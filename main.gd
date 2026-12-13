extends Node3D

const World = preload("res://world.gd")
const SAVE = "user://profile.cfg"
var world := World.new()
var camera := Camera3D.new()
var ui := CanvasLayer.new()
var hud := Label.new()
var hint := Label.new()
var action: Button
var mobile: Button
var keys := []
var pad := Label.new()
var panel := PanelContainer.new()
var menu := VBoxContainer.new()
var profile := ConfigFile.new()
var audio := preload("res://sound.gd").new()
var events := []
var playback := false
var playback_time := 0.0
var night := false
var clock := 0.0
var station := 0
var ride := false
var elapsed := 0.0
var score := 0
var rival := 0
var streak := 0
var beat := 0
var target := 0
var resolved := false
var yaw := 0.55
var pitch := 0.0
var player := Vector3(6,1.67,4)
var stick := Vector2.ZERO
var move_id := -1
var look_id := -1
var origin := Vector2.ZERO
var notice := ""
var expires := 0.0
var recorded := false
var flash := 0.0
var contact := -1

func _ready():
	if profile.load(SAVE)!=OK: profile.clear()
	add_child(audio)
	add_child(world)
	add_child(camera)
	camera.fov = 77
	world.construct(camera)
	add_child(ui)
	setup_ui()
	layout()
	get_viewport().size_changed.connect(layout)
	launch_screen()

var at_start := true

func launch_screen():
	camera.position = Vector3(7,1.8,5.4)
	camera.rotation.y = 0.72
	world.animate(0,0,true)
	for control in [mobile,hud,pad,action,hint,keys[0],keys[1],world.hands[0],world.hands[1]]:
		control.hide()
	page("СОСНЫ    ━━━    ОЗЁРНАЯ")
	var title := Label.new()
	title.text = "VEYRILOQ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",48)
	title.add_theme_color_override("font_color",Color("64efca"))
	menu.add_child(title)
	menu.move_child(title,0)
	var space := Control.new()
	space.custom_minimum_size.y = 30
	menu.add_child(space)
	var start := button("На платформу",begin,menu)
	start.custom_minimum_size.y = 64
	start.add_theme_stylebox_override("normal",style("13786e"))
	button("Сразу в поединок Pulse",quick_start,menu)
	var version := Label.new()
	version.text = "Версия 0.2.1    •    30 секунд на заезд"
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu.add_child(version)
	menu.alignment = BoxContainer.ALIGNMENT_CENTER

func begin():
	at_start = false
	menu.alignment = BoxContainer.ALIGNMENT_BEGIN
	panel.hide()
	for control in [mobile,hud,pad,action,hint,world.hands[0],world.hands[1]]:
		control.show()
	show_message("СОСНЫ    /    Подойди к оранжевым дверям",4)

func quick_start():
	begin()
	player = Vector3(3.2,1.67,0)
	interact()

func stat(key: String) -> int:
	return int(profile.get_value("career",key,100 if key=="cash" else 0))

func put(key: String, value: int):
	profile.set_value("career",key,value)

func save():
	if profile.save(SAVE)!=OK: show_message("Ошибка сохранения профиля")

