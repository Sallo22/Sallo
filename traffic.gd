extends RefCounted
const Fleet = preload("res://fleet.gd")
const AXES := [0.0,-8.1,-16.2,-22.3]
var lane := 0
var roster := [4,2,6]
var nearby := []
var through := []
var group := -1
var overview := false
var boarding := false
var signs := []
var cancel: Button
var game
var w
var line_time := 0.0
const STOP := 36.0
const LOOP := 60.0
var clocks := [0.0,9.0,19.0]
var parked := [0.0,0.0,0.0]
var center := 0.0

func setup(session):
	game = session
	w = game.world
	center = w.LENGTH*0.5
	for i in 3:
		var b: Button = game.button("",select.bind(i),game.ui,false)
		b.size = Vector2(157,50)
		b.hide()
		signs.append(b)
	cancel = game.button("Назад",close,game.ui)
	cancel.position = Vector2(56,18)
	cancel.size = Vector2(118,45)
	cancel.hide()
	for id in [0,5,3,1,4]:
		through.append(proxy(id))

func proxy(kind: int) -> Node3D:
	# Background sets share rolling stock profiles, without full walkable interiors.
	var unit := Node3D.new()
	w.add_child(unit)
	var active: Node3D = w.train
	w.train = unit
	Fleet.cab(w,kind)
	for child in unit.get_children():
		if child.is_in_group("forward_shell"): child.remove_from_group("forward_shell")
	w.train = active
	for car in [-22.4,0.,22.4]:
		w.piece(Vector3(0,1.34,car),Vector3(3.21,3.38,21.98),Fleet.HULL[kind])
		w.piece(Vector3(0,1.62,car),Vector3(3.25,1.56,21.99),"152436")
		w.piece(Vector3(0,3.03,car),Vector3(3.265,0.28,21.98),w.STEEL,1)
		w.piece(Vector3(0,0.29,car),Vector3(3.27,0.31,22),Fleet.PAINT[kind])
		w.piece(Vector3(0,-0.285,car),Vector3(3.14,0.28,22),w.INK)
		for j in [-1,1]:
			w.piece(Vector3(0,-0.45,car+7.13*j),Vector3(2.69,0.52,4.7),"151922")
			w.piece(Vector3(0,1.37,car+11*j),Vector3(2.79,2.77,0.49),w.INK)
		for j in range(-5,6):
			var z: float = car+2.0*j
			if j==0:
				w.piece(Vector3(0,1.43,z),Vector3(3.29,2.86,1.89),Fleet.PAINT[kind])
				for s in [-1,1]:
					w.piece(Vector3(0,1.65,z+0.474*s),Vector3(3.303,1.16,0.71),w.GLASS)
					w.piece(Vector3(0,1.43,z+0.022*s),Vector3(3.307,2.86,0.047),w.INK)
			else:
				w.piece(Vector3(0,1.61,z),Vector3(3.282,1.18,1.59),w.GLASS if posmod(j+kind,4)!=0 else "ba8b57")
				w.piece(Vector3(0,2.11,z),Vector3(3.294,0.026,1.53),"ffcc84")
		for height in [0.51,0.62,0.73]:
			w.piece(Vector3(0,height,car),Vector3(3.226,0.027,21.96),"87939a")
		if Fleet.is_field(kind):
			w.piece(Vector3(0,3.18,car),Vector3(3.13,0.24,21.94),"293746")
			for s in [-1,1]:
				w.piece(Vector3(1.43*s,3.312,car),Vector3(0.074,0.044,21.92),Fleet.glow(kind))
		else:
			w.piece(Vector3(0,3.17,car),Vector3(2.38,0.17,5.3),"66757e")
	w.merge(unit)
	return unit

func choose(id: int):
	if roster.has(id) and nearby.size()==3:
		lane = roster.find(id)
	else:
		lane = 0
		roster = [id,2,6] if not Fleet.is_field(id) else [id,6 if id!=6 else 2,7 if id!=7 else 2]
		for child in nearby:
			child.hide()
			child.queue_free()
		nearby.clear()
		for kind in roster: nearby.append(proxy(kind))
	for i in 3: nearby[i].visible = i!=lane
	w.train.position.x = AXES[lane]
	w.overhead.visible = false

func available(index: int) -> bool:
	return clocks[index] < STOP-1.0

func restart():
	clocks = [0.,9.,19.]
	parked = [0.,0.,0.]

