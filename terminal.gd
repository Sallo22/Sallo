extends Node3D
const NAVY = "162738"
const METAL = "788994"
const LIGHT = "ffefcc"
const PANEL = "e3dfd6"
const OAK = "995939"
const BLUE = "144462"
const LANE = 4.0
const GATE = 13.5
var crew := []
var public_flow := []
var paddles := []
var w
var line_color: String
var active := false
var entrance := []
var desk_display: Label3D

func box(x: float,y: float,z: float,a: float,b: float,c: float,color: String,kind := 0):
	w.piece(Vector3(x,y,z),Vector3(a,b,c),color,kind)

func print_x(title: String,x: float,y: float,z: float,height: float):
	w.label(self,title,Vector3(x,y,z),PI/2,height)

func build(route,index: int,hue: String):
	w = route
	line_color = hue
	position.z = -index*w.LENGTH
	var nameplate: String = w.NAMES[index].to_upper()
	# Forecourt and concourse share a floor so the player can walk through.
	box(22, -0.8,4,22,1.58,22,"99928b")
	furnishing()
	for y in [0.26,0.78,1.21]: box(32.4,y,4,0.06,0.052,13.4,NAVY)
	for i in 8: box(32.4,0.615,-2.62+1.89*i,0.08,1.23,0.08,METAL)
	for s in [-1,1]:
		var z: float = 4.0+s*9.0
		box(18.5,2.4,z,15.2,4.8,0.24,"315064")
		box(18.5,0.36,z,15.2,0.72,0.32,PANEL)
		for j in 8:
			box(11.25+2*j,2.5,z,0.13,5,0.45,METAL)
		for x in [11.15,25.9]:
			var width := 5.16 if x<12 else 6.6
			var center: float = 4+s*(9-width*0.5)
			box(x,2.44,center,0.20,4.88,width,"304f62")
			box(x,0.43,center,0.32,0.86,width,PANEL)
			for j in 4:
				box(x,2.5,4+s*(9-j*width/3.0),0.35,5,0.135,METAL)
			box(x,4.42,4,0.32,1.22,18.3,PANEL)
		box(27.5,2.01,4+s*5.2,0.36,4.02,0.36,NAVY,2)
		box(30,0.28,4+s*7.1,3.8,0.56,1.1,"898378")
		for j in 5: box(28.55+j*0.7,0.83,4+s*7.1,1.1,1.1,1.13,"476840",1)
		for j in range(7):
			box(11.76+j*2.15,4.67,4+s*4.4,1.6,0.05,0.12,LIGHT)
	box(18.6,5.08,4,16.3,0.24,19.5,NAVY)
	for k in 79: box(11.2+k*0.19,4.9,4,0.107,0.25,18,OAK)
	for s in [-1,1]:
		var rz: float = 4+2.08*s
		box(18.65,4.71,rz,14.95,0.135,0.264,NAVY)
		for j in 7: box(12.23+j*2.15,4.634,rz,2.02,0.045,0.127,LIGHT)
		for j in 7:
			var x := 11.84+2.15*j
			box(x,4.61,4+6.78*s,0.194,0.19,0.194,NAVY,2)
			box(x,4.51,4+6.78*s,0.146,0.035,0.146,LIGHT,2)
		box(18.62,0.145,4+s*8.755,14.68,0.232,0.14,NAVY)
		box(18.62,0.28,4+s*8.723,14.68,0.024,0.13,"ffb550")
		box(11.445,3.94,4+s*5.77,0.16,0.162,5.95,NAVY)
		box(11.518,3.832,4+s*5.77,0.047,0.048,5.95,"ffb550")
		for i in 4:
			box(11.47,1.89,4+s*(3.25+1.45*i),0.093,3.73,0.039,"ffb550")
		box(14.83,2.925,4+s*1.69,0.172,0.031,3.37,LIGHT)
		for x in [16.4,21.7]:
			box(x,4.708,4,0.117,0.097,17.92,NAVY)
			box(x,4.651,4,0.059,0.035,4.06,"ffb550")
		for i in 9:
			box(17.66+i*0.607,0.57,8.715,0.044,1.04,0.072,NAVY)
	box(20.3,1.115,8.665,5.46,0.022,0.042,LIGHT)
	box(20.3,0.108,8.687,5.56,0.048,0.042,"ffb550")
	box(27,4.14,4,3.6,0.17,13.4,NAVY)
	box(28.85,4.07,4,0.14,0.12,13.4,line_color)
	box(26,5.06,4,0.56,1.63,18.54,line_color)
	print_x(nameplate,26.31,5.05,4,0.90)
	print_x("М3",26.31,5.02,11.44,0.88)
	print_x("ВХОД",26.15,3.64,4,0.4)
	box(26.0,3.53,4,0.22,0.67,5.05,NAVY)
	for j in 6: box(27.45,3.98,-1.0+j*2,1.9,0.035,0.11,LIGHT)
	for side in [-1,1]:
		var door: Node3D = w.node(self,Vector3(26.02,0,4+side*2.1))
		entrance.append([door,side])
		for edge in [-1,1]:
			w.mobile(door,Vector3(0,1.59,edge*1.10),Vector3(0.06,3.16,0.065),METAL)
		for y in [0.08,1.12,3.15]:
			w.mobile(door,Vector3(0,y,0),Vector3(0.07,0.083,2.2),line_color if y==1.12 else METAL)
	for j in range(-2,3):
		var z := LANE+j*1.58+0.79
		box(GATE,0.5,z,1.48,1,0.32,METAL)
		box(GATE,1.02,z,1.53,0.09,0.34,NAVY)
		box(GATE+0.48,1.087,z,0.34,0.08,0.27,BLUE)
		box(GATE+0.5,1.135,z,0.19,0.015,0.16,"ffb550")
		box(GATE+0.75,0.79,z,0.06,0.13,0.18,"f56548" if j==0 else "61ffbf")
		box(GATE-0.218,1.145,z,0.989,0.175,0.369,"a9b5b9")
		w.piece(Vector3(GATE-0.498,1.343,z),Vector3(0.095,0.516,0.39),METAL,0,Vector3(0,0,0.38))
		w.piece(Vector3(GATE-0.437,1.39,z),Vector3(0.021,0.339,0.312),NAVY,0,Vector3(0,0,0.38))
		for q in [-1,1]:
			box(GATE+0.63,0.99,z+q*0.176,0.31,0.026,0.023,"f56548" if j==0 else "61ffbf")
		box(GATE+0.835,0.49,z,0.155,1.03,0.378,METAL,2)
		box(GATE+0.92,0.516,z,0.036,0.926,0.253,"111a23")
		box(GATE+0.942,0.761,z,0.015,0.296,0.025,"61ffbf" if j!=0 else "f56548")
		box(GATE+0.942,0.368,z,0.018,0.23,0.212,NAVY)
		print_x("0"+str(j+3),GATE+0.956,0.37,z,0.097)
		box(GATE+0.835,1.05,z,0.171,0.039,0.38,"f56548" if j==0 else "61ffbf",2)
		if j<2:
			var barrier: Node3D = w.node(self,Vector3(GATE,0.68,z-0.16))
			w.mobile(barrier,Vector3(0,0,-0.554),Vector3(0.07,0.48,1.13),"42678a")
			w.mobile(barrier,Vector3(0,0.27,-0.554),Vector3(0.09,0.052,1.13),PANEL)
			paddles.append(barrier)
	for s in [-1,1]:
		box(13.45,0.76,4+s*6.48,0.2,1.51,5.04,METAL)
		box(13.45,1.56,4+s*6.48,0.26,0.08,5.04,NAVY)
	for i in 17:
		for j in [-1,0,1]:
			box(14.68+i*0.58,0.016,LANE+j*0.086,0.551,0.015,0.063,"d59634")
	box(14.8,3.42,4,0.18,0.94,7.0,NAVY)
	box(14.92,3.42,6.89,0.088,0.91,1.15,line_color)
	print_x("М3",15.0,3.42,6.89,0.44)
	print_x("↑    К ПОЕЗДАМ",14.939,3.42,3.52,0.5)
	for side in [-1,1]: box(14.8,4.3,4+side*2.7,0.04,0.99,0.04,NAVY)
	# Ticket counter and passenger information.
	box(20.3,0.58,9.3,5.54,1.16,1.1,line_color)
	box(20.3,1.17,9.3,5.69,0.09,1.4,OAK)
	box(20.3,1.9,12.41,6.2,3.8,0.3,BLUE)
	for i in 3:
		box(17.55+2.75*i,2,9.4,0.12,3.95,0.12,METAL)
		if i<2:
			box(18.92+2.75*i,1.41,9.36,0.62,0.38,0.11,NAVY)
	box(20.3,3.48,9.45,5.69,0.78,1.25,line_color)
	w.label(self,"БИЛЕТЫ      01     •     02",Vector3(20.3,3.49,8.792),PI,0.343)
	box(19.2,2.49,-4.73,6.95,2.48,0.18,NAVY)
	w.label(self,"ОТПРАВЛЕНИЕ                ПУТЬ",Vector3(19.2,3.28,-4.61),0,0.30)
	desk_display = Label3D.new()
	desk_display.position = Vector3(19.2,2.25,-4.6)
	desk_display.font_size = 56
	desk_display.pixel_size = 0.0058
	desk_display.modulate = Color("ffcd76")
	add_child(desk_display)
	for z in [-2,10]:
		for i in 5: box(24.4+0.12*i,0.51,z,0.11,0.09,2.27,OAK)
		for side in [-1,1]: box(24.6,0.26,z+side*0.8,0.54,0.52,0.12,NAVY)
	for x in [15.3,20,25.1]:
		for z in [0.9,7.1]:
			w.lighting(self,Vector3(x,3.65,z))
	w.merge(self)
	for i in 4:
		var npc = w.person(self,4+i,i+1)
		crew.append(npc)
		npc.position = [Vector3(15.63,0,5.68),Vector3(11.7,0,1.5),Vector3(18.1,0,0.9),Vector3(19.6,0,10.06)][i]
		npc.rotation.y = [2.13,1.1,0.64,PI][i]
	for i in 15:
		var npc = w.person(self,12+i+index)
		public_flow.append(npc)
		npc.rotation.y = PI/2 if i%2 else -PI/2

