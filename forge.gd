extends RefCounted
# Compact vertex-colour batches for static scenery, motorcycle parts and articulated limbs.
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var idx := PackedInt32Array()
static var mats := {}

static func material(kind: int) -> StandardMaterial3D:
	if mats.has(kind): return mats[kind]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.73 if kind==0 else 0.38
	m.metallic = 0.19 if kind==1 else 0.
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if kind==2: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mats[kind] = m
	return m

func flush(parent: Node3D,kind:=0,casts:=true) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	if v.is_empty(): return obj
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_COLOR] = c
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material(kind))
	obj.mesh = mesh
	if not casts: obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(obj)
	v = PackedVector3Array()
	n = PackedVector3Array()
	c = PackedColorArray()
	idx = PackedInt32Array()
	return obj

func quad(a: Vector3,b: Vector3,d: Vector3,e: Vector3,color: Color,normal := Vector3.ZERO):
	var k := v.size()
	if normal.is_zero_approx(): normal = (b-a).cross(d-a).normalized()
	v.append_array(PackedVector3Array([a,b,d,e]))
	n.append_array(PackedVector3Array([normal,normal,normal,normal]))
	c.append_array(PackedColorArray([color,color,color,color]))
	idx.append_array(PackedInt32Array([k,k+2,k+1,k,k+3,k+2]))

func box(p: Vector3,size: Vector3,tint: Color,rot:=Basis.IDENTITY):
	var h := size*0.5
	for i in 3:
		var j := (i+1)%3
		var l := (i+2)%3
		var u := rot[j]*h[j]
		var w := rot[l]*h[l]
		for s in [-1,1]:
			var center: Vector3 = p+rot[i]*h[i]*s
			quad(center-u*s-w,center+u*s-w,center+u*s+w,center-u*s+w,tint,rot[i]*s)

static func between(a: Vector3,b: Vector3) -> Basis:
	var up := (b-a).normalized()
	if up.is_zero_approx(): return Basis.IDENTITY
	var right := up.cross(Vector3.BACK if absf(up.z)<0.91 else Vector3.RIGHT).normalized()
	return Basis(right,up,right.cross(up))

func beam(a: Vector3,b: Vector3,width: float,depth: float,col: Color):
	box((a+b)*0.5,Vector3(width,a.distance_to(b),depth),col,between(a,b))

func tube(a: Vector3,b: Vector3,r: float,col: Color,sides:=10,end:=-1.):
	if end<0: end = r
	var base := between(a,b)
	var start := v.size()
	for i in sides:
		var angle := TAU*i/sides
		var normal := base.x*cos(angle)+base.z*sin(angle)
		var k := start+i*2
		var j := start+((i+1)%sides)*2
		v.append(a+r*normal)
		v.append(b+end*normal)
		n.append(normal)
		n.append(normal)
		c.append(col)
		c.append(col)
		idx.append_array(PackedInt32Array([k,j,k+1,j,j+1,k+1]))
		if i>=2:
			idx.append_array(PackedInt32Array([start,k,k-2,start+1,k-1,k+1]))

func oval(p: Vector3,r: Vector3,col: Color,rot:=Basis.IDENTITY,sides:=14,rings:=9):
	var start := v.size()
	for i in rings+1:
		var f := PI*(float(i)/rings-0.5)
		for j in sides:
			var a := TAU*j/sides
			var norm := Vector3(cos(a)*cos(f),sin(f),sin(a)*cos(f))
			v.append(p+rot*(norm*r))
			n.append(rot*(norm/r).normalized())
			c.append(col)
			var k := start+i*sides+j
			var l := start+i*sides+(j+1)%sides
			if i>0: idx.append_array(PackedInt32Array([k-sides,l-sides,k,k,l-sides,l]))

func ring(p: Vector3,rad: float,r: float,width: float,col: Color,count:=40,sides:=9,rot:=Basis.IDENTITY):
	var start := v.size()
	for i in count:
		var a := TAU*i/count
		var unit := Vector3(0,cos(a),sin(a))
		for j in sides:
			var b := TAU*j/sides
			v.append(p+rot*(unit*(rad+r*cos(b))+Vector3.RIGHT*width*sin(b)))
			n.append(rot*(unit*cos(b)+Vector3.RIGHT*sin(b)))
			c.append(col)
			var k := start+i*sides+j
			var l := start+i*sides+(j+1)%sides
			var next := ((i+1)%count-i)*sides
			idx.append_array(PackedInt32Array([k,k+next,l,l,k+next,l+next]))

# Rows describe a tapered body along local Z, with a bevel on all four corners.
func shell(rows: Array,col: Color):
	var prev := PackedVector3Array()
	for row in rows:
		var x: float = row[3]
		var y: float = (row[1]+row[2])*0.5
		var h: float = (row[2]-row[1])*0.5
		var pts := PackedVector3Array()
		for q in [Vector2(1,-0.5),Vector2(1,0.5),Vector2(0.61,1),Vector2(-0.61,1),Vector2(-1,0.5),Vector2(-1,-0.5),Vector2(-0.61,-1),Vector2(0.61,-1)]:
			pts.append(Vector3(q.x*x,y+q.y*h,row[0]))
		if not prev.is_empty():
			for j in 8:
				var k := (j+1)%8
				quad(prev[j],prev[k],pts[k],pts[j],col)
		if row==rows[0] or row==rows[-1]:
			for j in range(1,7): quad(pts[0],pts[j],pts[j+1],pts[0],col,Vector3.FORWARD if row==rows[0] else Vector3.BACK)
		prev = pts
