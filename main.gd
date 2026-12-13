extends Node3D
const Line = preload("res://line.gd")
const Sim = preload("res://service.gd")
const World = preload("res://world.gd")
const Fleet = preload("res://fleet.gd")
const View = preload("res://hud.gd")
const SAVED := "user://virazh.cfg"
var s := Sim.new()
var world := World.new()
var fleet := Fleet.new()
var hud := View.new()
var cam := Camera3D.new()
var sound := preload("res://sound.gd").new()
var lift := preload("res://lift.gd").new()
var flock := preload("res://flock.gd").new()
var lamp := SpotLight3D.new()
var menu := "home"
var mode := 0
var train := 0
var from := 0
var assist := false
var roam := true
var record := 0.
var total_wins := 0
var booked_wins := 0
var rain := false
var wipers := false
var steadied := true
var weather := preload("res://weather.gd").new()
var time := 0.
var bucket := 0.
var angles := Vector2.ZERO
var camera_radius := 1.
var profile := ConfigFile.new()

var earned := 0
var served := 0
var peak := 0.
var day := ""
var shift_train := 0
var shift_goal := 3
var shift_done := 0
var paid := false
var best_chain := 0
var booked := 0
var count := 0
var dim := false
var lights := true
var quality := 0
var reduced := false
var strain := 0.
var lesson := false
var shake := 1.
var cam_time := 0.

func _ready():
	profile.load(SAVED)
	train = clampi(int(getv("train",0)),0,3)
	from = clampi(int(getv("from",0)),0,5)
	assist = bool(getv("auto",false))
	record = float(getv("race_time",0.))
	total_wins = int(getv("race_wins",0))
	rain = bool(getv("rain",false))
	wipers = bool(getv("wipers",false))
	steadied = bool(getv("stabilizer",true))
	quality = clampi(int(getv("quality",0)),0,2)
	served = int(getv("served",0))
	peak = float(getv("peak",0.))
	best_chain = int(getv("best_chain",0))
	day = getv("day","")
	shift_done = int(getv("shift_done",0))
	paid = bool(getv("paid",false))
	update_day()
	earned = int(getv("earned",0))
	lesson = not bool(getv("seen",false))
	shake = float(getv("shake",1.))
	lights = bool(getv("lights",true))
	add_child(world)
	world.setup()
	world.lighting(bool(getv("night",false)))
	graphics()
	add_child(fleet)
	fleet.setup(world.grain)
	add_child(flock)
	flock.setup()
	add_child(weather)
	add_child(sound)
	sound.mute(bool(getv("mute",false)))
	sound.speech = bool(getv("voices",true))
	add_child(cam)
	cam.far = 355.
	cam.near = .038
	cam.current = true
	lamp.position = Vector3(0,2.77,-11.)
	lamp.spot_range = 97.
	lamp.spot_angle = 33.
	lamp.light_energy = 3.1
	lamp.light_color = Color("fff3dc")
	lamp.rotation.x = -.088
	add_child(lamp)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.setup(self)
	cam.add_child(lift)
	lift.setup(self)
	prepare()

func getv(k: String,default_value):
	return profile.get_value("pilot",k,default_value)

func update_day():
	var today := Time.get_date_string_from_system()
	if day!=today:
		day = today
		shift_done = 0
		paid = false
	var stamp := int(day.replace("-",""))
	shift_train = posmod(stamp,4)
	shift_goal = 3+posmod(stamp,3)

func shift_text() -> String:
	return "Задание дня выполнено    +400 ₽" if paid else "%s    •    Остановки %d/%d    •    +400 ₽"%[Line.ROSTER[shift_train],shift_done,shift_goal]

