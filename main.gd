extends Node3D
const Park = preload("res://park.gd")
const Sim = preload("res://ride.gd")
const Bike = preload("res://bike.gd")
const Hud = preload("res://hud.gd")
const SETTINGS := "user://kren.cfg"
var sim := Sim.new()
var park := Park.new()
var rig: Bike
var sound := preload("res://motor.gd").new()
var cam := Camera3D.new()
var hud := Hud.new()
var shadow := MeshInstance3D.new()
var contact := ShaderMaterial.new()
var store := ConfigFile.new()
var page := "main"
var mode := false
var fps_mode := 0
var view := 0
var owns := [true,false,false]
var paint := [0,1,2]
var wallet := 0
var record := 0
var best := 0.
var run_paid := 0
var yaw_cam := 0.
var orbit := 0.
var delta_bank := 0.
var playtime := 0.
var first := true
var tip := ""
var tip_time := 0.
var time := 0.
var new_best := false
var ghost_frames := []
var trace := []
var ghost: Bike
var ghost_time := 0.
var frames_slow := 0.
var low := false

func _ready():
	store.load(SETTINGS)
	load_game()
	add_child(park)
	park.setup()
	park.lighting(get_val("night",false))
	add_child(sound)
	sound.silence(get_val("muted",false))
	quality()
	add_child(cam)
	cam.far = 314.
	cam.near = .041
	cam.current = true
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.34,2.77)
	shadow.mesh = plane
	contact.shader = preload("res://soft.gdshader")
	shadow.material_override = contact
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	mount()
	var canvas := CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.setup(self)
	sim.reset(false)
	menu_camera()

func get_val(k: String,default_value):
	return store.get_value("rider",k,default_value)

func load_game():
	sim.model = clampi(int(get_val("machine",0)),0,2)
	for i in 3:
		owns[i] = i==0 or bool(get_val("bike%d"%i,false))
		paint[i] = clampi(int(get_val("paint%d"%i,i)),0,5)
		sim.upgrades[i] = clampi(int(get_val("tune%d"%i,0)),0,3)
	if not owns[sim.model]: sim.model = 0
	wallet = maxi(0,int(get_val("credits",0)))
	record = maxi(0,int(get_val("record",0)))
	best = float(get_val("best",0.))
	mode = bool(get_val("mode",false))
	view = clampi(int(get_val("camera",0)),0,2)
	fps_mode = clampi(int(get_val("graphics",0)),0,2)
	first = bool(get_val("help",true))
	if FileAccess.file_exists("user://best.dat"):
		var file := FileAccess.open("user://best.dat",FileAccess.READ)
		if file:
			var data = file.get_var()
			if data is Array and data.size()>1 and data.size()<=1000: ghost_frames = data

func save():
	var data := {"machine":sim.model,"credits":wallet,"record":record,"best":best,"mode":mode,"camera":view,"graphics":fps_mode,"night":park.night,"muted":sound.muted,"help":first}
	for k in data: store.set_value("rider",k,data[k])
	for i in 3:
		store.set_value("rider","bike%d"%i,owns[i])
		store.set_value("rider","paint%d"%i,paint[i])
		store.set_value("rider","tune%d"%i,sim.upgrades[i])
	if store.save(SETTINGS)!=OK: say("Не удалось сохранить")

func say(msg: String):
	tip = msg
	tip_time = 1.7

func quality():
	Engine.max_fps = 60
	var vp := get_viewport()
	low = fps_mode==1
	vp.scaling_3d_scale = [0.83,0.65,1.][fps_mode] if OS.has_feature("mobile") else 1.
	vp.msaa_3d = Viewport.MSAA_2X if fps_mode==2 else Viewport.MSAA_DISABLED
	park.sun.shadow_enabled = not low
	frames_slow = 0.

func mount():
	if is_instance_valid(rig):
		rig.hide()
		rig.queue_free()
	rig = Bike.new()
	add_child(rig)
	rig.build(sim.model,paint[sim.model])
	rig.animate(sim,false,true)

