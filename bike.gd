extends Node3D
const F = preload("res://forge.gd")
const INK := Color("172029")
const RUBBER := Color("161719")
const DARK := Color("2a3340")
const LIGHT := Color("f6f7e9")
const ALU := Color("aab6bd")
const STEEL := Color("626878")
const GOLD := Color("e4ac54")
const PAINT := [Color("ff4923"),Color("b8f348"),Color("3bbde8"),Color("f7f5eb"),Color("b187ff"),Color("fc4675")]
var color: Color
var model := 0
var root := Node3D.new()
var body := Node3D.new()
var steering := Node3D.new()
var driver := Node3D.new()
var head := Node3D.new()
var chest := Node3D.new()
var wheels := []
var limbs := []
var hands := []
var boots := []
var prefix := []
var riding := true
var inside := false
var front := 0.656
var rear := 0.638

func build(index: int,paint: int):
	model = index
	color = PAINT[paint]
	if model==1: front = .692
	if model==2: front = .72
	add_child(root)
	root.add_child(body)
	body.add_child(steering)
	body.add_child(driver)
	root.position = Vector3(0,0.316,rear)
	body.position = -root.position
	steering.position = Vector3(0,.37,-front)
	wheel(false)
	wheel(true)
	frame()
	rider()

func wheel(is_front: bool):
	var f := F.new()
	var fork := steering if is_front else body
	var unit := Node3D.new()
	fork.add_child(unit)
	unit.position = Vector3(0,-.054,0) if is_front else Vector3(0,.316,rear)
	wheels.append(unit)
	var width := .055 if is_front else .073
	f.ring(Vector3.ZERO,.266,.047,width,RUBBER,44,12)
	f.ring(Vector3.ZERO,.223,.015,width*.75,STEEL,36,7)
	f.ring(Vector3.ZERO,.219,.009,width*.77,color,40,6)
	for s in [-1,1]:
		f.ring(Vector3(s*width*.96,0,0),.26,.005,.003,DARK,36,5)
		f.tube(Vector3(.028*s,0,0),Vector3(.084*s,0,0),.037,ALU,12,.028)
	if model!=2:
		for i in 36:
			var b := Basis(Vector3.RIGHT,TAU*i/36)
			f.box(b*Vector3(width*.15*(-1 if i%2 else 1),.312,0),Vector3(width*1.25,.011,.029),Color("232426"),b*Basis(Vector3.UP,0.24 if i%2 else -0.24))
	else:
		f.ring(Vector3.ZERO,.313,.0016,.031,DARK,44,6)
	f.tube(Vector3(-.052,0,0),Vector3(.052,0,0),.052,DARK)
	for i in (7 if model==2 else 24):
		var turns := 7 if model==2 else 24
		var b := Basis(Vector3.RIGHT,TAU*i/turns)
		var s := -1. if i%2 else 1.
		if model==2:
			f.beam(b*Vector3(.0,.018,0),b*Vector3(0,.206,.075),.053,.028,STEEL)
		else:
			f.tube(b*Vector3(.042*s,.032,0),b*Vector3(0,.208,s*.077),.0028,ALU,4)
	var side := 1. if is_front else -1.
	f.ring(Vector3(.054*side,0,0),.106,.013,.0035,ALU,34,6)
	for i in 7:
		var b := Basis(Vector3.RIGHT,TAU*i/7)
		f.beam(b*Vector3(.054*side,.026,0),b*Vector3(.054*side,.095,.037),.005,.014,STEEL)
		f.box(b*Vector3(.057*side,.107,0),Vector3(.003,.004,.014),DARK,b)
	f.flush(unit,1)

