extends Node3D
const F = preload("res://forge.gd")
const Sim = preload("res://ride.gd")
const D := Color("222e39")
const A := Color("fa582c")
const W := Color("f5eddb")
const L := Color("c9ff4f")
const T := Color("318482")
const S := Color("899399")
var sun := DirectionalLight3D.new()
var env := Environment.new()
var buildings := ShaderMaterial.new()
var sky_mat := ShaderMaterial.new()
var mat := ShaderMaterial.new()
var gate := Node3D.new()
var night := false
var rng := RandomNumberGenerator.new()
var f := F.new()
var lamps := F.new()
var signs := []
var asphalt: MeshInstance3D

func setup():
	rng.seed = 90217
	var sky := Sky.new()
	sky_mat.shader = preload("res://dusk.gdshader")
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.3
	env.fog_enabled = true
	env.fog_sky_affect = .08
	env.fog_sun_scatter = .09
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(sun)
	sun.rotation = Vector3(-.62,.55,0.)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 36.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = .046
	sun.shadow_normal_bias = 1.16
	sun.light_angular_distance = 0.
	for i in 7: ramp(Sim.RAMPS[i],i)
	f.flush(self)
	surface()
	fence()
	docks()
	buildings.shader = preload("res://skyline.gdshader")
	city()
	lamps.flush(self,2,false)
	add_child(gate)
	for s in [-1,1]:
		f.box(Vector3(s*5.2,2.4,0),Vector3(.158,4.8,.158),L)
		f.box(Vector3(s*5.2,2.1,0),Vector3(.23,.44,.23),D)
		for j in 3:
			var p := Vector3(s*(.19+j*.82),4.4,0)
			f.beam(p,p+Vector3(s*.54,.5,0),.145,.145,L)
	f.flush(gate,2,false)
	lighting(false)

func lighting(evening: bool):
	night = evening
	sky_mat.set_shader_parameter("night",float(night))
	buildings.set_shader_parameter("night",float(night))
	mat.set_shader_parameter("night",float(night))
	env.ambient_light_color = Color("9ab7fa" if night else "c6dcff")
	env.ambient_light_energy = .66 if night else .754
	env.tonemap_exposure = 1.14 if night else .96
	env.fog_light_color = Color("3c457a" if night else "b09083")
	env.fog_density = .0069 if night else .0029
	env.fog_light_energy = .73 if night else .80
	sun.light_color = Color("b4d2ff" if night else "ffdbaf")
	sun.light_energy = .72 if night else 1.37