func save():
	update_day()
	if s.kind==shift_train and not paid:
		shift_done += maxi(s.stop_count-count,0)
		if shift_done>=shift_goal:
			paid = true
			s.cash += 400
			s.notice("Задание дня выполнено    +400 ₽",4.)
	best_chain = maxi(best_chain,s.best_chain)
	total_wins += s.challenge.wins-booked_wins
	booked_wins = s.challenge.wins
	if s.challenge.best>0. and (record<=0. or record>s.challenge.best): record = s.challenge.best
	rain = s.rain
	wipers = s.wipers
	steadied = s.stabilizer
	earned += s.cash-booked
	served += s.stop_count-count
	booked = s.cash
	count = s.stop_count
	peak = maxf(peak,s.peak)
	var pairs := {"train":train,"from":from,"quality":quality,"auto":assist,"night":world.night,"earned":earned,"served":served,"peak":peak,"lights":lights,"mute":sound.muted,"voices":sound.speech,"shake":shake,"seen":not lesson}
	pairs.merge({"day":day,"shift_done":shift_done,"paid":paid,"best_chain":best_chain})
	pairs.merge({"race_time":record,"race_wins":total_wins,"rain":rain,"wipers":wipers,"stabilizer":steadied})
	for k in pairs: profile.set_value("pilot",k,pairs[k])
	if profile.save(SAVED)!=OK: s.notice("Не удалось сохранить профиль")

func prepare():
	s = Sim.new()
	s.setup(train,from,assist and not roam)
	s.roam = roam
	s.rain = rain
	s.wipers = wipers
	s.stabilizer = steadied
	s.challenge.best = record
	booked_wins = 0
	booked = 0
	count = 0
	if fleet.kind!=train: fleet.select(train)
	angles = Vector2.ZERO
	mode = 1
	sound.said = 0
	fleet.step(.04,s,mode)
	world.around(s.distance)
	flock.hide()
	world.set_rain(false)
	weather.hide()
	preview()

func start():
	if lift.active: lift.cancel()
	if menu!="home": save()
	prepare()
	mode = 0
	cam_time = 0.
	bucket = 0.
	change("play")
	if roam:
		s.notice("Свободный рейс   •   Выбирай остановки сам",2.5)
	elif lesson:
		s.notice("Скорость — ползунком   •   Для разгона нажми «Цель ∞»",5.)
		lesson = false
	else: s.notice("Следующая   •   "+Line.NAMES[s.index])
	save()
	refresh(0.)

func change(section: String):
	hud.release()
	menu = section
	if section!="play": dim = false
	if section=="pause": save()
	if section=="home":
		if lift.active: lift.cancel()
		save()
		prepare()
	hud.queue_redraw()

func select_mode(id: int):
	if lift.active: lift.cancel()
	angles = Vector2.ZERO
	camera_radius = 1.
	mode = id
	cam_time = 0.
	change("play")
	refresh(0.)

func graphics():
	Engine.max_fps = 60
	var vp := get_viewport()
	strain = 0.
	reduced = quality==1
	vp.scaling_3d_scale = [.79,.61,1.][quality] if OS.has_feature("mobile") else 1.
	vp.msaa_3d = Viewport.MSAA_2X if quality==2 else Viewport.MSAA_DISABLED
	world.sun.shadow_enabled = not reduced

func preview():
	lamp.hide()
	cam.fov = 46.
	var head: Node3D = fleet.active[0]
	var z: float = [-18.2,-20.3,-22.1,-17.35][train]
	var aim := head.to_global(Vector3(0.,2.34,-8.6))
	cam.position = head.to_global(Vector3(-6.43+.42*sin(time*.27),2.34+.22*sin(time*.32),z))
	cam.look_at(aim)
	cam.position -= cam.basis.x*2.83

func look(p: Vector2):
	if mode==6: return
	angles.x = wrapf(angles.x-p.x*.005,-PI,PI)
	angles.y = clampf(angles.y-p.y*.0043,-1.03,1.11)

func inside(head: Node3D,at: Vector3,pitch: float,yaw:=0.):
	var amount := s.shake*shake
	var sway := sin(time*19.9)*amount*.59
	var rattle := cos(time*37.31)*amount*.47
	cam.transform = head.global_transform*Transform3D(Basis.from_euler(Vector3(pitch+angles.y+rattle*.41,yaw+angles.x+sway*.21,-s.lean*.38-sway*.32)),at+Vector3(sway,rattle,sway*.113))

