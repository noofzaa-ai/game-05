extends RefCounted
## West landmark. The painted Tripo body and the two roof colors are independent meshes.
const Batch := preload("res://client/hub_sky/block_mesh.gd")
const BODY := "res://art/maps/hub_sky/card_hall_body.glb"
const EAVE := 5.19
const RADIUS := 4.32
const RISE := 3.09
const SLICES := 18
const COURSES := 10


static func place(art: Node3D, frame: Transform3D) -> bool:
	var scene := load(BODY) as PackedScene
	if scene == null:
		return false
	var hall := Node3D.new()
	hall.name = "CardHall"
	hall.transform = frame
	art.add_child(hall)
	var base := scene.instantiate()
	for child in base.find_children("*", "MeshInstance3D", true, false):
		_paint_body(child)
	if base is MeshInstance3D:
		_paint_body(base)
	hall.add_child(base)
	_half(hall, true)
	_half(hall, false)
	var trim := Batch.new()
	trim.drum(Vector3.UP*(EAVE-0.20), RADIUS+0.10, RADIUS+0.12, 0.20, Color("273f57"), 36)
	trim.drum(Vector3.UP*EAVE, RADIUS+0.11, RADIUS+0.01, 0.08, Color("c8a664"), 36)
	for angle in [0.0, PI]:
		for j in COURSES-1:
			var a := _point(angle, j)
			var b := _point(angle, j+1)
			# The visible joint is narrow and follows the dome to the finial.
			trim.beam(a,b,0.037,Color("4d3d36"))
	trim.drum(Vector3.UP*(EAVE+RISE-0.10),0.37,0.24,0.18,Color("b08c51"),12)
	trim.leaf_ball(Vector3.UP*(EAVE+RISE+0.16), Vector3(0.15,0.28,0.15), Color("e7bb57"),10)
	trim.finish(hall,"CorniceAndFinial",false)
	return true


static func _paint_body(wall: MeshInstance3D) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = Batch.Style.WORLD_SHADER
	paint.set_shader_parameter("sun_direction", Batch.SUN.normalized())
	var original := wall.mesh.surface_get_material(0) as BaseMaterial3D
	if original != null and original.albedo_texture != null:
		paint.set_shader_parameter("use_texture", true)
		paint.set_shader_parameter("albedo_tex", original.albedo_texture)
	paint.set_shader_parameter("grain_strength", 0.028)
	paint.set_shader_parameter("wash_strength", 0.065)
	wall.material_override = paint
	wall.set_meta("toon_prepared", true)


static func _point(angle: float, j: int) -> Vector3:
	var pitch := float(j)*PI/(2.0*COURSES)
	var r := RADIUS*cos(pitch)
	return Vector3(r*sin(angle),EAVE+RISE*sin(pitch),r*cos(angle))


static func _half(parent: Node3D, gold: bool) -> void:
	var shell := Batch.new()
	# From the square: golden left half, cool silver right half. No blending across the joint.
	var first := -PI if gold else 0.0
	var paint := Color("dd962a") if gold else Color("a8bed5")
	var highlight := Color("f9cf6d") if gold else Color("ebf5ff")
	for i in SLICES:
		var a := first+PI*i/SLICES
		var b := first+PI*(i+1)/SLICES
		for j in COURSES:
			var tint := paint.lerp(highlight, 0.11 + j*0.036 + (0.21 if i%3==0 else 0.0))
			var p := _point(a,j)
			var q := _point(b,j)
			var r := _point(b,j+1)
			if j == COURSES-1:
				shell.triangle(p,r,q,tint)
			else:
				shell.quad(p,_point(a,j+1),r,q,tint)
			if i%3 == 0 and j<COURSES-1:
				var offset := Vector3(sin(a),0,cos(a))*0.035
				shell.beam(p+offset,_point(a,j+1)+offset,0.049,highlight.lerp(paint,0.36))
	shell.finish(parent,"DomeGold" if gold else "DomeSilver",false)
