extends RefCounted
## Tripo landmarks (welded, reduced and re-baked by tools/maps/hub_sky/bake_hub_landmarks.py). Metres, front +Z.
## Each placement is its own MeshInstance3D sharing one LOD mesh and one material per paint atlas, so frustum
## culling and mesh LOD work per building (a merged island-wide batch never culls or drops a level).
## The visible meshes cast no shadow; a coarse closed copy of every building (<Name>Shadow in the bank) is merged
## into ONE shadows-only batch: one draw and ~1/6 of the triangles in the sun's shadow pass.
const BANK := "res://art/maps/hub_sky/landmarks.glb"
const Batch := preload("res://client/hub_sky/block_mesh.gd")
const Light := preload("res://client/hub_sky/hub_light.gd")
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
const INK_BANK := "res://art/maps/hub_sky/landmark_ink.glb"  ## tools/maps/hub_sky/build_hub_ink_hulls.py
const REPEATED := "Townhouse"
## Hull drawn from the visible (welded, closed) mesh itself: the townhouse's coarse copy collapsed into slivers that
## crossed the facade as long black spikes (balconies and window boxes sit close to the wall).
const FULL_HULL := ["Townhouse"]
var ink_meshes: Dictionary = {}
var ink := SurfaceTool.new()
var ink_parts := 0
var repeated_frames: Array[Transform3D] = []
var inked: Array[String] = []  ## models given a hull (tests)


func _init() -> void:
	shadow.begin(Mesh.PRIMITIVE_TRIANGLES)
	ink.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hulls := load(INK_BANK) as PackedScene
	if hulls == null:
		push_error("Import the Sky Island ink hull bank first: " + INK_BANK)
	else:
		var bank := hulls.instantiate()
		for node in bank.find_children("*", "MeshInstance3D", true, false):
			ink_meshes[String(node.name)] = (node as MeshInstance3D).mesh
		bank.free()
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
	add_ink(model, frame)
	return true


## Brush-ink hull of a placed landmark (the stages' inverted hull, drawn from the coarse closed <Name>Ink copy).
## Townhouses share one hull mesh in a MultiMesh; every other hull is merged into one batch: 2 draws for all.
func add_ink(model: String, frame: Transform3D) -> bool:
	var hull := (meshes.get(model) if model in FULL_HULL else ink_meshes.get(model + "Ink")) as Mesh
	if hull == null:
		return false
	if model == REPEATED:
		repeated_frames.append(frame)
	else:
		ink.append_from(hull, 0, frame)
		ink_parts += 1
	inked.append(model)
	return true


func finish(parent: Node3D) -> void:
	var group := Node3D.new()
	group.name = "Landmarks"
	group.set_meta("inked", inked)
	parent.add_child(group)
	for render in placed:
		group.add_child(render, true)
	# The battle stages' pen size (0.03 m, 1.5-4.5 px, brush wobble) in the hub's own instance: warm ink + far fade.
	var pen := Light.ink_pen(Batch.Style.STAGE_OUTLINE_WIDTH, 1.5, 4.5)
	if ink_parts > 0:
		var lines := MeshInstance3D.new()
		lines.name = "LandmarkInk"
		lines.mesh = clean_hull(Batch.Ink.outline_mesh(ink.commit()))
		lines.material_override = pen
		lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lines.set_meta("toon_prepared", true)
		group.add_child(lines)
	if not repeated_frames.is_empty():
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = clean_hull(Batch.Ink.outline_mesh(meshes[REPEATED] if REPEATED in FULL_HULL else ink_meshes[REPEATED + "Ink"]))
		many.instance_count = repeated_frames.size()
		for i in repeated_frames.size():
			many.set_instance_transform(i, repeated_frames[i])
		var lines := MultiMeshInstance3D.new()
		lines.name = REPEATED + "Ink"
		lines.multimesh = many
		lines.material_override = pen
		lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lines.set_meta("toon_prepared", true)
		group.add_child(lines)
	if shadow_parts > 0:
		var caster := MeshInstance3D.new()
		caster.name = "LandmarkShadows"
		caster.mesh = shadow.commit()
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		group.add_child(caster)


## Drops hull triangles whose averaged (outline) normals disagree with the face: thin sheets such as curtains,
## mullions and pennants, where the pushed-out hull folds through the front and shows as black wedges inside
## windows. Those few spots simply get no line; the silhouettes and masses keep theirs.
const HULL_AGREE := 0.3
static func clean_hull(mesh: Mesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if index.is_empty():
		index.resize(verts.size())
		for i in verts.size():
			index[i] = i
	var kept := PackedInt32Array()
	for t in range(0, index.size(), 3):
		var a := verts[index[t]]
		var face := (verts[index[t+2]] - a).cross(verts[index[t+1]] - a)
		if face.length_squared() < 1e-12:
			continue
		face = face.normalized()
		var agree := true
		for k in 3:
			if normals[index[t+k]].dot(face) < HULL_AGREE:
				agree = false
				break
		if agree:
			kept.append_array([index[t], index[t+1], index[t+2]])
	arrays[Mesh.ARRAY_INDEX] = kept
	arrays[Mesh.ARRAY_TANGENT] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out