func frame():
	var f := F.new()
	for s in [-1,1]:
		var x: float = .116*s
		f.beam(Vector3(x,.46,.05),Vector3(x,.319,.65),.058,.075,STEEL)
		f.tube(Vector3(x,.485,.088),Vector3(x,.78,-.356),.032,color)
		f.tube(Vector3(x,.49,.082),Vector3(x,.817,.27),.03,INK)
		f.tube(Vector3(x,.484,.12),Vector3(x,.884,.687),.018,ALU)
		f.beam(Vector3(x,.395,.008),Vector3(x,.407,-.277),.046,.029,STEEL)
		f.beam(Vector3(x,.403,-.263),Vector3(x,.89,-.339),.036,.037,INK)
		f.tube(Vector3(x,.393,.063),Vector3(.221*s,.393,.063),.023,RUBBER)
		for j in 4:
			f.tube(Vector3(s*(.161+j*.014),.394,.063),Vector3(s*(.166+j*.014),.394,.063),.027,STEEL,7)
		f.box(Vector3(s*.142,.773,-.212),Vector3(.013,.181,.345),color,Basis(Vector3.RIGHT,-.21))
		for j in 3:
			f.box(Vector3(.151*s,.773,-.286+j*.052),Vector3(.009,.122,.022),LIGHT if j==0 else INK,Basis(Vector3.RIGHT,.58))
		f.tube(Vector3(s*.132,.512,.073),Vector3(s*.151,.512,.073),.017,ALU,8)
		if model==1:
			f.beam(Vector3(s*.083,.791,-.306),Vector3(s*.073,.482,-.059),.044,.062,color)
		else:
			f.box(Vector3(s*.12,.861,.261),Vector3(.012,.061,.215),DARK,Basis(Vector3.RIGHT,-.28))
	f.tube(Vector3(-.14,.316,.638),Vector3(.14,.316,.638),.024,STEEL)
	f.tube(Vector3(-.121,.451,.06),Vector3(.121,.451,.06),.084,INK)
	f.tube(Vector3(-.134,.445,-.022),Vector3(.14,.445,-.022),.098,STEEL,20)
	for s in [-1,1]:
		f.tube(Vector3(.14*s,.445,-.022),Vector3(.156*s,.445,-.022),.075,DARK,14)
		f.tube(Vector3(.156*s,.445,-.022),Vector3(.159*s,.445,-.022),.044,ALU,12)
	if model==1:
		f.box(Vector3(0,.627,-.169),Vector3(.199,.31,.267),DARK,Basis(Vector3.RIGHT,-.24))
		for i in 7:
			f.box(Vector3(0,.526+i*.029,-.137-i*.008),Vector3(.21,.009,.184),STEEL,Basis(Vector3.RIGHT,-.24))
	else:
		for i in 9:
			f.box(Vector3(0,.473+.022*i,-.135-i*.011),Vector3(.204,.014,.134),ALU,Basis(Vector3.RIGHT,-.28))
		f.tube(Vector3(.115,.638,-.252),Vector3(.155,.478,-.315),.032,GOLD)
		f.tube(Vector3(.155,.478,-.315),Vector3(.165,.405,-.165),.032,GOLD)
		f.tube(Vector3(.165,.405,-.165),Vector3(.148,.701,.32),.032,GOLD)
		f.tube(Vector3(.148,.701,.32),Vector3(.153,.837,.676),.066,ALU,14,.059)
		f.tube(Vector3(.153,.837,.676),Vector3(.154,.849,.714),.049,INK,16,.028)
		f.tube(Vector3(.151,.76,.468),Vector3(.151,.817,.614),.0664,DARK,16)
	f.beam(Vector3(-.125,.41,.035),Vector3(-.125,.397,.638),.012,.013,GOLD)
	f.beam(Vector3(-.125,.39,.035),Vector3(-.125,.229,.638),.011,.012,GOLD)
	f.ring(Vector3(-.122,.316,.638),.087,.009,.008,STEEL,30,6)
	for j in 9:
		f.ring(Vector3(0,.538+j*.031,.287-j*.016),.046,.009,.009,color,14,5,Basis(Vector3.RIGHT,-.47)*Basis(Vector3.BACK,PI/2))
	f.shell([[-.39,.678,.85,.042],[-.31,.662,.922,.135],[-.139,.718,.914,.155],[.054,.752,.839,.113],[.312,.79,.875,.131],[.641,.862,.937,.091],[.817,.937,.955,.033]],color)
	f.shell([[-.215,.875,.934,.083],[-.063,.815,.9,.119],[.089,.813,.878,.132],[.386,.841,.914,.123],[.616,.902,.941,.086]],INK)
	f.shell([[.39,.742,.851,.078],[.52,.779,.894,.105],[.724,.88,.916,.086]],DARK)
	f.box(Vector3(0,.89,.728),Vector3(.117,.024,.021),Color("ff381c"))
	f.tube(Vector3(0,.909,-.26),Vector3(0,.946,-.26),.046,INK)
	f.flush(body,1)
	for s in [-1,1]:
		var x: float = .106*s
		f.tube(Vector3(x,-.063,0),Vector3(x,.31,.144),.031,ALU)
		f.tube(Vector3(x,.237,.119),Vector3(x,.624,.268),.038,GOLD)
		f.beam(Vector3(x,.023,-.026),Vector3(x,.235,.055),.072,.053,color)
		f.tube(Vector3(0,.653,.274),Vector3(.267*s,.735,.326),.016,STEEL)
		f.tube(Vector3(.246*s,.731,.322),Vector3(.407*s,.736,.358),.021,INK)
		f.tube(Vector3(.268*s,.73,.318),Vector3(.398*s,.722,.282),.006,ALU,7)
		f.tube(Vector3(.26*s,.728,.323),Vector3(.278*s,.728,.326),.033,color)
		f.tube(Vector3(.391*s,.736,.355),Vector3(.408*s,.736,.359),.023,STEEL)
		f.tube(Vector3(0,.595,.222),Vector3(x,.73,.316),.005,RUBBER,5)
	for h in [.438,.578]:
		f.box(Vector3(0,h,.195+(h-.438)*.42),Vector3(.287,.059,.073),DARK)
	f.tube(Vector3(-.142,-.054,0),Vector3(.142,-.054,0),.023,STEEL)
	f.tube(Vector3(-.116,.681,.279),Vector3(.116,.681,.279),.049,INK,14)
	f.box(Vector3(0,.71,.306),Vector3(.163,.035,.067),color)
	f.box(Vector3(0,.524,.116),Vector3(.24,.22,.07),LIGHT,Basis(Vector3.RIGHT,.33))
	for j in 2:
		f.box(Vector3(-.029+j*.059,.53,.071),Vector3(.03,.126,.011),INK,Basis(Vector3.RIGHT,.33)*Basis(Vector3.BACK,.2))
	f.shell([[-.338,.295,.319,.047],[-.198,.319,.368,.087],[.045,.324,.38,.102],[.245,.23,.31,.079]],color)
	f.flush(steering,1)
	for s in [-1,1]:
		f.tube(Vector3(.137*s,.876,-.353),Vector3(.15*s,.816,-.13),.011,ALU,6)
	f.flush(body,1)

