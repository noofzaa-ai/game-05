extends Node3D
## Other Summoners on the Sky Island (Boss 2026-12-16).
## Shot tools compile this file before autoloads exist, so never name one (GameState, Online, Audio, …).
## The nearest FULL are the real rig: walk / run / idle, the two golden cards, a name.
## Everyone past that is one low-poly stand-in (robe, head, hair) tinted from their look.
## Those stand-ins share three MultiMeshes, so the whole far crowd is three draws.
## Names and the golden cards are hidden past SHOW_M. A far Summoner never gets cards.
## A near rig keeps its face and hair, drops the ink-hull copies, and folds its cloth
## into one draw per texture plus one vertex-coloured draw, so thirty of them fit a phone.

const Avatar := preload("res://client/characters/studio05_character_model.gd")
const Orbit := preload("res://client/hub_sky/summoner_card_orbit.gd")
const Look := preload("res://logic/summoner_look.gd")
const Movement := preload("res://logic/movement.gd")
const Style := preload("res://client/draw_style/draw_style.gd")

const FULL := 8
const SHOW_M := 12.0
const CATCH := 12.0
const OUTFIT_COLOR := {
	"academy": Color("314e7a"),
	"ranger": Color("5e6a38"),
	"royal": Color("8a3040"),
	"alchemist": Color("3c3560"),
}

var _actors := {}
var _focus := Vector3.ZERO
var _body: MultiMeshInstance3D
var _head: MultiMeshInstance3D
var _hair: MultiMeshInstance3D


func apply_rows(rows: Array, self_id: String) -> void:
	var seen := {}
	for row in rows:
		if not row is Dictionary:
			continue
		var id := str(row.get("id", ""))
		if id.is_empty() or id == self_id:
			continue
		seen[id] = true
		_ensure(id, row)
		var actor: Dictionary = _actors[id]
		actor.row = row
		actor.target = Vector3(float(row.get("x", 0.0)), 0.0, float(row.get("z", 0.0)))
		actor.facing = Vector2(float(row.get("fx", 0.0)), float(row.get("fz", 1.0)))
		actor.moving = bool(row.get("moving", false)) or int(row.get("moving", 0)) != 0
		actor.running = bool(row.get("running", false)) or int(row.get("running", 0)) != 0
		if row.has("hair") or row.has("outfit"):
			_dress(actor, row)
		if not bool(actor.placed):
			actor.root.position = actor.target
			actor.placed = true
	var gone: Array = []
	for id in _actors:
		if not seen.has(id):
			gone.append(id)
	for id in gone:
		_drop_actor(id)


func clear_all() -> void:
	for id in _actors.keys():
		_drop_actor(id)
	_fill_crowd([])


func remote_count() -> int:
	return _actors.size()


## "full" (the real Summoner), "cheap" (the stand-in), or "" when that id is not here.
func visual_kind(id: String) -> String:
	if not _actors.has(id):
		return ""
	var model: Node = _actors[id].model
	if is_instance_valid(model) and model.visible and model.is_inside_tree():
		return "full"
	return "cheap"


func name_visible(id: String) -> bool:
	if not _actors.has(id):
		return false
	var label: Label3D = _actors[id].label
	return is_instance_valid(label) and label.visible


func orbit_visible(id: String) -> bool:
	if not _actors.has(id):
		return false
	var orbit: Node = _actors[id].orbit
	return is_instance_valid(orbit) and orbit.visible and orbit.is_inside_tree()


## How many far Summoners the shared stand-in is drawing.
func cheap_shown() -> int:
	if _body == null or _body.multimesh == null:
		return 0
	return _body.multimesh.instance_count if _body.visible else 0


func _ready() -> void:
	_crowd_nodes()


