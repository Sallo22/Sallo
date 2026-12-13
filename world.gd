extends Node3D

const INK = "182539"
const IVORY = "eee5d6"
const ORANGE = "ff5b30"
const MINT = "4fe5cc"
var blocks := {}
var walkers := []
var carriage: Node3D
var doors := []
var rings := []
var hands := []
var sun := DirectionalLight3D.new()
var sky := ProceduralSkyMaterial.new()
var environment := Environment.new()
var rng := RandomNumberGenerator.new()

func box(parent: Node3D, pos: Vector3, size: Vector3, tint: String, fixed := true) -> Node3D:
	if fixed:
		if not blocks.has(tint):
			blocks[tint] = []
		blocks[tint].append(Transform3D(Basis.from_scale(size), pos))
		return self
	var part := MeshInstance3D.new()
	part.mesh = cube(tint)
	part.scale = size
	part.position = pos
	parent.add_child(part)
	return part

func cube(tint: String) -> BoxMesh:
	var mesh := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	if tint in [MINT, "ffdd94", "ff6746"]:
		mat.emission_enabled = true
		mat.emission = Color(tint)
	mesh.material = mat
	return mesh

func batch(parent: Node3D):
	for tint in blocks:
		var instances := MultiMeshInstance3D.new()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = cube(tint)
		multi.instance_count = blocks[tint].size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, blocks[tint][i])
		instances.multimesh = multi
		parent.add_child(instances)
	blocks.clear()

func signboard(parent: Node3D, title: String, pos: Vector3, angle := 0.0, px := 0.015):
	var label := Label3D.new()
	label.text = title
	label.position = pos
	label.rotation.y = angle
	label.pixel_size = px
	label.font_size = 48
	label.outline_size = 2
	parent.add_child(label)

func construct(camera: Camera3D):
	rng.seed = 713
	var world := WorldEnvironment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky
	sky.sky_top_color = Color("416ab0")
	sky.sky_horizon_color = Color("ffbf92")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("d7e4ff")
	environment.ambient_light_energy = 0.8
	environment.fog_enabled = true
	environment.fog_density = 0.006
	environment.fog_light_color = Color("ffccaa")
	world.environment = environment
	add_child(world)
	sun.rotation_degrees = Vector3(-26,-55,0)
	sun.light_color = Color("ffdaa6")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55
	add_child(sun)
	box(self,Vector3(0,-1.5,-300),Vector3(230,0.5,840),"607556")
	for x in [-0.76,0.76]:
		box(self,Vector3(x,-1,-300),Vector3(0.13,0.18,810),"687484")
	for i in range(-60,665):
		box(self,Vector3(0,-1.17,-i),Vector3(2.6,0.15,0.28),"534540")
	for side in [-1,1]:
		for i in range(-3,34):
			var x: float = side * rng.randf_range(29,55)
			var z := float(-20*i)
			var floors := rng.randi_range(4,13)
			box(self,Vector3(x,1.5*floors-1,z),Vector3(12,3*floors,17),[IVORY,"c39177","9a9da7","c7b598"][i%4])
			for floor_id in floors:
				for col in 6:
					var window_tint := "ffdd94" if rng.randf()<0.24 else "46576e"
					box(self,Vector3(x-side*6.02,0.6+floor_id*3,z+col*2.7-6.75),Vector3(0.1,1.55,1.6),window_tint)
			for j in 3:
				var p := Vector3(side*rng.randf_range(14,24),1,z+j*6)
				box(self,p,Vector3(0.35,4,0.35),"614539")
				box(self,p+Vector3.UP*2.9,Vector3(3,rng.randf_range(3,6),3),"437563" if j else "879443")
	for stop in 2:
		station(stop)
	batch(self)
	build_train()
	for side in [-1,1]:
		var hand := Node3D.new()
		camera.add_child(hand)
		hands.append(hand)
		box(hand,Vector3(0,0,0.12),Vector3(0.12,0.13,0.32),INK,false)
		box(hand,Vector3.ZERO,Vector3(0.13,0.13,0.1),MINT if side<0 else "ff6746",false)
		for j in 4:
			box(hand,Vector3((j-1.5)*0.03,0,-0.09),Vector3(0.027,0.081,0.105),"32465c",false)
		box(hand,Vector3(-side*0.07,0.03,-0.05),Vector3(0.04,0.054,0.09),INK,false)

