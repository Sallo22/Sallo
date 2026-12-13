extends Node3D
const Route = preload("res://world.gd")
const SAVE = "user://journey.cfg"
const DURATION = 56.0
const SPOT_RANGE = 125.0
var world := Route.new()
var audio := preload("res://sound.gd").new()
var eye := Camera3D.new()
var ui := CanvasLayer.new()
var hud := Label.new()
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
var offset := Vector3(5.35,1.63,16)
var velocity := Vector3.ZERO
var yaw := 0.39
var pitch := -0.07
var mobile_move := -1
var mobile_look := -1
var drag_anchor := Vector2.ZERO
var stick_vector := Vector2.ZERO
var greeting := true
var silent := false
var busy := false
var until := 0.0
var sky_mode := 0
var contact := -1
var page_name := ""
var seated_side := 1
var drone := false
var drone_offset := Vector3.ZERO
var drone_velocity := Vector3.ZERO
var previous_view := Vector2.ZERO
var spring := Vector2.ZERO
var spring_speed := Vector2.ZERO
var challenge := false
var challenge_count := 0
var found := {}
var last_shot := -10.0

func _ready():
	save.load(SAVE)
	add_child(world)
	add_child(audio)
	add_child(eye)
	world.setup()
	eye.far = 370
	eye.near = 0.045
	eye.fov = 70
	setup_rain()
	sky_mode = int(save.get_value("trip","sky",0))
	set_sky(sky_mode)
	add_child(ui)
	setup_ui()
	layout()
	get_viewport().size_changed.connect(layout)
	welcome()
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
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_stylebox_override("normal",style("ffd395" if primary else "101d2bd9"))
	b.add_theme_stylebox_override("hover",style("ffdfac" if primary else "243746"))
	b.add_theme_stylebox_override("pressed",style("c58049" if primary else "39607a"))
	if primary:
		for key in ["font_color","font_hover_color","font_pressed_color"]:
			b.add_theme_color_override(key,Color("16212e"))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func setup_ui():
	for item in [hud,note]:
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_theme_font_size_override("font_size",16)
		item.add_theme_stylebox_override("normal",style("101b29bd"))
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ui.add_child(item)
	phone = button("Телефон",open_phone,ui)
	shot = button("Снять",take_photo,ui)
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
	hud.position = Vector2(55,18)
	phone.position = Vector2(size.x-172,18)
	phone.size = Vector2(115,46)
	shot.position = Vector2(size.x-172,78)
	shot.size = Vector2(115,46)
	act.position = Vector2(size.x-255,size.y-91)
	act.size = Vector2(198,56)
	alt.position = Vector2(size.x-255,size.y-150)
	alt.size = Vector2(198,48)
	stick.position = Vector2(66,size.y-151)
	note.position = Vector2(size.x/2-260,80)
	note.size = Vector2(520,42)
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
	stick_vector = Vector2.ZERO
	velocity = Vector3.ZERO
	mobile_move = -1
	mobile_look = -1
	for child in menu.get_children():
		menu.remove_child(child)
		child.queue_free()
	page_name = title
	screen.show()
	for control in [act,alt,phone,shot,hud,stick,note]: control.hide()
	if title!="": caption(title,23,"ffd599")
	layout()

func welcome():
	clear_page("")
	caption("V E Y R I L O Q",34)
	caption("Тихий рейс",22,"ffd599")
	caption("Сосны   •   Речная   •   Озёрная\n",15)
	button("Начать прогулку",start,menu,true)
	button("Сразу к окну",express,menu)
	button("Погода и свет",settings,menu)
	caption("\n0.3   /   Пригород",13,"a3b8cd")

func start():
	greeting = false
	screen.hide()
	layout()
	toast("Слева ходьба    •    Справа обзор",5)

func express():
	start()
	board()
	sit()
	depart()

func open_phone():
	if greeting or busy: return
	if drone:
		land()
		return
	if screen.visible:
		screen.hide()
		return
	home()

