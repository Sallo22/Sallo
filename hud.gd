extends Control
const MILK := Color("fbfcf1")
const LIME := Color("dbff4a")
const INK := Color("121920")
const SLATE := Color("2a333c")
const STOP := Color("ff7949")
const HINT := Color("bdc6c6")
const GLASS := Color("0d1822b5")
const Sim = preload("res://ride.gd")
const Bike = preload("res://bike.gd")
var g
var base: Font
var bold: FontVariation
var axis := Vector2.ZERO
var gas := 0.
var brake := 0.
var joy := -1
var throttle := -1
var orbit_id := -1
var home := Vector2.ZERO
var gas_start := Vector2.ZERO
var swipe := false
var previous_x := 0.
var buttons := {}
var down := {}
var side := 52.
var w := 1000.
var h := 480.
var pad := Vector2.ZERO
var power := Vector2.ZERO
var stop := Vector2.ZERO
var styles := {}

func setup(session):
	g = session
	base = ThemeDB.fallback_font
	bold = FontVariation.new()
	bold.base_font = base
	bold.variation_embolden = .75
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(release)
	layout()

func layout():
	w = size.x
	h = size.y
	side = maxf(52.,(w-1150.)*.35)
	pad = Vector2(side+93,h-126.)
	power = Vector2(w-side-62,h-110.)
	stop = power+Vector2(-128,26)

func rect(x: float,y: float,dx: float,dy: float,tint: Color,radius:=0):
	if radius==0:
		draw_rect(Rect2(x,y,dx,dy),tint)
		return
	if not styles.has(radius):
		var fresh := StyleBoxFlat.new()
		fresh.bg_color = Color.WHITE
		fresh.set_corner_radius_all(radius)
		fresh.corner_detail = 10
		styles[radius] = fresh
	var skin: StyleBoxFlat = styles[radius]
	skin.bg_color = tint
	draw_style_box(skin,Rect2(x,y,dx,dy))

