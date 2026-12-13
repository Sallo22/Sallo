extends Node3D
var hands := []
var glow := OmniLight3D.new()
var phase := 0
var finger := -1
var position2d := Vector2.ZERO
var step := 0.
var returning := false
var active := false
var g
var idle := 0.
var progress := 0.
var path := [0,1,1,0,1,0]

func setup(game):
	g = game
	add_child(glow)
	glow.position = Vector3(0.,.04,-.075)
	glow.light_color = Color("acfffb")
	glow.omni_range = .84
	glow.light_energy = .195
	for s in [-1,1]:
		var hand := preload("res://palms.gd").new()
		add_child(hand)
		hand.build(s)
		hands.append(hand)
	hide()

func begin(back:=false):
	active = true
	returning = back
	finger = -1
	phase = 0
	idle = 0.
	progress = 1. if back else 0.
	path = [1,0,0,1,0,1] if back else [0,1,1,0,1,0]
	g.mode = 6
	g.angles = Vector2.ZERO
	show()

func cancel():
	active = false
	finger = -1
	g.mode = 5 if returning else 4
	g.angles = Vector2.ZERO
	hide()

func origin() -> Vector2:
	return Vector2(g.hud.w*(.29 if path[mini(phase,5)]==0 else .71),g.hud.h*.72)

func aim() -> Vector2:
	var s: int = path[mini(phase,5)]
	return Vector2(g.hud.w*(.38 if s==0 else .62)+sin(phase*1.6)*39.,g.hud.h*(.41+.065*cos(phase*1.6)))

func touch(id: int,p: Vector2,pressed: bool):
	if not active: return
	if pressed and finger<0 and phase<6 and p.distance_to(origin())<61.:
		finger = id
		position2d = p
	elif finger==id and not pressed: finger = -1

func move(id: int,p: Vector2):
	if finger!=id or not active: return
	position2d = p
	if position2d.distance_to(aim())<=47.:
		phase += 1
		finger = -1
		idle = 0.
		g.sound.play(4,1.14+phase*.114)
		if OS.has_feature("ios"): Input.vibrate_handheld(12)

func tick(dt: float):
	if not active: return
	idle += dt
	var target := phase/6.
	if returning: target = 1.-target
	progress = move_toward(progress,target,dt*1.12)
	for i in 2:
		var hand = hands[i]
		var selected: bool = i==path[mini(phase,5)]
		var moving := selected and finger>=0
		var point := position2d if moving else Vector2(g.hud.w*(.29 if i==0 else .71),g.hud.h*(.72 if selected else .66))
		var goal: Vector3 = g.cam.to_local(g.cam.project_position(point,.388))
		goal.y -= .053
		goal.y += .011*sin(g.time*3.+i)
		var reach := sin(PI*clampf(idle/.43,0.,1.)) if not selected else 0.
		goal.y += reach*.146
		hand.position = hand.position.lerp(goal,minf(1.,dt*19.))
		hand.rotation = Vector3(-.38-.12*reach,0.,.26 if i==1 else -.26)
		hand.pose(.2 if moving else (.12 if selected else .82),g.time)
	if phase==6 and absf(target-progress)<.002:
		active = false
		hide()
		g.mode = 4 if returning else 5
		g.angles = Vector2.ZERO
		g.s.notice("Салон" if returning else "Панорама    •    Веди пальцем для обзора",2.)