func style(color: String, radius := 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(color)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(10)
	return s

func button(title: String, callback: Callable, parent: Node = ui) -> Button:
	var b := Button.new()
	b.text = title
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_stylebox_override("normal",style("122039ec"))
	b.add_theme_stylebox_override("pressed",style("cc482a"))
	b.add_theme_stylebox_override("hover",style("243757"))
	b.custom_minimum_size = Vector2(0,43)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func setup_ui():
	for label in [hud,hint,pad]:
		ui.add_child(label)
		label.add_theme_font_size_override("font_size",17)
		label.add_theme_stylebox_override("normal",style("10182ccc"))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pad.text = "✥"
	pad.add_theme_font_size_override("font_size",40)
	pad.add_theme_stylebox_override("normal",style("121c3477",48))
	pad.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action = button("Войти",interact)
	action.add_theme_stylebox_override("normal",style("db4826"))
	mobile = button("Телефон",phone)
	for i in 2:
		var b := button("ЛЕВАЯ" if i==0 else "ПРАВАЯ",hit.bind(i))
		b.add_theme_stylebox_override("normal",style("127e79" if i==0 else "d54629"))
		keys.append(b)
	ui.add_child(panel)
	panel.add_theme_stylebox_override("panel",style("0a1224fa",24))
	panel.add_child(menu)
	panel.hide()

func layout():
	var size := get_viewport().get_visible_rect().size
	hud.position = Vector2(54,16)
	mobile.position = Vector2(size.x-179,16)
	mobile.size = Vector2(125,45)
	hint.position = Vector2(size.x/2-270,72)
	hint.size = Vector2(540,44)
	pad.position = Vector2(69,size.y-135)
	pad.size = Vector2(95,95)
	action.position = Vector2(size.x-265,size.y-105)
	action.size = Vector2(210,61)
	for i in 2:
		keys[i].position = Vector2(60 if i==0 else size.x-225,size.y-120)
		keys[i].size = Vector2(165,76)
	panel.position = Vector2(size.x/2-177,12)
	panel.size = Vector2(354,size.y-24)

func show_message(message: String, seconds := 1.8):
	notice = message
	expires = clock+seconds

func page(title: String):
	stick = Vector2.ZERO
	move_id = -1
	look_id = -1
	for item in menu.get_children():
		menu.remove_child(item)
		item.queue_free()
	panel.show()
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",18)
	menu.add_child(label)
	menu.add_theme_constant_override("separation",3)

func phone():
	if at_start: return
	if playback:
		stop_replay()
		return
	if panel.visible:
		panel.hide()
		return
	page("PULSE    /    %d ₽    •    %d подписч." % [stat("cash"),stat("fans")])
	button("Камера   •   "+("выключить" if recorded else "включить"),toggle_camera,menu)
	button("Лента и публикации",feed,menu)
	button("Маркет и рюкзак",market,menu)
	button("Карта и рекорды",map_page,menu)
	button("Сообщения",chat,menu)
	button("Настройки   /   "+("Ночь" if night else "Закат"),settings,menu)
	button("Закрыть",panel.hide,menu)

func settings():
	page("ОКРУЖЕНИЕ")
	button("Сменить время суток",toggle_night,menu)
	button("Тени   •   "+("Вкл" if world.sun.shadow_enabled else "Выкл"),toggle_shadows,menu)
	button("Назад",back,menu)

func toggle_night():
	night = not night
	world.sun.light_energy = 0.13 if night else 1.0
	world.environment.ambient_light_energy = 0.36 if night else 0.8
	world.sky.sky_top_color = Color("081035" if night else "416ab0")
	world.sky.sky_horizon_color = Color("354174" if night else "ffbf92")
	world.environment.fog_light_color = Color("253356" if night else "ffccaa")
	panel.hide()

func toggle_shadows():
	world.sun.shadow_enabled = not world.sun.shadow_enabled
	settings()

func chat():
	page("МАКС   /   соперник\n\nЛови кольцо по сигналу «ЛОВИ».\nСлева мятные, справа красные.\nТри подряд дают бонус.\n\nВключи камеру перед поездкой,\nчтобы выложить результат.")
	button("Назад",back,menu)

func back():
	panel.hide()
	phone()

func toggle_camera():
	recorded = not recorded
	panel.hide()
	show_message("Камера включена" if recorded else "Камера выключена")

func feed():
	page("ЛЕНТА   /   %d просмотров\nПубликаций   %d\n\n%s" % [stat("views"),stat("posts"),profile.get_value("career","comment","Сними свой первый заезд")])
	if not ride and profile.has_section_key("career","events"):
		button("Смотреть повтор",replay,menu)
	if stat("clip")>0:
		button("Выложить заезд • %d очков" % stat("clip"),publish,menu)
	button("Назад",back,menu)

func replay():
	panel.hide()
	events = profile.get_value("career","events").duplicate(true)
	playback = true
	playback_time = 0
	station = stat("film_start")
	show_message("ПОВТОР    •    ×2",1.3)

func replay_frame(dt: float):
	playback_time += dt*2
	var p := clampf(playback_time/30,0,1)
	var z := -600*lerpf(float(station),1.0-station,smoothstep(0,1,p))
	world.animate(clock,z,false)
	audio.update(4*p*(1-p))
	camera.position = Vector3(0,1.6,z)
	camera.rotation = Vector3(0,station*PI,0)
	var index := mini(int(playback_time/1.5),events.size()-1)
	var event: Array = events[index]
	var phase := fposmod(playback_time,1.5)
	var pressed: bool = event[1]>=0 and phase>=event[1]
	for i in 2:
		var dir := 1-2*station
		world.rings[i].visible = event[0]==i and not pressed
		world.rings[i].position = Vector3((2*i-1)*0.53*dir,1.55,-maxf(0.94,8-phase*6.4)*dir)
		var extend := 0.2 if pressed and event[2]==i else 0.0
		world.hands[i].position = Vector3((2*i-1)*0.36,-0.31+extend,-0.45-extend)
		keys[i].hide()
	pad.hide()
	action.hide()
	hud.text = "ПОВТОР    /    %02d с" % int(playback_time)
	hint.hide()
	mobile.text = "Закрыть"
	if p>=1: stop_replay()

func stop_replay():
	playback = false
	mobile.text = "Телефон"
	station = int(round(-player.z/600))
	walk(0)
	for ring in world.rings: ring.hide()
	audio.update(0)
	feed()

func publish():
	var points := stat("clip")
	if points==0: return
	var views := points*(2+stat("lens"))+stat("fans")
	put("views",stat("views")+views)
	put("fans",stat("fans")+int(views/12.0))
	put("cash",stat("cash")+int(views/9.0))
	put("posts",stat("posts")+1)
	put("clip",0)
	profile.set_value("career","comment","Лера   •   Вот это серия!" if points>=120 else "Костя   •   Давай реванш?")
	save()
	feed()

func market():
	page("РЮКЗАК    /    %d ₽\n\nКамера ур. %d   •   Магнит ур. %d" % [stat("cash"),stat("lens")+1,stat("mag")+1])
	for key in ["lens","mag"]:
		var cost := 75*(stat(key)+1)
		var b := button(("Объектив" if key=="lens" else "Магнит")+"   /   "+("MAX" if stat(key)>=3 else "%d ₽"%cost),buy.bind(key,cost),menu)
		b.disabled = stat("cash")<cost or stat(key)>=3
	button("Назад",back,menu)

func buy(key: String,cost: int):
	if stat("cash")>=cost and stat(key)<3:
		put("cash",stat("cash")-cost)
		put(key,stat(key)+1)
		save()
	market()

func map_page():
	page("VEYRILOQ\n\nСосны   ━━━━━   Озёрная\n  0 м                            600 м\n\nПобеды   %d   /   %d\nРекорд   %d очков" % [stat("wins"),stat("runs"),stat("best")])
	button("Назад",back,menu)

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_TAB: phone()
		if panel.visible: return
		match event.keycode:
			KEY_E: interact()
			KEY_Q: hit(0)
			KEY_R: hit(1)
	if panel.visible or ride or playback: return
	if event is InputEventScreenTouch:
		if not event.pressed:
			if event.index==move_id:
				move_id = -1
				stick = Vector2.ZERO
			if event.index==look_id: look_id = -1
		elif event.position.x<get_viewport().get_visible_rect().size.x*0.42:
			move_id = event.index
			origin = event.position
		else: look_id = event.index
	if event is InputEventScreenDrag:
		if event.index==move_id: stick = ((event.position-origin)/51).limit_length()
		if event.index==look_id: look(event.relative)
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and look_id<0:
		look(event.relative)

func look(delta: Vector2):
	yaw -= delta.x*0.005
	pitch = clampf(pitch-delta.y*0.004,-1.15,1.15)

func interact():
	if ride or panel.visible or playback: return
	if player.x>4.5 or abs(player.z+600*station)>2.6:
		if contact>=0:
			meet()
		else:
			show_message("К дверям   •   %.0f м" % player.distance_to(Vector3(2,1.67,-600*station)))
		return
	events = []
	ride = true
	elapsed = 0
	score = 0
	streak = 0
	rival = 0
	beat = -1
	show_message("Лови кольцо, когда оно станет большим",1.3)

func hit(side: int):
	if not ride or resolved or panel.visible or beat<0: return
	resolved = true
	events[beat][1] = fposmod(elapsed,1.5)
	events[beat][2] = side
	var error := absf(fposmod(elapsed,1.5)-1.12)
	if side==target and error<=0.26+stat("mag")*0.035:
		streak += 1
		score += 10+mini(6,streak/3)*2
		world.sparks(camera,side)
		audio.note(1.0+streak*0.025)
		flash = 0.23
		show_message("Серия ×%d" % streak,0.42)
		if OS.has_feature("mobile"): Input.vibrate_handheld(25)
	else:
		streak = 0
		audio.note(0.45)
		show_message("Мимо!" if side==target else "Другая рука",0.4)

func travel(dt: float):
	elapsed += dt
	var u := minf(elapsed/30.0,1.0)
	audio.update(4*u*(1-u))
	var progress := smoothstep(0,1,u)
	var z := -600.0*lerpf(float(station),1.0-station,progress)
	world.carriage.position.z = z
	camera.position = Vector3(sin(elapsed*3)*0.035,1.6+sin(elapsed*7)*0.02,z)
	camera.rotation = Vector3(0,PI*station,sin(elapsed*2)*0.02)
	var current := int(elapsed/1.5)
	if current!=beat:
		if beat>=0:
			if not resolved: streak = 0
			if (beat*7+stat("runs"))%10<6: rival += 10
		beat = current
		target = randi_range(0,1)
		if beat<20: events.append([target,-1.0,-1])
		resolved = false
	if elapsed>=30:
		finish()
		return
	var phase := fposmod(elapsed,1.5)
	var ready := absf(phase-1.12)<=0.26+stat("mag")*0.035
	for i in 2:
		var ring: Node3D = world.rings[i]
		ring.visible = i==target and not resolved
		ring.position = Vector3((2*i-1)*0.53,1.55,-maxf(0.94,8.0-phase*6.4))*(1-2*station)
		ring.position.y = 1.55
		keys[i].text = "ЛОВИ!" if i==target and ready and not resolved else ("ЛЕВАЯ" if i==0 else "ПРАВАЯ")
	hud.text = "ТЫ %d    /    МАКС %d     •    %d с    %s" % [score,rival,ceil(30-elapsed),"● REC" if recorded else ""]
	if expires<=clock: hint.text = "◀   ЛЕВАЯ" if target==0 else "ПРАВАЯ   ▶"

func finish():
	ride = false
	station = 1-station
	player = Vector3(3.2,1.67,-600*station)
	yaw = -PI/2
	pitch = 0
	put("runs",stat("runs")+1)
	if score>rival: put("wins",stat("wins")+1)
	put("best",maxi(score,stat("best")))
	var reward := 15+score/4+(40 if score>rival else 0)
	put("cash",stat("cash")+reward)
	if recorded and score>=stat("clip"):
		put("clip",score)
		profile.set_value("career","events",events.duplicate(true))
		put("film_start",1-station)
	save()
	page("%s   /   +%d ₽\n\nТы   %d     •     Макс   %d\nРекорд   %d" % [("ПОБЕДА" if score>rival else ("НИЧЬЯ" if score==rival else "ФИНИШ")),reward,score,rival,stat("best")])
	if recorded and stat("clip")>0: button("В ленту",feed,menu)
	button("На платформу",panel.hide,menu)

func walk(dt: float):
	var move := stick+Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	move = move.limit_length()
	player += Vector3(move.x,0,move.y).rotated(Vector3.UP,yaw)*dt*4.4
	player.x = clampf(player.x,2.52,8.85)
	player.z = clampf(player.z,-600*station-29,-600*station+29)
	camera.position = player+Vector3.UP*sin(clock*11)*0.035*move.length()
	camera.rotation = Vector3(pitch,yaw,0)
	contact = -1
	for i in world.walkers.size():
		if world.walkers[i][0].position.distance_to(player-Vector3.UP*1.67)<1.9: contact=i
	var near: bool = player.x<=4.5 and abs(player.z+600*station)<=2.6
	action.text = "Начать Pulse" if near else ("Поговорить" if contact>=0 else "Где вход?")
	hud.text = "%s   /   %d ₽   %s" % ["СОСНЫ" if station==0 else "ОЗЁРНАЯ",stat("cash"),"● REC" if recorded else ""]
	world.carriage.position.z = -600*station
	if expires<=clock: hint.text = ""

func _process(dt: float):
	if at_start:
		clock += dt
		world.animate(clock,0,true)
		camera.rotation.y = 0.72+sin(clock*0.23)*0.16
		return
	if panel.visible: return
	clock += dt
	if playback:
		replay_frame(dt)
		return
	flash = maxf(0,flash-dt)
	if ride: travel(dt)
	else: walk(dt)
	world.animate(clock,world.carriage.position.z,not ride)
	for i in 2:
		keys[i].visible = ride
		if not ride: world.rings[i].hide()
		var reach := flash if i==target else 0.0
		world.hands[i].position = Vector3((2*i-1)*0.36,-0.31+reach*0.72,-0.45-reach)
		world.hands[i].rotation.x = 0.37
	pad.visible = not ride
	action.visible = not ride
	if expires>clock: hint.text = notice
	hint.visible = hint.text!=""

var opponent := 0
var health := 100
var stamina := 100
var foe_health := 100
var incoming := 0
var bout_log := ""

func meet():
	opponent = contact
	var rank := opponent%3+1
	page("%s   •   Уровень %d\n\n%s" % [["Миша","Лера","Макс"][rank-1],rank,["До Озёрной всего полминуты.","Сними заезд на камеру!","Хочешь проверить реакцию?"][rank-1]])
	button("Спортивный спарринг",start_bout,menu)
	button("Попрощаться",panel.hide,menu)

func start_bout():
	health = 100
	foe_health = 100
	stamina = 100
	bout_log = "Блок восстанавливает силы"
	next_round()

func next_round():
	incoming = randi_range(0,2)
	var prompt: String = ["Соперник атакует","Соперник в защите","Соперник устал"][incoming]
	page("СПАРРИНГ    /    Уровень %d\nВы %d    •    Соперник %d\nСилы %d%%\n\n%s\n%s" % [opponent%3+1,health,foe_health,stamina,prompt,bout_log])
	button("Быстрый удар   •   10",round_action.bind(0),menu).disabled = stamina<10
	button("Сильный удар   •   30",round_action.bind(1),menu).disabled = stamina<30
	button("Блок   •   +25",round_action.bind(2),menu)
	button("Закончить",panel.hide,menu)

func round_action(choice: int):
	var rank := opponent%3+1
	var damage: int = [13,29,0][choice]
	var received := 0
	stamina = mini(100,stamina+int([-10,-30,25][choice]))
	if incoming==1: damage = 3 if choice==0 else 0
	if incoming==0:
		received = 9+rank*6
		if choice==2:
			damage = 8
			received = 0
		elif choice==1: damage = 0
	if choice==2 and incoming!=0: received = rank*2
	if incoming==2 and choice==1: damage += 5
	health = maxi(0,health-received)
	foe_health = maxi(0,foe_health-damage)
	audio.note(0.7 if received>0 else 1.15)
	bout_log = "Потеряно %d   •   Нанесено %d" % [received,damage]
	if health>0 and foe_health>0:
		next_round()
		return
	if health>0:
		put("cash",stat("cash")+rank*15)
		put("bouts",stat("bouts")+1)
		save()
		page("ПОБЕДА   /   +%d ₽" % (rank*15))
	else:
		page("ПОРАЖЕНИЕ")
	button("Реванш",start_bout,menu)
	button("На платформу",panel.hide,menu)