func label(s: String,x: float,y: float,sz: int,col:=MILK,align:=0,strong:=false,shade:=false):
	var font: Font = bold if strong else base
	var width := font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x if align!=0 else 0.
	var at := Vector2(roundf(x-width*align*.5),roundf(y))
	if shade: draw_string_outline(font,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,5,Color("111820ad"))
	draw_string(font,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func slant(s: String,x: float,y: float,sz: int,col:=MILK):
	draw_set_transform_matrix(Transform2D(Vector2.RIGHT,Vector2(-.21,1),Vector2(x,y)))
	label(s,0,0,sz,col,0,true)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func stripe(p: Vector2,dx: float,dy: float,col: Color):
	var a := Vector2(dy*.29,-dy)
	draw_colored_polygon(PackedVector2Array([p,p+a,p+a+Vector2(dx,0),p+Vector2(dx,0)]),col)

func hit(id: String,x: float,y: float,dx: float,dy: float):
	buttons[id] = Rect2(x,y,dx,dy)

func button(id: String,s: String,x: float,y: float,dx: float,dy: float,primary:=false,sz:=17):
	var selected := down.values().has(id)
	rect(x,y,dx,dy,(LIME if primary else SLATE).darkened(.18 if selected else 0.),12)
	label(s,x+dx*.5,y+dy*.5+sz*.34,sz,INK if primary else MILK,1,true)
	hit(id,x,y,dx,dy)

func back_button():
	button("back","‹   Назад",side,h*.5-208,110,44,false,16)

func credits(x: float,y: float,amount: int):
	draw_circle(Vector2(x,y),10,LIME,true,-1,true)
	draw_circle(Vector2(x,y),6,INK,false,1.5,true)
	label(str(amount)+" кр.",x+18,y+6,17,MILK,0,true)

func _draw():
	if g==null: return
	buttons.clear()
	layout()
	if g.page=="ride":
		in_game()
		return
	if g.page in ["pause","finish"]:
		pause_screen()
		return
	var edge := side+380.
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(edge+35,0),Vector2(edge-20,h),Vector2(0,h)]),Color("0c131af5"))
	var y := (h-480)*.5
	if g.page=="main":
		for j in 3: stripe(Vector2(side+2+j*9,y+49),5,16,LIME if j==0 else STOP)
		label("МОТОПАРК   /   ПОРТ 17",side+39,y+46,14,HINT,0,true)
		slant("КРЕН",side-1,y+140,89)
		stripe(Vector2(side+275,y+139),18,63,LIME)
		stripe(Vector2(side+301,y+139),10,63,LIME)
		label("РЕЖИМ",side,y+188,13,HINT,0,true)
		button("free","Свободный",side,y+201,163,48,not g.mode,16)
		button("race","Заезд   90 с",side+171,y+201,158,48,g.mode,16)
		label("Рекорд    %d очков"%g.record if g.mode else "Лучшее вилли    %d м"%floori(g.best),side,y+276,15,HINT)
		button("start","",side,y+297,329,61,true,21)
		label("ЕХАТЬ",side+21,y+335,21,INK,0,true)
		var arrow := Vector2(side+299,y+327)
		for j in 2:
			draw_polyline(PackedVector2Array([arrow+Vector2(-11*j,-7),arrow+Vector2(7-11*j,0),arrow+Vector2(-11*j,7)]),INK,3.,true)
		button("garage","Гараж",side,y+369,161,51,false,17)
		button("help","Управление",side+169,y+369,160,51,false,16)
		label("НАСТРОЙКИ",side+3,y+452,13,HINT,0,true)
		hit("settings",side,y+423,136,48)
		credits(side+229,y+447,g.wallet)
		machine_tag()
	elif g.page=="garage":
		back_button()
		credits(side+220,y+54,g.wallet)
		slant("ГАРАЖ",side,y+126,44)
		for i in 3:
			button("bike%d"%i,Sim.TITLES[i],side+111*i,y+148,104,43,g.sim.model==i,14)
		label("ЦВЕТ",side,y+226,13,HINT,0,true)
		for i in 6:
			var center := Vector2(side+102+i*41,y+221)
			draw_circle(center,12,Bike.PAINT[i],true,-1,true)
			if g.paint[g.sim.model]==i: draw_circle(center,16,MILK,false,1.55,true)
			hit("color%d"%i,center.x-19,center.y-20,39,41)
		for i in 3:
			var level: int = g.sim.upgrades[i]
			var row := y+249.+i*43.
			label(["Разгон","Баланс","Тормоз"][i],side,row+23,15,MILK,0,true)
			for k in 3: rect(side+105+k*24,row+12,19,9,LIME if level>k else SLATE,3)
			button("tune%d"%i,"+  %d кр."%((level+1)*70) if level<3 else "Макс.",side+197,row,130,35,false,14)
		var title := "Выбрать" if g.owns[g.sim.model] else "Открыть   •   %d кр."%Sim.COST[g.sim.model]
		button("buy",title,side,y+395,327,55,true,19)
		machine_tag()
	elif g.page=="settings":
		back_button()
		slant("НАСТРОЙКИ",side,y+135,40)
		button("sun","Свет    /    "+("Ночь" if g.park.night else "Закат"),side,y+169,331,54)
		button("fx","Графика    /    "+["Авто","Лёгкая","Высокая"][g.fps_mode],side,y+235,331,54)
		button("sound","Звук    /    "+("Выкл" if g.sound.muted else "Вкл"),side,y+301,331,54)
		button("back","Готово",side,y+388,331,54,true)
	elif g.page=="help":
		back_button()
		slant("УПРАВЛЕНИЕ",side,y+126,38)
		var rows := [["Левый круг","Повороты и наклон"],["Потяни вниз","Поднять колесо"],["Зелёный круг","Газ"],["Свайп от газа вверх","Трюк или 360°"],["Серый круг","Тормоз"]]
		for i in rows.size():
			var off := y+165.+i*39.
			label(rows[i][0],side,off,14,HINT)
			label(rows[i][1],side+329,off,14,MILK,2,true)
			rect(side,off+11,329,1,SLATE)
		label("Опусти колесо, чтобы забрать очки.",side,y+364,15,LIME)
		button("start","Ехать",side,y+394,330,54,true)
	if g.tip_time>0: toast(g.tip,w*.70,65.)

func machine_tag():
	var i: int = g.sim.model
	rect(w-side-284,h-90,284,64,Color("101921d9"),14)
	stripe(Vector2(w-side-264,h-44),6,29,Bike.PAINT[g.paint[i]])
	label(Sim.TITLES[i],w-side-238,h-59,20,MILK,0,true)
	label(["Питбайк","Электробайк","Мотард"][i],w-side-238,h-39,14,HINT)
	label("%d"%roundi((Sim.TOP[i]+g.sim.upgrades[0]*1.3)*3.6),w-side-36,h-58,22,LIME,1,true)
	label("км/ч",w-side-36,h-39,12,HINT,1)

