extends Node3D
const Form = preload("res://surface.gd")
const DECK := 3.49
var grips := [false,false]
var fingers := {}
var hands := []
var pads := []
var live := false
var drifting := Vector2.ZERO
var position_xz := Vector2.ZERO
var slide := Vector2.ZERO
var sway := 0.0
var lift := 0.0
var charge := 1.0
var pressure := 0.0
var slip := 0.0
var help := Label.new()
var mobile_box := Control.new()
var returning := false
var kind := 2
var sign_z := 1
var pulse := 0.0
var roll := 0.0
var descent := 0.0
var descent_from := Vector2.ZERO
var ready_to_drop := false
var request := false
var rig_audio
var portal_open := 0.0
var crystal_burst := 0.0
var arrival := Vector2.ZERO
var prone := false
var flatten := 0.
var falling := false
var fall_time := 0.
var side := 1.
var manual := false
var goal := 0.
var last_hand := -1
var reach := [0.,0.]
var coils := []
var coil_mat: StandardMaterial3D

func setup(view: Camera3D,canvas: CanvasLayer):
	view.add_child(self)
	coil_mat = StandardMaterial3D.new()
	coil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coil_mat.albedo_color = Color("71ffeb")
	canvas.add_child(mobile_box)
	mobile_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in [-1,1]:
		var hand := preload("res://palms.gd").new()
		add_child(hand)
		hand.build(s)
		hands.append(hand)
		var loop := MeshInstance3D.new()
		var loop_mesh := TorusMesh.new()
		loop_mesh.inner_radius = 0.057
		loop_mesh.outer_radius = 0.061
		loop_mesh.rings = 32
		loop_mesh.ring_segments = 8
		loop_mesh.material = coil_mat
		loop.mesh = loop_mesh
		loop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(loop)
		loop.hide()
		coils.append(loop)
		var pad := Label.new()
		pad.text = "ЛЕВАЯ" if s<0 else "ПРАВАЯ"
		pad.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pad.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pad.size = Vector2(158,71)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_theme_font_size_override("font_size",15)
		mobile_box.add_child(pad)
		pads.append(pad)
		highlight(pads.size()-1,false)
	help.add_theme_font_size_override("font_size",16)
	help.add_theme_constant_override("outline_size",6)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mobile_box.add_child(help)
	resize()
	hide()
	mobile_box.hide()

func resize():
	var screen := get_viewport().get_visible_rect().size
	for i in 2: pads[i].position = Vector2(62 if i==0 else screen.x-220,screen.y-109)
	help.size = Vector2(400,42)
	help.position = Vector2(screen.x/2-200,screen.y-77)

func highlight(i: int,on: bool):
	if on and not grips[i] and live and manual and last_hand!=i:
		goal = minf(1.,goal+0.20)
		reach[i] = 1.
		last_hand = i
		rig_audio.note(0.7+goal)
	if on and not grips[i] and live and kind==6:
		pulse = minf(1.,pulse+0.78)
		drifting.x += 0.34 if i==1 else -0.34
		rig_audio.note(1.34 if i==1 else 1.17)
	grips[i] = on
	var bg := StyleBoxFlat.new()
	bg.set_corner_radius_all(34)
	bg.set_border_width_all(2)
	bg.bg_color = Color("147d78ec" if on else "102335b7")
	bg.border_color = Color("82fff3" if on else "bddcdead")
	pads[i].add_theme_stylebox_override("normal",bg)

func release():
	fingers.clear()
	for i in 2: highlight(i,false)

