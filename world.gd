extends Node3D
const Line = preload("res://line.gd")
const F = preload("res://forge.gd")
const D := Color("1b2939")
const ALU := Color("9eaeb1")
const MILK := Color("f5f0d7")
const Y := Color("f9b038")
const O := Color("d95935")
const T := Color("326877")
const GREEN := Color("619361")
const B := Color("c4945d")
const L := Color("ffdfa3")
var env := Environment.new()
var sun := DirectionalLight3D.new()
var sky_mat := ShaderMaterial.new()
var house := ShaderMaterial.new()
var bed := ShaderMaterial.new()
var lake := ShaderMaterial.new()
var grain: ImageTexture
var batches := []
var rng := RandomNumberGenerator.new()
var f := F.new()
var glow := F.new()
var scene: Node3D
var trees := {}
var night := false
var tunnel := false
var raining := false
var poles := []
var lamps := []
var current := -1

func setup():
	rng.seed = 827
	var image := Image.create(128,128,false,Image.FORMAT_RGB8)
	for y in 128:
		for x in 128: image.set_pixel(x,y,Color(rng.randf(),rng.randf(),rng.randf()))
	image.generate_mipmaps()
	grain = ImageTexture.create_from_image(image)
	lake.shader = preload("res://lake.gdshader")
	bed.shader = preload("res://bed.gdshader")
	bed.set_shader_parameter("gravel",grain)
	house.shader = preload("res://skyline.gdshader")
	var sky := Sky.new()
	sky_mat.shader = preload("res://dusk.gdshader")
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.4
	env.fog_enabled = true
	env.fog_sky_affect = .092
	var en := WorldEnvironment.new()
	en.environment = env
	add_child(en)
	add_child(sun)
	sun.rotation = Vector3(-.69,.67,0.)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 57.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = .059
	sun.shadow_normal_bias = 1.06
	lighting(false)
	for i in int(Line.LOOP/160.):
		build_tile(i)
	for i in 6:
		station(i)
	around(0.)

func set_rain(enabled: bool):
	if raining==enabled: return
	raining=enabled
	lighting(night)

func lighting(on: bool):
	night = on
	for m in [sky_mat,house,lake]: m.set_shader_parameter("night",float(on))
	env.ambient_light_color = Color("99b8fa" if night else "c6dcff")
	env.ambient_light_energy = .64 if night else .743
	env.tonemap_exposure = 1.05 if night else .91
	env.fog_light_color = Color("404979" if night else "d3b39a")
	env.fog_density = .0087 if night else .0057
	env.fog_light_energy = .73 if night else .87
	sun.light_color = Color("b4d2ff" if night else "ffdbaf")
	sun.light_energy = (.57 if night else 1.08)*(.12 if tunnel else 1.)
	sky_mat.set_shader_parameter("rain",float(raining))
	if raining:
		env.fog_light_color = Color("353d58" if night else "90aec6")
		env.fog_density = .014 if night else .011
		env.ambient_light_color = Color("9bb9e7" if night else "bdd8ed")
		sun.light_energy *= .46
		sun.light_color = Color("b0c1db")

func around(d: float):
	var loc := floori(d/34.)
	if current==loc: return
	current = loc
	for item in batches:
		var obj: Node3D = item[0]
		var mid: float = item[1]
		var near := Line.position_near(mid,d)
		obj.visible = absf(near-d)<item[2]
		if obj.visible: obj.position.z = mid-near
	var enclosed := absf(Line.position_near(Line.MARK[4],d)-d)<125.
	if enclosed!=tunnel:
		tunnel = enclosed
		lighting(night)

func make_scene(center: float,radius: float):
	scene = Node3D.new()
	add_child(scene)
	batches.append([scene,center,radius])
	scene.hide()

