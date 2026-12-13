extends RefCounted
const Form = preload("res://surface.gd")
const NAMES = ["Пригород","Стрела","Полюс М","Янтарь","Линия 7","Нева"]
const CATEGORY = ["электричка","экспресс","крыша","ретро","скоростной","городской"]
const SECONDS = [62.0,36.0,49.0,73.0,39.0,57.0]
const HULL = ["d9dbd8","dbe6f2","2d4254","285045","f2e9df","345284"]
const PAINT = ["c52f30","144fa3","12bba5","e1b45c","c22137","c9d6d3"]
const SEATS = ["364b65","2d6788","296760","8e593d","833445","345389"]

static func attach(parent: Node3D,shape: Form,location: Vector3,angles: Vector3):
	var skin := MeshInstance3D.new()
	skin.mesh = shape.finish()
	parent.add_child(skin)
	if location.z<0: skin.add_to_group("forward_shell")
	skin.position = location
	skin.rotation = angles

static func cab(w,kind: int):
	var length: float = [1.16,6.35,2.4,0.78,4.79,1.52][kind]
	var curve: float = [0.39,0.68,0.52,0.32,0.73,0.47][kind]
	var nose := Form.new()
	var tint: String = HULL[kind] if kind in [1,3,4,5] else PAINT[kind]
	# Lathed longitudinal sections allow the aerodynamic cab to taper smoothly.
	nose.shape(Vector3.ZERO,[[-0.22,1.66,1.77],[0,1.66,1.77],[length*0.26,1.62,1.71,0.045],[length*0.62,1.44,1.24,0.34],[length*0.92,1.18,0.78,0.66],[length,0.86,0.58,0.68],[length*1.022,0.02,0.02,0.55]],tint,Vector3.ZERO,32,curve)
	nose.shape(Vector3.ZERO,[[0.03,1.59,0.6,-0.864],[0.2*length,1.6,0.718,-0.866],[0.51*length,1.56,0.595,-0.77],[0.78*length,1.38,0.42,-0.57],[0.866*length,1.21,0.17,-0.4],[0.87*length,0.04,0.02,-0.4]],"122636",Vector3.ZERO,34,0.54)
	nose.shape(Vector3.ZERO,[[0.01,1.54,0.46,1.34],[length*0.6,1.47,0.346,1.31],[length*0.99,1.08,0.25,1.16],[length*1.02,0.25,0.1,1.15]],"24313c",Vector3.ZERO,24,0.45)
	for s in [-1,1]:
		var place := Vector3(0,1.37,s*33.4)
		var parent: Node3D = w.node(w.train,Vector3.ZERO)
		if s<0: parent.add_to_group("forward_shell")
		if kind==3:
			w.piece(place+Vector3(0,1.52,s*0.16),Vector3(0.61,0.54,0.52),"12262d",1)
			w.piece(place+Vector3(0,1.52,s*0.352),Vector3(0.34,0.34,0.21),w.LIGHT,1)
			for j in 5: w.piece(place+Vector3(0,-0.71-j*0.093,s*length),Vector3(1.48-j*0.05,0.039,0.163),"142d32")
		if kind==5:
			w.piece(place+Vector3(0,0.57,s*length*0.86),Vector3(0.088,1.08,0.18),PAINT[kind])
		if kind in [1,4]:
			for side in [-1,1]:
				for i in 15:
					var f := i/15.0
					var side_x: float = side*(1.668-0.52*f*f)
					w.piece(place+Vector3(side_x,-0.57-0.13*f,s*f*length),Vector3(0.087,0.18,0.49),PAINT[kind],0,Vector3(0,-s*side*0.17*f,0))
		attach(w.train,nose,place,Vector3(PI/2,0 if s==1 else PI,0))
		for edge in [-1,1]:
			var lamp := place+Vector3(edge*(0.77 if kind in [1,4] else 0.986),-0.432,s*length*0.981)
			w.piece(lamp,Vector3(0.644,0.337,0.24),"202630",1)
			if kind in [0,3]:
				for side in [-1,1]: w.piece(lamp+Vector3(side*0.115,0,s*0.115),Vector3(0.144,0.148,0.077),w.LIGHT,1)
			else:
				w.piece(lamp+Vector3(0,0,s*0.12),Vector3(0.476,0.073,0.082),w.LIGHT,1,Vector3(0,0,edge*0.23))
		w.piece(place+Vector3(0,-1.15,s*length),Vector3(1.05,0.25,0.38),"182632")
		w.merge(parent)
		w.label(parent,NAMES[kind].to_upper(),place+Vector3(0,-0.39,s*(length*1.04+0.035)),0.0 if s==1 else PI,0.149)

