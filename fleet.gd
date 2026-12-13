extends Node3D
const Line = preload("res://line.gd")
const F = preload("res://forge.gd")
const Person = preload("res://people.gd")
const D := Color("14202b")
const DARK := Color("253449")
const WINDOW := Color("183345")
const STEEL := Color("738694")
const ALU := Color("baccce")
const SUN := Color("ffd87a")
const WHITE := Color("e6e9df")
const RED := Color("fd4d36")
const MINT := Color("62ffd9")
const BLUE := Color("3c98ff")
const CAR := 20.48
var f := F.new()
var glow := F.new()
var other := []
var mesh_cache := {}
var noses := []
var lights := []
var active := []
var patrol := []
var rival := []
var gate := Node3D.new()
var finish := Node3D.new()
var gate_glow := []
var screens := []
var interior: OmniLight3D
var glass_panel := StandardMaterial3D.new()
var moving_doors := []
var forward_shell: MeshInstance3D
var front_mask: Node3D
var inside: Node3D
var train: Node3D
var visitors := []
var platform := []
var waiting := []
var guest: Node3D
var officer: Node3D
var panel := []
var siren: Node3D
var lever: Node3D
var roof: Node3D
var beacon := []
var window_panel: Node3D
var kind := 0
var old_visitor := -1
var cab_door: Node3D
var dial: Label3D
var dials := []
var last_text := ""
var previous_area := -1
var extra := []

func node(p: Node3D,at:=Vector3.ZERO) -> Node3D:
	var q := Node3D.new()
	p.add_child(q)
	q.position = at
	return q

func label(p: Node3D,s: String,v: Vector3,sz: float,c:=WHITE,a:=0.) -> Label3D:
	var t := Label3D.new()
	t.position = v
	t.font_size = 82
	t.pixel_size = sz/82.
	t.rotation.y = a
	t.outline_size = 0
	t.shaded = false
	t.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	t.modulate = c
	t.text = s
	p.add_child(t)
	return t

func setup(clouds: Texture2D):
	for id in 5: noses.append(preload("res://aero.gd").nose(id,clouds))
	glass_panel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_panel.albedo_color = Color(.22,.74,.87,.19)
	glass_panel.roughness = .08
	glass_panel.metallic = .21
	add_child(gate)
	for s in [-1,1]:
		f.box(Vector3(s*2.71,3.98,0),Vector3(.32,8.4,.51),D)
	f.box(Vector3(0,8.06,0),Vector3(5.85,.29,.51),D)
	f.flush(gate)
	for tone in [Color("ff955a"),MINT]:
		for s in [-1,1]:
			glow.box(Vector3(s*2.72,4.,.27),Vector3(.2,8.1,.08),tone)
			for k in 6:
				var p := Vector3(s*2.54,k+1.4,.26)
				glow.beam(p,p+Vector3(-s*.42,.23,0),.12,.13,tone)
				glow.beam(p+Vector3(-s*.42,.23,0),p+Vector3(0,.46,0),.12,.13,tone)
		glow.box(Vector3(0,8.07,.27),Vector3(5.65,.18,.08),tone)
		gate_glow.append(glow.flush(gate,2,false))
	gate.hide()
	add_child(finish)
	for s in [-1,1]:
		f.box(Vector3(s*10.,4.4,0),Vector3(.32,8.8,.34),DARK)
		glow.box(Vector3(s*10.,4.4,.18),Vector3(.135,8.8,.18),MINT)
	f.box(Vector3(0,8.8,0),Vector3(20.3,1.37,.35),DARK)
	for j in 34:
		for k in 2:
			if j in range(12,22): continue
			if (j+k)%2==0: glow.box(Vector3(-9.57+j*.58,8.52+k*.57,.21),Vector3(.58,.57,.06),WHITE)
	label(finish,"ФИНИШ",Vector3(0,8.8,.23),.951,MINT)
	f.flush(finish)
	glow.flush(finish,2,false)
	finish.hide()
	for k in 4:
		var opp := proxy(2,k==0,k==3)
		rival.append(opp)
		for s in [-1,1]:
			glow.box(Vector3(1.69*s,2.01,0),Vector3(.035,.06,20.05),MINT)
			glow.box(Vector3(1.69*s,3.54,0),Vector3(.035,.13,20.05),MINT)
		glow.flush(opp,2,false)
	label(rival[0],"ВЕКТОР    •    07",Vector3(1.70,1.66,-3.3),.374,SUN,PI/2)
	for i in 6:
		var list := []
		for k in 3: list.append(proxy((i*3+1)%4,k==0,k==2))
		other.append(list)
	for k in 3: patrol.append(proxy(4,k==0,k==2))
	siren = node(patrol[0],Vector3(0,4.11,-8.2))
	f.box(Vector3.ZERO,Vector3(2.48,.105,.44),D)
	f.flush(siren)
	for s in [-1,1]:
		f.box(Vector3(s*.771,.206,0),Vector3(.793,.324,.37),BLUE if s==1 else RED)
		beacon.append(f.flush(siren,2,false))
	label(patrol[0],"ПОЛИЦИЯ",Vector3(1.688,1.64,-3.48),.43,Color("214cae"),PI/2)
	label(patrol[0],"ПОЛИЦИЯ",Vector3(1.69,1.64,4.),.409,Color("214cae"),PI/2)
	label(patrol[0],"ПОЛИЦИЯ",Vector3(-1.69,1.64,-2.62),.44,Color("214cae"),-PI/2)
	for i in 11:
		var p := Person.new()
		add_child(p)
		p.make(i*3+1)
		platform.append(p)
	for i in 3:
		var p := Person.new()
		add_child(p)
		p.make(i+5)
		waiting.append(p)
	select(0)