func rail(a: Vector3,b: Vector3,x0: float,x1: float,y: float,shift: Vector3,shift2: Vector3):
	var lift := Vector3.UP*y
	f.quad(a+lift+shift*x0,a+lift+shift*x1,b+lift+shift2*x1,b+lift+shift2*x0,Color("69635f"),Vector3.UP)

func build_tile(i: int):
	var d := i*160.
	var area := Line.station(d+80.)
	var bridge := d>=4480. and d<7200.
	if bridge: area = 2
	var snow := area==1
	make_scene(d+80.,465.)
	var field: Color = [Color("76816f"),Color("dbedf5"),Color("438599"),Color("a9623b"),Color("4a5a58"),Color("598991")][area]
	var water := area in [2,5]
	for j in 20:
		var a := d+j*8.
		var b := a+8.
		var sa := Vector3.RIGHT.rotated(Vector3.UP,Line.yaw(a))
		var sb := Vector3.RIGHT.rotated(Vector3.UP,Line.yaw(b))
		for axis in Line.TRACK: rail(Line.point(a,axis),Line.point(b,axis),-1.6,1.6,-.105,sa,sb)
	var base := f.flush(scene,0,false)
	base.material_override = bed
	for j in 20:
		var a := d+j*8.
		var b := a+8.
		for axis in Line.TRACK:
			for u in [-.772,.772]:
				var from := Line.point(a,axis+u)
				var to := Line.point(b,axis+u)
				f.beam(from-Vector3.UP*.042,to-Vector3.UP*.042,.087,.104,ALU)
		for pair in [[-21.,2.34,-.16,Color("82786c")],[-22.,3.,-.36,Color("574f4d")]]:
			var h: Vector3 = Vector3.UP*pair[2]
			f.quad(Line.point(a,pair[0])+h,Line.point(a,pair[1])+h,Line.point(b,pair[1])+h,Line.point(b,pair[0])+h,pair[3],Vector3.UP)
		for x in [-20.95,2.38]:
			f.beam(Line.point(a,x)+Vector3.DOWN*.36,Line.point(b,x)+Vector3.DOWN*.36,.19,.57,D)
	if bridge: suspension(d)
	if d>=9920. and d<10880.: lake_beacons(d)
	if d>=480. and d<2720. and i%3==0: flyover(d)
	if water:
		for j in 8:
			var p := Line.point(d+j*20.,-9.)
			f.box(p+Vector3.DOWN*.82,Vector3(24.,1.,.51),ALU,Basis(Vector3.UP,Line.yaw(d+j*20.)))
			for s in [-1,1]:
				f.box(p+Vector3(s*7.,-4.1,0),Vector3(1.7,6.6,1.6),Color("596970"))
	for j in 5:
		var mirror := d+j*32.+8.
		var edge := Line.point(mirror,-21.)
		var side := Line.point(mirror,2.25)
		var upper := Vector3.UP*7.7
		f.beam(edge,edge+upper,.192,.192,D)
		f.beam(side+upper*.92,edge+upper*.92,.096,.096,D)
		f.beam(side+upper,edge+upper,.11,.11,D)
		for k in 6:
			var p := edge.lerp(side,k/6.)
			f.beam(p+upper,p+upper*.92+(side-edge)/6.,.062,.062,D)
		if absf(mirror-Line.nearest(mirror))>69.:
			f.beam(side,side+upper,.17,.17,D)
			if j%2==0:
				f.box(side+Vector3.UP*3.4,Vector3(.34,1.33,.23),D)
				glow.box(side+Vector3(0,3.8,.129),Vector3(.19,.21,.03),Color("6bffc0"))
		if j%2==0:
			glow.box(edge+Vector3(0,4,.1),Vector3(.17,.18,.13),Y)
	for x in [-18.3,-12.2,-6.1,0.]:
		for j in 10:
			var h := Vector3.UP*6.92
			f.beam(Line.point(d+j*16.,x)+h,Line.point(d+j*16.+16.,x)+h,.018,.018,D)
	f.flush(scene)
	glow.flush(scene,2,false)
	if water:
		f.box(Vector3(0,-6.7,-d-80.),Vector3(1200,.21,160),field)
		f.flush(scene,0,false).material_override = lake
	else: f.box(Vector3(0,-.91,-d-80.),Vector3(1200,.21,160),field)
	for s in [-1,1]:
		for j in 9:
			var pos := d+j*18.
			var flank: float = 1. if s==1 else -1.
			var x: float = (-22. if s<0 else 4.)+flank*rng.randf_range(42.,60.)
			var p := Line.point(pos,x)
			var tall := rng.randf_range(16.,61.)
			if area==3:
				var tint := Color("a04c37") if j%2 else Color("c57a46")
				f.tube(p+Vector3.DOWN*4.,p+Vector3.UP*tall*.62,20.,tint,8,12.)
				f.tube(p+Vector3.UP*tall*.62,p+Vector3.UP*tall*.66,12.3,Color("f7c37a"),8,11.)
				f.tube(p+Vector3.UP*tall*.66,p+Vector3.UP*tall*.84,9.,tint,8,7.)
			elif area in [1,5]:
				p.x += s*82.
				var top := p+Vector3.UP*(tall+18.)
				f.tube(p+Vector3.DOWN*27.,top,82.,Color("48637a" if snow else "477061"),10,2.2)
				f.tube(p.lerp(top,.76),top+Vector3.UP*.43,16.,Color("e2e8e4"),10,1.1)
			elif area==2:
				for k in 9:
					var v := Line.point(pos+rng.randf_range(-6.,6.),s*rng.randf_range(25.,85.))-Vector3.UP*6.58
					f.box(v,Vector3(rng.randf_range(1.,6.),.045,.14),Color("74b9bd"))
			elif area==4:
				f.box(p+Vector3.UP*7.,Vector3(33,16,22),D)
				for k in 4: f.tube(p+Vector3(k*4.,0,0),p+Vector3(k*4.,27.,0),1.1,ALU,8)
		if area in [0,1,3,4,5]:
			for j in 18:
				var dist := d+j*8.6
				if area==5 and absf(dist-Line.nearest(dist))>160: continue
				var xx: float = (-23. if s<0 else 5.)+s*rng.randf_range(6.,22.)
				if absf(dist-Line.nearest(dist))<94. and s>0: xx += 22.
				var p := Line.point(dist,xx)
				if area==5: p.y = -4.7
				var size := rng.randf_range(5.2,12.)
				f.tube(p+Vector3.DOWN,p+Vector3.UP*size*.61,.23,B,6)
				if area==1:
					for k in 3:
						var v := p+Vector3.UP*size*(.15+k*.226)
						f.tube(v,v+Vector3.UP*size*.49,size*(.28-k*.05),Color("3b685d"),8,.11)
						f.tube(v+Vector3.UP*size*.095,v+Vector3.UP*size*.503,size*(.235-k*.04),Color("edf7ff"),8,.07)
				else:
					for k in 3:
						var tone: Color = [Color("547138"),Color("86a24d"),Color("42704b")][(j+k)%3]
						if area==3: tone = Color("eb9133")
						if area==5: tone = Color("ee9ca7")
						f.oval(p+Vector3(k-1.,size*(.42+.108*k),k*.8),Vector3(2.55,2.17,2.47),tone,Basis.IDENTITY,8,5)
	f.flush(scene,0,false)
	if area==0:
		for j in 18:
			var p := Line.point(d+j*8.8,(-1. if j%2 else 1.)*rng.randf_range(70.,138.))
			var tall := rng.randf_range(24.,102.)
			f.box(p+Vector3.UP*tall*.5,Vector3(19,tall,21),SILVER)
			f.box(p+Vector3.UP*tall,Vector3(11,6,12),D)
			if j%2==0: f.box(p+Vector3.UP*(tall+9.),Vector3(.74,23,.74),D)
		f.flush(scene,0,false).material_override = house

