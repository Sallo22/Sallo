extends Node3D
var shards := []
var metal: StandardMaterial3D
var burst := 0.0

func build(color: Color):
	metal = StandardMaterial3D.new()
	metal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	metal.metallic = 0.33
	metal.roughness = 0.16
	metal.emission_enabled = true
	metal.emission = color
	metal.emission_energy_multiplier = 0.5
	metal.albedo_color = Color(color,0.54)
	var points := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 479
	for i in 6:
		var row := []
		for j in 5:
			var jitter_x := rng.randf_range(-0.129,0.129) if j>0 and j<4 else 0.
			var jitter_z := rng.randf_range(-0.112,0.112) if i>0 and i<5 else 0.
			row.append(Vector3(j*0.414-0.828+jitter_x,0,i*0.375-0.9375+jitter_z))
		points.append(row)
	for i in 5:
		for j in 4:
			var a: Vector3 = points[i][j]
			var b: Vector3 = points[i+1][j]
			var c: Vector3 = points[i][j+1]
			var d: Vector3 = points[i+1][j+1]
			for tri in [[a,b,c],[b,d,c]]:
				var o: Vector3 = (tri[0]+tri[1]+tri[2])/3
				var patch := SurfaceTool.new()
				patch.begin(Mesh.PRIMITIVE_TRIANGLES)
				patch.set_material(metal)
				for v in tri: patch.add_vertex((v-o)*0.989)
				patch.generate_normals()
				var mesh := MeshInstance3D.new()
				mesh.mesh = patch.commit()
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mesh)
				mesh.position = o
				var spin := Vector3(rng.randf_range(-4,4),rng.randf_range(-5,5),rng.randf_range(-8,8))
				shards.append([mesh,o,spin,rng.randf_range(0.65,2.38)])

func progress(f: float):
	if is_equal_approx(f,burst): return
	burst = f
	visible = f<0.99
	for entry in shards:
		var tile: Node3D = entry[0]
		var orig: Vector3 = entry[1]
		tile.rotation = entry[2]*f
		tile.position = orig*(1.0+f*2.7)+Vector3.UP*(f*entry[3]-f*f*0.31)
		tile.scale = Vector3.ONE*maxf(0.01,1.-f*f)