func cap(p: Node3D,id: int,front: bool) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = noses[id]
	obj.position = Vector3(0,2.18,-10.03 if front else 10.03)
	obj.rotation.y = PI if front else 0.
	p.add_child(obj)
	return obj

func chassis(id: int):
	f.box(Vector3(0,.71,0),Vector3(3.12,.69,19.94),D)
	f.box(Vector3(0,1.07,0),Vector3(3.31,.108,20.18),Color("555b61"))
	for end in [-1,1]:
		var z: float = end*6.79
		f.box(Vector3(0,.446,z),Vector3(2.63,.43,3.97),DARK)
		for j in [-1,1]:
			var v := Vector3(0,.307,z+1.26*j)
			f.tube(v-Vector3.RIGHT*1.168,v+Vector3.RIGHT*1.168,.282,D,12)
			for s in [-1,1]:
				f.box(v+Vector3(s*1.316,.15,0),Vector3(.08,.229,.791),STEEL)
				f.tube(v+Vector3(s*1.158,0,0),v+Vector3(s*1.34,0,0),.166,STEEL,10)
	f.box(Vector3(0,3.887,0),Vector3(3.19,.25,20.16),Color(Line.HULL[id]))
	f.box(Vector3(0,4.08,4.2),Vector3(2.37,.19,4.42),STEEL)
	for j in 9: f.box(Vector3(0,4.19,2.59+j*.402),Vector3(2.01,.04,.173),DARK)
	for s in [-1,1]:
		f.box(Vector3(s*1.595,3.765,0),Vector3(.165,.354,20.15),Color(Line.PAINT[id]))

func proxy(id: int,first: bool,last: bool) -> Node3D:
	var coach := node(self)
	if not mesh_cache.has(id):
		chassis(id)
		var hull := Color(Line.HULL[id])
		f.box(Vector3(0,2.33,0),Vector3(3.32,2.59,20.11),hull)
		f.box(Vector3(0,1.32,0),Vector3(3.351,.222,20.1),Color(Line.PAINT[id]))
		f.box(Vector3(0,2.665,0),Vector3(3.349,1.451,20.15),D)
		for j in range(-5,6):
			var z: float = j*1.79
			if j in [-3,3] and id!=4:
				f.box(Vector3(0,2.31,z),Vector3(3.369,2.44,1.735),Color(Line.PAINT[id]))
				for x in [-1,1]: f.box(Vector3(0,2.607,z+.407*x),Vector3(3.378,1.16,.63),WINDOW)
			else:
				f.box(Vector3(0,2.66,z),Vector3(3.362,1.17,1.56),WINDOW if (j+id)%4 else Color("996e4e"))
				f.box(Vector3(0,3.137,z),Vector3(3.368,.027,1.411),SUN)
		if id==4:
			f.box(Vector3(0,3.56,0),Vector3(3.368,.25,20.),Color("1c57b9"))
			f.box(Vector3(0,1.37,0),Vector3(3.369,.29,20.),Color("1c57b9"))
		mesh_cache[id] = f.flush(coach,1).mesh
	else:
		var shell := MeshInstance3D.new()
		shell.mesh = mesh_cache[id]
		coach.add_child(shell)
	if first: cap(coach,id,true)
	if last: cap(coach,id,false)
	if not last:
		f.box(Vector3(0,2.438,10.25),Vector3(2.70,2.86,1.19),D)
		f.flush(coach)
	coach.hide()
	return coach

