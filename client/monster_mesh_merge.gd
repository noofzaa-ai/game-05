extends RefCounted
## Fewer draw calls per monster without changing its look (tech-artist 2026-12-12, quarry Lag Reports: 6-8 goblins
## at ~11 draws each). A monster GLB keeps its weapons as separate meshes: the goblin's two daggers on BoneAttachment3D
## sockets, the archer's bow as a second skinned mesh, all with the body's material. Each of them costs its own fill,
## sun-light, shadow and ink-hull draws. This folds every piece that shares the body's material into the body's skinned
## surface: a socketed piece becomes skinned 100% to its socket bone (bind = inverse rest of that bone, so the skinned
## vertex lands exactly where the BoneAttachment3D put it), a skinned piece keeps its own weights, remapped into the
## body's skin. The skeleton, bones, rests and every source weight are untouched; only the instance's mesh / skin
## references change, and the merged mesh + skin are built once per model file and shared by every instance.
## Skipped: pieces with another material, blend shapes, attributes that do not fit the body's (_compatible), a piece named `keep` (the archer's nocked arrow, which is
## shown and hidden), unskinned pieces not under a BoneAttachment3D, a body without a skin.

static var _cache: Dictionary = {}  ## model path -> {"mesh": ArrayMesh, "skin": Skin, "merged": [node paths]} or {}


## Merges in place under `model` (an instantiated monster scene). Returns the number of meshes folded away.
static func merge(model: Node, model_path: String, keep: String = "") -> int:
	var body := _body(model)
	if body == null:
		return 0
	var key := model_path + "|" + keep
	if not _cache.has(key):
		_cache[key] = _build(model, body, keep)
	var entry: Dictionary = _cache[key]
	if entry.is_empty():
		return 0
	body.mesh = entry["mesh"]
	body.skin = entry["skin"]
	var folded := 0
	for path in entry["merged"]:
		var node := model.get_node_or_null(path)
		if node != null:
			node.get_parent().remove_child(node)
			node.free()
			folded += 1
	return folded


## The skinned mesh with the most triangles (the body).
static func _body(model: Node) -> MeshInstance3D:
	var best: MeshInstance3D = null
	var best_tris := -1
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or mi.mesh == null or mi.mesh.get_surface_count() != 1:
			continue
		var tris: int = mi.mesh.surface_get_array_index_len(0)
		if tris > best_tris:
			best = mi
			best_tris = tris
	return best