func pause_screen():
	rect(0,0,w,h,Color("0c121ab9"))
	var cx := w*.5
	var y := h*.5-211.
	var x := cx-162
	rect(cx-194,y,388,422,Color("121a21f9"),24)
	var end: bool = g.page=="finish"
	label("ЛИЧНЫЙ РЕКОРД" if end and g.new_best else ("ФИНИШ" if end else "ПАУЗА"),cx,y+55,28,LIME,1,true)
	label("%d очков   /   +%d кр."%[g.sim.score,g.sim.coins],cx,y+98,20,MILK,1,true)
	label("Вилли %d м   •   Ворота %d   •   Путь %.2f км"%[floori(g.sim.longest),g.sim.marks,g.sim.travel/1000.],cx,y+129,14,HINT,1)
	button("again" if end else "continue","Ещё заезд" if end else "Продолжить",x,y+157,324,52,true)
	if end:
		button("garage","Гараж",x,y+222,324,48)
		button("swap","Свободная езда",x,y+282,324,48)
	else:
		button("again","Сначала",x,y+222,324,48)
		button("reset","Вернуть байк",x,y+282,324,48)
	button("menu","Главное меню",x,y+342,324,48)

func toast(s: String,x: float,y: float):
	var width := base.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+43
	rect(x-width/2,y-22,width,40,Color("101920dd"),14)
	label(s,x,y+4,16,MILK,1,true)

func in_game():
	var sim = g.sim
	rect(side,22,57,45,GLASS,16)
	for i in 2: rect(side+20+i*11,35,6,19,MILK,2)
	hit("pause",side-4,17,65,56)
	rect(w-side-105,22,105,45,GLASS,16)
	label(["Сзади","От лица","Сбоку"][g.view],w-side-52,50,16,MILK,1,true)
	hit("camera",w-side-110,16,115,56)
	if sim.timed:
		var offset: Vector2 = sim.checkpoint()-Vector2(sim.pos.x,sim.pos.z)
		var phi: float = wrapf(atan2(-offset.x,-offset.y)-sim.yaw,-PI,PI)
		rect(w*.5-146,20,292,51,Color("111921db"),17)
		label("%d:%02d"%[ceili(90.-sim.elapsed)/60,ceili(90.-sim.elapsed)%60],w*.5-124,53,22,LIME,0,true)
		label(str(sim.score),w*.5+4,54,23,MILK,1,true)
		var center := Vector2(w*.5+73,46)
		var up := Vector2.UP.rotated(-phi)
		var right := up.rotated(PI*.5)
		draw_colored_polygon(PackedVector2Array([center+up*11,center-up*9+right*8,center-up*5,center-up*9-right*8]),LIME)
		label("%d м"%ceili(offset.length()),w*.5+119,51,14,MILK,1)
	if sim.message_time>0.:
		toast(sim.message,w*.5,105)
	elif sim.wheelie>1.5:
		var msg := "%d м    ×%d"%[floori(sim.wheelie),sim.combo]
		if sim.pitch>1.24: msg = "Баланс!"
		label(msg,w*.5,108,23,LIME if sim.pitch<1.24 else STOP,1,true,true)
	elif g.first and g.playtime<9. and sim.crash<=0.:
		toast("Газ справа   •   Левый круг вниз для вилли" if g.playtime<4.4 else "Свайп вверх от газа для трюка",w*.5,102)
	if sim.crash>0.:
		rect(0,0,w,h,Color(.11,.065,.046,sin(sim.crash*PI/1.16)*.32))
	for circle in [[pad,83.,Color("101c275c")],[stop,45.,GLASS],[power,59.,LIME if gas>0 else Color("daff4bd4")]]:
		draw_circle(circle[0],circle[1],circle[2],true,-1,true)
		draw_circle(circle[0],circle[1],Color("ffffff60"),false,1.3,true)
	draw_line(pad-Vector2(63,0),pad+Vector2(63,0),Color("ffffff4c"),1.6,true)
	draw_line(pad-Vector2(0,64),pad+Vector2(0,61),Color("ffffff4c"),1.6,true)
	draw_arc(pad,76,1.04,2.1,28,STOP if sim.pitch>1.24 else LIME,4.,true)
	draw_circle(pad+axis*61.,28.,Color("f6f7f1cf"),true,-1,true)
	label("ВИЛЛИ",pad.x,pad.y+104,12,MILK,1,true,true)
	label("ТОРМОЗ",stop.x,stop.y+5,13,STOP if brake>0 else MILK,1,true)
	label("ГАЗ",power.x,power.y+8,22,INK,1,true)
	for j in 2:
		var p := power+Vector2(0,-82-j*9)
		draw_polyline(PackedVector2Array([p+Vector2(-11,5),p+Vector2(0,-2),p+Vector2(11,5)]),MILK,2.,true)
	if sim.air or sim.pitch>.34: label("ТРЮК",power.x,power.y-111,14,LIME,1,true,true)