func door(p: Node3D,z: float,side: int,id: int):
	for s in [-1,1]:
		var leaf := node(p,Vector3(side*1.603,1.12,z+s*.445))
		moving_doors.append([leaf,z,s,side])
		f.box(Vector3(0,1.194,0),Vector3(.128,2.39,.894),Color(Line.PAINT[id]))
		f.box(Vector3(0,1.497,0),Vector3(.139,1.203,.659),D)
		f.box(Vector3(0,1.502,0),Vector3(.15,1.11,.565),WINDOW)
		f.box(Vector3(0,1.196,-.424*s),Vector3(.14,2.35,.034),D)
		f.box(Vector3(0,.658,0),Vector3(.137,.047,.89),WHITE)
		f.flush(leaf,1)
	glow.box(Vector3(side*1.667,3.612,z),Vector3(.055,.058,1.7),MINT)

func partition(p: Node3D):
	var shield := node(p)
	screens.append(shield)
	for s in [-1,1]:
		for z in [-5.395,5.395]:
			f.box(Vector3(1.443*s,2.312,z),Vector3(.018,2.37,1.85),WHITE)
	f.flush(shield,0,false).material_override=glass_panel
	for s in [-1,1]:
		for z in [-5.395,5.395]:
			for y in [1.35,2.012,3.43]:
				f.box(Vector3(1.441*s,y,z),Vector3(.066,.065,1.89),STEEL)
			for j in [-1,1]:
				f.box(Vector3(1.443*s,2.295,z+j*.906),Vector3(.071,2.4,.063),DARK)
			for j in 11:
				glow.box(Vector3(1.44*s,2.149,z-.75+j*.15),Vector3(.058,.024,.094),MINT)
			glow.box(Vector3(1.438*s,3.35,z),Vector3(.064,.037,1.82),MINT)
	f.flush(shield,1)
	glow.flush(shield,2,false)
	shield.hide()

func wall(z1: float,z2: float,s: int,id: int,front: bool):
	var hue := Color(Line.HULL[id])
	var x := 1.6*s
	var z := (z1+z2)*.5
	var length := z2-z1
	for row in [[1.502,.826,hue],[1.317,.252,Color(Line.PAINT[id])],[3.541,.421,hue],[1.94,.075,ALU],[3.313,.085,D]]:
		f.box(Vector3(x,row[0],z),Vector3(.146 if row[2]==hue else .163,row[1],length),row[2])
	var count := maxi(1,roundi(length/1.76))
	for k in count+1:
		f.box(Vector3(x,2.66,z1+k*length/count),Vector3(.143,1.439,.133),D)
	if not front:
		f.box(Vector3(x,2.655,z),Vector3(.041,1.385,length),WINDOW)
		f.box(Vector3(x,3.15,z),Vector3(.051,.035,length),SUN)

