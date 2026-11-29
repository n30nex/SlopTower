extends RefCounted
## Bakes an individual furnishing set into one indexed surface. Shared primitive
## arrays are only used while authoring the room, never as scene nodes.
const MATTE := 0
const METAL := 1
const GLAZE := 2
const LIT := 3
const SOFT_LIGHT := 4

static var cube: Array = []
static var sphere: Array = []
static var cones := {}
var surface := SurfaceTool.new()
var motion := 0
var pivot := Vector2.ZERO

func _init():
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if cube.is_empty():
		cube = BoxMesh.new().get_mesh_arrays()
		var ball := SphereMesh.new()
		ball.radius = .5
		ball.height = 1.0
		ball.radial_segments = 14
		ball.rings = 6
		sphere = ball.get_mesh_arrays()

func joint(kind := 0, center := Vector2.ZERO):
	motion = kind
	pivot = center

func paint(ink: Color, finish: int):
	surface.set_color(ink)
	surface.set_uv(Vector2(motion,finish))
	surface.set_uv2(pivot)

func geometry(arrays: Array, xf: Transform3D, ink: Color, finish: int):
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normal_basis := xf.basis.inverse().transposed()
	paint(ink,finish)
	for i in indices:
		surface.set_normal((normal_basis*normals[i]).normalized())
		surface.add_vertex(xf*vertices[i])

func box(x: float, y: float, z: float, w: float, h: float, d: float, ink: Color, finish := MATTE):
	geometry(cube,Transform3D(Basis.from_scale(Vector3(w,h,d)),Vector3(x,y,z)),ink,finish)

func orb(at: Vector3, size: Vector3, ink: Color, finish := MATTE):
	geometry(sphere,Transform3D(Basis.from_scale(size),at),ink,finish)

func cone(a: Vector3, b: Vector3, r0: float, r1: float, ink: Color, finish := MATTE, sides := 12):
	var edge := b-a
	var radius := maxf(r0,r1)
	var key := Vector3i(roundi(r0/radius*1000),roundi(r1/radius*1000),sides)
	if not cones.has(key):
		var form := CylinderMesh.new()
		form.bottom_radius = key.x*.001
		form.top_radius = key.y*.001
		form.height = 1.0
		form.rings = 0
		form.radial_segments = sides
		cones[key] = form.get_mesh_arrays()
	var basis := Basis(Quaternion(Vector3.UP,edge.normalized()))*Basis.from_scale(Vector3(radius,edge.length(),radius))
	geometry(cones[key],Transform3D(basis,(a+b)*.5),ink,finish)

func rail(a: Vector3, b: Vector3, radius: float, ink: Color, finish := MATTE, sides := 8):
	cone(a,b,radius,radius,ink,finish,sides)

func upright(x: float, z: float, bottom: float, top: float, r0: float, r1: float, ink: Color, finish := MATTE):
	cone(Vector3(x,bottom,z),Vector3(x,top,z),r0,r1,ink,finish)

func disk(x: float, y: float, z: float, radius: float, depth: float, ink: Color, finish := MATTE):
	rail(Vector3(x,y,z-depth*.5),Vector3(x,y,z+depth*.5),radius,ink,finish,24)

func triangle(a: Vector3, b: Vector3, c: Vector3, normal: Vector3):
	surface.set_normal(normal)
	surface.add_vertex(a)
	if (b-a).cross(c-a).dot(normal) > 0.0:
		surface.add_vertex(c)
		surface.add_vertex(b)
	else:
		surface.add_vertex(b)
		surface.add_vertex(c)

func panel(profile: PackedVector2Array, z: float, depth: float, ink: Color, finish := MATTE):
	var order := Geometry2D.triangulate_polygon(profile)
	var back := z-depth*.5
	var front := z+depth*.5
	var clockwise := Geometry2D.is_polygon_clockwise(profile)
	paint(ink,finish)
	for i in range(0,order.size(),3):
		var a := profile[order[i]]
		var b := profile[order[i+1]]
		var c := profile[order[i+2]]
		triangle(Vector3(a.x,a.y,front),Vector3(b.x,b.y,front),Vector3(c.x,c.y,front),Vector3.BACK)
		triangle(Vector3(a.x,a.y,back),Vector3(b.x,b.y,back),Vector3(c.x,c.y,back),Vector3.FORWARD)
	for i in profile.size():
		var p := profile[i]
		var q := profile[(i+1)%profile.size()]
		var n := Vector3(q.y-p.y,p.x-q.x,0).normalized()
		if clockwise: n = -n
		var a := Vector3(p.x,p.y,front)
		var b := Vector3(q.x,q.y,front)
		var c := Vector3(q.x,q.y,back)
		var d := Vector3(p.x,p.y,back)
		triangle(a,b,c,n)
		triangle(a,c,d,n)

func plaque(x: float, y: float, z: float, w: float, h: float, d: float, corner: float, ink: Color, finish := MATTE):
	var points := PackedVector2Array()
	var radius := minf(corner,minf(w,h)*.49)
	for quadrant in 4:
		var ax := x+(w*.5-radius)*([1,-1,-1,1][quadrant] as int)
		var ay := y+(h*.5-radius)*([1,1,-1,-1][quadrant] as int)
		for step in 4:
			var angle := (quadrant+step/3.0)*PI*.5
			points.append(Vector2(ax+radius*cos(angle),ay+radius*sin(angle)))
	panel(points,z,d,ink,finish)

func finish(material: Material) -> ArrayMesh:
	surface.index()
	var mesh := surface.commit()
	mesh.surface_set_material(0,material)
	return mesh
