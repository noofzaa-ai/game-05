extends RefCounted
## One vertex-colour surface per static batch, in metres. Local +Z faces the square.
const Style := preload("res://client/draw_style/draw_style.gd")
const Ink := preload("res://client/ink_style.gd")
const Lod := preload("res://client/mesh_lod.gd")
const SUN := Vector3(0.56, 0.87, -0.38)
var frame := Transform3D.IDENTITY
var surface := SurfaceTool.new()


func _init() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	surface.set_normal(frame.basis * n)
	surface.set_color(color)
	for p in [a, b, c]:
		surface.add_vertex(frame * p)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(a, b, c, color)
	triangle(a, c, d, color)


func box(center: Vector3, size: Vector3, color: Color, tilt := 0.0) -> void:
	var saved := frame
	frame *= Transform3D(Basis(Vector3.RIGHT, tilt), center)
	var h := size * 0.5
	for i in 3:
		var a := Vector3.ZERO
		var b := Vector3.ZERO
		var c := Vector3.ZERO
		a[i] = h[i]
		b[(i+1)%3] = h[(i+1)%3]
		c[(i+2)%3] = h[(i+2)%3]
		quad(a-b-c, a-b+c, a+b+c, a+b-c, color)
		quad(-a-b-c, -a+b-c, -a+b+c, -a-b+c, color)
	frame = saved


func drum(center: Vector3, bottom: float, top: float, height: float, color: Color, sides := 16, other := Color.TRANSPARENT) -> void:
	var cap := center + Vector3.UP * height
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.DOWN, TAU*i/sides)
		var b := Vector3.RIGHT.rotated(Vector3.DOWN, TAU*(i+1)/sides)
		var paint := other if other.a > 0 and a.x + b.x < 0 else color
		triangle(center+a*bottom, center+b*bottom, cap+b*top, paint)
		if top > 0:
			triangle(center+a*bottom, cap+b*top, cap+a*top, paint)
			triangle(cap, cap+a*top, cap+b*top, paint)


func finish(parent: Node3D, label: String, outline := true, shadow := true) -> MeshInstance3D:
	surface.index()
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := surface.commit()
	node.mesh = Lod.with_lods(mesh)
	# These batches are unique. Drop the helper's source cache (can reference itself).
	mesh.remove_meta(Lod.META)
	var ink := ShaderMaterial.new()
	ink.shader = Style.WORLD_SHADER
	ink.set_shader_parameter("use_vertex_color", true)
	ink.set_shader_parameter("sun_direction", SUN.normalized())
	node.material_override = ink
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("toon_prepared", true)
	parent.add_child(node)
	if outline:
		var pen := ShaderMaterial.new()
		pen.shader = Style.BRUSH_SHADER
		pen.set_shader_parameter("width", 0.035)
		pen.set_shader_parameter("min_pixels", 0.85)
		pen.set_shader_parameter("max_pixels", 3.0)
		var hull := MeshInstance3D.new()
		hull.name = "InkBrush"
		hull.mesh = Ink.outline_mesh(node.mesh)
		hull.material_override = pen
		hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hull.set_meta("toon_prepared", true)
		node.add_child(hull)
	return node


# Thin painted details use a single face instead of an outlined solid.
func panel(p: Vector3, w: float, h: float, color: Color, roll := 0.0) -> void:
	var a := Vector3.RIGHT.rotated(Vector3.BACK, roll) * w/2
	var b := Vector3.UP.rotated(Vector3.BACK, roll) * h/2
	quad(p-a-b,p-a+b,p+a+b,p+a-b,color)


func beam(a: Vector3, b: Vector3, width: float, paint: Color) -> void:
	var old := frame
	frame *= Transform3D(Basis(Quaternion(Vector3.UP, a.direction_to(b))), (a+b)/2)
	box(Vector3.ZERO, Vector3(width,a.distance_to(b),width), paint)
	frame = old


func leaf_ball(p: Vector3, size: Vector3, paint: Color, count := 7) -> void:
	for i in count:
		var a := p + Vector3.RIGHT.rotated(Vector3.DOWN, TAU*i/count)*size
		var b := p + Vector3.RIGHT.rotated(Vector3.DOWN, TAU*(i+1)/count)*size
		triangle(a,b,p+Vector3.UP*size.y,paint)
		triangle(b,a,p-Vector3.UP*size.y,paint.darkened(0.12))