func select(id: int):
	if is_instance_valid(train):
		train.hide()
		train.queue_free()
	kind = id
	old_visitor = -1
	train = node(self)
	active.clear()
	moving_doors.clear()
	screens.clear()
	visitors.clear()
	dials.clear()
	extra.clear()
	var total: int = Line.LENGTH[kind]
	for i in total:
		var p := node(train)
		active.append(p)
		chassis(id)
		for s in [-1,1]:
			var front := i==0
			wall(-10.04,-6.27,s,id,front)
			wall(-4.52,4.52,s,id,front)
			wall(6.27,10.04,s,id,front)
			f.flush(p,1)
			for z in [-5.395,5.395]: door(p,z,s,id)
			for j in 2:
				f.box(Vector3(s*1.693,1.702,7.36+j*.842),Vector3(.015,.046,.68),DARK)
		if i<total-1:
			f.box(Vector3(0,2.43,10.25),Vector3(2.89,2.965,1.12),D)
		else:
			cap(p,id,false)
		f.flush(p,1)
		glow.flush(p,2,false)
		partition(p)
		if i==0:
			interior = OmniLight3D.new()
			p.add_child(interior)
			interior.position = Vector3(0,3.33,-7.95)
			interior.light_color = Color("ffe6bb")
			interior.light_energy = .95
			interior.omni_range = 5.3
			interior.hide()
			forward_shell = cap(p,id,true)
			front_mask = node(p)
			for side in [-1,1]:
				for win in [[-8.16,3.72],[0.,9.1],[8.16,3.72]]:
					f.box(Vector3(side*1.596,2.66,win[0]),Vector3(.042,1.34,win[1]),WINDOW)
					f.box(Vector3(side*1.599,3.18,win[0]),Vector3(.045,.037,win[1]),SUN)
			f.flush(front_mask,1)
			lounge(p)
			cab(p)
			cover(p)

func lounge(p: Node3D):
	inside = node(p)
	for s in [-1,1]:
		for z in [-5.39,5.39]:
			for offset in [-1.04,1.04]:
				f.tube(Vector3(s*1.341,1.162,z+offset),Vector3(s*1.341,3.65,z+offset),.033,SUN,8)
		for j in 6:
			var spot := Vector3(.998*s,1.11,-3.4+j*1.315)
			f.box(spot+Vector3.UP*.23,Vector3(.82,.46,.54),DARK)
			f.box(spot+Vector3.UP*.499,Vector3(.973,.152,.616),TURQ)
			f.box(spot+Vector3(0,.827,.266),Vector3(.941,.713,.169),TURQ,Basis(Vector3.RIGHT,.095))
			f.box(spot+Vector3(0,1.133,.21),Vector3(.846,.185,.142),ALU)
			if (s==1 and j==2) or (s==-1 and j==4): continue
			var human := Person.new()
			inside.add_child(human)
			human.make(j+(0 if s==1 else 6))
			human.seated = true
			human.position = spot+Vector3(0,-.353,-.082)
			human.rotation.y = PI
			visitors.append(human)
		glow.box(Vector3(.755*s,3.705,.85),Vector3(.117,.056,17.35),WHITE)
		f.box(Vector3(1.432*s,3.365,0),Vector3(.222,.15,19.),STEEL)
	f.box(Vector3(0,2.375,9.98),Vector3(3.2,2.78,.184),DARK)
	f.box(Vector3(0,2.32,9.831),Vector3(1.25,2.35,.142),STEEL)
	f.flush(inside)
	glow.flush(inside,2,false)
	guest = Person.new()
	inside.add_child(guest)
	guest.make(7)
	officer = Person.new()
	inside.add_child(officer)
	officer.make(4,2)
	guest.rotation.y = PI
	officer.rotation.y = PI
	officer.position = Vector3(.691,1.12,-4.59)