func change(next: String):
	hud.release()
	tip_time = 0.
	page = next
	if page in ["main","garage","help","settings"]:
		sim.clear_pose()
		sim.steer = 0.
		park.gate.hide()
		if is_instance_valid(ghost): ghost.hide()
		menu_camera()
	if page=="ride":
		yaw_cam = sim.yaw
		show_ride(0.,true)
	hud.queue_redraw()

func select_bike(i: int):
	if sim.model==i: return
	sim.model = i
	mount()
	menu_camera()
	tip_time = 0.

func purchase():
	var i: int = sim.model
	if not owns[i]:
		if wallet<Sim.COST[i]:
			say("Не хватает %d кр."%(Sim.COST[i]-wallet))
			return
		wallet -= Sim.COST[i]
		owns[i] = true
	save()
	change("main")

func tune(i: int):
	if not owns[sim.model]:
		say("Сначала открой байк")
		return
	var level: int = sim.upgrades[i]
	if level>=3:
		say("Уже максимум")
		return
	var price := (level+1)*70
	if price>wallet:
		say("Не хватает %d кр."%(price-wallet))
		return
	wallet -= price
	sim.upgrades[i] += 1
	save()
	say("Улучшение установлено")

func start():
	orbit = 0.
	if not owns[sim.model]: return
	sim.reset(mode)
	trace.clear()
	ghost_time = 0.
	new_best = false
	run_paid = 0
	playtime = 0.
	delta_bank = 0.
	if is_instance_valid(ghost):
		ghost.hide()
		ghost.queue_free()
		ghost = null
	if mode and not ghost_frames.is_empty():
		ghost = Bike.new()
		add_child(ghost)
		ghost.build(1,4)
		ghost.hide()
	change("ride")
	save()

func cashout():
	wallet += maxi(0,sim.coins-run_paid)
	run_paid = sim.coins
	best = maxf(best,sim.longest)
	if sim.timed and sim.done and sim.score>record:
		new_best = true
		record = sim.score
		ghost_frames = trace.duplicate()
		var file := FileAccess.open("user://best.dat",FileAccess.WRITE)
		if file: file.store_var(ghost_frames)
	save()

func pause_game():
	if page!="ride": return
	cashout()
	change("pause")

func menu_camera():
	rig.position = Vector3(15,0,34)
	rig.rotation.y = .12
	rig.animate(sim,false,true)
	rig.root.rotation = Vector3(0,0,.062)
	rig.root.position.y = .316
	shadow.position = rig.position+Vector3.UP*.009
	shadow.rotation = Vector3(0,.12,0)
	contact.set_shader_parameter("opacity",1.)
	cam.fov = 34.8
	var a := .37+orbit+.094*sin(time*.27)
	var dist := 3.27 if page!="garage" else 3.04
	var aim := rig.position+Vector3.UP*.554
	cam.position = aim+Vector3(cos(a)*dist,.64+.16*sin(.26*time),sin(a)*dist)
	cam.look_at(aim)
	var slide := -cam.basis.x*(.95 if page!="garage" else .896)
	cam.position += slide

func update_shadow():
	shadow.position = sim.pos+Vector3.UP*.012
	shadow.rotation = Vector3(sim.angle_base,sim.yaw,0)
	shadow.position.y -= sim.altitude
	contact.set_shader_parameter("opacity",.95/(1.+sim.altitude*1.5))