func enter(type: int,dir: int,sound):
	manual = false
	goal = 0.
	last_hand = -1
	flatten = 0.
	prone = false
	falling = false
	fall_time = 0.
	reach = [0.,0.]
	kind = type
	sign_z = dir
	rig_audio = sound
	descent = 0.
	pulse = 0.
	roll = 0.
	request = false
	ready_to_drop = false
	portal_open = 1.
	crystal_burst = 1.
	arrival = Vector2(0,4.8*dir)
	if type==6: arrival = Vector2(0.49,6.1*dir)
	if type==7: arrival = Vector2(-0.55,5.2*dir)
	pads[0].text = "ИМПУЛЬС Л" if kind==6 else ("СДВИГ Л" if kind==7 else "ЛЕВАЯ")
	pads[1].text = "ИМПУЛЬС П" if kind==6 else ("СДВИГ П" if kind==7 else "ПРАВАЯ")
	live = true
	returning = false
	slip = 0.0
	position_xz = Vector2.ZERO
	drifting = Vector2.ZERO
	slide = Vector2.ZERO
	sway = 0
	charge = 1.0
	lift = 0
	show()
	mobile_box.show()
	release()

func manual_start():
	manual = true
	coil_mat.albedo_color = Color(preload("res://fleet.gd").glow(kind))

func start_fall():
	if falling or returning: return
	falling = true
	prone = false
	side = -1. if position_xz.x<0. else 1.
	rig_audio.note(0.51)
	release()

func leave():
	live = false
	release()
	hide()
	mobile_box.hide()

func handle(event: InputEvent) -> bool:
	if not live or falling or not mobile_box.visible: return false
	if event is InputEventKey and event.keycode in [KEY_A,KEY_D]:
		highlight(0 if event.keycode==KEY_A else 1,event.pressed)
		return true
	if event is InputEventScreenDrag: return fingers.has(event.index)
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		var id: int = event.index if event is InputEventScreenTouch else -1
		if not event.pressed and fingers.has(id):
			var hand: int = fingers[id]
			fingers.erase(id)
			if not fingers.values().has(hand): highlight(hand,false)
			return true
		if event.pressed:
			for i in 2:
				if pads[i].get_global_rect().has_point(event.position):
					fingers[id] = i
					highlight(i,true)
					return true
	return false

func begin_drop():
	if returning or not live: return
	returning = true
	descent_from = position_xz
	rig_audio.note(1.71)
	request = false

