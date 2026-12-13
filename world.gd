extends Node3D
const Terminal = preload("res://terminal.gd")
const Person = preload("res://people.gd")
const Fleet = preload("res://fleet.gd")
var stations := []
var model := 0
var riders := []
var connectors := []
var driver: Person
var dial: Label3D
var remote_prop: Node3D
var local_z := 0.0
var remote_open := false
var cab_view := false
var facing := 1
var station_scene := true
var overhead := Node3D.new()
var cabin_lamps := []
var hatch := []
var lifting := false
var portal
var burst := 0.0
var seat_people := []
const INK = "1b2939"
const STEEL = "748390"
const WHITE = "e8e4da"
const RUBY = "c92f30"
const LIGHT = "ffefcc"
const GLASS = "274359"
const TIMBER = "995939"
const NAMES = ["Сосны","Речная","Озёрная"]
const LENGTH = 1440.0
const SPOTS = ["Часовая башня","Белый парус","Ветряки","Маяк"]
const LOCATIONS = [Vector3(32,13,-170),Vector3(-29,4,-497),Vector3(48,21,-918),Vector3(-34,13,-1260)]
var rng := RandomNumberGenerator.new()
var batches := {}
var meshes := {}
var train := Node3D.new()
var doors := []
var pedestrians := []
var blades := []
var environment := Environment.new()
var sun := DirectionalLight3D.new()
var sky_mat := ShaderMaterial.new()


var glass := ShaderMaterial.new()
var lights := []
var clouds := NoiseTexture2D.new()
var ground := NoiseTexture2D.new()
var weather_materials := []
const FINISHES = {
	"748390":1, "788994":1, "a9b5b9":1, "abb1ae":1,
	"315064":2, "304f62":2, "274359":2, "42678a":2,
	"995939":3, "506378":4, "627442":5, "757674":5,
	"898378":5, "99928b":6, "aaa7a1":6
}

func node(parent: Node3D,pos: Vector3) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	return n

func mesh_for(tint: String, kind: int) -> Mesh:
	var key := tint+str(kind)
	if meshes.has(key): return meshes[key]
	var mesh: PrimitiveMesh
	if kind==0:
		mesh = BoxMesh.new()
	elif kind==1:
		var cap := SphereMesh.new()
		cap.radial_segments = 10
		cap.rings = 5
		mesh = cap
	else:
		var pipe := CylinderMesh.new()
		pipe.radial_segments = 12
		pipe.rings = 1
		pipe.height = 1
		if kind==3: pipe.top_radius = 0.035
		mesh = pipe
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.roughness = 0.77
	if tint in [STEEL,WHITE] or tint in Fleet.HULL:
		mat.roughness = 0.365
		mat.metallic = 0.22
	if tint in [LIGHT,"ffb550","f56548","61ffbf","baa2ff"]:
		mat.emission_enabled = true
		mat.emission = Color(tint)
		mat.emission_energy_multiplier = 1.65
	elif tint==STEEL or tint==GLASS:
		mat.metallic = 0.5
		mat.roughness = 0.25
	elif tint in ["99928b","757674","898378","627442",TIMBER,"475464"]:
		mat.albedo_texture = ground
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.25,0.25,0.25)
	if kind==0 and FINISHES.has(tint):
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://finish.gdshader")
		finish.set_shader_parameter("grain",ground)
		finish.set_shader_parameter("pigment",Color(tint))
		finish.set_shader_parameter("surface_id",FINISHES[tint])
		if FINISHES[tint]==6: weather_materials.append(finish)
		mesh.material = finish
	elif kind==1 and tint in ["405b36","688345","8c9747","476840","708444"]:
		var leaf := ShaderMaterial.new()
		leaf.shader = preload("res://leaves.gdshader")
		leaf.set_shader_parameter("tint",Color(tint))
		leaf.set_shader_parameter("noise_tex",clouds)
		mesh.material = leaf
	else:
		mesh.material = mat
	meshes[key] = mesh
	return mesh

func piece(pos: Vector3, size: Vector3, tint: String, kind := 0, rot := Vector3.ZERO):
	var mesh := mesh_for(tint,kind)
	if not batches.has(mesh): batches[mesh] = []
	batches[mesh].append(Transform3D(Basis.from_euler(rot)*Basis.from_scale(size),pos))

