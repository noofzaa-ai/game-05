extends RefCounted
## Tripo landmarks (welded, reduced and re-baked by tools/maps/hub_sky/bake_hub_landmarks.py). Metres, front +Z.
## Each placement is its own MeshInstance3D sharing one LOD mesh and one material per paint atlas, so frustum
## culling and mesh LOD work per building (a merged island-wide batch never culls or drops a level).
## The visible meshes cast no shadow; a coarse closed copy of every building (<Name>Shadow in the bank) is merged
## into ONE shadows-only batch: one draw and ~1/6 of the triangles in the sun's shadow pass.
const BANK := "res://art/maps/hub_sky/landmarks.glb"
const Batch := preload("res://client/hub_sky/block_mesh.gd")
const SITE_MODELS := {
	"smith": "Forge", "tailor": "Tailor", "shop": "ArmourHall", "vault": "Vault",
	"gacha": "BannerPress", "quests": "NoticeBoard", "campfire": "Campfire",
	"tower": "Watchtower", "house": "Townhouse",
}
## Painted Tripo albedo already carries its own line work and shading: the ink world shader keeps its bands and
## warmth but only a whisper of wash, grain and hatching (full strength read as noise over the paint).
const PAINT_WASH := 0.03
const PAINT_GRAIN := 0.012
const PAINT_HATCH := 0.1
var meshes: Dictionary = {}
var paints: Dictionary = {}  ## source material -> ShaderMaterial
var placed: Array[MeshInstance3D] = []
var shadow := SurfaceTool.new()
var shadow_parts := 0


func _init() -> void:
	shadow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var library := load(BANK) as PackedScene
	if library == null:
		push_error("Import the Sky Island landmark library first: " + BANK)
		return
	var scene := library.instantiate()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var mesh: Mesh = instance.mesh
		if not String(instance.name).ends_with("Shadow"):
			mesh = Batch.Lod.with_lods(mesh)
		meshes[String(instance.name)] = mesh
	scene.free()


static func paint_for(mat: BaseMaterial3D) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = Batch.hub_world()
	paint.set_shader_parameter("sun_direction", Batch.SUN.normalized())
	if mat != null and mat.albedo_texture != null:
		paint.set_shader_parameter("use_texture", true)
		paint.set_shader_parameter("albedo_tex", mat.albedo_texture)
	paint.set_shader_parameter("wash_strength", PAINT_WASH)
	paint.set_shader_parameter("grain_strength", PAINT_GRAIN)
	paint.set_shader_parameter("hatch_strength", PAINT_HATCH)
	paint.set_shader_parameter("saturation", 0.97)
	return paint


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
	var render := MeshInstance3D.new()
	render.name = model
	render.mesh = mesh
	render.transform = frame
	render.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as BaseMaterial3D
		if not paints.has(mat):
			paints[mat] = paint_for(mat)
		render.set_surface_override_material(i, paints[mat])
	render.set_meta("toon_prepared", true)
	placed.append(render)
	var proxy := meshes.get(model + "Shadow") as Mesh
	if proxy != null:
		shadow.append_from(proxy, 0, frame)
		shadow_parts += 1
	else:
		render.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return true


func finish(parent: Node3D) -> void:
	var group := Node3D.new()
	group.name = "Landmarks"
	parent.add_child(group)
	for render in placed:
		group.add_child(render, true)
	if shadow_parts > 0:
		var caster := MeshInstance3D.new()
		caster.name = "LandmarkShadows"
		caster.mesh = shadow.commit()
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		group.add_child(caster)
