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

func setup(view: Camera3D,canvas: CanvasLayer):
	view.add_child(self)
	canvas.add_child(mobile_box)
	mobile_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in [-1,1]:
		var form := Form.new()
		form.shape(Vector3.ZERO,[[-0.46,0.087,0.086],[-0.28,0.083,0.079],[-0.20,0.081,0.078],[-0.14,0.077,0.069],[-0.115,0.063,0.062],[-0.104,0.071,0.065],[-0.072,0.061,0.063],[-0.056,0.052,0.054],[0.02,0.049,0.045]],"253446",Vector3.ZERO,28)
		form.shape(Vector3.ZERO,[[-0.119,0.069,0.066],[-0.10,0.072,0.066],[-0.086,0.071,0.066]],"121d2b",Vector3.ZERO,24)
		for y in [-0.086,-0.10,-0.109]:
			form.shape(Vector3.ZERO,[[y,0.072,0.068],[y+0.002,0.072,0.068]],"445161",Vector3.ZERO,24)
		form.shape(Vector3.ZERO,[[-0.064,0.057,0.059],[-0.06,0.061,0.063],[-0.01,0.061,0.064],[0,0.055,0.051]],"141c24",Vector3.ZERO,26)
		for y in [-0.055,-0.013]:
			form.shape(Vector3.ZERO,[[y,0.063,0.065],[y+0.004,0.063,0.065]],"48d4c0",Vector3.ZERO,26)
		form.oval(Vector3(0,0.062,0),Vector3(0.067,0.094,0.04),"212632")
		for i in 4:
			var length := 0.057 if i==0 or i==3 else 0.068
			var x: float = (i-1.5)*0.03
			form.oval(Vector3(x,0.15,0),Vector3(0.0147,length,0.019),"313b4b",Vector3(-0.3,0,-x))
			for h in [0.131,0.162,0.186]:
				var offset: float = 0.022-(h-0.142)*0.32
				form.oval(Vector3(x,h,offset-0.0021),Vector3(0.014,0.014,0.005),"465364",Vector3(-0.33,0,0))
			form.oval(Vector3(x,0.119,0.027),Vector3(0.0134,0.012,0.007),"192532")
			form.oval(Vector3(x,0.12,0.032),Vector3(0.008,0.003,0.004),"84e8d2")
		form.oval(Vector3(-0.06*s,0.07,-0.01),Vector3(0.021,0.058,0.026),"313b4b",Vector3(-0.34,0,0.49*s))
		form.oval(Vector3(0,0.065,0.038),Vector3(0.051,0.048,0.012),"101923",Vector3.ZERO,20)
		form.oval(Vector3(0,0.065,0.045),Vector3(0.038,0.038,0.008),"435465",Vector3.ZERO,24)
		form.oval(Vector3(0,0.065,0.048),Vector3(0.033,0.033,0.008),"101b25",Vector3.ZERO,24)
		for n in 14:
			var angle := TAU*n/14.0
			form.oval(Vector3(sin(angle)*0.027,0.065+cos(angle)*0.027,0.054),Vector3(0.0045,0.003,0.0014),"6ae3d5",Vector3(0,0,-angle),8)
		for n in [-1,1]:
			form.oval(Vector3(0.006*n,0.065,0.056),Vector3(0.0037,0.014,0.002),"b5e3e1",Vector3(0,0,-n*0.48))
		for n in [-1,1]:
			form.oval(Vector3(0.04*n,0.064,0.038),Vector3(0.005,0.033,0.009),"4b5464",Vector3(0,0,n*0.09))
		var hand := MeshInstance3D.new()
		hand.mesh = form.finish()
		add_child(hand)
		hands.append(hand)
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

func enter():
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

func leave():
	live = false
	release()
	hide()
	mobile_box.hide()

func handle(event: InputEvent) -> bool:
	if not live or not mobile_box.visible: return false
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

func step(dt: float,time: float,speed: float,axis: Vector2,view: Camera3D,train_z: float,heading: float,tilt: float,phone_open := false):
	lift = minf(1,lift+dt/1.45)
	var phase := smoothstep(0,1,lift)
	var strength := 1.0 if phone_open else float(int(grips[0])+int(grips[1]))*0.5
	var wind := clampf(speed/27,0.0,1.1)
	pressure = wind*wind*(0.78+0.22*sin(time*1.72))
	var gust := Vector2(0.49*sin(time*1.1)+0.24*sin(time*2.7),0.64)*pressure
	var pull := Vector2(float(int(grips[1])-int(grips[0]))*0.32,0)
	var accel := (gust+pull)*3.1-drifting*(2.5+strength*9)
	drifting += accel*minf(dt,0.04)
	slide = slide.lerp(axis*2.35,minf(1,dt*4))
	position_xz += (slide+drifting)*dt
	position_xz.x = clampf(position_xz.x,-1.12,1.12)
	position_xz.y = clampf(position_xz.y,-30.7,30.7)
	if not phone_open: charge = clampf(charge+dt*(0.28*strength-0.37*pressure*(1-strength)),0,1)
	if charge<=0.01: returning = true
	if returning: slip = minf(1,slip+1.6*dt)
	sway = lerpf(sway,drifting.x*0.24,minf(1,dt*5.2))
	view.position = Vector3(position_xz.x,1.59+DECK*phase+0.32*sin(PI*phase)+wind*sin(time*8)*0.014-0.86*slip,train_z+position_xz.y)
	view.rotation = Vector3(tilt-0.3*slip,heading,-sway+slip*0.44)
	for i in 2:
		var s := i*2-1
		var active := 1.0 if grips[i] else 0.0
		var hand: Node3D = hands[i]
		var point := Vector3(s*(0.345-active*0.071),-0.37+active*0.09+0.012*sin(time*5.3+i),-0.475-active*0.046)
		hand.position = hand.position.lerp(point,minf(dt*12.0,1)) if lift>0.08 else point
		hand.rotation = Vector3(-0.82+active*0.49,0.06*s,0.21*s)
	help.text = ""
	if returning: help.text = "Автовозврат в салон"