func merge(parent: Node3D):
	for mesh in batches:
		var inst := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = batches[mesh].size()
		for i in mm.instance_count: mm.set_instance_transform(i,batches[mesh][i])
		inst.multimesh = mm
		parent.add_child(inst)
	batches.clear()

func mobile(parent: Node3D,pos: Vector3,size: Vector3,tint: String,kind := 0) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh_for(tint,kind)
	item.position = pos
	item.scale = size
	parent.add_child(item)
	return item

func label(parent: Node3D, words: String, pos: Vector3, angle: float, height: float):
	var sign := Label3D.new()
	sign.text = words
	sign.position = pos
	sign.rotation.y = angle
	sign.font_size = 64
	sign.pixel_size = height/64.0
	sign.outline_size = 1
	sign.modulate = Color("fff3db")
	parent.add_child(sign)

func setup():
	rng.seed = 7331
	for tex in [ground,clouds]:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.013 if tex==clouds else 0.22
		noise.fractal_octaves = 5
		tex.noise = noise
		tex.seamless = true
		tex.width = 256
		tex.height = 256
	ground.color_ramp = Gradient.new()
	ground.color_ramp.colors = PackedColorArray([Color("aeaaa6"),Color.WHITE])
	glass.shader = preload("res://pane.gdshader")
	glass.set_shader_parameter("noise_tex",ground)
	sky_mat.shader = preload("res://evening.gdshader")
	sky_mat.set_shader_parameter("clouds",clouds)
	var backdrop := WorldEnvironment.new()
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_mat
	environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_64
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c2d7ff")
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.06
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.975
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.075
	environment.adjustment_saturation = 1.07
	environment.glow_enabled = RenderingServer.get_current_rendering_method()!="gl_compatibility"
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.glow_intensity = 0.39
	environment.glow_strength = 0.77
	environment.glow_hdr_threshold = 1.26
	backdrop.environment = environment
	add_child(backdrop)
	sun.rotation_degrees = Vector3(-13,-146,0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 91
	sun.light_angular_distance = 0.48
	sun.shadow_bias = 0.05
	add_child(sun)
	weather(0)
	add_child(overhead)
	for section in range(-1,21):
		landscape(section)
	for i in 3: platform(i)
	landmarks()
	add_child(train)
	set_train(0)

func set_train(kind: int):
	model = kind
	for lamp in cabin_lamps: lights.erase(lamp)
	cabin_lamps.clear()
	hatch.clear()
	portal = null
	seat_people.clear()
	riders.clear()
	connectors.clear()
	for child in train.get_children():
		train.remove_child(child)
		child.queue_free()
	doors.clear()
	overhead.visible = false
	car()
	merge(train)
	Fleet.cab(self,kind)
	Fleet.cockpit(self)
	for mid in [-11.2,11.2]: Fleet.bridge(self,mid)
	if Fleet.is_field(model): Fleet.magdeck(self)
	else: Fleet.wire_gear(self)
	merge(train)
	for hall in stations: hall.update_board("Озёрная",Fleet.NAMES[model],34)

func step_world(t: float,dt: float,here: int,viewer: Vector3,opened: bool,on_platform: bool):
	var focus := -here*LENGTH if on_platform else train.position.z
	if is_instance_valid(portal): portal.progress(burst)
	for panel in hatch:
		panel[0].position.x = move_toward(panel[0].position.x,panel[1]*(1.415 if lifting else 0.417),4.8*dt)
	for index in stations.size():
		var hall = stations[index]
		hall.active = index==here and absf(focus+index*LENGTH)<76
		hall.visible = absf(focus+index*LENGTH)<300
		hall.animate(t,dt,viewer,opened)
	for rider in seat_people: rider.pose(dt,0)
	driver.pose(dt,0)
	dial.text = "М3    •    "+NAMES[here]
	for panel in connectors:
		var passing: bool = remote_open or absf(local_z-panel[1])<2.1
		panel[0].position.x = move_toward(panel[0].position.x,(1.31 if passing else 0.41)*panel[2],2.65*dt)
	for shell in get_tree().get_nodes_in_group("forward_shell"): shell.visible = not cab_view
	for j in riders.size():
		var human: Person = riders[j]
		if human.fallen>0:
			human.pose(dt,0)
			continue
		var phase := fposmod(t*0.76+j*4.12,12)
		human.position = Vector3(0.308*(-1 if j%2 else 1),0,-24.0+9.4*j+absf(phase-6)-3.0)
		human.rotation.y = lerp_angle(human.rotation.y,PI if phase<6 else 0.0,dt*4.8)
		human.pose(dt,0.75)

func lighting(parent: Node3D, pos: Vector3):
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ffe6bf")
	lamp.position = pos
	lamp.omni_range = 6.35
	lamp.omni_attenuation = 0.94
	parent.add_child(lamp)
	lights.append(lamp)
	if parent==train: cabin_lamps.append(lamp)

func weather(mode: int):
	for m in weather_materials: m.set_shader_parameter("wet",1.0 if mode==2 else 0.0)
	glass.set_shader_parameter("wetness",1.0 if mode==2 else 0.0)
	for lamp in lights: lamp.light_energy = [2.1,2.65,1.85][mode] if lamp.get_parent() is Terminal else [0.78,2.4,1.25][mode]
	sky_mat.set_shader_parameter("zenith",Color(["234673","09132b","78889b"][mode]))
	sky_mat.set_shader_parameter("rim",Color(["fbac7f","51436d","c9d6d8"][mode]))
	sky_mat.set_shader_parameter("daylight",[1.0,0.02,0.14][mode])
	sun.light_energy = [1.13,0.16,0.32][mode]
	sun.light_color = Color(["ffbd83","acc8ff","d3e1ff"][mode])
	environment.ambient_light_energy = [0.35,0.19,0.48][mode]
	environment.fog_density = [0.0023,0.005,0.011][mode]
	environment.fog_light_color = Color(["dfbfa8","242950","b6c1cc"][mode])

func tree(x: float,z: float):
	var h := rng.randf_range(5.2,12.5)
	var p := Vector3(x,-1.7,z)
	for j in 3:
		var a := j*2.1
		var point := Vector3(sin(a)*0.073,0.521,cos(a)*0.073)*h
		piece(p+point,Vector3(h*0.014,h*0.31,h*0.014),"554738",2,Vector3(0.59*cos(a),0,-0.59*sin(a)))
	piece(p+Vector3.UP*h*0.29,Vector3(0.26,h*0.63,0.26),"554738",2)
	var shades := ["405b36","688345","8c9747","476840","708444"]
	for i in 7:
		var offset := Vector3(sin(i*2.36)*h*0.162,h*(0.51+0.063*i),cos(i*2.36)*h*0.149)
		piece(p+offset,Vector3(h*0.348,h*(0.342+0.07*cos(i)),h*0.366),shades[rng.randi_range(0,4)],1)

func house(x: float,z: float):
	var h := rng.randi_range(6,15)
	var id := rng.randi_range(2,27)
	preload("res://district.gd").facade(self,x,z,h,id)
	# Service rooms and recessed balconies break up the long station frontage.
	for j in [-1,1]:
		var sign_x := signf(x)
		for i in range(1,h):
			var p := Vector3(x-sign_x*7.9,i*3.1-1.6,z+j*5.2)
			piece(p,Vector3(1.02,0.12,2.38),"697380")
			piece(p-Vector3(sign_x*0.52,-0.39,0),Vector3(0.095,0.73,2.38),"273846")
			piece(p-Vector3(sign_x*0.52,-0.81,0),Vector3(0.098,0.07,2.38),"9fa2a4")

func landscape(k: int):
	var z := -144.0*k
	var river := k in [3,9,13,18]
	piece(Vector3(-11.15,-1.37,z),Vector3(26.77,0.48,144),"898378")
	for side in [-1,1]:
		for i in 4:
			piece(Vector3(-11.15+side*(13.33+i*0.36),-1.21-i*0.132,z),Vector3(0.51,0.17,144),"757674",0,Vector3(0,0,-0.36*side))
	for offset in [0.0,-8.1,-16.2,-22.3]:
		piece(Vector3(offset,-1.04,z),Vector3(3.55,0.24,144),"757674")
		for rail in [-0.76,0.76]:
			piece(Vector3(offset+rail,-0.758,z),Vector3(0.061,0.154,144),"51423e")
			piece(Vector3(offset+rail,-0.681,z),Vector3(0.097,0.042,144),STEEL)
			piece(Vector3(offset+rail,-0.835,z),Vector3(0.172,0.025,144),"453833")
		for j in 170:
			piece(Vector3(offset,-0.9,z-72+j*0.847),Vector3(2.74,0.12,0.253),"554d49")
	for side in [-1,1]:
		var edge := 6.0 if side>0 else 24.7
		piece(Vector3(side*(120.+edge),-2.05 if river else -1.75,z),Vector3(240,0.22,144),"497f96" if river else "627442")
		if river:
			for j in 90:
				piece(Vector3(side*rng.randf_range(8,78),-1.932,z+rng.randf_range(-72,72)),Vector3(0.12,0.02,rng.randf_range(0.3,3.8)),"a3bdc1")
		else:
			var outer := 24.85 if side<0 else 7.4
			if k in [0,10,20]:
				for j in 3: house(side*rng.randf_range(87,116),z+j*39-43)
			for j in 39:
				var pz := z+rng.randf_range(-72,72)
				var setback := 8.6 if side>0 else 2.7
				if absf(pz+170)>13 and absf(pz+918)>16 and (side<0 or absf(wrapf(pz,-720.0,720.0))>18):
					tree(side*(outer+setback+rng.randf_range(0,34)),pz)
			for j in 23:
				var bush := Vector3(side*(outer+rng.randf_range(0.6,4.8)),-0.94,z-69+j*6.2)
				if side<0 or absf(wrapf(bush.z,-720.0,720.0))>39:
					piece(bush,Vector3(2.82,2.28,6.45),"476840" if j%2 else "688345",1)
			for j in 9:
				var p := Vector3(side*(outer+6.6),-1.5,z-65+16*j)
				if side>0 and absf(wrapf(p.z,-720.0,720.0))<22: continue
				piece(p+Vector3.UP*0.51,Vector3(0.14,1.72,0.163),TIMBER)
				for u in [0.42,0.89]:
					piece(p+Vector3.UP*u,Vector3(0.116,0.096,16.0),"766b5b")
		if k in [1,2,4,5,6,7,8,11,12,14,15,16,17,19]:
			for j in 5:
				var peak := Vector3(side*rng.randf_range(93,143),-10,z-68+j*34)
				piece(peak,Vector3(88,rng.randf_range(37,71),107),"465e52",1)
		elif river:
			for j in 9:
				piece(Vector3(side*82,-3.3,z+j*17-70),Vector3(41,14+8*sin(j),26),"476455",1)
	merge(self)

func landmarks():
	var p: Vector3 = LOCATIONS[0]
	piece(p-Vector3.UP*7,Vector3(7,18,7),"bb7556")
	piece(p+Vector3.UP*5,Vector3(8,8,8),"486c70",3)
	piece(p-Vector3.RIGHT*3.54,Vector3(3.4,0.15,3.4),WHITE,2,Vector3(0,0,PI/2))
	for a in [0.1,2.1]:
		piece(p-Vector3.RIGHT*3.66,Vector3(0.12,2.7,0.11),INK,0,Vector3(a,0,0))
	p = LOCATIONS[1]
	piece(p-Vector3.UP*5.7,Vector3(3,1.7,11),"fcf0d7",1)
	piece(p,Vector3(0.15,13,0.15),INK)
	piece(p+Vector3(0,0,1.8),Vector3(0.12,10,5),WHITE,3)
	piece(p+Vector3(0,-1,-1.5),Vector3(0.14,8,4),"efb065",3)
	for j in 3:
		p = LOCATIONS[2]+Vector3(j*11,0,j*26)
		piece(p-Vector3.UP*11,Vector3(1.5,23,1.5),WHITE,2)
		var rotor := node(self,p-Vector3.RIGHT)
		blades.append(rotor)
		for i in 3:
			var arm := node(rotor,Vector3.ZERO)
			arm.rotation.x = TAU*i/3
			mobile(arm,Vector3.UP*5,Vector3(0.32,11,0.83),WHITE,1)
	p = LOCATIONS[3]
	for i in 6:
		piece(p-Vector3.UP*(i*2.5+1),Vector3(5+i*0.35,2.5,5+i*0.35),RUBY if i%2 else WHITE,2)
	piece(p+Vector3.UP*1.6,Vector3(4,3,4),LIGHT,2)
	piece(p+Vector3.UP*4,Vector3(6,2.3,6),RUBY,3)
	merge(self)

func platform(id: int):
	var z := -LENGTH*id
	for i in [1,2]: preload("res://traffic.gd").island(self,-8.1*i,z,i+1)
	var accent: String = [RUBY,"246b93","288072"][id]
	piece(Vector3(6.6,-0.65,z),Vector3(9.6,1.28,74),"99928b")
	for j in range(-37,37):
		piece(Vector3(6.65,0,z+j),Vector3(9.48,0.02,0.98),"99928b" if j%3 else "aaa7a1")
		for i in 4:
			piece(Vector3(2.42,0.017,z+j+0.25*i),Vector3(0.39,0.02,0.214),"f4bc4c")
	for i in 7: piece(Vector3(3+i*1.25,0.012,z),Vector3(0.014,0.004,73),"6a6561")
	piece(Vector3(2.03,0.021,z),Vector3(0.095,0.01,73),WHITE)
	for s in [-1,1]:
		for i in 6: piece(Vector3(2.4+i*1.72,0.61,z+s*36.22),Vector3(0.078,1.22,0.078),STEEL)
		for y in [0.24,0.78,1.18]: piece(Vector3(6.7,y,z+s*36.22),Vector3(8.7,0.064,0.055),INK)
	for i in range(-12,13):
		if absf(i*3-4)<3.85: continue
		piece(Vector3(11.04,0.65,z+i*3),Vector3(0.07,1.35,0.07),STEEL)
	for j in 5:
		for side in [-1,1]:
			var limit: float = 4+side*3.82
			var width: float = 36-side*limit
			piece(Vector3(11.04,0.22+0.24*j,z+limit+side*width/2),Vector3(0.05,0.045,width),INK)
	piece(Vector3(6.85,4.87,z-4),Vector3(9.5,0.21,39),INK)
	piece(Vector3(6.85,4.73,z-4),Vector3(9.56,0.09,39),accent)
	for j in 36: piece(Vector3(2.45+j*0.25,4.65,z-4),Vector3(0.21,0.1,39),TIMBER)
	for j in range(-3,3):
		var pos := Vector3(8.7,0,z+7*j)
		lighting(self,pos+Vector3(-3.65,4.12,0))
		piece(pos+Vector3.UP*2.35,Vector3(0.27,4.7,0.32),INK)
		piece(pos+Vector3(-1.3,3.8,0),Vector3(3.2,0.18,0.18),INK,0,Vector3(0,0,-0.46))
		piece(pos+Vector3(-2,4.5,0),Vector3(9,0.15,0.28),STEEL)
		piece(pos+Vector3(-3.65,4.4,0),Vector3(3,0.06,0.15),LIGHT)
		if j%2==0:
			for leg in [-1,1]:
				piece(pos+Vector3(0.58,0.24,leg*1.03),Vector3(0.52,0.46,0.09),INK)
			for plank in 5:
				piece(pos+Vector3(0.28+plank*0.128,0.5,0),Vector3(0.115,0.083,2.95),TIMBER)
				piece(pos+Vector3(0.96,0.58+plank*0.11,0),Vector3(0.06,0.09,2.95),TIMBER)
		else:
			piece(pos+Vector3(-0.2,1.83,0),Vector3(0.09,0.73,3.4),accent)
			label(self,NAMES[id],pos+Vector3(-0.26,1.82,0),-PI/2,0.41)
	for j in [-12,9]:
		var sign := Vector3(5.11,3.44,z+j)
		piece(sign,Vector3(4.85,0.97,0.16),INK)
		piece(sign+Vector3(-2,0,0),Vector3(0.83,0.98,0.19),accent)
		for s in [-1,1]:
			piece(sign+Vector3(1.7*s,0.75,0),Vector3(0.035,0.86,0.04),INK)
			label(self,"1",sign+Vector3(-2,0,0.11*s),0 if s==1 else PI,0.52)
			label(self,NAMES[id].to_upper(),sign+Vector3(0.4,0,0.1*s),0 if s==1 else PI,0.48)
	for j in [-30,26,34]:
		var column := Vector3(9,0,z+j)
		piece(column+Vector3.UP*2.9,Vector3(0.11,5.8,0.11),INK,2)
		piece(column+Vector3(-0.85,5.8,0),Vector3(1.84,0.12,0.19),INK)
		piece(column+Vector3(-1.45,5.7,0),Vector3(0.8,0.12,0.34),LIGHT)
	merge(self)
	var hall := Terminal.new()
	add_child(hall)
	hall.build(self,id,accent)
	stations.append(hall)
	for i in 19:
		var human := person(self,i+id)
		pedestrians.append([human,z,4.6+fmod(i*1.41,3.1),rng.randf_range(0.69,1.48),i*6.13])

func person(parent: Node3D,i: int,role := 0) -> Person:
	var human := Person.new()
	parent.add_child(human)
	human.make(i,role)
	return human

func car():
	for j in [-7,0,7]: lighting(train,Vector3(0,2.65,j))
	for coach in range(-1,2):
		var z := coach*22.4
		piece(Vector3(0,-0.215,z),Vector3(3.35,0.43,22),INK)
		piece(Vector3(0,0,z),Vector3(3.24,0.025,22),"475464")
		if Fleet.is_field(model) and coach==0:
			for s in [-1,1]:
				piece(Vector3(0,3.01,s*5.985),Vector3(3.22,0.28,10.03),Fleet.HULL[model])
				piece(Vector3(s*1.235,3.01,0),Vector3(0.75,0.28,1.94),Fleet.HULL[model])
				piece(Vector3(s*0.863,2.855,0),Vector3(0.05,0.039,1.95),Fleet.glow(model))
		else:
			piece(Vector3(0,3.01,z),Vector3(3.22,0.28,22),Fleet.HULL[model])
			piece(Vector3(0,3.15,z),Vector3(3.28,0.41,22),STEEL,1)
		if not Fleet.is_field(model):
			for j in [-6,0,6]:
				piece(Vector3(0,3.32,z+j),Vector3(2,0.31,2.7),STEEL)
				for k in 9: piece(Vector3(0,3.482,z+j+k*0.26-1.04),Vector3(1.74,0.027,0.135),INK)
		for s in [-1,1]:
			var x: float = 1.59*s
			for i in range(-5,6):
				var p := Vector3(x,0,z+i*2)
				if i==0:
					for side in [-1,1]:
						var door := node(train,p)
						mobile(door,Vector3(0,1.38,0),Vector3(0.112,2.75,1),Fleet.PAINT[model])
						mobile(door,Vector3(0,1.75,0),Vector3(0.133,1.17,0.73),INK)
						mobile(door,Vector3(0,1.75,0),Vector3(0.151,1.06,0.62),GLASS)
						doors.append([door,side,z,s])
					piece(p+Vector3.UP*2.85,Vector3(0.17,0.26,2),INK)
					continue
				piece(p+Vector3.UP*0.48,Vector3(0.145,0.96,2),Fleet.HULL[model])
				piece(p+Vector3.UP*0.28,Vector3(0.16,0.24,2),Fleet.PAINT[model])
				piece(p+Vector3.UP*2.61,Vector3(0.145,0.71,2),Fleet.HULL[model])
				piece(p+Vector3.UP*2.37,Vector3(0.155,0.26,2),INK)
				piece(p+Vector3.UP*1.02,Vector3(0.16,0.17,2),INK)
				piece(p+Vector3(0,1.64,0.82),Vector3(0.16,1.29,0.36),INK)
				piece(p+Vector3(0,1.64,-0.93),Vector3(0.16,1.29,0.14),INK)
				piece(p+Vector3(0,2.03,-0.08),Vector3(0.1,0.03,1.56),STEEL)
				if model==4:
					piece(p+Vector3.UP*2.675,Vector3(0.163,0.24,2.0),Fleet.PAINT[model])
				if model==3 or model==5:
					piece(p+Vector3.UP*0.876,Vector3(0.176,0.068,2.0),Fleet.PAINT[model])
				for edge in [0.41,0.51,0.61,0.71]:
					piece(p+Vector3.UP*edge,Vector3(0.166,0.022,1.998),"abb1ae")
				if coach!=-1 or i>=-4:
					var window := MeshInstance3D.new()
					var plane := QuadMesh.new()
					plane.size = Vector2(1.68,1.21)
					plane.material = glass
					window.mesh = plane
					window.rotation.y = PI/2
					window.position = p+Vector3(0,1.66,-0.1)
					train.add_child(window)
					var seat := Vector3(s*0.977,0,z+i*1.84)
					piece(seat+Vector3.UP*0.26,Vector3(0.63,0.52,0.28),STEEL)
					for offset in [-0.258,0.258]:
						var base := seat+Vector3(offset,0,0)
						piece(base+Vector3.UP*0.51,Vector3(0.497,0.156,0.56),Fleet.SEATS[model])
						piece(base+Vector3(0,0.96,0.26*signi(i)),Vector3(0.493,0.92,0.135),Fleet.SEATS[model],0,Vector3(0.09*signi(i),0,0))
						piece(base+Vector3(0,1.35,0.29*signi(i)),Vector3(0.46,0.245,0.214),"668599" if model in [0,2,5] else "c5b493",1)
						piece(base+Vector3(0,0.557,0),Vector3(0.509,0.133,0.586),Fleet.SEATS[model],1)
						for edge in [-1,1]:
							piece(base+Vector3(edge*0.192,0.988,signi(i)*0.20),Vector3(0.105,0.837,0.129),Fleet.SEATS[model],1,Vector3(0.09*signi(i),0,0))
					piece(seat+Vector3(-s*0.53,0.738,0),Vector3(0.068,0.08,0.58),STEEL)
			for j in [-8,8]:
				piece(Vector3(x*0.79,-0.48,z+j),Vector3(0.31,0.66,3.7),"252930")
				for k in [-1,1]: piece(Vector3(x*0.67,-0.46,z+j+k),Vector3(0.8,0.33,0.8),INK,2,Vector3(0,0,PI/2))
			if Fleet.is_field(model) and coach==0:
				for end in [-1,1]: piece(Vector3(0.58*s,2.85,5.96*end),Vector3(0.14,0.04,9.72),LIGHT)
			else: piece(Vector3(0.58*s,2.85,z),Vector3(0.14,0.04,21.7),LIGHT)
			piece(Vector3(1.28*s,2.27,z),Vector3(0.48,0.048,21.6),STEEL)
			for j in [-1.17,1.17]: piece(Vector3(0.57*s,1.43,z+j),Vector3(0.039,2.87,0.039),STEEL,2)
			if coach==1 and s==1:
				piece(Vector3(0,1.39,z+s*10.94),Vector3(3.17,2.8,0.1),WHITE)
				piece(Vector3(0,1.54,z+s*10.94),Vector3(0.98,1.06,0.18),GLASS)
			if not (coach==-1 and s==-1):
				piece(Vector3(0,2.64,z+s*10.94),Vector3(2.13,0.33,0.18),INK)
				label(train,"М3   •   "+Fleet.NAMES[model].to_upper(),Vector3(0,2.64,z+s*10.824),PI if s>0 else 0.0,0.144)
	for j in 6: riders.append(person(train,j+5))
	for row in [-3,-2,1,2,4,5]:
		for coach in [-1,0,1]:
			var rider := person(train,12+row*2+coach)
			rider.position = Vector3(0.76 if row%2==0 else -0.75,-0.30,coach*22.4+row*1.84)
			rider.rotation.y = PI if row>0 else 0
			rider.seated = true
			seat_people.append(rider)
	for i in [3,-6,8,-9]:
		var rider := person(train,i+10)
		rider.position = Vector3(signi(i)*1.23,-0.296,signi(i)*roundf(absf(i)/1.84)*1.84)
		rider.rotation.y = PI if i>0 else 0
		rider.seated = true
		seat_people.append(rider)

func tick(t: float, dt: float, z: float, open: bool):
	train.position.z = z
	train.rotation.y = PI if facing<0 else 0.0
	for d in doors:
		var desired: float = d[2]+d[1]*(1.53 if open and d[3]==facing else 0.5)
		d[0].position.z = move_toward(d[0].position.z,desired,dt*1.55)
	for rotor in blades: rotor.rotation.x = t*0.48
	for data in pedestrians:
		var human: Person = data[0]
		human.visible = absf(data[1]-z)<85
		if not human.visible: continue
		if human.fallen>0:
			human.pose(dt,0)
			continue
		var phase: float = fposmod(t*data[3]+data[4],112)
		var swing := sin(phase*4.4)
		human.position = Vector3(data[2],0.004-absf(swing)*0.02,data[1]+absf(phase-56)-28)
		if human.wave<=0 and human.response<=0 and human.fallen<=0: human.rotation.y = lerp_angle(human.rotation.y,PI if phase<56 else 0.0,minf(dt*8,1))
		if human.fallen>0 or human.wave>0: human.pose(dt,0)
		else: human.pose(dt,data[3])