func _process(delta: float) -> void:
	var host = get_parent()
	if host != null and host.get("player") is Node3D:
		_focus = (host.player as Node3D).global_position
	# Snap or step first, then rank. A teleport must free its full rig the same frame,
	# or the person who just arrived nearby stays a stand-in for one update.
	for id in _actors:
		var actor: Dictionary = _actors[id]
		var root: Node3D = actor.root
		if not is_instance_valid(root):
			continue
		var target: Vector3 = actor.target
		if root.position.distance_to(target) > 6.0:
			root.position = target
		else:
			root.position = root.position.lerp(target, 1.0 - exp(-CATCH * delta))
	var order: Array = _actors.keys()
	order.sort_custom(func(a, b):
		var da := (_actors[a].root as Node3D).global_position.distance_squared_to(_focus)
		var db := (_actors[b].root as Node3D).global_position.distance_squared_to(_focus)
		return da < db)
	var cheap: Array = []
	var rank := 0
	for id in order:
		var actor: Dictionary = _actors[id]
		var root: Node3D = actor.root
		if not is_instance_valid(root):
			continue
		var near: bool = rank < FULL
		rank += 1
		var close := root.global_position.distance_to(_focus) <= SHOW_M
		_tier(actor, near, close)
		if not near:
			cheap.append(actor)
			continue
		_pose(actor, delta)
	_fill_crowd(cheap)