func release():
	buttons.clear()
	joy = -1
	throttle = -1
	orbit_id = -1
	gas = 0.
	brake = 0.
	axis = Vector2.ZERO
	down.clear()
	swipe = false

func keyboard():
	if joy<0:
		var x := float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A))
		var y := float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W))
		axis = Vector2(x,y*.7)
	if throttle<0:
		gas = float(Input.is_key_pressed(KEY_UP))
		brake = float(Input.is_key_pressed(KEY_DOWN))

func touch(id: int,p: Vector2,pressed: bool):
	if not pressed:
		if id==joy:
			joy = -1
			axis = Vector2.ZERO
		if id==throttle:
			throttle = -1
			gas = 0.
			brake = 0.
		if orbit_id==id: orbit_id = -1
		if down.has(id):
			var action: String = down[id]
			down.erase(id)
			if buttons.has(action) and buttons[action].grow(10).has_point(p): act(action)
		return
	for a in buttons:
		if buttons[a].has_point(p):
			down[id] = a
			return
	if g.page=="ride":
		if p.x<w*.45 and joy<0:
			joy = id
			home = pad if p.distance_to(pad)<108 else p
			move(id,p)
		elif p.x>w*.52 and throttle<0:
			throttle = id
			gas_start = p
			swipe = false
			move(id,p)
	elif g.page in ["main","garage"] and p.x>side+387:
		orbit_id = id
		previous_x = p.x

func move(id: int,p: Vector2):
	if id==orbit_id:
		g.orbit -= (p.x-previous_x)*.012
		previous_x = p.x
	elif id==joy:
		axis = ((p-home)/72.).limit_length()
		if absf(axis.x)<.11: axis.x = 0.
		if absf(axis.y)<.085: axis.y = 0.
	elif id==throttle:
		var stopping := p.distance_to(stop)<57.
		gas = 0. if stopping else 1.
		brake = 1.-gas
		if gas_start.y-p.y>54. and not swipe and not stopping:
			swipe = true
			g.sim.perform(axis.x)
		if p.y>gas_start.y-19: swipe = false

func _input(e):
	if e is InputEventScreenTouch: touch(e.index,e.position,e.pressed)
	elif e is InputEventScreenDrag: move(e.index,e.position)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.device!=-1: touch(99,e.position,e.pressed)
	elif e is InputEventMouseMotion and e.device!=-1 and e.button_mask & MOUSE_BUTTON_MASK_LEFT: move(99,e.position)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE:
			if g.page=="ride": g.pause_game()
			elif g.page=="pause": act("continue")
			else: act("back")
		elif e.keycode==KEY_SPACE and g.page=="ride": g.sim.perform(axis.x)
		elif e.keycode==KEY_C and g.page=="ride": act("camera")
		elif e.keycode==KEY_ENTER and g.page=="main": act("start")

func act(a: String):
	match a:
		"start","again": g.start()
		"free","race":
			g.mode = a=="race"
			g.save()
		"pause": g.pause_game()
		"continue": g.change("ride")
		"swap":
			g.mode = false
			g.start()
		"reset":
			g.sim.recover()
			g.change("ride")
		"camera":
			g.view = (g.view+1)%3
			g.show_ride(0.,true)
		"settings","help","garage":
			g.change(a)
		"back","menu":
			if g.page=="garage":
				g.select_bike(int(g.get_val("machine",0)))
			g.save()
			g.change("main")
		"sun":
			g.park.lighting(not g.park.night)
			g.save()
		"sound":
			g.sound.silence(not g.sound.muted)
			g.save()
		"fx":
			g.fps_mode = (g.fps_mode+1)%3
			g.quality()
			g.save()
		"buy": g.purchase()
		_:
			if a.begins_with("bike"): g.select_bike(int(a.right(1)))
			if a.begins_with("color"):
				g.paint[g.sim.model] = int(a.right(1))
				g.mount()
				g.menu_camera()
			if a.begins_with("tune"): g.tune(int(a.right(1)))
	buttons.clear()
	queue_redraw()