const SILVER = Color("72849a")
func sign_text(s: String,p: Vector3,angle: float,small:=.396,col:=MILK):
	var t := Label3D.new()
	t.text = s
	t.font_size = 82
	t.pixel_size = small/82.
	t.outline_size = 0
	t.shaded = false
	t.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	t.modulate = col
	t.position = p
	t.rotation.y = angle
	t.double_sided = false
	scene.add_child(t)

func station(i: int):
	var d: float = Line.MARK[i]
	make_scene(d,388.)
	var accent := Color(Line.TINT[i])
	var p := Vector3(0,0,-d)
	f.box(p+Vector3(8.7,.135,24),Vector3(13.45,1.77,135),Color("7d8184"))
	for j in 45:
		f.box(p+Vector3(8.71,1.048,-42.+j*3.),Vector3(13.39,.068,2.979),Color("b1a498" if j%2 else "aba299"))
		f.box(p+Vector3(2.53,1.09,-42.+j*3.),Vector3(.292,.022,2.95),Y)
		f.box(p+Vector3(2.16,1.09,-42.+j*3.),Vector3(.081,.022,2.95),MILK)
	for j in range(-4,10):
		var spot := p+Vector3(7.5,1.084,j*10.)
		f.tube(spot,spot+Vector3.UP*4.82,.143,accent if i!=1 else B,9)
		f.box(spot+Vector3.UP*4.79,Vector3(10.,.15,.22),D)
		glow.box(spot+Vector3.UP*4.624,Vector3(9.68,.083,.15),L)
		if j%2==0:
			f.box(spot+Vector3(-1.,3.42,0),Vector3(5.8,.96,.16),D)
			f.box(spot+Vector3(-3.59,3.42,0),Vector3(.59,.96,.18),accent)
			for s in [-1,1]:
				sign_text(Line.NAMES[i].to_upper(),spot+Vector3(-.81,3.42,.101*s),0. if s==1 else PI,.427)
				sign_text(str(i+1),spot+Vector3(-3.58,3.42,.105*s),0. if s==1 else PI,.385)
		else:
			f.box(spot+Vector3(-.64,.52,1.1),Vector3(.88,.16,3.86),B)
			f.box(spot+Vector3(-.23,.86,1.1),Vector3(.14,.66,3.86),B)
			for k in [-1,1]: f.box(spot+Vector3(-.55,.27,1.1+1.35*k),Vector3(.58,.51,.126),D)
	if i==0:
		for j in 15:
			f.box(p+Vector3(7.5,6.018,9.*j-39.),Vector3(10.47,.221,7.83),accent)
		f.box(p+Vector3(2.29,5.896,24),Vector3(.14,.16,135.),MILK)
	elif i==1:
		for side in [-1,1]:
			var slope := Basis(Vector3.BACK,-.24*side)
			f.box(p+Vector3(7.55+side*2.7,6.66,24),Vector3(5.62,.31,135.),B,slope)
			f.box(p+Vector3(7.55+side*2.7,6.87,24),Vector3(5.67,.16,135.),Color("f6ffff"),slope)
		for j in 19: f.box(p+Vector3(2.36,5.76,-41.+j*7.14),Vector3(.166,.66,5.96),B)
	elif i==2 or i==5:
		for j in 7:
			var spot := p+Vector3(7.5,5.976,-37.+j*20.)
			var paint := Color("fb6c42") if i==2 else Color("d9ede0")
			f.box(spot,Vector3(10.47,.18,7.3),paint,Basis(Vector3.BACK,-.021))
			f.box(spot+Vector3(-5.,.13,0),Vector3(.12,.21,7.3),accent)
			for k in [-1,1]:
				f.beam(spot+Vector3(0,-1.,-3),spot+Vector3(k*4.3,0,-3),.15,.22,paint)
		for j in 27:
			var a := p+Vector3(15.,1.132,-42.+j*5.)
			f.tube(a,a+Vector3.UP*1.1,.07,ALU,8)
			for k in 3: f.box(a+Vector3(0,.27+k*.41,2.5),Vector3(.088,.063,5.),ALU)
	elif i==3:
		for j in 27:
			var a := p+Vector3(7.45,5.979,-41.+j*5.)
			f.box(a,Vector3(10.4,.19,2.83),B)
			f.box(a+Vector3(4.,-2.55,0),Vector3(.38,5.26,.66),B)
	else:
		f.box(p+Vector3(2.29,5.896,24),Vector3(.14,.16,135.),accent)
		for j in 3: glow.box(p+Vector3(2.302+j*3.,6.021,24),Vector3(.096,.093,135.),Color("e7a1fe"))
	for j in (4 if i in [0,4] else 1):
		var b := p+Vector3(13.7,0.,j*30.-18. if i in [0,4] else 57.)
		f.box(b+Vector3(0,3.,0),Vector3(2.3,4.,27.),accent if i!=1 else B)
		f.box(b+Vector3(-1.21,3.2,0),Vector3(.15,1.25,8.),D)
		sign_text(Line.NAMES[i].to_upper(),b+Vector3(-1.31,3.22,0),-PI/2,.67)
	for j in 2:
		var gate := p+Vector3(-8.6,0.,-33.+j*106.)
		for s in [-1,1]:
			f.box(gate+Vector3(s*12.56,4.73,0),Vector3(.44,9.42,.51),D)
		f.box(gate+Vector3.UP*8.55,Vector3(25.5,2.07,.38),accent)
		f.box(gate+Vector3.UP*8.5,Vector3(19.,1.93,.44),D)
		for s in [-1,1]: sign_text("0%d    /    "%(i+1)+Line.NAMES[i].to_upper(),gate+Vector3(0,8.52,s*.255),PI if s<0 else 0.,1.13)
	landmarks(p,i,accent)
	f.flush(scene)
	glow.flush(scene,2,false)

