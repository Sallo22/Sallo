extends Node3D
const Route = preload("res://world.gd")
const SAVE = "user://journey.cfg"
const Fleet = preload("res://fleet.gd")
var console := preload("res://drive.gd").new()
var runner := preload("res://runner.gd").new()
var crowd := preload("res://crowd.gd").new()
var hit_button: Button
var speak: Button
var patrol := preload("res://patrol.gd").new()
var traffic := preload("res://traffic.gd").new()
var held_phone := preload("res://phone_rig.gd").new()
var deck := preload("res://magdeck.gd").new()
var roof: Button
var route_button: Button
var duration := 62.0
var train_type := 0
const SPOT_RANGE = 125.0
var world := Route.new()
var audio := preload("res://sound.gd").new()
var eye := Camera3D.new()
var ui := CanvasLayer.new()
var note := Label.new()
var act: Button
var alt: Button
var phone: Button
var shot: Button
var stick := Control.new()
var knob := Panel.new()
var screen := PanelContainer.new()
var menu := VBoxContainer.new()
var photo := TextureRect.new()
var rain := CPUParticles3D.new()
var save := ConfigFile.new()
var platform := true
var sitting := false
var driving := false
var station := 0
var direction := 1
var elapsed := 0.0
var t := 0.0
var train_z := 0.0
var speed := 0.0
var distance_walked := 0.0
var offset := Vector3(31.6,1.63,4)
var velocity := Vector3.ZERO
var yaw := PI/2
var pitch := 0.19
var mobile_move := -1
var mobile_look := -1
var drag_anchor := Vector2.ZERO
var stick_vector := Vector2.ZERO
var greeting := true
var silent := false
var busy := false
var until := 0.0
var sky_mode := 0
var page_name := ""
var seated_side := 1
var drone := false
var drone_offset := Vector3.ZERO
var drone_velocity := Vector3.ZERO
var previous_view := Vector2.ZERO
var spring := Vector2.ZERO
var spring_speed := Vector2.ZERO
var last_shot := -10.0

static var checkpoint := -1

func _ready():
	save.load(SAVE)
	add_child(world)
	add_child(audio)
	add_child(eye)
	world.setup()
	patrol.setup(self)
	traffic.setup(self)
	choose_train(clampi(int(save.get_value("trip","kind",2)),0,Fleet.NAMES.size()-1))
	eye.far = 370
	eye.near = 0.045
	eye.fov = 70
	setup_rain()
	sky_mode = int(save.get_value("trip","sky",0))
	set_sky(sky_mode)
	add_child(ui)
	setup_ui()
	deck.setup(eye,ui)
	held_phone.setup(self)
	console.setup(self)
	add_child(crowd)
	crowd.setup(self)
	hit_button = button("Удар",crowd.punch,ui)
	speak = button("Говорить",crowd.talk,ui)
	runner.setup(self)
	layout()
	get_viewport().size_changed.connect(layout)
	welcome()
	if checkpoint>=0:
		station = checkpoint
		checkpoint = -1
		direction = -1 if station==2 else 1
		train_z = -station*Route.LENGTH
		choose_train(train_type)
		start()
	render_frame(0.7)

func setup_rain():
	eye.add_child(rain)
	rain.amount = 1400
	rain.lifetime = 0.72
	rain.local_coords = false
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(11,1,11)
	rain.position = Vector3(0,5,-4)
	rain.direction = Vector3(0,-1,0)
	rain.spread = 4
	rain.initial_velocity_min = 10
	rain.initial_velocity_max = 14
	var drop := BoxMesh.new()
	drop.size = Vector3(0.007,0.125,0.007)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("c2d4eb77")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = mat
	rain.mesh = drop

func set_sky(index: int):
	sky_mode = index
	world.weather(index)
	rain.emitting = index==2 and platform
	save.set_value("trip","sky",index)
	store()