func _ensure(id: String, row: Dictionary) -> void:
	if _actors.has(id) and is_instance_valid(_actors[id].root):
		var label: Label3D = _actors[id].label
		if label.text != str(row.get("name", "")):
			label.text = str(row.get("name", ""))
		return
	var root := Node3D.new()
	root.name = "Remote_" + id
	add_child(root)
	var label := Label3D.new()
	label.name = "Name"
	label.text = str(row.get("name", ""))
	label.font = ThemeDB.fallback_font
	label.font_size = 48
	label.pixel_size = 0.005
	label.position = Vector3(0.0, 1.62, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 16
	label.modulate = Color("f6edd8")
	label.outline_modulate = Color("2a1c12")
	label.no_depth_test = false
	label.visible = false
	root.add_child(label)
	_actors[id] = {
		"root": root, "model": null, "label": label, "orbit": null,
		"target": root.position, "facing": Vector2.DOWN,
		"moving": false, "running": false, "placed": false,
		"look": "", "loaded": "", "near": false, "row": row,
		"hair_color": Color("2a1c12"), "skin_color": Color("ddbfae"),
		"cloth_color": OUTFIT_COLOR["academy"],
	}


func _dress(actor: Dictionary, row: Dictionary) -> void:
	var key := "%s|%s|%s|%s|%s" % [row.get("hair", ""), row.get("hair_color", ""), row.get("iris", ""), row.get("skin", ""), row.get("outfit", "")]
	_paint(actor, row)
	if key == str(actor.look):
		return
	actor.look = key
	if bool(actor.near) and is_instance_valid(actor.model):
		_load(actor)


func _paint(actor: Dictionary, row: Dictionary) -> void:
	var hair := str(row.get("hair_color", ""))
	actor.hair_color = Color(hair) if hair.begins_with("#") and Color.html_is_valid(hair) else Color("2a1c12")
	var skin_id := str(row.get("skin", ""))
	actor.skin_color = Look.skin_color(skin_id) if not skin_id.is_empty() else Color("ddbfae")
	actor.cloth_color = OUTFIT_COLOR.get(str(row.get("outfit", "")), Color("4a5568"))


func _tier(actor: Dictionary, near: bool, close: bool) -> void:
	if bool(actor.near) != near or (near and not is_instance_valid(actor.model)):
		actor.near = near
		if near:
			_ensure_full(actor)
		else:
			_drop_model(actor)
	var label: Label3D = actor.label
	if is_instance_valid(label):
		label.visible = close
	var orbit: Node = actor.orbit
	var want_orbit := near and close
	if want_orbit and not is_instance_valid(orbit):
		var cards := Orbit.new()
		cards.name = "CardOrbit"
		(actor.root as Node).add_child(cards)
		actor.orbit = cards
	elif not want_orbit and is_instance_valid(orbit):
		_detach(orbit)
		actor.orbit = null


func _ensure_full(actor: Dictionary) -> void:
	if not is_instance_valid(actor.model):
		var model := Avatar.new()
		model.name = "Model"
		Style.dress_hero(model)
		(actor.root as Node).add_child(model)
		actor.model = model
		actor.loaded = ""
	(actor.model as Node).visible = true
	_load(actor)


func _load(actor: Dictionary) -> void:
	var model: Node = actor.model
	if not is_instance_valid(model) or not model.has_method("load_summoner"):
		return
	var key := str(actor.look)
	if key == str(actor.loaded) and model.has_method("is_summoner") and model.is_summoner():
		return
	var row: Dictionary = actor.row
	var skin := Color(0, 0, 0, 0)
	var skin_id := str(row.get("skin", ""))
	if not skin_id.is_empty():
		skin = Look.skin_color(skin_id)
	if not model.load_summoner(str(row.get("hair", "")), int(row.get("iris", -1)), str(row.get("hair_color", "")), str(row.get("outfit", "")), skin):
		return
	actor.loaded = key
	if model.has_method("model_height") and model.model_height() > 0.01:
		model.scale = Vector3.ONE * (1.30 / model.model_height())
	_drop_hulls(model)
	_collapse_cloth(model)
	_shadows(model, true)


func _drop_model(actor: Dictionary) -> void:
	var model: Node = actor.model
	actor.model = null
	actor.loaded = ""
	if is_instance_valid(model):
		_detach(model)


func _drop_actor(id: String) -> void:
	if not _actors.has(id):
		return
	var actor: Dictionary = _actors[id]
	_drop_model(actor)
	var orbit: Node = actor.orbit
	if is_instance_valid(orbit):
		_detach(orbit)
	var root: Node = actor.root
	if is_instance_valid(root):
		_detach(root)
	_actors.erase(id)


func _detach(node: Node) -> void:
	node.visible = false
	var parent := node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.queue_free()


func _pose(actor: Dictionary, delta: float) -> void:
	var model: Node = actor.model
	if not is_instance_valid(model) or not model.has_method("set_pose"):
		return
	var running := bool(actor.running)
	var moving := bool(actor.moving)
	var speed := Movement.RUN_MULTIPLIER if running else (1.0 if moving else 0.0)
	var kind := "run" if running else ("walk" if moving else "idle")
	model.set_pose(kind, 0.0, speed, true, actor.facing, false)
	model.apply_pose(delta)


func _shadows(node: Node, off: bool) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if off else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child in node.get_children():
		_shadows(child, off)


func _drop_hulls(model: Node) -> void:
	var hulls: Array = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		if str(node.name).ends_with("StudioInk") or node.has_meta("studio05_ink"):
			hulls.append(node)
	for node in hulls:
		var parent: Node = (node as Node).get_parent()
		if parent != null and parent.has_meta("card_hull"):
			parent.remove_meta("card_hull")
		_detach(node)


## Folds part-0 cloth into one draw per albedo texture, plus one vertex-coloured draw for the flat pieces.
## Face and hair stay on their own materials so the eyes and the hair shader are unchanged.
func _collapse_cloth(model: Node) -> void:
	var skeleton := _skeleton_of(model)
	if skeleton == null:
		return
	var instances: Array = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var inst := node as MeshInstance3D
		if _cloth_instance(inst, skeleton):
			instances.append(inst)
	if instances.is_empty():
		return
	var buckets := {}
	for inst in instances:
		for surface in inst.mesh.get_surface_count():
			var mat := inst.get_active_material(surface) as ShaderMaterial
			var key := _bucket_key(mat)
			if not buckets.has(key):
				buckets[key] = []
			(buckets[key] as Array).append({"inst": inst, "surface": surface, "mat": mat})
	# A bucket that cannot be folded stays on the original meshes. Anything that shared a mesh with
	# that bucket stays too, so a piece is never drawn twice.
	var failed := {}
	var hosts: Array = []
	for key in buckets:
		var built: MeshInstance3D = _build_bucket(str(key), buckets[key], skeleton)
		if built == null:
			failed[key] = true
			continue
		hosts.append(built)
	var blocked := {}
	if not failed.is_empty():
		for key in failed:
			for item in buckets[key]:
				blocked[item.inst] = true
		for host in hosts:
			_detach(host)
		hosts = []
		for key in buckets:
			if failed.has(key):
				continue
			var kept: Array = []
			for item in buckets[key]:
				if not blocked.has(item.inst):
					kept.append(item)
			if kept.is_empty():
				continue
			var again: MeshInstance3D = _build_bucket(str(key), kept, skeleton)
			if again == null:
				for item in kept:
					blocked[item.inst] = true
				continue
			hosts.append(again)
	for inst in instances:
		if not blocked.has(inst):
			(inst as MeshInstance3D).visible = false


func _skeleton_of(model: Node) -> Skeleton3D:
	var found: Array = model.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if found.size() > 0 else null


func _cloth_instance(inst: MeshInstance3D, skeleton: Skeleton3D) -> bool:
	if inst == null or not inst.visible or inst.mesh == null or inst.skin == null:
		return false
	if str(inst.name) == "HubCloth" or str(inst.name).ends_with("StudioInk") or inst.has_meta("studio05_ink"):
		return false
	if inst.mesh.get_blend_shape_count() > 0 or inst.mesh.get_surface_count() == 0:
		return false
	if inst.get_node_or_null(inst.skeleton) != skeleton or not inst.transform.is_equal_approx(Transform3D.IDENTITY):
		return false
	for surface in inst.mesh.get_surface_count():
		var mat = inst.get_active_material(surface)
		if not mat is ShaderMaterial or int((mat as ShaderMaterial).get_shader_parameter("part")) != 0:
			return false
		if inst.mesh.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS:
			return false
		if inst.mesh.surface_get_array_index_len(surface) <= 0:
			return false
	return true


func _bucket_key(mat: ShaderMaterial) -> String:
	# A missing uniform comes back null. bool(null) is a runtime error in this Godot,
	# so test the variant itself. Unset or false means the piece has no albedo texture.
	if mat != null and mat.get_shader_parameter("use_albedo_tex"):
		var tex = mat.get_shader_parameter("albedo_tex")
		if tex is Texture2D:
			var path := (tex as Texture2D).resource_path
			return "tex:" + (path if not path.is_empty() else str((tex as Texture2D).get_instance_id()))
	return "flat"


func _build_bucket(key: String, items: Array, skeleton: Skeleton3D) -> MeshInstance3D:
	if items.is_empty():
		return null
	var first: Dictionary = items[0]
	var first_inst: MeshInstance3D = first.inst
	var skin: Skin = first_inst.skin.duplicate()
	var mesh: ArrayMesh = _flat_mesh(items, skin, skeleton) if key == "flat" else _textured_mesh(items, skin, skeleton)
	if mesh == null:
		return null
	var host := MeshInstance3D.new()
	host.name = "HubCloth"
	host.mesh = mesh
	host.skin = skin
	host.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.layers = first_inst.layers
	host.material_override = _flat_material(first.mat) if key == "flat" else (first.mat as ShaderMaterial).duplicate()
	skeleton.add_child(host)
	host.skeleton = host.get_path_to(skeleton)
	return host


func _flat_material(source: ShaderMaterial) -> ShaderMaterial:
	var mat := source.duplicate() as ShaderMaterial
	mat.set_shader_parameter("use_vertex_color", true)
	mat.set_shader_parameter("use_albedo_tex", false)
	mat.set_shader_parameter("use_normal_tex", false)
	mat.set_shader_parameter("albedo_is_paint", false)
	mat.set_shader_parameter("base_color_linear", Vector3.ONE)
	mat.set_shader_parameter("part", 0)
	mat.set_shader_parameter("has_rest", false)
	mat.set_shader_parameter("rest_in_custom", false)
	return mat


func _flat_mesh(items: Array, skin: Skin, skeleton: Skeleton3D) -> ArrayMesh:
	# Same array join as the textured bucket. SurfaceTool rewrote the bone indices, so the
	# cape and legs skinned onto the wrong bones and the outfit disappeared.
	var merged: Array = []
	for item in items:
		var inst: MeshInstance3D = item.inst
		var arrays: Array = inst.mesh.surface_get_arrays(int(item.surface))
		var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		var bones := arrays[Mesh.ARRAY_BONES] as PackedInt32Array
		var weights := arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
		if verts == null or indices == null or bones == null or weights == null:
			return null
		var piece: Array = []
		piece.resize(Mesh.ARRAY_MAX)
		piece[Mesh.ARRAY_VERTEX] = verts
		var norms = arrays[Mesh.ARRAY_NORMAL]
		if norms is PackedVector3Array:
			piece[Mesh.ARRAY_NORMAL] = norms
		else:
			var up := PackedVector3Array()
			up.resize(verts.size())
			up.fill(Vector3.UP)
			piece[Mesh.ARRAY_NORMAL] = up
		piece[Mesh.ARRAY_BONES] = _remap_bones(bones, _remap_table(skin, skeleton, inst.skin))
		piece[Mesh.ARRAY_WEIGHTS] = weights
		piece[Mesh.ARRAY_INDEX] = indices
		piece[Mesh.ARRAY_COLOR] = _baked_colors(item.mat, arrays, verts.size())
		if merged.is_empty():
			merged = piece
		else:
			var joined: Array = _join(merged, piece)
			if joined.is_empty():
				return null
			merged = joined
	if merged.is_empty():
		return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged)
	return mesh if mesh.get_surface_count() > 0 else null