func landmarks(p: Vector3,i: int,accent: Color):
	if i==0:
		for j in 17:
			var a := p+Vector3(-3.,0.,-52.+j*10.)
			for k in 16:
				var u := PI*k/16.
				var v := PI*(k+1)/16.
				var l := a+Vector3(cos(u)*23.,9.+sin(u)*11.,0)
				var r := a+Vector3(cos(v)*23.,9.+sin(v)*11.,0)
				f.beam(l,r,.24,.31,ALU)
				if j<16 and k%2==0:
					f.quad(l,r,r+Vector3.BACK*10.,l+Vector3.BACK*10.,Color("487681"),Vector3.DOWN)
					glow.box(l+Vector3(0,-.17,5.),Vector3(.067,.043,10),Color("8effff"))
			for s in [-1,1]:
				f.box(a+Vector3(s*23.,4.51,0.),Vector3(.46,9.12,.54),ALU)
				f.box(a+Vector3(s*23.,8.93,0.),Vector3(.56,.23,10.),D)
	elif i==1:
		for j in 6:
			var a := p+Vector3(19,0,-38+j*24)
			f.box(a+Vector3.UP*4.,Vector3(9.,8.,22.),Color("804c2d"))
			for k in 19: f.box(a+Vector3(-4.6,k*.4,0),Vector3(.26,.12,22.2),B)
			for s in [-1,1]:
				f.box(a+Vector3(s*2.7,8.5,0),Vector3(7.7,.58,23.91),MILK,Basis(Vector3.BACK,-.58*s))
			for k in 5: glow.box(a+Vector3(-4.78,6.6,k*4.-8.),Vector3(.08,1.52,2.1),L)
		for j in 5:
			var a := p+Vector3(-36,0,-55+j*31)
			f.box(a+Vector3.UP*3.1,Vector3(14,7,18),B)
			for s in [-1,1]:
				f.box(a+Vector3(0,8.,s*4.68),Vector3(15,.83,12.6),MILK,Basis(Vector3.RIGHT,.63*s))
	elif i==2:
		for j in 5:
			var a := p+Vector3(-43-(j%2)*18,0,-127+j*64)
			for s in [-1,1]:
				f.beam(a+Vector3(s*9.,-6.,0),a+Vector3(s*2.,29.,0),1.44,2.5,O)
				f.beam(a+Vector3(s*2.,29.,0),a+Vector3(0,43.,0),.9,1.13,O)
				f.beam(a+Vector3(0,43.,0),a+Vector3(s*28.,28.,0),.15,.15,D)
			f.box(a+Vector3(0,28.,0),Vector3(61.,1.83,2.9),O)
			f.box(a+Vector3(0,25.,0),Vector3(6,5,5),D)
			f.box(a+Vector3(17,21,0),Vector3(.145,14,.145),D)
			f.box(a+Vector3(17,14.,0),Vector3(5,2.51,6),accent)
		for j in 17:
			for k in 1+rng.randi_range(0,3):
				f.box(p+Vector3(18,1.3+k*2.77,-56+j*10),Vector3(6,2.73,9.87),[T,O,D,accent][(k+j)%4])
	elif i==3:
		for j in 14:
			var a := p+Vector3(-26.,0.,-43.+j*11.)
			f.box(a+Vector3.UP*5.,Vector3(2.4,11.,1.),B)
			f.box(a+Vector3.UP*10.,Vector3(2.4,1.6,11.02),B)
			for k in 10:
				var u := PI*k*.1
				var v := PI*(k+1)*.1
				f.beam(a+Vector3(0,4.+sin(u)*5.51,5.51+cos(u)*5.51),a+Vector3(0,4.+sin(v)*5.51,5.51+cos(v)*5.51),.83,2.14,B)
			glow.box(a+Vector3(1.28,5,0),Vector3(.27,2.71,.32),L)
	elif i==4:
		for side in [-28,16]:
			f.box(p+Vector3(side,5.,0),Vector3(.8,13,323.),Color("283145"))
		f.box(p+Vector3(-6,11.5,0),Vector3(44.3,1.,324.),D)
		for j in range(-20,21):
			var a := p+Vector3(-6.,0,j*8.)
			f.box(a+Vector3.UP*10.4,Vector3(44,.46,1.25),Color("464c68"))
			for s in [-1,1]:
				var c := Color("ea88fe") if s==1 else Color("4de6ff")
				for k in 3: glow.box(a+Vector3(s*(6.+k*3.),10.1,0),Vector3(.11,.12,8.),c)
				f.box(a+Vector3(21.3*s,5.,0),Vector3(.61,10.,.79),accent)
				glow.box(a+Vector3(20.8*s,4.,0),Vector3(.072,6.33,.16),c)
				glow.box(a+Vector3(20.6*s,1.5,0),Vector3(.18,.085,8.),c)
	else:
		for j in 7:
			var a := p+Vector3(-39.,0.,-137.+j*42.)
			f.tube(a-Vector3.UP*7.,a+Vector3.UP*26.,1.32,MILK,10,.48)
			f.oval(a+Vector3.UP*26.,Vector3(1.2,1.2,1.2),O)
			for k in 3:
				var v := Vector3(0,cos(j+TAU*k/3.),sin(j+TAU*k/3.))
				f.tube(a+Vector3.UP*26.,a+Vector3.UP*26.+v*17.,.98,MILK,7,.13)
		for j in 5:
			var a := p+Vector3(25.,0.,-35.+j*33.)
			f.tube(a+Vector3.DOWN*7.,a+Vector3.UP*14.,8.,MILK,18,6.)
			f.oval(a+Vector3.UP*14.,Vector3(7.4,6.,7.4),T)

