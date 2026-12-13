extends RefCounted
const Form = preload("res://surface.gd")
const NAMES = ["Пригород","Стрела","Полюс М"]
const SECONDS = [62.0,41.0,49.0]
const HULL = ["d9dbd8","dbe6f2","2d4254"]
const PAINT = ["c52f30","144fa3","12bba5"]
const SEATS = ["364b65","2d6788","296760"]

static func attach(parent: Node3D,shape: Form,location: Vector3,angles: Vector3):
	var skin := MeshInstance3D.new()
	skin.mesh = shape.finish()
	parent.add_child(skin)
	skin.position = location
	skin.rotation = angles

static func cab(w,kind: int):
	var length: float = [1.16,3.8,2.4][kind]
	var curve: float = [0.39,0.68,0.52][kind]
	var nose := Form.new()
	var tint: String = PAINT[kind]
	# Lathed longitudinal sections allow the aerodynamic cab to taper smoothly.
	nose.shape(Vector3.ZERO,[[-0.22,1.66,1.77],[0,1.66,1.77],[length*0.26,1.62,1.71,0.045],[length*0.62,1.51,1.44,0.24],[length*0.92,1.32,1.0,0.47],[length,1.05,0.72,0.56],[length*1.022,0.02,0.02,0.55]],tint,Vector3.ZERO,32,curve)
	nose.shape(Vector3.ZERO,[[0.03,1.59,0.6,-0.864],[0.2*length,1.6,0.718,-0.866],[0.51*length,1.56,0.595,-0.77],[0.78*length,1.38,0.42,-0.57],[0.866*length,1.21,0.17,-0.4],[0.87*length,0.04,0.02,-0.4]],"122636",Vector3.ZERO,34,0.54)
	nose.shape(Vector3.ZERO,[[0.01,1.54,0.46,1.34],[length*0.6,1.47,0.346,1.31],[length*0.99,1.08,0.25,1.16],[length*1.02,0.25,0.1,1.15]],"24313c",Vector3.ZERO,24,0.45)
	for s in [-1,1]:
		var place := Vector3(0,1.37,s*33.4)
		attach(w.train,nose,place,Vector3(PI/2,0 if s==1 else PI,0))
		for edge in [-1,1]:
			var lamp := place+Vector3(edge*0.986,-0.432,s*length*0.981)
			w.piece(lamp,Vector3(0.644,0.337,0.24),"202630",1)
			if kind==0:
				for side in [-1,1]: w.piece(lamp+Vector3(side*0.115,0,s*0.115),Vector3(0.144,0.148,0.077),w.LIGHT,1)
			else:
				w.piece(lamp+Vector3(0,0,s*0.12),Vector3(0.476,0.073,0.082),w.LIGHT,1,Vector3(0,0,edge*0.23))
		w.piece(place+Vector3(0,-1.15,s*length),Vector3(1.05,0.25,0.38),"182632")
		w.label(w.train,NAMES[kind].to_upper(),place+Vector3(0,-0.46,s*length*1.05),PI if s<0 else 0.0,0.136)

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