func stat(key: String) -> int:
	return int(save.get_value("trip",key,100 if key=="cash" else 0))

func add_stat(key: String,amount: int):
	save.set_value("trip",key,stat(key)+amount)

func store():
	if save.save(SAVE)!=OK: toast("Не удалось сохранить поездку")

func style(color: String, radius := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(color)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(10)
	return s

func button(title: String,callback: Callable,parent: Node,primary := false) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = title
	b.custom_minimum_size = Vector2(0,43)
	b.add_theme_font_size_override("font_size",15)
	b.add_theme_stylebox_override("normal",style("ffda9bf5" if primary else "0a121cc2",20))
	b.add_theme_stylebox_override("hover",style("ffdfac" if primary else "243746"))
	b.add_theme_stylebox_override("pressed",style("c58049" if primary else "39607a"))
	if primary:
		for key in ["font_color","font_hover_color","font_pressed_color"]:
			b.add_theme_color_override(key,Color("16212e"))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func setup_ui():
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_font_size_override("font_size",15)
	note.add_theme_stylebox_override("normal",style("101b29bd"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui.add_child(note)
	phone = button("Телефон",open_phone,ui)
	shot = button("Камера",take_photo,ui)
	roof = button("На крышу",roof_action,ui,true)
	route_button = button("Поезда",show_trains,ui)
	act = button("К дверям",interact,ui,true)
	alt = button("Сесть",secondary,ui)
	ui.add_child(stick)
	stick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var circle := Panel.new()
	circle.add_theme_stylebox_override("panel",style("12233454",60))
	circle.size = Vector2(108,108)
	circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stick.add_child(circle)
	knob.add_theme_stylebox_override("panel",style("ffffff99",28))
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knob.size = Vector2(48,48)
	stick.add_child(knob)
	ui.add_child(screen)
	screen.add_theme_stylebox_override("panel",style("0f1c2bf4",24))
	screen.add_child(menu)
	menu.alignment = BoxContainer.ALIGNMENT_CENTER
	ui.add_child(photo)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.hide()
	photo.gui_input.connect(close_photo)

func layout():
	var size := get_viewport().get_visible_rect().size
	phone.position = Vector2(size.x-172,18)
	phone.size = Vector2(115,46)
	shot.position = Vector2(size.x-292,18)
	shot.size = Vector2(115,46)
	roof.position = Vector2(size.x-255,size.y-210)
	roof.size = Vector2(198,46)
	route_button.position = Vector2(size.x-172,72)
	route_button.size = Vector2(115,43)
	deck.resize()
	runner.resize()
	console.layout()
	hit_button.position = Vector2(size.x-367,size.y-91)
	hit_button.size = Vector2(102,56)
	speak.position = Vector2(size.x-388,size.y-149)
	speak.size = Vector2(123,48)
	act.position = Vector2(size.x-255,size.y-91)
	act.size = Vector2(198,56)
	alt.position = Vector2(size.x-255,size.y-150)
	alt.size = Vector2(198,48)
	stick.position = Vector2(66,size.y-151)
	note.position = Vector2(size.x/2-260,68)
	note.size = Vector2(520,42)
	if page_name=="В пути":
		screen.size = Vector2(273,398)
		screen.position = Vector2(size.x-331,(size.y-398)/2)
		photo.size = size
		return
	screen.size = Vector2(358,size.y-38)
	screen.position = Vector2(56 if greeting else (size.x-358)*0.5,19)
	photo.size = size

func caption(text: String, font_size := 17, tint := "ebeff2") -> Label:
	var item := Label.new()
	item.text = text
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_theme_font_size_override("font_size",font_size)
	item.add_theme_color_override("font_color",Color(tint))
	menu.add_child(item)
	return item

func clear_page(title: String):
	runner.hide_controls()
	stick_vector = Vector2.ZERO
	velocity = Vector3.ZERO
	mobile_move = -1
	mobile_look = -1
	for child in menu.get_children():
		child.hide()
		child.queue_free()
	page_name = title
	console.dashboard = title=="В пути"
	screen.add_theme_stylebox_override("panel",StyleBoxEmpty.new() if console.dashboard else style("0f1c2bf4",24))
	console.visible(false)
	crowd.words.hide()
	crowd.mark.hide()
	hit_button.hide()
	speak.hide()
	screen.show()
	deck.release()
	deck.mobile_box.hide()
	for control in [act,alt,phone,shot,stick,note,roof,route_button]: control.hide()
	for arm in crowd.arms: arm.hide()
	for palm in deck.hands: palm.hide()
	if title!="" and not console.dashboard: caption(title,23,"ffd599")
	layout()

func welcome():
	clear_page("")
	caption("V E Y R I L O Q",34)
	caption("Станция Сосны",22,"ffd599")
	caption("Свободная игра   /   0.8",15)
	button("Начать у вокзала",start,menu,true)
	button("Поезда   •   "+Fleet.NAMES[train_type],show_trains,menu)
	button("Быстрый старт   •   "+Fleet.NAMES[train_type if Fleet.is_field(train_type) else 2],quick_deck,menu)
	button("Время и погода",settings,menu)

func choose_train(kind: int):
	train_type = kind
	duration = Fleet.SECONDS[kind]
	if world.model!=kind:
		console.exit_cab()
		console.remote = false
		console.operator = false
		console.doors_open = false
		crowd.target = null
		world.set_train(kind)
		world.weather(sky_mode)
	traffic.choose(kind)
	for hall in world.stations:
		hall.update_board(Route.NAMES[station+direction],Fleet.NAMES[kind],34+stat("rides")%23)
	save.set_value("trip","kind",kind)
	store()

func show_trains():
	if driving or deck.live or drone: return
	clear_page("Выбор состава")
	var grille := GridContainer.new()
	grille.columns = 2
	grille.add_theme_constant_override("h_separation",6)
	grille.add_theme_constant_override("v_separation",7)
	menu.add_child(grille)
	for i in Fleet.NAMES.size():
		var label: String = Fleet.NAMES[i]+"\n"+Fleet.CATEGORY[i]
		var item := button(label,pick.bind(i),grille,i==train_type)
		item.custom_minimum_size = Vector2(165,57)
	button("Назад",back_from_fleet,menu)

func pick(kind: int):
	choose_train(kind)
	back_from_fleet()
	if not greeting: toast("Выбран состав   •   "+Fleet.NAMES[kind])

func back_from_fleet():
	if greeting: welcome()
	else: screen.hide()

func start():
	greeting = false
	screen.hide()
	layout()
	eye.fov = 69
	toast("Вход прямо   •   Кассы в зале слева",3)

func quick_deck():
	start()
	if not Fleet.is_field(train_type): choose_train(2)
	patrol.paid = true
	patrol.inside = true
	board()
	roof_action()
	depart()
	deck.manual_start()
	toast("Чередуй касания рук, чтобы зарядить поле",4.4)

func roof_action():
	if deck.live:
		deck.leave()
		stand()
		offset.z = 0
		yaw = 0 if direction==1 else PI
		pitch = -0.07
		velocity = Vector3.ZERO
		toast("Возврат в салон")
		return
	if not Fleet.is_field(train_type) or platform or drone: return
	if console.operator: console.set_operator(false)
	if not driving and not patrol.paid and patrol.state==patrol.Phase.CALM:
		patrol.gate()
		return
	sitting = false
	offset = Vector3(0,1.63,0)
	velocity = Vector3.ZERO
	stick_vector = Vector2.ZERO
	yaw = 0 if direction==1 else PI
	pitch = -0.32
	deck.enter(train_type,direction,audio)
	var hint := "Удерживай обе руки"
	if train_type==6: hint = "Нажимай для импульса"
	if train_type==7: hint = "Сдвигай поле влево и вправо"
	toast(hint+"   •   Для спуска встань на светящееся стекло",4.8)

func open_phone():
	if greeting or busy or runner.defeated or (deck.live and deck.falling): return
	if screen.visible:
		if page_name=="В пути": screen.hide()
		return
	console.stats()

func home():
	clear_page("Мой маршрут")
	if not held_phone.active: held_phone.raise_phone()
	caption("%d ₽     •     %d подписчиков" % [stat("cash"),stat("fans")])
	button("Галерея",album,menu)
	if not drone and not deck.live: button("Камера-дрон",launch_drone,menu)
	button("Скорость и статистика",console.stats,menu)
	button("Билет и баланс",passes,menu)
	button("Погода и свет",settings,menu)
	if not deck.live: button("Скрыть интерфейс",hide_ui,menu)
	button("Продолжить",screen.hide,menu,true)

func settings():
	clear_page("Время и погода")
	for i in 3:
		button(["Тёплый вечер","Синяя ночь","Дождь"][i],choose_weather.bind(i),menu,i==sky_mode)
	button("Тени   •   "+("вкл" if world.sun.shadow_enabled else "выкл"),toggle_shadow,menu)
	button("Звук   •   "+("выкл" if AudioServer.is_bus_mute(0) else "вкл"),mute,menu)
	button("Назад",back,menu)

func choose_weather(i: int):
	set_sky(i)
	settings()

func back():
	if greeting: welcome()
	else: home()

func mute():
	AudioServer.set_bus_mute(0,not AudioServer.is_bus_mute(0))
	settings()

func toggle_shadow():
	world.sun.shadow_enabled = not world.sun.shadow_enabled
	settings()

func route_map():
	clear_page("Линия М3")
	for i in 3:
		var mark := "●  " if i==station else "○  "
		caption(mark+Route.NAMES[i])
	caption("\nСледующая — "+Route.NAMES[station+direction]+"\nПоезда уходят по расписанию.",15)
	button("Назад",home,menu)

func passes():
	clear_page("Проезд")
	caption(Fleet.NAMES[train_type]+"   •   "+patrol.status(),16)
	caption("Баланс   %d ₽     /     Долг   %d ₽"%[stat("cash"),stat("debt")],15)
	button("Карта линии",route_map,menu)
	if not patrol.paid and not driving and patrol.afford() and patrol.state==0:
		button("Билет   •   40 ₽",patrol.ticket,menu,true)
	if stat("debt")>0 and stat("cash")>0: button("Погасить долг",patrol.pay_debt,menu)
	button("Назад",home,menu)

func launch_drone():
	if console.in_cab: console.exit_cab()
	screen.hide()
	previous_view = Vector2(yaw,pitch)
	drone = true
	drone_offset = Vector3(-12,10,19)
	drone_velocity = Vector3.ZERO
	yaw = -0.5
	pitch = -0.34
	toast("Слева полёт    •    Справа обзор",2.5)

func land():
	drone = false
	yaw = previous_view.x
	pitch = previous_view.y
	stick_vector = Vector2.ZERO
	mobile_move = -1
	mobile_look = -1

func fly(dt: float):
	var move := Vector3(stick_vector.x,0,stick_vector.y).rotated(Vector3.UP,yaw)
	drone_velocity = drone_velocity.lerp(move*12,1-exp(-3.4*dt))
	drone_offset += drone_velocity*dt
	drone_offset.x = clampf(drone_offset.x,-13,13)
	drone_offset.z = clampf(drone_offset.z,-50,50)
	drone_offset.y = lerpf(drone_offset.y,10.5+sin(t*1.7)*0.12,dt*1.6)
	eye.position = drone_offset+Vector3(world.train.position.x if not platform else 0.0,0,train_z)
	eye.rotation = Vector3(pitch,yaw,-drone_velocity.dot(eye.basis.x)*0.007)

func hide_ui():
	screen.hide()
	silent = true
	ui.hide()

func album():
	clear_page("Галерея")
	for i in 4:
		if FileAccess.file_exists("user://photo%d.jpg"%i):
			button(Route.SPOTS[i],view_photo.bind(i),menu)
	if FileAccess.file_exists("user://photo4.jpg"): button("Последний снимок",view_photo.bind(4),menu)
	else: caption("Здесь будут твои фотографии")
	if stat("draft")>0: button("Опубликовать в ленте",publish,menu,true)
	button("Назад",home,menu)

func publish():
	var reward := 20+stat("draft")*8
	add_stat("cash",reward)
	add_stat("fans",stat("draft")*3)
	save.set_value("trip","draft",0)
	store()
	screen.hide()
	toast("Лера оценила фото в ленте",3)

func view_photo(i: int):
	var img := Image.load_from_file("user://photo%d.jpg"%i)
	if img==null: return
	photo.texture = ImageTexture.create_from_image(img)
	photo.show()

func close_photo(event):
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and not event.pressed: photo.hide()

func sight() -> int:
	for i in 4:
		var delta: Vector3 = Route.LOCATIONS[i]-eye.global_position
		if delta.length()<SPOT_RANGE and -eye.global_basis.z.dot(delta.normalized())>0.9:
			return i
	return -1

func take_photo():
	if busy or screen.visible or t-last_shot<1.0: return
	busy = true
	last_shot = t
	var id := sight()
	ui.hide()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	ui.show()
	busy = false
	if image==null or image.is_empty():
		toast("Снимок недоступен")
		return
	if image.get_width()>1440: image.resize(1440,roundi(image.get_height()*1440.0/image.get_width()))
	if image.save_jpg("user://photo4.jpg",0.9)!=OK:
		toast("Не удалось записать снимок")
		return
	audio.note(1.38)
	if id<0:
		save.set_value("trip","draft",maxi(1,stat("draft")))
		store()
		toast("Кадр сохранён в галерею")
		return
	if image.save_jpg("user://photo%d.jpg"%id,0.9)!=OK: return
	if stat("spot"+str(id))==0: add_stat("draft",1)
	add_stat("spot"+str(id),1)
	store()
	toast("Снято   •   "+Route.SPOTS[id])

func toast(message: String,seconds := 2.8):
	note.text = message
	until = t+seconds

func _input(event):
	if held_phone.active and event is InputEventScreenTouch and event.pressed: held_phone.click = 1.0
	if deck.live and deck.handle(event):
		get_viewport().set_input_as_handled()

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		runner.set_dash(false)
		deck.release()
		stick_vector = Vector2.ZERO
		mobile_move = -1
		mobile_look = -1

func _unhandled_input(event):
	if traffic.overview or runner.defeated: return
	if silent:
		if event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey:
			silent = false
			ui.show()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_TAB: open_phone()
		if screen.visible: return
		match event.keycode:
			KEY_E: interact()
			KEY_Q: secondary()
			KEY_F: take_photo()
	if screen.visible: return
	if event is InputEventScreenTouch:
		if not event.pressed:
			if event.index==mobile_move:
				mobile_move = -1
				stick_vector = Vector2.ZERO
			if event.index==mobile_look: mobile_look = -1
		elif (not sitting or drone) and event.position.x<get_viewport().get_visible_rect().size.x*0.4:
			mobile_move = event.index
			drag_anchor = event.position
		else: mobile_look = event.index
	if event is InputEventScreenDrag:
		if event.index==mobile_move: stick_vector = ((event.position-drag_anchor)/48).limit_length()
		if event.index==mobile_look: look(event.relative)
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and mobile_look<0 and mobile_move<0:
		look(event.relative)

func look(delta: Vector2):
	yaw -= delta.x*0.005
	pitch = clampf(pitch-delta.y*0.004,-1.23,1.13)

func board():
	if platform and not traffic.overview and traffic.lane!=0 and offset.x>=2.0 and offset.x<4.2 and not greeting:
		if not traffic.boarding: choose_train(traffic.roster[0])
	if not traffic.available(traffic.lane):
		toast("Поезд уже уехал")
		return
	platform = false
	patrol.board_chase()
	rain.emitting = false
	offset = Vector3(0,1.62,0)
	velocity = Vector3.ZERO
	yaw = 0
	pitch = -0.06
	toast("Можно пройти по салону или сесть у окна")

func sit():
	sitting = true
	seated_side = -1 if sin(yaw)>0 else 1
	if absf(sin(yaw))<0.15: seated_side = 1
	offset = Vector3(seated_side*1.27,1.37,-3.65)
	yaw = -seated_side*PI/2
	pitch = 0
	stick_vector = Vector2.ZERO
	velocity = Vector3.ZERO

func stand():
	sitting = false
	offset.x = 0
	offset.y = 1.63
	yaw = 0.0 if offset.z>0 else PI

func depart():
	if driving or platform: return
	if not patrol.paid and patrol.state==patrol.Phase.CALM:
		patrol.gate()
		return
	console.doors_open = false
	driving = true
	elapsed = 0
	deck.release()
	audio.note(0.84)
	toast("Следующая станция   •   "+Route.NAMES[station+direction])

func interact():
	if screen.visible: return
	if console.in_cab:
		if console.remote: console.set_operator(not console.operator)
		else: console.get_remote()
		return
	if console.operator and not driving and not drone and not deck.live:
		console.set_operator(false)
		return
	if drone:
		land()
		return
	if deck.live:
		if not driving: depart()
		return
	if platform:
		if patrol.shift_near(): patrol.earn()
		elif patrol.near_desk(): patrol.cashier()
		elif patrol.near_gate() and not patrol.opened(): patrol.gate()
		elif offset.x>14.6:
			if patrol.paid:
				toast("Выбери любой из четырёх проходов")
			else: patrol.cashier()
		elif by_door():
			if traffic.available(0): board()
			else: traffic.open()
		elif offset.x<=8.2:
			offset = Vector3(3.45,1.63,0.23)
			yaw = PI/2
			pitch = -0.04
			velocity = Vector3.ZERO
		else: toast("Иди прямо к платформе")
	elif not driving:
		if not patrol.paid and patrol.state==patrol.Phase.CALM:
			patrol.gate()
		else: depart()
	elif sitting: stand()
	else: sit()

func secondary():
	if screen.visible: return
	if console.in_cab:
		crowd.say(world.driver,"Пульт у тебя." if console.remote else "Сегодня можно взять управление.",true)
		return
	if drone:
		hide_ui()
		return
	if deck.live: return
	if platform:
		if offset.x>12: route_map()
		else: traffic.open()
	elif not driving:
		console.operator = false
		console.remote = false
		console.doors_open = false
		world.remote_prop.show()
		platform = true
		sitting = false
		offset = Vector3(3.4,1.63,0.2)
		yaw = -PI/2
		pitch = -0.04
		rain.emitting = sky_mode==2
		velocity = Vector3.ZERO
	elif sitting:
		seated_side *= -1
		offset.x = seated_side*1.27
		yaw = -seated_side*PI/2
		pitch = 0
	else: sit()

func by_door() -> bool:
	return offset.x<4.2 and absf(offset.z)<1.9

func move_player(dt: float):
	if sitting or drone or deck.live or console.in_cab:
		runner.pace(dt,false)
		return
	var axes := Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	axes = (axes+stick_vector).limit_length()
	var wish := Vector3(axes.x,0,axes.y).rotated(Vector3.UP,yaw)
	if platform and offset.x>22 and velocity.x< -1.0 and mobile_look<0:
		pitch = lerpf(pitch,-0.027,dt*1.7)
	var pace: float = runner.pace(dt,wish.length()>0.15)
	velocity = velocity.move_toward(wish*pace,dt*(14.0 if runner.sprint else 12.0))
	var next := offset+velocity*dt
	if platform:
		next = patrol.hall().confine(offset,next,patrol.opened())
		if offset.x>14.60 and offset.x<15.18 and patrol.hall().in_lane(offset.z) and velocity.x< -1.0 and not patrol.opened():
			patrol.gate()
			return
	else:
		next.x = clampf(next.x,-0.27,0.27)
		next.z = direction*clampf(next.z*direction,-29.95,32.53)
	var old := offset
	offset = next
	if platform: patrol.position_changed(old)
	distance_walked += offset.distance_to(old)
	runner.footsteps(offset.distance_to(old))

func travel(dt: float):
	var start_z := train_z
	integrate_train(dt)
	console.ride_time += dt
	console.top = maxf(console.top,speed*3.6)
	console.odometer += absf(train_z-start_z)

func integrate_train(dt: float):
	if console.operator:
		console.drive(dt)
		return
	elapsed = minf(elapsed+dt,duration)
	var u := clampf((elapsed-1.6)/(duration-1.6),0,1)
	var curve := u*u*u*(10.0-15*u+6*u*u)
	speed = Route.LENGTH/(duration-1.6)*30*u*u*(1-u)*(1-u)
	train_z = -Route.LENGTH*(station+direction*curve)
	if elapsed<duration: return
	arrive()

func arrive():
	if drone: land()
	station += direction
	traffic.restart()
	if station==2 or station==0: direction *= -1
	driving = false
	speed = 0
	add_stat("rides",1)
	if deck.live: roof_action()
	if console.in_cab: console.exit_cab()
	console.operator = false
	console.doors_open = false
	offset = Vector3(0,1.63,0)
	sitting = false
	var reward := 50 if patrol.paid else 0
	add_stat("cash",reward)
	for hall in world.stations: hall.update_board(Route.NAMES[station+direction],Fleet.NAMES[train_type],34+stat("rides")%23)
	store()
	audio.note(1.07)
	toast("Прибыли   •   "+Route.NAMES[station],3)
	patrol.arrived()

func render_frame(dt: float):
	world.lifting = (deck.live and deck.portal_open>0.15) or (patrol.following and patrol.altitude>0.01 and patrol.altitude<deck.DECK-0.01)
	world.burst = deck.crystal_burst if deck.live else 0.0
	world.facing = direction
	world.local_z = offset.z*direction
	world.cab_view = console.in_cab or (not platform and not drone and not deck.live and offset.z*direction< -25.0)
	world.remote_open = console.doors_open
	world.tick(t,dt,train_z,(not driving and traffic.available(traffic.lane)) or (console.doors_open and Fleet.is_field(train_type)))
	traffic.movement(t,dt)
	world.step_world(t,dt,station,offset,patrol.opened(),platform)
	var v := speed/25.0
	var bob := sin(distance_walked*(3.57 if runner.sprint else 5.57))*velocity.length()*0.0065
	var target := Vector2(sin(train_z*0.14)*0.028,0.008*sin(train_z*0.49))*v
	var step := minf(0.033,dt)
	spring_speed += ((target-spring)*134-spring_speed*15)*step
	spring += spring_speed*step
	var sway := spring.x
	var bump := spring.y
	if greeting:
		eye.position = Vector3(5.54+world.train.position.x,1.24,43.89)
		eye.rotation = Vector3(0.025,0.972+sin(t*0.14)*0.037,0)
	elif deck.live:
		var walking := stick_vector.rotated(-yaw) if deck.lift>=1.0 and not screen.visible else Vector2.ZERO
		deck.step(dt,t,speed,walking,eye,train_z,yaw,pitch,screen.visible)
		eye.position.x += world.train.position.x
		if deck.fall_time>=1.0:
			runner.lose("Персонаж погиб при срыве")
			return
		if deck.slip>=1: roof_action()
	elif drone:
		fly(dt)
	else:
		eye.position = offset+Vector3(sway if platform else sway+world.train.position.x,bob+bump,train_z)
		eye.rotation = Vector3(pitch,yaw,-sway*0.29)
	eye.fov = lerpf(eye.fov,57 if sitting and not drone else 69,minf(dt*4,1))
	audio.update(v)
	audio.ambience(sky_mode,platform or drone or deck.live)
	if screen.visible:
		console.visible(false)
		hit_button.hide()
		speak.hide()
		return
	phone.show()
	shot.show()
	act.show()
	alt.show()
	knob.position = Vector2(30,30)+stick_vector*29
	stick.visible = not sitting or drone
	stick.position.y = get_viewport().get_visible_rect().size.y-(237 if deck.live else 151)
	stick.modulate.a = 0.6 if deck.live else 1.0
	roof.visible = Fleet.is_field(train_type) and not platform and not drone and not deck.live
	route_button.visible = not driving and not drone and not deck.live and (not platform or offset.x>12)
	roof.text = "На крышу" if train_type==2 else ("Импульсный старт" if train_type==6 else "Орбитальное поле")
	deck.mobile_box.visible = deck.live
	if deck.live:
		for palm in deck.hands: palm.show()
	act.position = get_viewport().get_visible_rect().size-Vector2(255,91)
	if deck.live:
		shot.hide()
		alt.hide()
		act.visible = not driving
		act.position = Vector2(get_viewport().get_visible_rect().size.x-255,86)
		act.text = "Отправиться"
	elif drone:
		act.text = "К пассажиру"
		alt.text = "Без интерфейса"
	elif platform:
		if patrol.shift_near(): act.text = "Проверить табло"
		elif patrol.near_desk(): act.text = "Касса"
		elif patrol.near_gate() and not patrol.opened(): act.text = "Турникет"
		elif offset.x>14.6: act.text = "К платформе" if patrol.paid else "Билеты"
		elif offset.x>8.2: act.text = "К платформе"
		elif by_door(): act.text = "Войти в вагон" if traffic.available(0) else "Выбрать другой"
		else: act.text = "К дверям"
		alt.text = "Маршрут" if offset.x>12 else "Обзор путей"
		rain.emitting = sky_mode==2 and offset.x>27.5
	elif driving:
		act.text = "Встать" if sitting else "Сесть у окна"
		alt.text = "Сменить сторону"
		alt.visible = sitting
	else:
		act.text = "Ехать  →  "+Route.NAMES[station+direction]
		alt.text = "На платформу"
	note.visible = t<until
	console.step(dt)
	crowd.frame(dt)
	if screen.visible: return
	hit_button.visible = crowd.active and not sitting and not console.operator
	runner.refresh()
	speak.visible = crowd.active and is_instance_valid(crowd.target) and not console.operator and not sitting and not console.in_cab

func _process(dt: float):
	if busy: return
	held_phone.update_rig(dt)
	if traffic.overview:
		t += dt
		traffic.schedule(dt)
		world.tick(t,dt,train_z,traffic.available(traffic.lane))
		traffic.movement(t,dt)
		world.step_world(t,dt,station,offset,patrol.opened(),platform)
		return
	if not greeting and screen.visible:
		if console.dashboard and page_name=="В пути":
			if not driving:
				traffic.schedule(dt)
				if not driving:
					t += dt
					render_frame(dt)
			if driving:
				t += dt
				travel(dt)
				if screen.visible: console.step(dt)
				render_frame(dt)
			console.refresh()
			return
		audio.update(0.0)
		return
	t += dt
	if not greeting:
		traffic.schedule(dt)
		move_player(dt)
		if driving: travel(dt)
		if not screen.visible: patrol.step(dt)
	if not runner.defeated: render_frame(dt)