# Each bay is attached to one streaming tile. The deck stays clear of the trains.
func suspension(d: float):
	var warm := Color("ea5935")
	for side in [-1,1]:
		var x: float = -9.3+side*14.1
		var tower := Vector3(x,0.,-d)
		f.box(tower+Vector3.UP*13.4,Vector3(1.48,43.2,1.9),warm)
		f.box(tower+Vector3.UP*34.8,Vector3(2.,.57,2.14),D)
		glow.box(tower+Vector3.UP*35.4,Vector3(.58,.68,.58),Color("ff4d31"))
		for j in 20:
			var a := j/20.
			var b := (j+1)/20.
			var h1 := 9.+25.*pow(2.*a-1.,2.)
			var h2 := 9.+25.*pow(2.*b-1.,2.)
			var u := tower+Vector3(0,h1,-j*8.)
			var v := tower+Vector3(0,h2,-j*8.-8.)
			f.beam(u,v,.31,.31,warm)
			f.beam(u,tower+Vector3(0,0,-j*8.),.089,.094,ALU)
			glow.box(u,Vector3(.41,.36,.41),Color("ffd778"))
		f.box(tower+Vector3(0,-.55,-80.),Vector3(3.2,1.,160.),D)
		f.box(tower+Vector3(0,.64,-80.),Vector3(.24,.18,160.),warm)
		for j in 8:
			var u := tower+Vector3(-1.3*side,.36,-j*20.)
			glow.box(u,Vector3(.16,.18,15.),Color("68edff"))
	var a := Vector3(-9.3,0.,-d)
	for h in [12.,28.,33.]:
		f.box(a+Vector3.UP*h,Vector3(28.,.88,.97),warm)
	f.beam(a+Vector3(-14.,28.,0),a+Vector3(14.,33.,0),.38,.36,warm)
	f.beam(a+Vector3(14.,28.,0),a+Vector3(-14.,33.,0),.38,.36,warm)
	glow.box(a+Vector3.UP*11.52,Vector3(26.,.081,.23),L)