func station(index: int):
	var z := -600.0*index
	var accent := ORANGE if index==0 else "266ca5"
	var title := "СОСНЫ" if index==0 else "ОЗЁРНАЯ"
	box(self,Vector3(6,-0.62,z),Vector3(8.4,1.24,62),"a6a4a0")
	box(self,Vector3(2.26,0.014,z),Vector3(0.32,0.03,62),"ffbe49")
	for i in range(-15,16):
		box(self,Vector3(6,0.005,z+i*2),Vector3(8.3,0.01,0.027),"736e72")
	box(self,Vector3(6,4.55,z),Vector3(9,0.32,42),INK)
	box(self,Vector3(6,4.32,z),Vector3(9,0.15,42),accent)
	for i in range(-3,4):
		box(self,Vector3(9.8,2,z+i*6),Vector3(0.33,4.6,0.35),INK)
		box(self,Vector3(5,4.2,z+i*6),Vector3(4,0.06,0.15),"ffdd94")
		if i%2==0:
			box(self,Vector3(9.6,0.5,z+i*6),Vector3(0.8,0.18,3),"955f42")
			box(self,Vector3(9.8,0.25,z+i*6),Vector3(0.35,0.5,2),INK)
	for side in [-1,1]:
		box(self,Vector3(6,3.47,z+side*7),Vector3(5,1.05,0.15),INK)
		signboard(self,title,Vector3(6,3.46,z+side*6.91),PI if side>0 else 0.0)
	for i in 12:
		var person := Node3D.new()
		add_child(person)
		var jacket: String = ["cc5447","354963","ffb637","388978","6c506c",IVORY][i%6]
		var skin: String = ["e6af86","af7453","f2c7a2"][i%3]
		person.scale = Vector3.ONE*rng.randf_range(0.85,1.12)
		for side in [-1,1]:
			box(person,Vector3(side*0.116,0.39,0),Vector3(0.17,0.78,0.21),INK,false)
			box(person,Vector3(side*0.29,1,0),Vector3(0.13,0.62,0.2),jacket,false)
		box(person,Vector3(0,1.08,0),Vector3(0.47,0.66,0.31),jacket,false)
		box(person,Vector3(0,1.6,0),Vector3(0.34,0.38,0.34),skin,false)
		box(person,Vector3(0,1.78,0),Vector3(0.37,0.12,0.38),"493538",false)
		box(person,Vector3(0,1.12,-0.21),Vector3(0.36,0.47,0.18),"41445b",false)
		walkers.append([person,z,4.1+(i%5)*1.12,rng.randf_range(0.65,1.6),i*4.8])

func build_train():
	carriage = Node3D.new()
	add_child(carriage)
	box(carriage,Vector3(0,-0.34,0),Vector3(3.4,0.65,38),INK)
	box(carriage,Vector3(0,3.12,0),Vector3(3.45,0.25,38),IVORY)
	for side in [-1,1]:
		var x: float = side*1.65
		for i in range(-9,10):
			if i==0: continue
			box(carriage,Vector3(x,0.54,i*2),Vector3(0.12,1.08,2),IVORY)
			box(carriage,Vector3(x,0.78,i*2),Vector3(0.14,0.19,2),ORANGE)
			box(carriage,Vector3(x,2.7,i*2),Vector3(0.12,0.64,2),INK)
			box(carriage,Vector3(x,1.73,i*2+0.9),Vector3(0.13,1.3,0.2),INK)
			box(carriage,Vector3(side*1.27,0.53,i*2),Vector3(0.63,0.2,1.78),"38678a")
			box(carriage,Vector3(side*1.51,0.94,i*2),Vector3(0.14,0.79,1.78),"38678a")
			box(carriage,Vector3(side*0.85,2.96,i*2),Vector3(0.12,0.05,1.75),"ffdd94")
		doors.append(box(carriage,Vector3(1.65,1.5,side*1.6),Vector3(0.16,3,1),ORANGE,false))
		box(carriage,Vector3(0,0.48,side*19),Vector3(3.4,0.96,0.18),ORANGE)
		box(carriage,Vector3(0,2.76,side*19),Vector3(3.4,0.53,0.18),INK)
		signboard(carriage,"PULSE   /   01",Vector3(0,2.76,side*18.88),0.0 if side<0 else PI,0.009)
	batch(carriage)
	for i in 2:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.32
		torus.outer_radius = 0.39
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(MINT if i==0 else "ff6746")
		torus.material = mat
		ring.mesh = torus
		ring.rotation.x = PI/2
		carriage.add_child(ring)
		rings.append(ring)

func animate(t: float, z: float, opened: bool):
	carriage.position.z = z
	for i in 2:
		doors[i].position.z = move_toward(doors[i].position.z,(1.6 if opened else 0.5)*(2*i-1),0.045)
	for data in walkers:
		var person: Node3D = data[0]
		var phase: float = fposmod(t*data[3]+data[4],88)
		person.position = Vector3(data[2],abs(sin(t*5*data[3]))*0.04,data[1]+abs(phase-44)-22)
		person.rotation.y = PI if phase<44 else 0.0
		for j in 4:
			person.get_child(j).rotation.x = sin(t*5*data[3])*[0.26,-0.32,-0.26,0.32][j]

func sparks(eye: Camera3D, side: int):
	var burst := CPUParticles3D.new()
	burst.amount = 22
	burst.lifetime = 0.34
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.direction = Vector3(0,1,0)
	burst.spread = 155
	burst.initial_velocity_min = 0.6
	burst.initial_velocity_max = 2.8
	burst.gravity = Vector3(0,-5,0)
	burst.mesh = cube("ffdd94")
	burst.scale_amount_min = 0.007
	burst.scale_amount_max = 0.023
	burst.local_coords = true
	burst.position = Vector3((2*side-1)*0.45,0,-0.98)
	eye.add_child(burst)
	burst.finished.connect(burst.queue_free)
	burst.emitting = true