func update_board(destination: String,kind: String,minutes: int):
	desk_display.text = "%02d:%02d    %s      1\n%s     •     посадка" % [18+minutes/60,minutes%60,destination,kind]

func animate(t: float,dt: float,visitor: Vector3,opened: bool):
	if not active: return
	var near_exit := absf(visitor.x-26)<3.15 or sin(t*0.57)>0.26
	for d in entrance:
		d[0].position.z = move_toward(d[0].position.z,4+d[1]*(3.2 if near_exit else 1.14),dt*2.9)
	for i in paddles.size():
		var passage: bool = opened or (i!=2 and sin(t*1.4+i*2.1)>0.15)
		paddles[i].rotation.y = move_toward(paddles[i].rotation.y,1.47 if passage else 0.0,dt*4.75)
	for i in public_flow.size():
		var npc = public_flow[i]
		if npc.fallen>0:
			npc.pose(dt,0)
			continue
		var phase := fposmod(t*(1.13+(i%3)*0.32)+(i/3)*6.12+i%3,31.0)
		var x := 10.77+absf(phase-15.5)
		var lane: float = [2.42,5.58,0.84][i%3]
		# Two streams follow opposite sides of a lane before splitting into the hall.
		var spacing := smoothstep(0.7,1.52,absf(x-GATE))
		lane += (1.0 if phase>15.5 else -1.0)*(0.238+0.12*spacing)
		if i%3==1:
			lane += 1.14*smoothstep(14.03,15.37,x)*(1.0-smoothstep(21.3,25.22,x))
		elif i%3==2:
			lane -= 1.04*smoothstep(14.38,16.3,x)*(1.0-smoothstep(20.3,24.38,x))
		if x>23.44: lane = lerpf(lane,LANE+(lane-LANE)*0.55,smoothstep(23.44,25.78,x))
		if x<12.5 and i%3==2: lane += 0.21*(12.5-x)/1.77
		npc.position = Vector3(x,0,lane)
		if npc.wave<=0 and npc.response<=0 and npc.fallen<=0:
			npc.rotation.y = lerp_angle(npc.rotation.y,PI/2 if phase>15.5 else -PI/2,minf(1,dt*7))
		var hurried: bool = i%5==1
		var jump := maxf(0.0,1.0-pow((x-GATE)/1.4,2.0)) if hurried else 0.0
		if npc.wave>0 or npc.fallen>0 or npc.response>0:
			npc.pose(dt,0)
			continue
		npc.pose(dt,2.4 if npc.fright>0 else (1.9 if hurried else 1.06))
		if jump>0:
			npc.position.y += jump*1.13
			npc.legs[0].rotation.x = -jump*1.4
			npc.legs[1].rotation.x = -jump*0.91
			for leg in npc.knees: leg.rotation.x = jump*1.46
			for arm in npc.arms: arm.rotation.x = -jump*1.35
			npc.shadow.hide()
		if not hurried and absf(x-GATE)<1.17:
			paddles[[1,3,0][i%3]].rotation.y = 1.52
	for npc in crew: npc.pose(dt,0)