static func wire_gear(w):
	# A fixed decorative silhouette, with no collision or interaction targets.
	for centre in [-22.4,22.4]:
		for side in [-1,1]:
			var x: float = 0.34*side
			w.piece(Vector3(x,3.62,centre),Vector3(0.085,0.16,3.3),"313c46")
			w.piece(Vector3(x,4.27,centre-0.8),Vector3(0.085,2.14,0.086),"393d41",0,Vector3(-0.88,0,0))
			w.piece(Vector3(x,5.67,centre-0.81),Vector3(0.082,2.2,0.084),"393d41",0,Vector3(0.85,0,0))
		w.piece(Vector3(0,6.414,centre),Vector3(2.15,0.068,0.19),"26313f")

static func magdeck(w):
	for car in [-22.4,0.0,22.4]:
		if car==0:
			for s in [-1,1]:
				w.piece(Vector3(0,3.32,s*5.96),Vector3(3.2,0.28,9.96),"354453")
				w.piece(Vector3(1.24*s,3.32,0),Vector3(0.74,0.28,2.0),"354453")
				var slot: Node3D = w.node(w.train,Vector3(s*0.417,3.15,0))
				w.mobile(slot,Vector3.ZERO,Vector3(0.833,0.56,1.9),"234050")
				w.mobile(slot,Vector3(0,0.29,0),Vector3(0.056,0.028,1.85),"61ffbf")
				w.mobile(slot,Vector3(0,-0.296,0),Vector3(0.07,0.03,1.85),"61ffbf")
				w.hatch.append([slot,s])
		else: w.piece(Vector3(0,3.32,car),Vector3(3.2,0.28,21.92),"354453")
		for side in [-1,1]:
			w.piece(Vector3(side*1.45,3.472,car),Vector3(0.04,0.035,21.93),"61ffbf")
			for k in range(-5,6):
				if car!=0 or k!=0: w.piece(Vector3(side*0.78,3.465,car+k*1.97),Vector3(1.37,0.027,1.92),"506378")
				w.piece(Vector3(side*1.23,3.49,car+k*1.97),Vector3(0.16,0.018,0.48),"61ffbf")
	for j in [-1,1]:
		w.piece(Vector3(0,3.44,j*11.2),Vector3(2.73,0.04,0.55),"61ffbf")

static func passing_train(w):
	var other := Node3D.new()
	w.add_child(other)
	for i in range(-2,3):
		var z := i*20.8
		w.piece(Vector3(0,1.15,z),Vector3(3.24,3.1,20.35),"62756e")
		w.piece(Vector3(0,0.65,z),Vector3(3.29,0.14,20.35),"edc583")
		w.piece(Vector3(0,2.92,z),Vector3(3.26,0.5,20.35),w.STEEL,1)
		for j in range(-5,6):
			w.piece(Vector3(0,1.73,z+j*1.72),Vector3(3.28,1.24,1.39),w.INK)
			w.piece(Vector3(0,1.74,z+j*1.72),Vector3(3.3,1.1,1.26),w.GLASS if j%3 else "ffc988")
		for s in [-1,1]: w.piece(Vector3(0,-0.42,z+7*s),Vector3(2.6,0.74,3.85),w.INK)
	w.merge(other)
	return other

