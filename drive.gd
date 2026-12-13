extends RefCounted
var game
var in_cab := false
var remote := false
var operator := false
var manual_speed := 0.0
var top := 0.0
var odometer := 0.0
var doors_open := false
var cab_button: Button
var controls := []
var bottom := Panel.new()
var readout: Label
var memory := Vector3.ZERO
var saved_angles := Vector2.ZERO
var ride_time := 0.0
var dashboard := false
var throttle := 0

func setup(session):
	game = session
	game.ui.add_child(bottom)
	bottom.add_theme_stylebox_override("panel",game.style("0e1c2eef",16))
	cab_button = game.button("К машинисту",toggle,game.ui)
	for entry in [["−",slower],["+",faster],["Стоп",stop],["Двери",doors]]:
		var b: Button = game.button(entry[0],entry[1],game.ui)
		controls.append(b)
	layout()
	visible(false)

func layout():
	var size: Vector2 = game.get_viewport().get_visible_rect().size
	cab_button.position = Vector2(55,75)
	cab_button.size = Vector2(161,45)
	var widths := [65,65,91,117]
	var left := size.x/2-183
	bottom.position = Vector2(left-8,size.y-92)
	bottom.size = Vector2(382,68)
	for i in 4:
		controls[i].position = Vector2(left,size.y-85)
		controls[i].size = Vector2(widths[i],54)
		left += widths[i]+8

func visible(show: bool):
	cab_button.visible = show and not game.platform and not game.drone and not game.deck.live
	var panel_on := cab_button.visible and remote and operator
	bottom.visible = panel_on
	for control in controls: control.visible = panel_on

func toggle():
	if in_cab:
		exit_cab()
		return
	if game.sitting: game.stand()
	memory = game.offset
	saved_angles = Vector2(game.yaw,game.pitch)
	game.offset = Vector3(0.35*game.direction,1.69,-30.32*game.direction)
	game.yaw = 0.27+(PI if game.direction<0 else 0.0)
	game.pitch = -0.11
	game.velocity = Vector3.ZERO
	in_cab = true
	game.toast("Кабина    •    "+game.Fleet.NAMES[game.train_type])

func exit_cab():
	if not in_cab: return
	in_cab = false
	game.offset = memory
	game.yaw = saved_angles.x
	game.pitch = saved_angles.y
	game.velocity = Vector3.ZERO

func get_remote():
	if not in_cab: return
	if not remote:
		remote = true
		game.crowd.say(game.world.driver,"Бери пульт. Линия свободна.",true)
		game.yaw = 0.04+(PI if game.direction<0 else 0.0)
		game.pitch = -0.134
		game.offset = Vector3(0.39*game.direction,1.945,-31.04*game.direction)
		game.world.remote_prop.visible = false
	set_operator(true)

func set_operator(value: bool):
	operator = value
	if value:
		if game.driving:
			manual_speed = game.speed
			throttle = roundi(manual_speed*3.6)
		else:
			throttle = 0
			manual_speed = 0
	else:
		doors_open = false
		if game.driving:
			var progress: float = absf(game.train_z+game.station*game.Route.LENGTH)/game.Route.LENGTH
			var a := 0.0
			var b := 1.0
			for i in 16:
				var u := (a+b)*0.5
				if u*u*u*(10.0-15*u+6*u*u)<progress: a = u
				else: b = u
			game.elapsed = 1.6+(a+b)*0.5*(game.duration-1.6)

func slower():
	throttle = maxi(0,throttle-20)

func faster():
	if not game.driving:
		game.depart()
		if not game.driving: return
	throttle = mini(throttle+20,limit())

func limit() -> int:
	return [110,220,158,92,190,126][game.train_type]

func stop():
	throttle = 0

func doors():
	doors_open = not doors_open
	game.audio.note(0.89 if doors_open else 1.17)
	var text := "Двери закрыты"
	if doors_open:
		text = "Межвагонные двери открыты" if game.driving and game.train_type!=2 else "Двери открыты"
		if game.train_type==2 and game.driving: text = "Двери открыты    •    Поле активно"
	game.toast(text)

func drive(dt: float):
	game.elapsed += dt
	var remaining: float = absf(game.train_z+(game.station+game.direction)*game.Route.LENGTH)
	var wanted := minf(throttle/3.6,sqrt(maxf(0,remaining)*8.0))
	if game.elapsed<1.6: wanted = 0.0
	manual_speed = move_toward(manual_speed,wanted,(4.8 if wanted<manual_speed else 2.45)*dt)
	game.speed = manual_speed
	game.train_z -= game.direction*minf(remaining,manual_speed*dt)
	if remaining<0.24:
		game.train_z = -(game.station+game.direction)*game.Route.LENGTH
		manual_speed = 0
		throttle = 0
		doors_open = false
		game.arrive()

func step(dt: float):
	visible(not game.screen.visible and not game.greeting)
	cab_button.text = "В салон" if in_cab else "К машинисту"
	if game.driving:
		ride_time += dt
		top = maxf(top,game.speed*3.6)
		odometer += dt*game.speed
	if game.screen.visible: return
	if in_cab:
		game.stick.hide()
		game.roof.hide()
		game.route_button.hide()
		game.act.text = "Взять пульт" if not remote else ("Автопилот" if operator else "Вести поезд")
		game.alt.text = "Машинист"
		game.alt.show()
	if operator and not game.deck.live and not game.drone and not game.platform:
		var remain: float = absf(game.train_z+(game.station+game.direction)*game.Route.LENGTH)
		game.hud.text = "%d км/ч   •   Цель %d   /   %d м"%[roundi(game.speed*3.6),throttle,ceili(remain)]
		controls[3].text = "Закрыть" if doors_open else "Открыть"
		if not in_cab and not game.driving: game.act.text = "Автопилот"

func stats():
	dashboard = true
	game.clear_page("В пути")
	game.caption(game.Fleet.NAMES[game.train_type]+"    •    "+game.Route.NAMES[game.station+game.direction],16)
	readout = game.caption("",18)
	game.button("Назад",game.home,game.menu)
	refresh()

func refresh():
	if not is_instance_valid(readout) or not game.screen.visible or game.page_name!="В пути":
		dashboard = false
		return
	var remain: float = absf(game.train_z+(game.station+game.direction)*game.Route.LENGTH)
	readout.text = "\n%d км/ч   •   пик %d км/ч\n\nДо станции   %d м\nПройдено   %.2f км\nВ поездке   %02d:%02d\nПерегонов   %d\n"%[roundi(game.speed*3.6),roundi(top),ceili(remain),odometer/1000,int(ride_time)/60,int(ride_time)%60,game.stat("rides")]