func surface():
	var noise := FastNoiseLite.new()
	noise.seed = 762
	noise.frequency = .034
	noise.fractal_octaves = 4
	var img := Image.create(256,256,false,Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			img.set_pixel(x,y,Color(rng.randf(),.5+.5*noise.get_noise_2d(x,y),rng.randf()))
	img.generate_mipmaps()
	mat.shader = preload("res://pavement.gdshader")
	mat.set_shader_parameter("flecks",ImageTexture.create_from_image(img))
	asphalt = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(260,340)
	asphalt.mesh = plane
	asphalt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	asphalt.material_override = mat
	add_child(asphalt)

func ramp(row: Array,id: int):
	var x: float = row[0]
	var z: float = row[1]
	var w: float = row[2]*.5
	var len_z: float = row[3]
	var h: float = row[4]
	var a := Vector3(x,0,z+len_z*.5)
	var b := a
	var col := A if len_z>0 else T
	for j in range(1,11):
		var t := j*.1
		b = Vector3(x,h*t*(.62+.38*t),z+len_z*(.5-t))
		var normal := Vector3.RIGHT.cross(b-a).normalized()*signf(len_z)
		var dx := Vector3.RIGHT*w
		f.quad(a-dx,b-dx,b+dx,a+dx,Color("3b4851") if j%2 else Color("37424c"),normal)
		for s in [-1,1]:
			var edge: Vector3 = dx*s
			f.quad(a+edge,b+edge,b+edge-Vector3.UP*b.y,a+edge-Vector3.UP*a.y,col,Vector3.RIGHT*s)
			f.beam(a+edge*.94,b+edge*.94,.29,.037,W)
			f.beam(a+edge*.83,b+edge*.83,.14,.037,col)
			if j%3==0:
				f.beam(b+Vector3.UP*.036,a+edge*.46+Vector3.UP*.04,.29,.048,L)
			if j%2==0:
				f.beam(b+edge,b+edge-Vector3.UP*b.y,.07,.07,D)
		a = b
	f.box(Vector3(x,b.y*.50,b.z),Vector3(w*2,b.y,.11),D)
	f.box(b,Vector3(2*w,.09,.16),col)
	for j in 9:
		f.box(Vector3(x+w*(j-4)*.20,h*.5,b.z-.066*signf(len_z)),Vector3(w*.064,h*.58,.017),col,Basis(Vector3.BACK,-.44))
	for s in [-1,1]:
		for i in [0,1]:
			var p := Vector3(x+s*(w+.38),0.,z+len_z*(.52+i*.19))
			f.box(p+Vector3.UP*.036,Vector3(.43,.066,.43),D)
			f.tube(p,p+Vector3.UP*.68,.187,A,10,.037)
			f.tube(p+Vector3.UP*.26,p+Vector3.UP*.405,.138,W,10,.103)

func text3(words: String,point: Vector3,size: float,angle: float,col:=W):
	var t := Label3D.new()
	t.text = words
	t.font_size = 88
	t.pixel_size = size/88.
	t.outline_size = 0
	t.shaded = false
	t.modulate = col
	t.position = point
	t.rotation.y = angle
	t.double_sided = false
	t.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	add_child(t)
	signs.append(t)

func fence():
	for s in [-1,1]:
		for i in range(-13,13):
			var p := Vector3(49.*s,0,i*8.+4.)
			f.box(p+Vector3.UP*.62,Vector3(.8,1.24,7.89),D if i%2 else S)
			f.box(p+Vector3.UP*1.13,Vector3(.826,.134,7.9),A)
			if i%2:
				f.tube(p,p+Vector3.UP*4.74,.043,D,6)
				for j in 8:
					f.box(p+Vector3(0,1.5+j*.41,0),Vector3(.026,.028,16),D)
		for i in range(-7,7):
			var p := Vector3(i*7.+3.5,0.,s*105.)
			f.box(p+Vector3.UP*.66,Vector3(6.93,1.32,.82),A if i%2 else D)
			f.box(p+Vector3.UP*1.18,Vector3(6.94,.09,.84),W)
		for i in range(-3,4):
			var p := Vector3(s*50.,0.,i*30.)
			f.tube(p,p+Vector3.UP*11.,.125,S,7,.065)
			f.beam(p+Vector3.UP*10.,p+Vector3(-s*2.7,11.76,0),.109,.115,D)
			f.box(p+Vector3(-s*2.82,11.8,0),Vector3(1.7,.21,1.14),D)
			for k in 3: lamps.box(p+Vector3(-s*2.82,11.67,.31*(k-1)),Vector3(1.58,.04,.22),Color("fff2cc"))
		f.flush(self)
		for j in 4:
			var p := Vector3((-37. if j<2 else 37.)+(j%2)*4.-2.,0,s*107.)
			f.tube(p,p+Vector3.UP*8.6,.062,D,7)
			f.box(p+Vector3(1,5.2,0),Vector3(2.,6.8,.05),L if j%2 else A)
			for k in 3: f.box(p+Vector3(1,4.7+k*.69,-s*.05),Vector3(1.51,.246,.046),D,Basis(Vector3.BACK,.36))
	f.flush(self)


func docks():
	for s in [-1,1]:
		for j in range(-7,8):
			var p := Vector3(s*56,0,j*13.4)
			var col: Color = [A,D,T,S][rng.randi()%4]
			var levels := rng.randi_range(1,3)
			for k in levels:
				var at := p+Vector3(0,1.49+k*2.98,0)
				if k>0: col = [Color("c9452e"),D,T,S][rng.randi()%4]
				f.box(at,Vector3(5,2.94,12.43),col)
				for side in [-1,1]:
					f.box(at+Vector3(0,side*1.41,0),Vector3(5.2,.116,12.58),col.lightened(.11))
				for m in 17:
					f.box(at+Vector3(-s*2.512,0,(m-8)*.70),Vector3(.116,2.67,.14),col.darkened(.16))
				if k==levels-1 and j%4==0:
					text3("К Р Е Н   //   17",at+Vector3(-s*2.61,0,0),1.18,-s*PI/2)
		f.flush(self)
		var hub := Vector3(0,0,s*113.)
		f.box(hub+Vector3.UP*5.5,Vector3(58,11,8),D)
		for j in range(-10,11):
			var p := hub+Vector3(j*2.72,0,-s*4.1)
			f.box(p+Vector3.UP*4.8,Vector3(.108,9.61,.14),S)
			for y in 3:
				lamps.box(p+Vector3(1.2,3+y*1.3,0),Vector3(2.16,.85,.042),Color("ffba6b" if (j+y)%5==0 else "576275"))
		f.box(hub+Vector3(0,8.52,-s*4.45),Vector3(57.6,3.8,.45),D)
		text3("17     /     П О Р Т     •     К Р Е Н     /     17",hub+Vector3(0,8.54,-s*4.74),2.87,0. if s<0 else PI,L)
		lamps.box(hub+Vector3(0,6.53,-s*4.61),Vector3(57.6,.15,.13),A)
		f.flush(self)
	for p in [Vector3(-46,0,-138),Vector3(86,0,-72),Vector3(19,0,164),Vector3(-83,0,36)]:
		for s in [-1,1]:
			f.beam(p+Vector3(8*s,0,0),p+Vector3(1.85*s,32,0),1.36,2.1,A)
			f.beam(p+Vector3(1.87*s,32,0),p+Vector3(0,45,0),.88,1.,A)
			f.beam(p+Vector3(0,45,0),p+Vector3(29*s,32,0),.1,.1,D)
		f.box(p+Vector3.UP*31,Vector3(69,1.7,3.1),A)
		f.box(p+Vector3(0,28,0),Vector3(6.2,5.1,4.1),D)
		f.box(p+Vector3(-28,29.3,0),Vector3(8.,3.,5.),S)
		f.box(p+Vector3(0,13,0),Vector3(12,.86,2.7),A)
		for x in [20,21]: f.box(p+Vector3(x,23,0),Vector3(.146,16,.146),D)
		f.box(p+Vector3(20.5,14.6,0),Vector3(3.2,1.3,1.8),D)
		f.flush(self,0,false)

func city():
	for ring in 6:
		for j in 13:
			var angle := TAU*(ring*13+j)/78.
			var dist := rng.randf_range(148.,223.)
			var h := rng.randf_range(14.,54.)
			if j%3==0: h *= 1.46
			var p := Vector3(sin(angle)*dist,0.,cos(angle)*dist)
			var w := rng.randf_range(13.,23.)
			var color: Color = [Color("667883"),Color("c3aea3"),Color("667187"),Color("596b78")][j%4]
			f.box(p+Vector3.UP*h*.5,Vector3(w,h,w),color)
			f.box(p+Vector3.UP*h,Vector3(w*.58,4.,w*.69),color.darkened(.23))
			if j%2==0:
				f.box(p+Vector3.UP*(h+6.),Vector3(.28,11.,.28),D)
				lamps.box(p+Vector3.UP*(h+11.5),Vector3(.43,.58,.43),A)
		var skyline := f.flush(self,0,false)
		skyline.material_override = buildings

func marker(sim):
	gate.visible = sim.timed
	if not gate.visible: return
	var target: Vector2 = sim.checkpoint()
	gate.position = Vector3(target.x,0,target.y)
	gate.rotation.y = atan2(sim.pos.x-target.x,sim.pos.z-target.y)
