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
	for j in 17:
		for k in 14:
			box(11.8+j*1.25,0, -4.125+k*1.25,1.24,0.022,1.24,"bab7b0" if (k+j)%4 else "b2b0ad")
	for s in [-1,1]:
		var z: float = 4.0+s*9.0
		box(18.5,2.4,z,15.2,4.8,0.24,"315064")
		box(18.5,0.36,z,15.2,0.72,0.32,PANEL)
		for j in 8:
			box(11.25+2*j,2.5,z,0.13,5,0.45,METAL)
		for x in [11.15,25.9]:
			var width := 6.05 if x<12 else 6.6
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
	for k in 49: box(11.2+k*0.31,4.9,4,0.256,0.18,18,OAK)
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
		if j<2:
			var barrier: Node3D = w.node(self,Vector3(GATE,0.68,z-0.16))
			w.mobile(barrier,Vector3(0,0,-0.554),Vector3(0.07,0.48,1.13),"42678a")
			w.mobile(barrier,Vector3(0,0.27,-0.554),Vector3(0.09,0.052,1.13),PANEL)
			paddles.append(barrier)
	for s in [-1,1]:
		box(13.45,0.76,4+s*6.92,0.2,1.51,4.38,METAL)
		box(13.45,1.56,4+s*6.92,0.26,0.08,4.38,NAVY)
	for i in 12:
		box(14.68+i*0.91,0.021,LANE,0.899,0.012,0.32,"d9ac42")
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
			w.lighting(self,Vector3(x,4.15,z))
	w.merge(self)
	for i in 4:
		var npc = w.person(self,4+i,i+1)
		crew.append(npc)
		npc.position = [Vector3(15.63,0,5.68),Vector3(11.7,0,1.5),Vector3(18.1,0,0.9),Vector3(19.6,0,10.06)][i]
		npc.rotation.y = [2.13,1.1,0.64,PI][i]
	for i in 6:
		var npc = w.person(self,12+i+index)
		public_flow.append(npc)
		npc.rotation.y = PI/2 if i%2 else -PI/2

func update_board(destination: String,kind: String,minutes: int):
	desk_display.text = "%02d:%02d    %s      1\n%s     •     посадка" % [18+minutes/60,minutes%60,destination,kind]

func animate(t: float,dt: float,visitor: Vector3,opened: bool):
	if not active: return
	var near_exit := absf(visitor.x-26)<3.15
	for d in entrance:
		d[0].position.z = move_toward(d[0].position.z,4+d[1]*(3.2 if near_exit else 1.14),dt*2.9)
	for i in paddles.size():
		var passage: bool = opened if i==2 else sin(t*1.4+i*2.1)>0.15
		paddles[i].rotation.y = move_toward(paddles[i].rotation.y,1.47 if passage else 0.0,dt*4.75)
	for i in public_flow.size():
		var npc = public_flow[i]
		var phase := fposmod(t*(0.78+i*0.068)+i*4.64,26.0)
		var x := 11.84+absf(phase-13.0)
		var lane := 2.42 if i%2==0 else 5.58
		npc.position = Vector3(x,0,lane)
		npc.rotation.y = lerp_angle(npc.rotation.y,PI/2 if phase>13 else -PI/2,minf(1,dt*7))
		npc.pose(dt,1.0)
		if absf(x-GATE)<1.17:
			paddles[1 if i%2==0 else 3].rotation.y = 1.52
	for npc in crew: npc.pose(dt,0)

func confine(old: Vector3,proposed: Vector3,gate_open: bool) -> Vector3:
	var p := proposed
	p.x = clampf(p.x,2.45,31.8)
	if old.x<8.16 and p.x>8.16 and absf(p.z-LANE)>2.38: p.x = 8.16
	if p.x<8.17:
		p.z = clampf(p.z,-35.7,35.7)
	elif p.x<11.63 or (p.x>=25.4 and p.x<=26.6):
		p.z = clampf(p.z,LANE-2.18,LANE+2.18)
	elif p.x>26.6:
		p.z = clampf(p.z,-1.95,9.95)
	else:
		p.z = clampf(p.z,-4.06,12.24)
		if p.x>17.15 and p.x<23.5 and p.z>8.12: p.z = 8.12
		if p.x>23.92 and (absf(p.z+2)<1.58 or absf(p.z-10)<1.58): p.x = 23.92
	if (absf(p.x-11.15)<0.56 or absf(p.x-26)<0.62) and absf(old.z-LANE)>2.18:
		p.x = old.x
		p.z = old.z+clampf(proposed.z-old.z,-0.15,0.15)
	if absf(p.x-GATE)<1.12:
		if absf(old.z-LANE)>0.51 or not gate_open:
			p.x = GATE+(1.12 if old.x>GATE else -1.12)
		else:
			p.z = clampf(p.z,LANE-0.5,LANE+0.5)
	return p
