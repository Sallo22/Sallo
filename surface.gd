extends RefCounted

# A profile ring consists of height, half width, depth and optional forward shift.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
static var painted: StandardMaterial3D

func power(a: float,k: float) -> float:
	return signf(a)*pow(absf(a),k)

func ring_point(row: Array, angle: float, curve: float) -> Vector3:
	var z0: float = row[3] if row.size()>3 else 0.0
	return Vector3(row[1]*power(sin(angle),curve),row[0],z0+row[2]*power(cos(angle),curve))

func shape(at: Vector3, rows: Array, color: String, rot := Vector3.ZERO, sides := 14, curve := 1.0):
	var first := vertices.size()
	var basis := Basis.from_euler(rot)
	var tint := Color(color)
	var min_y: float = rows[0][0]
	var max_y: float = rows[-1][0]
	for i in rows.size():
		var lower: Array = rows[maxi(i-1,0)]
		var upper: Array = rows[mini(i+1,rows.size()-1)]
		for j in sides:
			var a := TAU*j/sides
			var across := ring_point(rows[i],a+0.006,curve)-ring_point(rows[i],a-0.006,curve)
			var along := ring_point(upper,a,curve)-ring_point(lower,a,curve)
			var n := across.cross(along).normalized()
			vertices.append(at+basis*ring_point(rows[i],a,curve))
			normals.append(basis*n)
			var normal := basis*n
			var h := inverse_lerp(min_y,max_y,rows[i][0])
			var fabric := 0.78+0.16*h+normal.y*0.16+normal.x*0.037
			var sculpt := 1.0-0.09*pow(absf(sin(a)),4.0)
			var value := clampf(fabric*sculpt,0.56,1.08)
			colors.append(Color(tint.r*value,tint.g*value,tint.b*(value+0.031)))
			if i>0:
				var p := first+(i-1)*sides+j
				var q := first+(i-1)*sides+(j+1)%sides
				indices.append_array(PackedInt32Array([p,p+sides,q,q,p+sides,q+sides]))

func oval(at: Vector3, radius: Vector3, color: String, rot := Vector3.ZERO, sides := 10):
	var rows := []
	for i in 7:
		var theta := (i/6.0-0.5)*3.131
		rows.append([sin(theta)*radius.y,cos(theta)*radius.x,cos(theta)*radius.z])
	shape(at,rows,color,rot,sides)

func finish() -> ArrayMesh:
	if painted==null:
		painted = StandardMaterial3D.new()
		painted.vertex_color_use_as_albedo = true
		painted.vertex_color_is_srgb = true
		painted.roughness = 0.63
		painted.rim_enabled = true
		painted.rim = 0.118
		painted.rim_tint = 0.85
		painted.cull_mode = BaseMaterial3D.CULL_DISABLED
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,painted)
	return mesh