const LANES = [0.84,2.42,4.0,5.58]

func nearest(z: float) -> float:
	return LANES[clampi(roundi((z-0.84)/1.58),0,3)]

func in_lane(z: float) -> bool:
	return absf(z-nearest(z))<=0.52

func confine(old: Vector3,proposed: Vector3,gate_open: bool) -> Vector3:
	var p := proposed
	p.x = clampf(p.x,2.07,32.06)
	for door in [11.1,25.9]:
		var radius := 3.56 if door<12 else 2.12
		if absf(p.x-door)<0.385:
			if absf(old.z-LANE)>radius:
				p.x = old.x
			else:
				p.z = clampf(p.z,LANE-radius,LANE+radius)
	if p.x<11.1:
		p.z = clampf(p.z,-35.92,35.92)
	elif p.x>25.9:
		p.z = clampf(p.z,-2.24,10.24)
	else:
		p.z = clampf(p.z,-4.58,12.58)
		if p.x>13.79 and p.x<17.16 and p.z< -1.72: p.z = -1.72
		if p.x>17.15 and p.x<23.5 and p.z>8.12: p.z = 8.12
		if p.x>23.92 and (absf(p.z+2)<1.58 or absf(p.z-10)<1.58): p.x = 23.92
	if absf(p.x-GATE)<1.12:
		if not in_lane(old.z) or not gate_open:
			p.x = GATE+(1.12 if old.x>GATE else -1.12)
		else:
			var lane := nearest(old.z)
			p.z = clampf(p.z,lane-0.515,lane+0.515)
	return p

