extends RefCounted

static func facade(w,x: float,z: float,floors: int,index: int):
	var h := floors*3.1
	var skin := BoxMesh.new()
	skin.size = Vector3(15,h,22.0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://facade.gdshader")
	mat.set_shader_parameter("tint",Color(["ab9083","7d8791","cdbdb1","887e78","b5b3ab","a37258"][index%6]))
	mat.set_shader_parameter("offset_id",float(index))
	mat.set_shader_parameter("grain",w.ground)
	skin.material = mat
	var node := MeshInstance3D.new()
	node.mesh = skin
	node.position = Vector3(x,h*0.5-1.6,z)
	node.visibility_range_end = 330.0
	w.add_child(node)
	var s := signf(x)
	w.piece(Vector3(x,h-1.4,z),Vector3(15.15,0.42,22.24),"3a454e")
	w.piece(Vector3(x,h-0.48,z),Vector3(5,1.82,7),"616469")
	w.piece(Vector3(x,h+1.67,z),Vector3(0.126,4.91,0.121),"273743")
	w.piece(Vector3(x,h+4.14,z),Vector3(0.18,0.22,0.18),"f56548")
	for j in [-1,1]:
		var place := Vector3(x-s*7.58,h*0.5-1.6,z+6.6*j)
		w.piece(place,Vector3(0.34,h,0.51),"45505c")
		if index%3==0:
			w.piece(place-Vector3(s*0.18,0,0),Vector3(0.074,h,0.08),"ffb550")

static func car(w,s: int,z: float,index: int):
	var p := Vector3(16.34*s,-1.69,z)
	var color: String = ["81342e","22364a","cbc5b7","42474e","c09049","263948"][index%6]
	w.piece(p+Vector3.UP*0.614,Vector3(1.86,0.743,4.49),color)
	w.piece(p+Vector3.UP*1.013,Vector3(1.774,0.97,3.54),"192838",1)
	w.piece(p+Vector3.UP*1.45,Vector3(1.543,0.131,2.326),color,1)
	for side in [-1,1]:
		w.piece(p+Vector3(0.636*side,0.646,s*2.249),Vector3(0.48,0.148,0.066),w.LIGHT)
		w.piece(p+Vector3(0.674*side,0.668,-s*2.249),Vector3(0.39,0.165,0.068),"f56548")
		for axle in [-1,1]:
			w.piece(p+Vector3(side*0.86,0.339,1.368*axle),Vector3(0.68,0.25,0.68),"171e26",2,Vector3(0,0,PI/2))

static func block(w,k: int,z: float,s: int):
	if s>0 and k in [0,5,10]: return
	w.piece(Vector3(18.14*s,-1.728,z),Vector3(7.5,0.13,144),"393f47")
	w.piece(Vector3(13.45*s,-1.68,z),Vector3(1.91,0.23,144),"868485")
	w.piece(Vector3(22.88*s,-1.66,z),Vector3(2.23,0.29,144),"9d9591")
	for i in 28:
		w.piece(Vector3(18.15*s,-1.651,z-71.5+i*5.14),Vector3(0.113,0.016,2.5),"cfcdc7")
	for j in 6:
		var p := Vector3(s*13.9,-1.6,z-59+24*j)
		w.piece(p+Vector3.UP*3.22,Vector3(0.136,6.45,0.13),"324150",2)
		w.piece(p+Vector3(s*0.81,6.43,0),Vector3(1.71,0.084,0.087),"36444f")
		w.piece(p+Vector3(s*1.4,6.351,0),Vector3(0.736,0.066,0.233),w.LIGHT)
		if (j+k)%3!=0: car(w,s,p.z+0.65+3.1*sin(k*3.0+j),posmod(k*7+j,6))
	if k in [1,2,4,6,7,8,11,-1]:
		for i in 4:
			var id := posmod(k*11+i*7+s,37)
			var floors := 5+posmod(id*19,12)
			var px := s*(34.2+float(id%4)*2.4)
			var pz := z-55.6+i*35.5
			if absf(pz+170)<22 or absf(pz+918)<20: continue
			facade(w,px,pz,floors,id)
			if id%2==0: facade(w,s*81,pz+8.0,12+id%14,id+3)
	# Trackside service corridor, broken up by short sections of planting.
	for j in 8:
		var p := Vector3(s*9.38,-1.59,z-63+18*j)
		w.piece(p+Vector3.UP*0.33,Vector3(0.21,0.82,17.92),"646469")
		for i in 3:
			w.piece(p+Vector3(0,0.98+0.33*i,0),Vector3(0.061,0.044,17.87),"334250")
		for i in 5: w.piece(p+Vector3(0,1.12,-8.77+i*3.6),Vector3(0.083,1.64,0.09),"313942")
		for i in 4:
			w.piece(p+Vector3(s*1.43,0.58,-7.2+i*4.44),Vector3(2.23,1.87+0.7*cos(i*j),4.6),"405b36" if i%2 else "688345",1)