func link_piece(col: Color,ra: float,rb: float,patch: bool):
	var f := F.new()
	f.tube(Vector3.ZERO,Vector3.UP,ra,col,12,rb)
	f.oval(Vector3.ZERO,Vector3(ra,.152,ra),col,Basis.IDENTITY,12,6)
	if patch:
		f.tube(Vector3.UP*.43,Vector3.UP*.56,lerpf(ra,rb,.43)+.0018,color,12,lerpf(ra,rb,.56)+.0018)
		f.tube(Vector3.UP*.60,Vector3.UP*.63,lerpf(ra,rb,.60)+.0019,LIGHT,12,lerpf(ra,rb,.63)+.0019)
	limbs.append(f.flush(driver))

func rider():
	var f := F.new()
	driver.add_child(head)
	driver.add_child(chest)
	f.oval(Vector3(0,.027,0),Vector3(.181,.133,.154),DARK)
	f.tube(Vector3.UP*.048,Vector3.UP*.416,.149,INK,18,.198)
	f.oval(Vector3.UP*.397,Vector3(.236,.103,.155),INK)
	f.tube(Vector3.UP*.447,Vector3.UP*.541,.086,DARK)
	f.tube(Vector3.UP*.12,Vector3.UP*.147,.161,color,18,.167)
	f.tube(Vector3.UP*.366,Vector3.UP*.408,.193,color,18,.2)
	for s in [-1,1]:
		f.beam(Vector3(.034*s,.191,.179),Vector3(.069*s,.331,.192),.028,.009,LIGHT)
	f.oval(Vector3(0,.452,.114),Vector3(.179,.107,.099),DARK)
	f.flush(chest)
	f.oval(Vector3(0,.026,0),Vector3(.159,.174,.184),LIGHT,Basis.IDENTITY,24,16)
	f.oval(Vector3(0,.024,-.085),Vector3(.162,.099,.139),INK,Basis.IDENTITY,24,11)
	f.oval(Vector3(0,.03,-.101),Vector3(.158,.069,.132),Color("367086"),Basis.IDENTITY,24,11)
	f.oval(Vector3(0,.061,-.133),Vector3(.152,.023,.099),Color("8ac4c3"),Basis.IDENTITY,18,8)
	f.shell([[-.259,-.087,-.044,.072],[-.179,-.123,-.034,.112],[-.02,-.121,-.063,.143],[.054,-.082,-.049,.101]],INK)
	f.shell([[-.269,.095,.106,.096],[-.119,.09,.133,.157],[.01,.084,.162,.126]],color)
	f.oval(Vector3(0,.018,.151),Vector3(.131,.048,.042),INK)
	f.oval(Vector3(0,.011,.17),Vector3(.073,.021,.027),color)
	for s in [-1,1]:
		f.tube(Vector3(.141*s,0.,0.),Vector3(.17*s,0.,0.),.047,DARK,16)
		f.tube(Vector3(.165*s,0.,0.),Vector3(.174*s,0.,0.),.025,color,12)
		f.oval(Vector3(s*.082,.159,.036),Vector3(.025,.034,.095),color,Basis(Vector3.RIGHT,.2))
	f.flush(head,1)
	for s in [-1,1]:
		link_piece(INK,.079,.065,true)
		link_piece(DARK,.068,.042,false)
		link_piece(DARK,.103,.079,false)
		link_piece(INK,.078,.054,true)
		f.oval(Vector3.ZERO,Vector3(.062,.047,.061),INK)
		f.oval(Vector3(0,.034,-.01),Vector3(.054,.021,.045),color)
		for j in 4:
			f.oval(Vector3(s*(j*.022-.031),0,-.039),Vector3(.014,.034,.026),DARK)
		hands.append(f.flush(driver))
		f.oval(Vector3(0,-.006,-.049),Vector3(.069,.065,.132),INK)
		f.oval(Vector3(0,-.043,-.055),Vector3(.072,.029,.139),LIGHT)
		f.oval(Vector3(0,.058,0),Vector3(.069,.087,.074),DARK)
		f.box(Vector3(.065*s,.032,-.029),Vector3(.012,.029,.097),color)
		boots.append(f.flush(driver))