const TURQ = Color("28647a")
func cab(p: Node3D):
	for s in [-1,1]:
		f.box(Vector3(1.153*s,2.42,-6.584),Vector3(1.018,2.68,.112),DARK)
		f.box(Vector3(1.452*s,2.81,-10.),Vector3(.124,2.15,.182),D)
		f.box(Vector3(1.404*s,2.18,-9.61),Vector3(.32,.259,1.15),DARK)
	f.box(Vector3(0,3.536,-6.584),Vector3(1.4,.43,.117),DARK)
	f.flush(p)
	cab_door = node(p,Vector3(0,2.211,-6.59))
	for s in [-1,1]:
		f.box(Vector3(.522*s,0,0),Vector3(.257,2.21,.08),STEEL)
	f.box(Vector3(0,-.648,0),Vector3(.869,.932,.081),STEEL)
	f.box(Vector3(0,.948,0),Vector3(.862,.311,.082),STEEL)
	f.box(Vector3(-.509,-.036,-.104),Vector3(.166,.056,.105),SUN)
	f.flush(cab_door)
	label(p,"САЛОН     /     01",Vector3(0,3.515,-6.671),.123,WHITE,PI)
	label(p,"КАБИНА",Vector3(0,3.515,-6.48),.138,MINT)
	f.box(Vector3(0,3.628,-9.916),Vector3(3.19,.29,.298),D)
	f.box(Vector3(0,1.61,-9.72),Vector3(3.22,1.01,.779),DARK)
	f.box(Vector3(0,2.078,-9.537),Vector3(3.1,.112,1.266),Color("344555"),Basis(Vector3.RIGHT,.145))
	f.box(Vector3(0,2.112,-9.95),Vector3(3.32,.236,.13),D)
	f.box(Vector3(0,2.032,-8.975),Vector3(3.04,.22,.115),D)
	for s in [-1,1]:
		f.beam(Vector3(1.456*s,3.62,-10.034),Vector3(1.546*s,2.06,-10.07),.13,.14,DARK)
		f.box(Vector3(s*1.299,2.21,-9.435),Vector3(.338,.176,.498),D)
		for j in 5:
			f.box(Vector3(s*1.31,2.306,-9.302-j*.065),Vector3(.263,.012,.022),STEEL)
	for k in 3:
		var point := Vector3((k-1)*.746,2.273,-9.624)
		var basis := Basis(Vector3.RIGHT,-.21)
		f.box(point,Vector3(.723,.407,.138),D,basis)
		f.box(point+Vector3(0,0,.065),Vector3(.646,.33,.041),Color("071823"),basis)
		glow.box(point+Vector3(0,.13,.064),Vector3(.622,.008,.027),[MINT,BLUE,SUN][k],basis)
		var l := label(p,"",point+Vector3(0,.005,.111),.065,[MINT,WHITE,SUN][k])
		l.rotation.x = -.21
		dials.append(l)
	for k in 17:
		var pos := Vector3(-1.106+k*.127,2.119,-9.222)
		f.box(pos,Vector3(.105,.075,.117),D)
		glow.box(pos+Vector3.UP*.044,Vector3(.078,.021,.081),[MINT,ALU,BLUE,RED,SUN,STEEL][(k*5)%6])
	f.box(Vector3(0,2.132,-9.062),Vector3(.867,.053,.172),D)
	for k in 18:
		f.box(Vector3(-.378+.044*k,2.17,-9.065),Vector3(.033,.035,.103),STEEL)
	lever = node(p,Vector3(.739,2.094,-9.046))
	f.flush(p)
	glow.flush(p,2,false)
	f.tube(Vector3.ZERO,Vector3.UP*.35,.023,ALU)
	f.tube(Vector3(-.146,.35,0),Vector3(.146,.35,0),.054,D)
	f.tube(Vector3(.146,.35,0),Vector3(.154,.35,0),.046,RED)
	f.flush(lever)
	label(p,Line.ROSTER[kind].to_upper(),Vector3(-1.06,3.55,-9.748),.068,MINT)

func cover(p: Node3D):
	roof = node(p,Vector3.UP*4.029)
	f.box(Vector3(0,.081,-3.69),Vector3(3.14,.201,11.44),DARK)
	for s in [-1,1]:
		f.box(Vector3(1.46*s,.391,-3.69),Vector3(.108,.471,11.29),D)
		glow.box(Vector3(1.413*s,.589,-3.69),Vector3(.051,.042,11.28),MINT)
		for j in 17:
			f.box(Vector3(s*1.038,.191,-8.93+.655*j),Vector3(.654,.011,.036),ALU)
	for j in 5:
		var z := -9.165+j*2.721
		for s in [-1,1]:
			var a := Vector3(1.469*s,.52,z)
			var b := Vector3(1.288*s,1.951,z)
			var c := Vector3(.932*s,2.221,z)
			f.beam(a,b,.055,.061,ALU)
			f.beam(b,c,.051,.056,ALU)
			if j in [0,4]: glow.box(Vector3(1.424*s,.765,z),Vector3(.041,.61,.077),MINT)
		f.box(Vector3(0,2.218,z),Vector3(1.9,.052,.082),D)
	f.box(Vector3(0,.402,-9.173),Vector3(2.94,.436,.132),D)
	glow.box(Vector3(0,.627,-9.173),Vector3(2.92,.025,.096),MINT)
	f.flush(roof,1)
	glow.flush(roof,2,false)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.albedo_color = Color(.39,.89,.97,.094)
	glass.roughness = .14
	f.box(Vector3(0,1.38,-3.72),Vector3(2.746,1.7,10.96),MILK)
	f.flush(roof,0,false).material_override = glass