func step(dt: float,time: float,speed: float,axis: Vector2,view: Camera3D,train_z: float,heading: float,tilt: float,phone_open := false):
	if manual:
		lift = move_toward(lift,goal,dt*0.91)
		if lift>=1.: manual = false
	else:
		lift = minf(1,lift+dt/1.45)
	flatten = move_toward(flatten,1. if prone and not returning else 0.,dt*2.7)
	var flat := smoothstep(0.,1.,flatten)
	var phase := smoothstep(0,1,lift)
	var strength := 1.0 if phone_open else float(int(grips[0])+int(grips[1]))*0.5
	pulse = move_toward(pulse,0,dt*0.27)
	if kind==6 and not phone_open: strength = maxf(pulse,strength*0.45)
	if kind==7:
		var orbit := float(int(grips[1])-int(grips[0]))
		roll = lerpf(roll,orbit,dt*3.65)
		if not phone_open: strength = 1.0 if absf(orbit)>0.1 else strength
	var wind := clampf(speed/27,0.0,1.1)
	pressure = wind*wind*(0.78+0.22*sin(time*1.72))
	if lift<1. or phone_open: pressure = 0.
	pressure *= (1.-0.54*flat)
	var gust := Vector2(0.49*sin(time*1.1)+0.24*sin(time*2.7),0.49*sign_z)*pressure
	var pull := Vector2(float(int(grips[1])-int(grips[0]))*0.32,0)
	var accel := (gust+pull)*3.1-drifting*(2.5+strength*9)
	drifting += accel*minf(dt,0.04)
	slide = slide.lerp(axis*(2.35-1.42*flat),minf(1,dt*4))
	position_xz += (slide+drifting)*dt
	if not phone_open and lift>=1. and not returning and (absf(position_xz.x)>1.65 or absf(position_xz.y)>33.25):
		start_fall()
	if not phone_open: charge = clampf(charge+dt*(0.28*strength-0.37*pressure*(1-strength)),0,1)
	if lift<1.0:
		var fly := smoothstep(0.44,1.,lift)
		position_xz = arrival*fly
		if kind==6: position_xz.x += 0.44*sin(fly*PI)
		if kind==7: position_xz.x += 0.92*sin(fly*TAU)
		slide = Vector2.ZERO
	elif position_xz.length()>2.2:
		ready_to_drop = true
	if not phone_open and ready_to_drop and absf(position_xz.y)<0.89 and absf(position_xz.x)<0.97 and axis.length()>0.07:
		begin_drop()
	if charge<=0.01: start_fall()
	var altitude := smoothstep(0,0.54,lift)
	portal_open = 1.-smoothstep(0.47,0.77,lift)
	crystal_burst = portal_open
	if returning:
		descent = minf(1.,descent+dt/1.26)
		portal_open = smoothstep(0.0,0.27,descent)
		crystal_burst = smoothstep(0.0,0.54,descent)
		position_xz = descent_from*(1.-smoothstep(0.,0.36,descent))
		altitude = 1.0-smoothstep(0.37,0.97,descent)
		slip = descent
	if falling:
		fall_time = minf(1.,fall_time+dt*0.92)
		position_xz.x += side*dt*3.2
		position_xz.y += sign_z*dt*(3.+speed*0.35)*fall_time
	var hover := altitude*(0.39+0.081*sin(time*2.34)) if kind==7 else 0.0
	var arc := sin(PI*phase)*0.62 if kind==6 else 0.
	var lean := roll*0.126 if kind==7 else 0.
	var drop := sin(descent*PI)
	var motion := sin(PI*phase)*(0.27 if kind==7 else 0.)
	sway = lerpf(sway,drifting.x*0.24,minf(1,dt*5.2))
	view.position = Vector3(position_xz.x,1.61+DECK*altitude+arc+hover-1.04*flat-4.68*fall_time*fall_time+0.19*sin(PI*phase)+wind*sin(time*8)*0.012+drop*0.11,train_z+position_xz.y)
	view.rotation = Vector3(tilt-0.79*drop+0.47*fall_time,heading+motion+side*fall_time*0.64,-sway+lean+drop*0.061+side*fall_time*0.83)
	for i in 2:
		var s := i*2-1
		var active := 1.0 if grips[i] else 0.0
		var hand: Node3D = hands[i]
		hand.visible = not phone_open
		reach[i] = maxf(0.,reach[i]-dt*1.98)
		var grabbing := sin(PI*reach[i])
		var coil: MeshInstance3D = coils[i]
		coil.visible = not phone_open and manual
		coil.position = Vector3(s*0.207,0.073+0.013*sin(time*3+i),-0.437)
		coil.rotation.x = 1.24
		coil.scale = Vector3.ONE*(0.62 if i==last_hand else 1.+0.08*sin(time*6))
		hand.pose(0.11+0.61*active+0.024*sin(time*3+i)-0.25*drop-0.47*flat-0.32*fall_time,time)
		var point := Vector3(s*(0.233-active*0.042),-0.217+active*0.04+0.005*sin(time*5.3+i),-0.34-active*0.023)
		point += Vector3(-s*0.085,0.11,-0.094)*drop
		point += Vector3(0.,0.214,-0.078)*grabbing+Vector3(s*0.06,0.021,-0.107)*flat
		point += Vector3(0.11*s,0.14,0.)*fall_time
		if kind==6: point.z -= 0.11*pulse
		hand.position = hand.position.lerp(point,minf(dt*12.0,1)) if lift>0.08 else point
		hand.rotation = Vector3(-0.59+active*0.33-0.85*flat,-0.11*s,0.302*s+sin(time*2.35)*0.024)
	help.text = ""
	if manual:
		help.text = "Левая или правая" if last_hand<0 else ("Теперь правая" if last_hand==0 else "Теперь левая")
	elif falling: help.text = "Срыв"
	elif not returning and charge<0.29: help.text = "Поле слабеет"