func home():
	clear_page("Мой маршрут")
	caption("%d ₽     •     %d подписчиков" % [stat("cash"),stat("fans")])
	button("Фотоальбом    /    %d из 4"%collected(),album,menu)
	button("Камера-дрон",launch_drone,menu)
	button("Карта и расписание",route_map,menu)
	button("Сообщения",messages,menu)
	button("Погода и свет",settings,menu)
	button("Скрыть интерфейс",hide_ui,menu)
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
		caption(mark+Route.NAMES[i]+"     "+str(i*720)+" м")
	caption("\nСледующая — "+Route.NAMES[station+direction]+"\nДо отправления можно гулять.\nВ пути 56 секунд.",15)
	button("Назад",home,menu)

func messages():
	clear_page("Лера    /    фотограф")
	caption("Я успела снять один объект\nза перегон. Сможешь снять два?\n\nСосны — Речная\nБашня справа, парус слева.\nРечная — Озёрная\nВетряки справа, маяк слева.\n\nСтороны указаны по ходу\nдвижения к озеру.",14)
	if not driving: button("Принять вызов   •   80 ₽",accept,menu,true)
	button("Назад",home,menu)

func accept():
	challenge = true
	screen.hide()
	toast("Сними оба ориентира за один перегон")

func launch_drone():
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
	drone_offset.z = clampf(drone_offset.z,-35,35)
	drone_offset.y = lerpf(drone_offset.y,10.5+sin(t*1.7)*0.12,dt*1.6)
	eye.position = drone_offset+Vector3(0,0,train_z)
	eye.rotation = Vector3(pitch,yaw,-drone_velocity.dot(eye.basis.x)*0.007)

func hide_ui():
	screen.hide()
	silent = true
	ui.hide()

func collected() -> int:
	var count := 0
	for i in 4:
		if stat("spot"+str(i))>0: count += 1
	return count

func album():
	clear_page("Фотоальбом")
	for i in 4:
		var exists := stat("spot"+str(i))>0
		button(("✓  " if exists else "○  ")+Route.SPOTS[i],view_photo.bind(i),menu).disabled = not exists
	if FileAccess.file_exists("user://photo4.jpg"): button("Последний снимок",view_photo.bind(4),menu)
	if stat("draft")>0: button("Опубликовать в ленте",publish,menu,true)
	button("Назад",home,menu)

func publish():
	var reward := 20+stat("draft")*8
	add_stat("cash",reward)
	add_stat("fans",stat("draft")*3)
	save.set_value("trip","draft",0)
	store()
	screen.hide()
	toast("Фото в ленте   •   +%d ₽   •   Лера оценила кадр"%reward,3)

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
		toast("Кадр сохранён в альбом")
		return
	if image.save_jpg("user://photo%d.jpg"%id,0.9)!=OK: return
	if stat("spot"+str(id))==0: add_stat("draft",1)
	add_stat("spot"+str(id),1)
	if driving and not found.has(id):
		found[id] = true
		challenge_count += 1
	store()
	toast("Снято   •   "+Route.SPOTS[id])

func toast(message: String,seconds := 2.8):
	note.text = message
	until = t+seconds

func _unhandled_input(event):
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
	platform = false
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
	driving = true
	elapsed = 0
	found.clear()
	challenge_count = 0
	audio.note(0.84)
	toast("Следующая станция   •   "+Route.NAMES[station+direction])

func interact():
	if drone:
		land()
		return
	if screen.visible: return
	if platform:
		if by_door(): board()
		else:
			offset = Vector3(3.45,1.63,0.23)
			yaw = PI/2
			pitch = -0.04
			velocity = Vector3.ZERO
	elif not driving: depart()
	elif sitting: stand()
	else: sit()

func secondary():
	if drone:
		hide_ui()
		return
	if screen.visible: return
	if platform:
		if contact>=0:
			toast(["Лера   •   За мостом виден белый парус.","Илья   •   У окна вечером лучше всего.","Миша   •   Загляни в сообщения!"][contact%3])
		else: route_map()
	elif not driving:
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
	if sitting or drone: return
	var axes := Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	axes = (axes+stick_vector).limit_length()
	var wish := Vector3(axes.x,0,axes.y).rotated(Vector3.UP,yaw)
	velocity = velocity.move_toward(wish*(3.25 if platform else 1.85),dt*10.0)
	var next := offset+velocity*dt
	if platform:
		next.x = clampf(next.x,2.38,8.17)
		next.z = clampf(next.z,-35.7,35.7)
	else:
		next.x = clampf(next.x,-0.27,0.27)
		next.z = clampf(next.z,-10.25,10.25)
	offset = next
	distance_walked += velocity.length()*dt