static func cockpit(w):
	for s in [-1,1]:
		w.piece(Vector3(1.37*s,1.55,-32.95),Vector3(0.14,2.77,0.22),"202e3a",0,Vector3(0,0,s*0.13))
		w.piece(Vector3(0.35*s,1.54,-33.16),Vector3(0.034,2.26,0.042),"273742")
		w.piece(Vector3(0.67*s,0.85,-32.6),Vector3(1.38,0.95,0.96),"223343")
		w.piece(Vector3(0.68*s,1.337,-32.53),Vector3(1.33,0.096,0.77),"455766",0,Vector3(0.26,0,0))
		w.piece(Vector3(0.65*s,1.514,-32.68),Vector3(0.83,0.387,0.12),"142332",0,Vector3(0.23,0,0))
		w.piece(Vector3(0.65*s,1.533,-32.61),Vector3(0.78,0.33,0.016),"172938",0,Vector3(0.23,0,0))
		for j in 6:
			w.piece(Vector3(0.28*s+s*j*0.126,1.357,-32.28),Vector3(0.064,0.048,0.063),"61ffbf" if j%2 else "ffb550",2)
		w.piece(Vector3(0.64*s,0.35,-31.12),Vector3(0.27,0.7,0.27),w.INK,2)
		w.piece(Vector3(0.64*s,0.63,-31.12),Vector3(0.65,0.17,0.62),"253642")
		w.piece(Vector3(0.64*s,1.03,-30.83),Vector3(0.65,0.86,0.14),"253642")
	w.driver = w.person(w.train,11,5)
	w.driver.position = Vector3(-0.65,-0.18,-31.17)
	w.driver.rotation.y = PI
	w.driver.seated = true
	w.remote_prop = w.node(w.train,Vector3(-0.178,1.365,-32.21))
	w.mobile(w.remote_prop,Vector3.ZERO,Vector3(0.187,0.068,0.279),"111f28")
	w.mobile(w.remote_prop,Vector3(0,0.041,-0.061),Vector3(0.15,0.02,0.103),"61ffbf")
	w.dial = Label3D.new()
	w.dial.position = Vector3(0.65,1.542,-32.54)
	w.dial.rotation.x = 0.23
	w.dial.font_size = 56
	w.dial.pixel_size = 0.00118
	w.dial.modulate = Color("7ff2dc")
	w.train.add_child(w.dial)
	w.label(w.train,"М3   •   "+NAMES[w.model],Vector3(-0.65,1.542,-32.54),0.0,0.055)

static func bridge(w,mid: float):
	for s in [-1,1]:
		w.piece(Vector3(s*0.94,1.26,mid),Vector3(0.13,2.54,0.66),"334351")
		w.piece(Vector3(s*0.84,1.02,mid),Vector3(0.055,0.056,0.67),w.STEEL)
		for j in 5: w.piece(Vector3(s*0.851,1.39,mid+j*0.129-0.26),Vector3(0.087,2.58,0.086),"192630")
		var pane: Node3D = w.node(w.train,Vector3(0.41*s,1.22,mid))
		w.mobile(pane,Vector3(0,-0.75,0),Vector3(0.82,0.98,0.065),w.STEEL)
		w.mobile(pane,Vector3(0,1.012,0),Vector3(0.82,0.42,0.065),w.STEEL)
		w.mobile(pane,Vector3(s*0.378,0.24,0),Vector3(0.064,1.55,0.065),w.INK)
		w.connectors.append([pane,mid,s])
	w.piece(Vector3(0,-0.052,mid),Vector3(1.92,0.117,0.78),"586678")
	w.piece(Vector3(0,2.61,mid),Vector3(1.9,0.34,0.94),"273546")
	w.piece(Vector3(0,2.43,mid),Vector3(0.67,0.053,0.11),w.LIGHT)
	for end in [-1,1]:
		for s in [-1,1]:
			w.piece(Vector3(s*1.193,1.39,mid+end*0.267),Vector3(0.845,2.81,0.095),w.WHITE)