func furnishing():
	var ground := PlaneMesh.new()
	ground.size = Vector2(21.67,18.3)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://terrazzo.gdshader")
	mat.set_shader_parameter("flecks",w.ground)
	ground.material = mat
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = ground
	floor_node.position = Vector3(22.05,0.008,4)
	add_child(floor_node)
	for s in [-1,1]:
		var place := Vector3(15.75,0.0,4+s*6.86)
		box(place.x,0.32,place.z,0.74,0.62,0.74,PANEL,2)
		box(place.x,0.64,place.z,0.68,0.086,0.68,"4a4134",2)
		for j in 17:
			var a := TAU*j/17
			var r := 0.19+0.07*(j%3)
			var p := place+Vector3(sin(a)*r,0.96+0.013*j,cos(a)*r)
			w.piece(p,Vector3(0.13,0.92+0.035*j,0.13),"386440" if j%2==0 else "61804d",1,Vector3(cos(a)*0.63,0,-sin(a)*0.63))
		for q in [0.4,1.3,2.4,3.8]: box(18.57,q,4+s*8.83,14.2,0.062,0.095,NAVY)
		for j in 9: box(11.25+0.211*j,2.04,4+s*5.5,0.15,3.9,0.19,OAK)
		for j in 11: box(11.34,2,4+s*(3.28+j*0.205),0.16,4.0,0.13,OAK)
		box(11.62,1.7,4+6.84*s,0.23,2.28,1.5,NAVY)
		box(11.75,1.7,4+6.84*s,0.04,2.12,1.36,"146766" if s==1 else "893448")
		print_x("М3",11.79,2.13,4+6.84*s,0.59)
		print_x("ПРИГОРОД",11.79,1.35,4+6.84*s,0.175)
	for j in range(-2,3):
		var z := LANE+j*1.58+0.79
		for x in [GATE-0.77,GATE+0.77]:
			box(x,0.53,z,0.082,1.05,0.35,"334150")
			box(x+0.052,0.84,z,0.024,0.126,0.125,"61ffbf" if j!=0 else "f56548")
			box(x,0.074,z,0.22,0.14,0.38,NAVY)
			if x>GATE: print_x("0"+str(j+3),x+0.056,0.58,z,0.116)
	for k in range(10):
		box(20.3,0.1+k*0.094,8.739,5.48,0.016,0.053,"702639")
	for j in 3:
		box(17.6+j*2.7,1.76,8.97,0.067,1.2,0.09,METAL)
	box(20.3,2.34,8.97,5.48,0.075,0.09,METAL)
	box(20.3,2.86,8.965,5.3,0.062,0.1,LIGHT)
	for j in 5:
		box(22.7+j*0.28,2.21,-4.75,0.18,4.3,0.31,OAK)
	# Platform clock, hands are separate from the face to stay legible in motion.
	box(15.47,2.48,-4.73,2.98,1.0,0.22,"102d59")
	w.label(self,"ПОЛИЦИЯ",Vector3(15.47,2.48,-4.56),0,0.348)
	box(15.47,0.49,-2.36,2.78,1.01,0.56,"193251")
	box(15.47,1.026,-2.36,2.92,0.081,0.67,OAK)
	box(14.84,1.27,-2.43,0.56,0.343,0.07,NAVY)
	var center := Vector3(14.98,3.47,0.023)
	w.piece(center,Vector3(1.0,0.123,1.0),NAVY,2,Vector3(0,0,PI/2))
	w.piece(center+Vector3.RIGHT*0.067,Vector3(0.904,0.07,0.904),LIGHT,2,Vector3(0,0,PI/2))
	for j in 12:
		var angle := TAU*j/12.0
		w.piece(center+Vector3(0.121,0.376*cos(angle),0.376*sin(angle)),Vector3(0.021,0.078,0.021),NAVY,0,Vector3(angle,0,0))
	for angle in [3.38,1.21]:
		var length := 0.273 if angle>2 else 0.361
		w.piece(center+Vector3(0.136,length*0.5*cos(angle),length*0.5*sin(angle)),Vector3(0.018,length,0.034),NAVY,0,Vector3(angle,0,0))
	box(14.98,4.33,0.023,0.05,1,0.04,NAVY)