func travel(dt: float):
	elapsed = minf(elapsed+dt,DURATION)
	var u := clampf((elapsed-1.6)/(DURATION-1.6),0,1)
	var curve := u*u*u*(10.0-15*u+6*u*u)
	speed = Route.LENGTH/(DURATION-1.6)*30*u*u*(1-u)*(1-u)
	train_z = -Route.LENGTH*(station+direction*curve)
	if elapsed<DURATION: return
	if drone: land()
	station += direction
	if station==2 or station==0: direction *= -1
	driving = false
	speed = 0
	add_stat("rides",1)
	var reward := 15
	if challenge and challenge_count>=2: reward += 80
	challenge = false
	add_stat("cash",reward)
	store()
	audio.note(1.07)
	toast(Route.NAMES[station]+"    •    Прибыли    +%d ₽"%reward,4)

func render_frame(dt: float):
	world.tick(t,dt,train_z,not driving)
	var v := speed/25.0
	var bob := sin(distance_walked*8.6)*velocity.length()*0.009
	var target := Vector2(sin(train_z*0.14)*0.028,0.008*sin(train_z*0.49))*v
	var step := minf(0.033,dt)
	spring_speed += ((target-spring)*134-spring_speed*15)*step
	spring += spring_speed*step
	var sway := spring.x
	var bump := spring.y
	if greeting:
		eye.position = Vector3(5.2,1.55,41.0)
		eye.rotation = Vector3(0.025,0.76+sin(t*0.14)*0.055,0)
	elif drone:
		fly(dt)
	else:
		eye.position = offset+Vector3(sway,bob+bump,train_z)
		eye.rotation = Vector3(pitch,yaw,-sway*0.29)
	eye.fov = lerpf(eye.fov,57 if sitting and not drone else 69,minf(dt*4,1))
	audio.update(v)
	audio.ambience(sky_mode,platform or drone)
	if screen.visible: return
	phone.show()
	shot.show()
	act.show()
	alt.show()
	hud.show()
	knob.position = Vector2(30,30)+stick_vector*29
	stick.visible = not sitting or drone
	phone.text = "Вернуться" if drone else "Телефон"
	contact = -1
	if drone:
		hud.text = "ДРОН   /   %d км/ч" % roundi(speed*3.6)
		act.text = "К пассажиру"
		alt.text = "Без интерфейса"
	elif platform:
		for i in world.pedestrians.size():
			var person: Node3D = world.pedestrians[i][0]
			if person.position.distance_to(eye.position-Vector3.UP*1.6)<1.75: contact = i
		hud.text = "М3    /    "+Route.NAMES[station]+"    •    %d ₽"%stat("cash")
		act.text = "Войти в вагон" if by_door() else "К дверям   %d м"%ceili(Vector2(offset.x-2,offset.z).length())
		alt.text = "Поговорить" if contact>=0 else "Маршрут"
	elif driving:
		hud.text = "→  %s    •    %d км/ч    •    %d с"%[Route.NAMES[station+direction],roundi(speed*3.6),ceili(DURATION-elapsed)]
		act.text = "Встать" if sitting else "Сесть у окна"
		alt.text = "Сменить сторону"
		alt.visible = sitting
		if t>=until:
			for i in 4:
				var p: Vector3 = Route.LOCATIONS[i]
				if absf(p.z-eye.position.z)<86 and not found.has(i):
					toast(Route.SPOTS[i]+("    •    Снимай!" if sight()==i else ("    •    У левого окна" if p.x<0 else "    •    У правого окна")),0.15)
	else:
		hud.text = "М3    /    "+Route.NAMES[station]
		act.text = "Ехать  →  "+Route.NAMES[station+direction]
		alt.text = "На платформу"
	note.visible = t<until

func _process(dt: float):
	if busy: return
	if not greeting and screen.visible:
		audio.update(0.0)
		return
	t += dt
	if not greeting:
		move_player(dt)
		if driving: travel(dt)
	render_frame(dt)