func _baked_colors(mat: ShaderMaterial, arrays: Array, count: int) -> PackedColorArray:
	var base := Color.WHITE
	var raw = mat.get_shader_parameter("base_color_linear")
	if raw is Vector3:
		base = Color(raw.x, raw.y, raw.z, 1.0)
	# A surface with no COLOR_0 stores null here. `as PackedColorArray` on that null
	# aborts the bake, and the flat mesh then reads off the end of an empty array.
	var src := PackedColorArray()
	var raw_color = arrays[Mesh.ARRAY_COLOR]
	if raw_color is PackedColorArray:
		src = raw_color
	var use := false
	if mat != null and mat.get_shader_parameter("use_vertex_color") and not src.is_empty():
		use = true
	var colors := PackedColorArray()
	colors.resize(count)
	for i in count:
		if use and i < src.size():
			colors[i] = Color(base.r * src[i].r, base.g * src[i].g, base.b * src[i].b, 1.0)
		else:
			colors[i] = base
	return colors


func _textured_mesh(items: Array, skin: Skin, skeleton: Skeleton3D) -> ArrayMesh:
	var first: Dictionary = items[0]
	var arrays: Array = (first.inst as MeshInstance3D).mesh.surface_get_arrays(int(first.surface))
	arrays[Mesh.ARRAY_BONES] = _remap_bones(arrays[Mesh.ARRAY_BONES], _remap_table(skin, skeleton, (first.inst as MeshInstance3D).skin))
	for i in range(1, items.size()):
		var item: Dictionary = items[i]
		var inst: MeshInstance3D = item.inst
		var piece: Array = inst.mesh.surface_get_arrays(int(item.surface))
		piece[Mesh.ARRAY_BONES] = _remap_bones(piece[Mesh.ARRAY_BONES], _remap_table(skin, skeleton, inst.skin))
		var joined: Array = _join(arrays, piece)
		if joined.is_empty():
			return null
		arrays = joined
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh if mesh.get_surface_count() > 0 else null