func schedule(dt: float):
	if game.greeting or game.driving: return
	for i in 3:
		if i==lane and not game.platform:
			if game.console.operator or (not game.patrol.paid and game.patrol.state==0): continue
		var clock: float = fposmod(clocks[i]+dt,LOOP)
		clocks[i] = clock
		if i==lane and not game.platform and clock>=STOP:
			game.depart()
			return
		var offset := 0.
		if clock>STOP and clock<48.:
			offset = -3.12*pow(clock-STOP,2.)
		elif clock>=48.:
			offset = 3.12*pow(LOOP-clock,2.)
		parked[i] = game.direction*offset

func movement(t: float,dt: float):
	if nearby.size()!=3: return
	var z: float = game.train_z
	var section: float = absf(z+game.station*w.LENGTH)/w.LENGTH
	var wave := sin(PI*clampf(section,0,1))
	if game.driving: line_time += dt
	else: line_time = 0
	for i in 3:
		var coach: Node3D = w.train if i==lane else nearby[i]
		var ahead := (i-lane+3)%3==1
		var gap := wave*(39.0*sin(0.19*line_time-0.8) if ahead else -62.0*sin(0.13*line_time+0.97))
		var delta: float = parked[i]*(1.-smoothstep(0.,0.26,section))-float(game.direction)*gap
		coach.position = Vector3(AXES[i],0,z+(0.0 if i==lane and not game.platform else delta))
		coach.rotation.y = PI if game.direction<0 else 0.
	for i in through.size():
		var oncoming: Node3D = through[i]
		oncoming.position = Vector3(AXES[3],0,fposmod(39.0*t+i*742.+3230.,3710.)-3200.)
		oncoming.visible = absf(oncoming.position.z-z)<352.
	if overview: arrange()

func open():
	if game.driving or game.deck.live or game.drone or not game.platform: return
	overview = true
	game.silent = false
	game.runner.hide_controls()
	game.stick_vector = Vector2.ZERO
	game.velocity = Vector3.ZERO
	game.mobile_move = -1
	game.mobile_look = -1
	for child in game.ui.get_children():
		if child is Control: child.hide()
	for arm in game.crowd.arms: arm.hide()
	cancel.show()
	arrange()

func arrange():
	var cam: Camera3D = game.eye
	cam.position = Vector3(-8.1,10.48,game.train_z+49.4)
	cam.fov = 49
	cam.rotation = Vector3(-0.45,0,0)
	for i in 3:
		var b: Button = signs[i]
		b.text = "Путь %d  ·  "%(i+1)+Fleet.NAMES[roster[i]]
		b.disabled = not available(i)
		if b.disabled: b.text = "Путь %d  ·  "%(i+1)+("Прибывает" if clocks[i]>48 else "Уехал")
		b.position = cam.unproject_position(Vector3(AXES[i],3.72,game.train_z+34.0))-b.size*0.5
		b.show()

func close():
	overview = false
	cancel.hide()
	for b in signs: b.hide()
	game.eye.fov = 69

func select(i: int):
	if not overview or not available(i): return
	close()
	game.choose_train(roster[i])
	boarding = true
	game.board()
	boarding = false
	game.toast("Путь %d   •   "%(i+1)+Fleet.NAMES[roster[i]])

static func island(world,x: float,z: float,index: int):
	var p := Vector3(x+4.05,0,z)
	world.piece(p+Vector3.DOWN*0.668,Vector3(4.14,1.31,73),"99928b")
	for side in [-1,1]:
		world.piece(p+Vector3(side*1.72,0.004,0),Vector3(0.19,0.022,72.8),"f4bc4c")
		world.piece(p+Vector3(side*1.956,0.008,0),Vector3(0.056,0.032,72.9),world.WHITE)
	for j in range(-3,4):
		var anchor := p+Vector3(0,0,j*9)
		world.piece(anchor+Vector3.UP*2.35,Vector3(0.126,4.7,0.13),world.INK,2)
		world.piece(anchor+Vector3.UP*4.68,Vector3(2.96,0.128,0.22),world.INK)
		world.piece(anchor+Vector3.UP*4.61,Vector3(2.78,0.036,0.19),world.LIGHT)
		if j%2==0:
			world.piece(anchor+Vector3.UP*2.82,Vector3(1.87,0.65,0.16),"18334b")
			world.label(world,"ПУТЬ   "+str(index),anchor+Vector3(0,2.82,0.094),0,0.239)
			world.label(world,"ПУТЬ   "+str(index),anchor+Vector3(0,2.82,-0.094),PI,0.239)
		else:
			world.piece(anchor+Vector3(0,0.47,1.9),Vector3(0.83,0.15,2.38),"805445")
			for side in [-1,1]:world.piece(anchor+Vector3(0,0.24,1.9+0.79*side),Vector3(0.62,0.48,0.16),world.INK)