func link(i: int,a: Vector3,b: Vector3):
	limbs[i].transform = Transform3D(F.between(a,b)*Basis.from_scale(Vector3(1.,a.distance_to(b),1.)),a)

func animate(sim,seat: bool,demo:=false):
	var angle: float = sim.pitch+sim.angle_base
	var pose: float = sin(sim.trick*PI) if sim.trick>0. else 0.
	root.rotation = Vector3(angle,sim.spin,sim.lean)
	root.position = Vector3(0,.316-sim.spring,rear)
	if not sim.air and sim.prev_ramp>=0:
		root.position.y -= sin(sim.angle_base)*rear
	if sim.air: root.position.y -= sin(angle)*rear
	steering.rotation.y = -sim.steer*.282
	steering.position.y = .37+sim.spring
	for wheel_obj in wheels: wheel_obj.rotation.x = -sim.track
	inside = seat
	driver.visible = not demo
	if demo: return
	head.visible = not seat
	chest.visible = not seat
	var up: float = (0.051 if sim.air else 0.)+minf(.079,absf(sim.omega)*.019)
	var hips := Vector3(.026*sim.steer,.934+up,.151)
	var back: float = clampf(sim.pitch,0.,1.4)*.26
	chest.position = hips
	chest.rotation.x = -.386+back+sim.spring
	head.position = hips+chest.basis*Vector3(0,.64,-.077)
	head.rotation.x = -.064-angle*.54
	head.rotation.y = -sim.steer*.466
	for i in 2:
		var s := i*2-1
		var shoulder := hips+chest.basis*Vector3(.186*s,.389,.0)
		var hand: Vector3 = steering.transform*Vector3(.34*s,.74,.338)
		if sim.trick_id==2 or (sim.trick_id==0 and i==0):
			hand = hand.lerp(shoulder+Vector3(.427*s,.37,.104),pose)
		var elbow := (shoulder+hand)*.5+Vector3(.09*s,-.093,.085)
		if seat:
			shoulder = Vector3(.281*s,1.31,.237)
			elbow = Vector3(.37*s,1.015,.043)
		var hip := hips+Vector3(.117*s,0,0)
		var foot := Vector3(.196*s,.448,.079)
		if sim.trick_id==1 and i==0:
			foot = foot.lerp(hip+Vector3(-.697,.047,-.266),pose)
		var knee := (hip+foot)*.5+Vector3(.055*s,.022,-.242)
		link(i*4,shoulder,elbow)
		link(i*4+1,elbow,hand)
		link(i*4+2,hip,knee)
		link(i*4+3,knee,foot)
		hands[i].position = hand
		boots[i].position = foot
