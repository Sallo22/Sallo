extends Node3D
# Each finger rotates about three successive pivots. Model space is metres,
# with the back of the hand facing the player and fingertips pointing up.
const Form = preload("res://surface.gd")
const SKIN := "da9b78"
const WARM := "c58769"
const CREASE := "a5634e"
const NAIL := "efb49c"
const SLEEVE := "262b36"
var joints := []
var laterality := 1
var curl := 0.0
var wrist: Node3D
var thumb: Node3D
var thumb_end: Node3D

static func mesh_node(parent: Node3D,geometry: Form,point := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = geometry.finish()
	m.position = point
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

static func link(parent: Node3D,length: float,r: float,last: bool,base := false) -> Node3D:
	var f := Form.new()
	var mid := r*0.91
	var rings := [[-0.64*r,r*0.49,r*0.56],[-r*0.26,r*0.94,r*0.94],[0,r*1.014,r*0.986],[length*0.22,mid,mid],[length*0.56,mid*0.94,mid*0.98]]
	if last:
		rings.append_array([[length*0.76,r*0.81,r*0.89,-0.0007],[length*0.89,r*0.667,r*0.694,-0.001],[length*0.97,r*0.414,r*0.417,-0.001],[length,0.0001,0.0001,-0.001]])
	else:
		rings.append_array([[length*0.82,r*0.915,mid],[length,r*0.89,r*0.91],[length+0.52*r,0.59*r,0.59*r],[length+0.75*r,0.0002,0.0002]])
	f.shape(Vector3.ZERO,rings,SKIN if base or last else "d89776",Vector3.ZERO,16,0.89)
	if last:
		f.oval(Vector3(0,length*0.613,r*0.815),Vector3(r*0.566,length*0.252,r*0.090),NAIL,Vector3(-0.177,0,0),16)
		f.oval(Vector3(0,length*0.817,r*0.714),Vector3(r*0.401,length*0.041,r*0.06),"efd0b2",Vector3(-0.18,0,0),12)
	if not base:
		for j in 2:
			f.oval(Vector3(0,0.0012+j*0.00146,r*(0.952-j*0.04)),Vector3((0.58-j*0.17)*r,0.00037,0.00042),WARM,Vector3(0,0,0.095-j*0.125))
	return mesh_node(parent,f)

func build(side: int):
	laterality = side
	var sleeve := Form.new()
	sleeve.shape(Vector3.ZERO,[[-0.59,0.086,0.080],[-0.31,0.071,0.069],[-0.231,0.074,0.067],[-0.19,0.065,0.063],[-0.163,0.064,0.064],[-0.147,0.063,0.058],[-0.128,0.056,0.054],[-0.113,0.065,0.058],[-0.096,0.061,0.056],[-0.085,0.053,0.051],[-0.071,0.058,0.058],[-0.049,0.051,0.048],[-0.039,0.041,0.039]],SLEEVE,Vector3.ZERO,24)
	sleeve.shape(Vector3.ZERO,[[-0.061,0.047,0.045],[-0.049,0.048,0.047],[-0.018,0.042,0.039],[-0.015,0.031,0.031]],"161e26",Vector3.ZERO,28)
	for i in 6:
		var y := -0.044+i*0.0044
		var r := 0.0475-i*0.00093
		sleeve.shape(Vector3.ZERO,[[y,r,r-0.001],[y+0.00092,r+0.00035,r-0.001]],"424959",Vector3.ZERO,24)
	sleeve.shape(Vector3.ZERO,[[-0.041,0.032,0.029],[-0.012,0.031,0.024],[0.012,0.032,0.022],[0.024,0.029,0.018]],WARM,Vector3.ZERO,24)
	mesh_node(self,sleeve)
	var f := Form.new()
	f.shape(Vector3.ZERO,[[-0.005,0.031,0.022],[0.007,0.031,0.023],[0.022,0.036,0.023],[0.039,0.042,0.022],[0.062,0.044,0.019],[0.074,0.043,0.017],[0.081,0.041,0.016],[0.089,0.031,0.013],[0.094,0.017,0.009],[0.095,0.001,0.001]],SKIN,Vector3(0,0,0.049*side),28,0.79)
	f.oval(Vector3(-0.029*side,0.037,-0.009),Vector3(0.0225,0.039,0.019),SKIN,Vector3(-0.22,-0.12*side,0.37*side),16)
	f.oval(Vector3(side*0.023,0.034,-0.011),Vector3(0.015,0.033,0.017),"d79771",Vector3(0.075,0,-0.12*side),14)
	for i in 4:
		var x := (-0.0345+0.02155*i)*side
		f.oval(Vector3(x*0.63,0.053,0.0158),Vector3(0.0039,0.029,0.0038),"d69976",Vector3(-0.086,0,-x*10.0))
		f.oval(Vector3(x,0.079-0.003*i,0.008),Vector3(0.0105,0.012,0.0087),"dfa07e",Vector3.ZERO,14)
	# Fabric seams, knuckle padding and a contrasting wrist tab.
	f.shape(Vector3.ZERO,[[-0.028,0.037,0.036],[-0.012,0.041,0.035],[0.002,0.041,0.031],[0.028,0.046,0.028],[0.052,0.048,0.026],[0.069,0.047,0.024],[0.078,0.046,0.022],[0.082,0.044,0.019]],"252d38",Vector3.ZERO,28,0.70)
	f.oval(Vector3(-0.033*side,0.031,-0.007),Vector3(0.023,0.036,0.024),"222934",Vector3(0,0,0.31*side),18)
	for i in 4:
		var x := (-0.033+0.0215*i)*side
		f.oval(Vector3(x,0.067-0.002*i,0.02),Vector3(0.0097,0.016,0.007),"434c57",Vector3(0.08,0,-0.04*i),16)
		f.oval(Vector3(x,0.063-0.002*i,0.026),Vector3(0.0065,0.0015,0.001),"222a34",Vector3.ZERO,12)
	f.shape(Vector3.ZERO,[[-0.019,0.043,0.037],[-0.012,0.045,0.037],[0.002,0.044,0.034],[0.006,0.042,0.034]],"0d161c",Vector3.ZERO,24)
	f.shape(Vector3.ZERO,[[-0.009,0.045,0.0375],[-0.005,0.045,0.0375]],"d98246",Vector3.ZERO,24)
	for i in 6:
		f.oval(Vector3((0.028-i*0.009)*side,0.023+i*0.003,0.028),Vector3(0.0032,0.0007,0.001),"969185",Vector3(0.,0.,-side*0.29))
	wrist = mesh_node(self,f)
	for i in 4:
		var m: float = [1.0,1.053,1.0,0.83][i]
		var r: float = [0.0109,0.011,0.01035,0.00912][i]
		var a := link(wrist,m*0.036,r,false,true)
		var b := link(a,m*0.024,r*0.885,false)
		var c := link(b,m*0.023,r*0.793,true)
		a.position = Vector3((-0.034+0.0214*i)*side,[0.081,0.0845,0.080,0.072][i],0)
		b.position.y = m*0.036
		c.position.y = m*0.024
		joints.append([a,b,c])
	thumb = link(wrist,0.034,0.0146,false,true)
	thumb.position = Vector3(-0.04*side,0.04,-0.009)
	thumb_end = link(thumb,0.03,0.0129,true)
	thumb_end.position.y = 0.034
	pose(0.1,0)

func pose(amount: float,time: float):
	curl = clampf(amount,0,1)
	var s := float(laterality)
	for i in 4:
		var f := clampf(curl+0.017*sin(time*3.1+i)+i*0.027*(1.0-curl),0.0,1.0)
		var finger: Array = joints[i]
		var spread: float = [0.14,0.028,-0.066,-0.216][i]
		finger[0].rotation = Vector3(-0.074-f*1.33,0,spread*s*(1.-f))
		finger[1].rotation.x = -0.118-f*1.48
		finger[2].rotation.x = -0.069-f*0.84
	thumb.rotation = Vector3(-0.37-0.67*curl,-0.38*s,s*(0.69-curl*1.77))
	thumb_end.rotation = Vector3(-0.11-0.73*curl,0,s*(-0.15-0.55*curl))
	wrist.rotation.x = -0.095+0.093*curl