const MILK = Color("ffe6cf")
func update_signs(sim):
	# Match the HUD at every rendered frame. Avoid reshaping unchanged labels.
	var departure: String = "М6  /  "+Line.NAMES[sim.index].to_upper()+"\n%d м"%maxi(0,roundi(sim.left()))
	var current: String = "%s км/ч\nЦель %s"%[Line.speed_text(sim.kmh),sim.target_text()]
	var state: String = ("ПАТРУЛЬ\n%d м"%ceili(sim.police_gap)) if sim.patrol else ("ДВЕРИ\n"+("Открыты" if sim.doors>.5 else "Закрыты"))
	if sim.venting: state = "СТЕКЛО\n"+"Поднято"
	if dials[0].text!=departure: dials[0].text = departure
	if dials[1].text!=current:
		dials[1].text = current
		dials[1].pixel_size = (.047 if sim.kmh>=10000. or sim.desired>=10000. else .065)/82.
	if dials[2].text!=state: dials[2].text = state

func place(obj: Node3D,d: float,lane: float,ref: float,reverse:=false):
	var near := Line.position_near(d,ref)
	obj.visible = absf(near-ref)<372.
	if not obj.visible: return
	obj.position = Line.point(near,lane)
	obj.rotation = Vector3(0,Line.yaw(near)+(PI if reverse else 0.),0)

func car_next(d: float,lane: float,offset: float) -> float:
	var mid := d+offset*.5
	var slope := Line.slope(mid)
	var scale := sqrt(1.+slope*slope)*(1.-lane*Line.curvature(mid))
	return d+offset/scale

func step(dt: float,sim,mode: int):
	var d: float = sim.distance
	var here := d
	for j in active.size():
		var car: Node3D = active[j]
		place(car,here,0.,d)
		here = car_next(here,0.,-CAR)
		var wreck := smoothstep(.0,1.85,sim.off-j*.195)
		car.position += car.basis.x*(wreck*(-3.9+j*.44))
		car.position.y += .76*sin(wreck*PI)
		car.rotation.z = sim.lean*.42+sin(sim.clock*12.+j)*sim.shake*.14+1.06*wreck
		car.rotation.y += wreck*.23
	for j in other.size():
		var dir := -1. if j<3 else 1.
		# Vary the speed within a bounded timetable to preserve separation.
		var speed := 33. if j<3 else 37.
		var turn := float(j)*1.58
		var variation := 87.*(sin(sim.clock*.16+turn)-sin(turn))
		var along: float = Line.MARK[sim.start]+[165.,765.,1758.,-146.,422.,-976.][j]+dir*(speed*sim.clock+variation)
		var lane := -6.1 if j<3 else -18.3
		for k in 3:
			place(other[j][k],along,lane,d,dir<0.)
			along = car_next(along,lane,-CAR*dir)
	here = d-sim.police_gap
	for j in patrol.size():
		if sim.patrol:
			place(patrol[j],here,-12.2,d)
			here = car_next(here,-12.2,-CAR)
		else: patrol[j].hide()
	for j in 2: beacon[j].visible = int(sim.clock*6.)%2==j
	interior.visible = sim.cabin_light and mode in [0,3,4,7]
	var task = sim.challenge
	var along_opp: float = d+task.rival-task.travelled
	for coach in rival:
		if task.mode==1:
			place(coach,along_opp,-12.2,d)
			along_opp = car_next(along_opp,-12.2,-CAR)
		else: coach.hide()
	if task.mode==1 and task.travelled>task.TRACK-315.:
		place(finish,d+task.TRACK-task.travelled,-6.1,d)
	else: finish.hide()
	if task.mode==3 and task.gate<315.:
		place(gate,d+task.gate,0.,d)
		gate_glow[1].visible = task.green() or task.scored
		gate_glow[0].visible = not gate_glow[1].visible
	else: gate.hide()
	for panel_node in screens: panel_node.visible = sim.venting
	for door_data in moving_doors:
		var leaf: float = sim.right_open if door_data[3]>0 else sim.left_open
		door_data[0].position.z = door_data[1]+door_data[2]*(.445+smoothstep(0.,1.,leaf)*.861)
	forward_shell.visible = mode not in [0,3]
	front_mask.visible = mode not in [0,3,4,7]
	inside.visible = mode in [3,4,7] or (sim.doors>.01 and mode in [0,1,2,8])
	lever.rotation.x = lerpf(lever.rotation.x,clampf(-sim.accel*.231,-.64,.74),minf(1.,dt*6.))
	update_signs(sim)
	update_people(sim,dt,d)

