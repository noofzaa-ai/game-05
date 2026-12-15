extends RefCounted
## Instances share the atlas batches. The input library is authored in metres, front +Z.
const BANK := "res://art/maps/hub_sky/landmarks.glb"
const Batch := preload("res://client/hub_sky/block_mesh.gd")
const SITE_MODELS := {
	"smith": "Forge", "tailor": "Tailor", "shop": "ArmourHall", "vault": "Vault",
	"gacha": "BannerPress", "quests": "NoticeBoard", "campfire": "Campfire",
	"tower": "Watchtower", "house": "Townhouse",
}
var meshes: Dictionary = {}
var batches: Dictionary = {}


func _init() -> void:
	var library := load(BANK) as PackedScene
	if library == null:
		push_error("Import the Sky Island landmark library first: " + BANK)
		return
	var scene := library.instantiate()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		meshes[String(instance.name)] = instance.mesh
	scene.free()


func append(model: String, frame: Transform3D, dimensions: Vector3 = Vector3.ZERO) -> bool:
	var mesh := meshes.get(model) as Mesh
	if mesh == null:
		return false
	var size := mesh.get_aabb().size
	var stretch := Vector3.ONE
	for axis in 3:
		if dimensions[axis] > 0.0:
			stretch[axis] = dimensions[axis] / size[axis]
	frame.basis = frame.basis.scaled_local(stretch)
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as BaseMaterial3D
		if not batches.has(mat):
			var batch := SurfaceTool.new()
			batch.begin(Mesh.PRIMITIVE_TRIANGLES)
			batches[mat] = batch
		(batches[mat] as SurfaceTool).append_from(mesh, i, frame)
	return true


func finish(parent: Node3D) -> void:
	for mat: BaseMaterial3D in batches:
		var combined := (batches[mat] as SurfaceTool).commit()
		var render := MeshInstance3D.new()
		render.name = mat.resource_name
		render.mesh = Batch.Lod.with_lods(combined)
		combined.remove_meta(Batch.Lod.META)
		var paint := ShaderMaterial.new()
		paint.shader = Batch.Style.WORLD_SHADER
		paint.set_shader_parameter("sun_direction", Batch.SUN.normalized())
		paint.set_shader_parameter("use_texture", true)
		paint.set_shader_parameter("albedo_tex", mat.albedo_texture)
		paint.set_shader_parameter("wash_strength", 0.054)
		paint.set_shader_parameter("grain_strength", 0.023)
		render.material_override = paint
		render.set_meta("toon_prepared", true)
		parent.add_child(render)