func show_ride(dt: float,snap:=false):
	rig.position = sim.pos
	rig.rotation.y = sim.yaw
	rig.animate(sim,view==1)
	park.marker(sim)
	update_shadow()
	yaw_cam = lerp_angle(yaw_cam,sim.yaw,1. if snap else 1.-exp(-dt*9.))
	var forward := Vector3(-sin(yaw_cam),0.,-cos(yaw_cam))
	var side := Vector3(cos(yaw_cam),0.,-sin(yaw_cam))
	var height := sim.pos.y-.26*sim.altitude
	var shake := sin(time*50.)*sim.thump*.028
	var aim := Vector3(sim.pos.x,height,sim.pos.z)
	var vel := sim.speed/28.
	if view==1:
		cam.fov = 78.+vel*6.
		cam.position = rig.body.to_global(Vector3(0,1.571,.174))
		cam.rotation = Vector3(-.321+clampf(sim.pitch*.465+sim.angle_base*.73,-.34,.53)+shake,sim.yaw+sim.spin,sim.lean*.42)
	else:
		var chase := view==0
		var pull := smoothstep(.1,.98,sim.pitch)
		var goal := aim-forward*(3.92+vel*.76)+side*1.25*pull+Vector3.UP*(1.97+vel*.4) if chase else aim-forward*1.62+side*4.44+Vector3.UP*1.38
		var distance := goal-aim
		var scale_cam := 1.
		for i in [0,2]:
			var margin := 48.45 if i==0 else 104.5
			if absf(goal[i])>margin and absf(distance[i])>.001:
				scale_cam = minf(scale_cam,absf((signf(goal[i])*margin-aim[i])/distance[i]))
		goal.x = aim.x+distance.x*scale_cam
		goal.z = aim.z+distance.z*scale_cam
		goal.y += (1.-scale_cam)*1.3
		var ridx := sim.ramp_at(goal)
		if ridx>=0: goal.y = maxf(goal.y,sim.ramp_h(sim.RAMPS[ridx],goal.z)+.48)
		cam.fov = (56. if chase else 43.)+vel*6.
		cam.position = goal+Vector3.UP*shake
		cam.look_at(aim+Vector3.UP*(.88+.34*sim.altitude)+forward*(1.65 if chase else .54))
		cam.rotate_object_local(Vector3.BACK,sim.lean*.092)

func record_ghost():
	if not sim.timed: return
	if sim.elapsed>=ghost_time:
		trace.append([sim.pos,sim.yaw,sim.pitch+sim.angle_base,sim.lean,sim.track])
		ghost_time += .1
	if not is_instance_valid(ghost): return
	var val := sim.elapsed*10.
	var j := int(val)
	if j+1>=ghost_frames.size():
		ghost.hide()
		return
	var a: Array = ghost_frames[j]
	var b: Array = ghost_frames[j+1]
	var t := val-j
	ghost.position = a[0].lerp(b[0],t)
	var d := sim.pos.distance_to(ghost.position)
	ghost.visible = d>2.42 and d<67.
	if not ghost.visible: return
	ghost.rotation.y = lerp_angle(a[1],b[1],t)
	ghost.root.rotation = Vector3(lerpf(a[2],b[2],t),0,lerpf(a[3],b[3],t))
	for w in ghost.wheels: w.rotation.x = -lerpf(a[4],b[4],t)

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		pause_game()
		hud.release()

func _process(dt: float):
	time += dt
	tip_time -= dt
	if page=="ride":
		if fps_mode==0 and OS.has_feature("mobile") and playtime>1.:
			frames_slow = maxf(0.,frames_slow+dt*(1. if dt>.024 else -.65))
			if frames_slow>1.5 and not low:
				low = true
				get_viewport().scaling_3d_scale = .69
				park.sun.shadow_enabled = false
		playtime += dt
		hud.keyboard()
		delta_bank = minf(delta_bank+dt,.1)
		while delta_bank>=1./120.:
			sim.step(1./120.,hud.axis,hud.gas,hud.brake)
			delta_bank -= 1./120.
		if first and playtime>13.: first = false
		record_ghost()
		show_ride(dt)
		if sim.done:
			cashout()
			change("finish")
	elif page in ["main","garage","help","settings"]:
		park.gate.hide()
		menu_camera()
	sound.tick(sim,hud.gas,page=="ride",dt)
	hud.queue_redraw()