func update_people(sim,dt: float,d: float):
	var base := Line.nearest(d)
	for i in platform.size():
		var p = platform[i]
		p.visible = absf(base-d)<131.
		if not p.visible: continue
		var cycle := fposmod(sim.clock*(.84+i*.07)+i*6.6,46.)
		var rank := posmod(i*7+Line.segment(base)*4,11)
		p.position = Vector3(4.09+(i%3)*.74,1.106,-base+rank*7.-34.+(absf(cycle-23.)-9.)*.58)
		p.rotation.y = PI if cycle<23. else 0.
		p.pose(dt,1.01)
	for i in waiting.size():
		var p = waiting[i]
		p.visible = not sim.venting and sim.can_open() and sim.right_open>.55 and sim.opening and sim.dwell<2.85+i*.16
		if not p.visible: continue
		var ftime := clampf((sim.dwell-i*.33)/1.92,0.,1.)
		var into := smoothstep(0.,1.,ftime)
		if i==1: into = 1.-into
		p.position = Vector3(3.7-into*2.86,1.13,-d+[-5.37,5.37,15.08][i])
		p.rotation.y = PI/2 if i==1 else -PI/2
		p.pose(dt,1.26)
	if not inside.visible: return
	for j in visitors.size():
		var person = visitors[j]
		person.fright = sim.crowd_panic
		person.pose(dt,0.)
		var upset: float = sim.crowd_panic*(.63+.05*(j%6))
		person.torso.rotation.x = (1.14 if j%3==0 else .58)*upset+.04*sin(sim.clock*1.8+j)
		person.head.rotation.x += .47*upset
		person.torso.rotation.z = sim.lean*(2.2+.22*(j%3))+sin(sim.clock*16.+j)*sim.shake
		if sim.talk_time>0 and sim.talker%visitors.size()==j:
			person.chat_left = .25
			person.head.rotation.y = sin(sim.clock*2.)*.43
			person.arms[0].rotation.x = -.8-.28*sin(sim.clock*5.)
	if sim.cabin_guest!=old_visitor:
		old_visitor = sim.cabin_guest
		guest.queue_free()
		guest = Person.new()
		inside.add_child(guest)
		guest.make(old_visitor)
	guest.visible = sim.walk>.01
	if guest.visible:
		guest.position = Vector3(0.,1.126,lerpf(2.,-5.936,sim.walk))
		guest.rotation.y = PI if sim.knocking else 0.
		guest.pose(dt,1.96 if sim.walk<1. else 0.)
		if sim.walk>=1.:
			guest.chat_left = .17
			guest.arms[1].rotation.x = -1.41-.34*sin(sim.clock*14.)
			guest.elbows[1].rotation.x = -1.23+.72*sin(sim.clock*14.)
	officer.visible = sim.guard>0.
	if officer.visible:
		officer.pose(dt,0.)
		officer.wave = .6