func refresh(dt: float):
	world.around(s.distance)
	world.set_rain(s.rain)
	fleet.step(dt,s,mode)
	flock.animate(dt,s)
	var head: Node3D = fleet.active[0]
	weather.step(s,head,mode)
	lamp.visible = lights and (world.night or world.tunnel)
	lamp.transform = head.global_transform*Transform3D(Basis(Vector3.RIGHT,-.112),Vector3(0,2.76,-12.1))
	cam.fov = 68.
	if s.off>0.:
		cam.position = Line.point(s.distance+14.2,11.3)+Vector3.UP*(4.1+s.off*1.35)
		cam.look_at(head.to_global(Vector3(0,2.,-3.)))
		return
	match mode:
		0:
			inside(head,Vector3(-.068,2.872,-8.078),-.118)
		1,2:
			var patrol_view := mode==2 and s.patrol
			var focus := s.distance
			var side := 0.
			if patrol_view:
				focus -= s.police_gap
				side = -12.2
			var mount := Line.point(focus,side)
			var target := mount+Vector3.UP*2.38
			var angle := Line.yaw(focus)+angles.x+(-2.41 if mode==1 else 2.505)
			var h := clampf(5.13+angles.y*14.,2.,26.)
			var vec := Vector3(sin(angle),0.,cos(angle))
			var far := 23.8*camera_radius
			if patrol_view:
				vec = Vector3(sin(Line.yaw(focus)-2.51),0.,cos(Line.yaw(focus)-2.51))
				vec = vec.rotated(Vector3.UP,angles.x)
				target += Vector3.RIGHT.rotated(Vector3.UP,Line.yaw(focus))*3.2
				far = 33.
				h = 6.35+angles.y*11.
			if mode==2 and not patrol_view:
				target += head.basis.z*9.
				far = 36.*camera_radius
				h += 7.
			cam.fov = 48.
			cam.position = target+vec*far+Vector3.UP*(clampf(h,2.,26.)-2.38)
			if world.tunnel: cam.position.y = minf(8.76,cam.position.y)
			cam.look_at(target)
		3:
			inside(head,Vector3(.0,2.66,-8.04),-.064,PI)
		4:
			inside(head,Vector3(-.21,2.703,-6.27),-.11,PI)
		5:
			inside(head,Vector3(.0,5.673,-1.31),-.137)
		7:
			var side := 1. if s.side>=0 or (s.can_open() and not s.venting) else -1.
			inside(head,Vector3(-.12*side,2.644,-5.382),-.123,-PI*.5*side)
		8:
			var base := Line.point(s.distance,-6.1)
			var axes := Basis(Vector3.UP,Line.yaw(s.distance)+angles.x)
			var altitude := clampf(6.34+angles.y*12.,2.2,17.)
			if world.tunnel: altitude=minf(8.7,altitude)
			cam.fov=52.
			cam.position=base+axes*Vector3(2.,altitude,-29.)
			cam.look_at(base+Vector3.UP*2.35)
		6:
			lift.tick(dt)
			inside(head,Vector3(.0,2.645+lift.progress*3.037,-1.31),-.087)
			fleet.inside.visible = false
			fleet.roof.visible = lift.progress>.605
	fleet.roof.visible = mode!=6 or lift.progress>.605
	if mode==6: fleet.active[0].visible = false

func toggle_assist():
	s.auto_stop = not s.auto_stop
	s.boost_left = 0.
	s.coasting = false
	if not roam: assist = s.auto_stop
	s.notice("Автостоп включён" if s.auto_stop else "Ручное управление")

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		if menu=="play": change("pause")
		hud.release()

func _process(dt: float):
	time += dt
	if menu=="play":
		cam_time += dt
		if quality==0 and OS.has_feature("mobile") and s.clock>1.3 and not reduced:
			strain = maxf(0.,strain+dt*(1. if dt>.026 else -.75))
			if strain>1.35:
				reduced = true
				get_viewport().scaling_3d_scale = .65
				world.sun.shadow_enabled = false
		bucket = minf(.166,bucket+dt)
		while bucket>=1./60.:
			s.step(1./60.)
			bucket -= 1./60.
		if s.off>0. and lift.active: lift.cancel()
		if s.intercepted:
			if lift.active: lift.cancel()
			mode = 2
			angles = Vector2.ZERO
			change("inspect")
		if s.failed: change("loss")
		if s.stop_count!=count or s.challenge.wins!=booked_wins: save()
		refresh(dt)
	elif menu in ["home","station","select"]:
		preview()
		fleet.step(dt,s,1)
	sound.update(s,menu=="play",dt)
	hud.queue_redraw()
