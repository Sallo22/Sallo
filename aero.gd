extends RefCounted

# Longitudinal loft. The windshield, running lights and skirt are continuous
# material regions on the shell, so their seams follow every profile.
static func signed_power(v: float,k: float) -> float:
	return signf(v)*pow(absf(v),k)

static func point(u: float,theta: float,length: float,curve: float,sport: float) -> Vector3:
	var t := maxf(u,0.0)
	var slope := t*t*(3.0-2.0*t)
	var nose := smoothstep(0.10,1.0,t)
	var lip := pow(maxf(0.0,(t-0.866)/0.134),2.0)
	var tip := sqrt(maxf(0,1.0-lip))
	var high := 1.80-slope*(1.12+0.69*sport)-0.07*t
	var low := -1.74+0.17*nose+0.25*slope
	var width := (1.667-0.22*nose-0.13*t*t*t)*tip
	var r := 0.35+0.21*t+0.25*lip+curve*0.055
	var height := signed_power(cos(theta),r)
	width *= 1.0-maxf(0,height)*0.064*(0.4+t)
	return Vector3(width*signed_power(sin(theta),r),(high+low)*0.5+height*tip*(high-low)*0.5,length*u)

static func build(w,kind: int,length: float,curve: float):
	var sport: float = [0.09,1.0,0.52,0.02,0.93,0.21,0.97,0.78][kind]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	const N := 64
	const M := 48
	for row in M+1:
		var u := 1.0-pow(1.0-float(row)/M,1.56)
		for j in N+1:
			var a := (float(j)/N-0.5)*TAU
			var p := point(u,a,length,curve,sport)
			var along := point(minf(1,u+0.0004),a,length,curve,sport)-point(u-0.0004,a,length,curve,sport)
			var around := point(minf(u,0.9997),a+0.002,length,curve,sport)-point(minf(u,0.9997),a-0.002,length,curve,sport)
			vertices.append(p)
			normals.append(along.cross(around).normalized() if row<M else Vector3.BACK)
			uvs.append(Vector2(u,a))
			if row<M and j<N:
				var p0 := row*(N+1)+j
				var p1 := p0+N+1
				indices.append_array(PackedInt32Array([p0,p0+1,p1,p0+1,p1+1,p1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://aero.gdshader")
	mat.set_shader_parameter("enamel",Color(w.Fleet.HULL[kind]))
	mat.set_shader_parameter("livery",Color(w.Fleet.PAINT[kind]))
	mat.set_shader_parameter("sport",sport)
	mat.set_shader_parameter("clouds",w.clouds)
	shape.surface_set_material(0,mat)
	for s in [-1,1]:
		var cap := MeshInstance3D.new()
		cap.mesh = shape
		w.train.add_child(cap)
		cap.position = Vector3(0,1.37,s*33.4)
		cap.rotation.y = PI if s<0 else 0
		if s<0: cap.add_to_group("forward_shell")
		if s>0:
			w.label(cap,w.Fleet.NAMES[kind].to_upper(),Vector3(0,-0.31-0.346*sport,length+0.063),0.0,0.108)
		var axle := Vector3(0,-0.39,s*(33.45+length*0.25))
		w.piece(axle,Vector3(2.46,0.32,minf(2.62,length*0.88)),"151a22")
		if length>3.5:
			for side in [-1,1]:
				w.piece(axle+Vector3(side*1.03,-0.02,0),Vector3(0.63,0.16,0.63),"1d252b",2,Vector3(0,0,PI/2))