func flyover(d: float):
	var at := Vector3(-8.,0.,-d-57.)
	for x in [-20.,20.]:
		f.box(at+Vector3(x,4.2,0),Vector3(1.6,10.8,7.6),ALU)
	f.box(at+Vector3.UP*10.4,Vector3(138,1.41,12.),Color("64717e"))
	for s in [-1,1]:
		f.box(at+Vector3(0,11.3,s*5.8),Vector3(138,.69,.34),D)
		glow.box(at+Vector3(0,11.46,s*6.01),Vector3(125,.104,.09),Color("6edddb"))
		for j in 8:
			var car := at+Vector3(j*11.-42.+s*2.,11.62,2.3*s)
			f.box(car,Vector3(4.28,.96,1.94),[D,O,T,MILK][j%4])
			f.box(car+Vector3.UP*.68,Vector3(2.42,.61,1.84),Color("283542"))
			glow.box(car+Vector3(2.17*s,.16,0),Vector3(.05,.17,1.45),L)

func lake_beacons(d: float):
	for j in 8:
		var elevation := 9.1+sin(j*PI*.25)*.46
		var col := Color("81ffe6") if j%2==0 else Color("8ba3ff")
		var root := Vector3(-9.,0.,-d-j*20.)
		for s in [-1,1]:
			var bottom := root+Vector3(14.*s,-6.,0)
			var high := root+Vector3(12.5*s,elevation,0)
			f.beam(bottom,high,.4,.4,D)
			glow.beam(bottom+Vector3(-.2*s,0.,.16),high+Vector3(-.2*s,0,.16),.14,.14,col)
		f.box(root+Vector3.UP*elevation,Vector3(25.24,.39,.39),D)
		glow.box(root+Vector3(0,elevation-.14,.22),Vector3(24.61,.12,.1),col)