func _remap_table(skin: Skin, skeleton: Skeleton3D, other: Skin) -> PackedInt32Array:
	var map := PackedInt32Array()
	for b in other.get_bind_count():
		map.append(_bind_slot(skin, skeleton, other, b))
	return map


func _remap_bones(bones: PackedInt32Array, map: PackedInt32Array) -> PackedInt32Array:
	if bones == null:
		return bones
	var out := bones.duplicate()
	for i in out.size():
		var src := int(out[i])
		out[i] = map[src] if src >= 0 and src < map.size() else 0
	return out


func _bind_slot(skin: Skin, skeleton: Skeleton3D, other: Skin, b: int) -> int:
	var name := other.get_bind_name(b)
	if name == &"" and other.get_bind_bone(b) >= 0:
		name = skeleton.get_bone_name(other.get_bind_bone(b))
	var pose := other.get_bind_pose(b)
	for i in skin.get_bind_count():
		var own := skin.get_bind_name(i)
		if own == &"" and skin.get_bind_bone(i) >= 0:
			own = skeleton.get_bone_name(skin.get_bind_bone(i))
		if own == name and skin.get_bind_pose(i).is_equal_approx(pose):
			return i
	skin.add_named_bind(name, pose)
	return skin.get_bind_count() - 1


func _join(body: Array, piece: Array) -> Array:
	if body.is_empty() or piece.is_empty() or body[Mesh.ARRAY_VERTEX] == null or piece[Mesh.ARRAY_VERTEX] == null:
		return []
	if body[Mesh.ARRAY_INDEX] == null or piece[Mesh.ARRAY_INDEX] == null:
		return []
	var out := body.duplicate()
	var na := (body[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var nb := (piece[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for slot in Mesh.ARRAY_MAX:
		if slot == Mesh.ARRAY_INDEX:
			continue
		if body[slot] == null:
			if piece[slot] != null:
				return []
			continue
		var extra = piece[slot]
		if extra == null:
			extra = _fill(slot, body[slot], nb)
			if extra == null:
				return []
		if typeof(extra) != typeof(body[slot]):
			return []
		var joined = body[slot].duplicate()
		joined.append_array(extra)
		out[slot] = joined
	var indices := (body[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
	for index in piece[Mesh.ARRAY_INDEX]:
		indices.append(int(index) + na)
	out[Mesh.ARRAY_INDEX] = indices
	return out


func _fill(slot: int, like, count: int):
	match slot:
		Mesh.ARRAY_NORMAL:
			var normals := PackedVector3Array()
			normals.resize(count)
			normals.fill(Vector3.UP)
			return normals
		Mesh.ARRAY_TANGENT:
			var tangent := PackedFloat32Array()
			tangent.resize(count * 4)
			for i in count:
				tangent[i * 4] = 1.0
				tangent[i * 4 + 3] = 1.0
			return tangent
		Mesh.ARRAY_COLOR:
			var colors := PackedColorArray()
			colors.resize(count)
			colors.fill(Color.WHITE)
			return colors
		Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2:
			var uv := PackedVector2Array()
			uv.resize(count)
			return uv
	if like == null:
		return null
	var copy = like.duplicate()
	copy.resize(0)
	if copy.size() == 0 and count > 0:
		return null
	return copy


func _crowd_nodes() -> void:
	if _body != null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_body = _crowd_part("CrowdBody", _prism(0.26, 0.16, 0.0, 0.94, 6), mat)
	_head = _crowd_part("CrowdHead", _prism(0.13, 0.12, 0.96, 1.24, 6), mat)
	_hair = _crowd_part("CrowdHair", _prism(0.15, 0.04, 1.14, 1.36, 6), mat)


func _crowd_part(part_name: String, mesh: ArrayMesh, mat: Material) -> MultiMeshInstance3D:
	var many := MultiMeshInstance3D.new()
	many.name = part_name
	many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	many.visible = false
	many.material_override = mat
	many.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 8, 80))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = 0
	many.multimesh = multi
	add_child(many)
	return many


func _fill_crowd(cheap: Array) -> void:
	_crowd_nodes()
	_paint_crowd(_body, cheap, "cloth")
	_paint_crowd(_head, cheap, "head")
	_paint_crowd(_hair, cheap, "hair")


func _paint_crowd(many: MultiMeshInstance3D, cheap: Array, slot: String) -> void:
	var multi := many.multimesh
	if multi.instance_count != cheap.size():
		multi.instance_count = cheap.size()
	many.visible = not cheap.is_empty()
	for i in cheap.size():
		var actor: Dictionary = cheap[i]
		var facing: Vector2 = actor.facing
		var root: Node3D = actor.root
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(facing.x, facing.y)), root.position))
		var color: Color = actor.cloth_color
		if slot == "head":
			color = actor.skin_color
		elif slot == "hair":
			color = actor.hair_color
		multi.set_instance_color(i, color)


static func _prism(radius_bottom: float, radius_top: float, y0: float, y1: float, sides: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom: PackedVector3Array = PackedVector3Array()
	var top: PackedVector3Array = PackedVector3Array()
	for i in sides:
		var angle := TAU * float(i) / float(sides)
		bottom.append(Vector3(sin(angle) * radius_bottom, y0, cos(angle) * radius_bottom))
		top.append(Vector3(sin(angle) * radius_top, y1, cos(angle) * radius_top))
	for i in sides:
		var j := (i + 1) % sides
		_tri(tool, bottom[i], bottom[j], top[j])
		_tri(tool, bottom[i], top[j], top[i])
	for i in range(1, sides - 1):
		_tri(tool, top[0], top[i], top[i + 1])
		_tri(tool, bottom[0], bottom[i + 1], bottom[i])
	tool.generate_normals()
	return tool.commit()


static func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	tool.set_color(Color.WHITE)
	tool.add_vertex(a)
	tool.set_color(Color.WHITE)
	tool.add_vertex(b)
	tool.set_color(Color.WHITE)
	tool.add_vertex(c)