static func _build(model: Node, body: MeshInstance3D, keep: String) -> Dictionary:
	var skeleton := body.get_node_or_null(body.skeleton) as Skeleton3D
	if skeleton == null or body.mesh.get_blend_shape_count() > 0 or not body.transform.is_equal_approx(Transform3D.IDENTITY):
		return {}
	var material: Material = body.mesh.surface_get_material(0)
	var skin: Skin = body.skin.duplicate()
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var format: int = body.mesh.surface_get_format(0)
	if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_INDEX] == null or (format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS):
		return {}
	var merged: Array = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == body or mi.mesh == null or mi.mesh.get_surface_count() != 1 or mi.mesh.get_blend_shape_count() > 0:
			continue
		if (not keep.is_empty() and str(mi.name) == keep) or mi.mesh.surface_get_material(0) != material:
			continue
		if mi.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS:
			continue
		var piece: Array = mi.mesh.surface_get_arrays(0)
		if piece[Mesh.ARRAY_INDEX] == null:
			continue
		if not _compatible(arrays, piece, format, mi.mesh.surface_get_format(0)):
			continue  # (checked before the skin gets any bind for it: a skipped piece leaves no trace)
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var count: int = (piece[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if mi.skin != null:
			if mi.get_node_or_null(mi.skeleton) != skeleton or not mi.transform.is_equal_approx(Transform3D.IDENTITY) or piece[Mesh.ARRAY_BONES] == null:
				continue
			var remap := PackedInt32Array()
			for b in mi.skin.get_bind_count():
				remap.append(_bind_index(skin, skeleton, mi.skin, b))
			bones = (piece[Mesh.ARRAY_BONES] as PackedInt32Array).duplicate()
			for i in bones.size():
				bones[i] = remap[bones[i]] if bones[i] < remap.size() else 0
			weights = piece[Mesh.ARRAY_WEIGHTS]
		else:
			var socket := _socket_of(mi, skeleton)
			if socket == null or socket.override_pose or socket.use_external_skeleton:
				continue
			var bone := skeleton.find_bone(socket.bone_name)
			if bone < 0:
				continue
			# Mesh vertices -> the socket bone's space (the nodes between) -> skeleton space at rest.
			var to_socket := Transform3D.IDENTITY
			var walk: Node = mi
			while walk != socket:
				to_socket = (walk as Node3D).transform * to_socket
				walk = walk.get_parent()
			var rest := skeleton.get_bone_global_rest(bone)
			piece = _transformed(piece, rest * to_socket)
			var bind := skin.get_bind_count()
			skin.add_named_bind(skeleton.get_bone_name(bone), rest.affine_inverse())
			bones.resize(count * 4)
			weights.resize(count * 4)
			for i in count:
				bones[i * 4] = bind
				weights[i * 4] = 1.0
		piece[Mesh.ARRAY_BONES] = bones
		piece[Mesh.ARRAY_WEIGHTS] = weights
		var joined = _appended(arrays, piece)
		if joined == null:
			continue  # (cannot happen after _compatible; never fold away a piece that was not drawn into the body)
		arrays = joined
		merged.append(model.get_path_to(mi))
	if merged.is_empty():
		return {}
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	mesh.resource_name = str(body.mesh.resource_name) + "_merged"
	return {"mesh": mesh, "skin": skin, "merged": merged}


## The BoneAttachment3D a rigid piece rides on (the nearest one above it, below the skeleton).
static func _socket_of(mi: Node, skeleton: Skeleton3D) -> BoneAttachment3D:
	var walk := mi.get_parent()
	while walk != null and walk != skeleton:
		if walk is BoneAttachment3D:
			return walk
		walk = walk.get_parent()
	return null


## The bind of `skin` for bind `b` of `other` (same bone, same pose), added when missing.
static func _bind_index(skin: Skin, skeleton: Skeleton3D, other: Skin, b: int) -> int:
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


static func _transformed(arrays: Array, xform: Transform3D) -> Array:
	var out := arrays.duplicate()
	var positions := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for i in positions.size():
		positions[i] = xform * positions[i]
	out[Mesh.ARRAY_VERTEX] = positions
	var basis := xform.basis.inverse().transposed()
	if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
		var normals := (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
		for i in normals.size():
			normals[i] = (basis * normals[i]).normalized()
		out[Mesh.ARRAY_NORMAL] = normals
	if arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
		var tangents := (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
		for i in tangents.size() / 4:
			var t := (xform.basis * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])).normalized()
			tangents[i * 4] = t.x
			tangents[i * 4 + 1] = t.y
			tangents[i * 4 + 2] = t.z
		out[Mesh.ARRAY_TANGENT] = tangents
	return out


## A piece can join the body only when every attribute it has, the body has too (none would be dropped: a vertex
## colour or a second UV on the weapon only), every attribute the body has that the piece lacks can be filled with a
## neutral value (normal, tangent, colour, UVs; bones / weights are always set by _build), the types match, and any
## custom channels have the same format. Otherwise the piece stays its own mesh (QA 2026-12-12).
const FILLABLE := [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]
const CUSTOM_FORMAT_MASK := (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM_BASE) | \
	(Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + Mesh.ARRAY_FORMAT_CUSTOM_BITS)) | \
	(Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + Mesh.ARRAY_FORMAT_CUSTOM_BITS * 2)) | \
	(Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + Mesh.ARRAY_FORMAT_CUSTOM_BITS * 3))

static func _compatible(body: Array, piece: Array, body_format: int, piece_format: int) -> bool:
	if (body_format & CUSTOM_FORMAT_MASK) != (piece_format & CUSTOM_FORMAT_MASK):
		return false
	for slot in Mesh.ARRAY_MAX:
		if slot in [Mesh.ARRAY_INDEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			continue
		var has_body: bool = body[slot] != null
		var has_piece: bool = piece[slot] != null
		if has_piece and not has_body:
			return false
		if has_body and not has_piece and not slot in FILLABLE:
			return false
		if has_body and has_piece and typeof(body[slot]) != typeof(piece[slot]):
			return false
	return true


## `a` + `b` as one surface: the attributes of `a` (missing ones in `b` filled with neutral values), b's indices
## shifted by a's vertex count. null when they do not fit together (see _compatible; nothing is dropped silently).
static func _appended(a: Array, b: Array):
	var out := a.duplicate()
	var na: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var nb: int = (b[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for slot in Mesh.ARRAY_MAX:
		if slot == Mesh.ARRAY_INDEX:
			continue
		if a[slot] == null:
			if b[slot] != null:
				return null  # (b has an attribute the body lacks)
			continue
		var extra = b[slot]
		if extra == null:
			extra = _filler(slot, a[slot], nb)
		if typeof(extra) != typeof(a[slot]):
			return null
		var joined = a[slot].duplicate()
		joined.append_array(extra)
		out[slot] = joined
	var indices := (a[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
	for i in (b[Mesh.ARRAY_INDEX] as PackedInt32Array):
		indices.append(i + na)
	out[Mesh.ARRAY_INDEX] = indices
	return out


static func _filler(slot: int, like, n: int):
	match slot:
		Mesh.ARRAY_NORMAL:
			var v := PackedVector3Array(); v.resize(n); v.fill(Vector3.UP); return v
		Mesh.ARRAY_TANGENT:
			var t := PackedFloat32Array(); t.resize(n * 4)
			for i in n: t[i * 4] = 1.0; t[i * 4 + 3] = 1.0
			return t
		Mesh.ARRAY_COLOR:
			var c := PackedColorArray(); c.resize(n); c.fill(Color.WHITE); return c
		Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2:
			var uv := PackedVector2Array(); uv.resize(n); return uv
	var copy = like.duplicate()
	copy.resize(0)
	return copy
