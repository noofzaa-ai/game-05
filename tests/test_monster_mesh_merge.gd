extends RefCounted
## client/monster_mesh_merge.gd (tech-artist 2026-12-12): monster weapons that share the body's material are folded
## into the body's skinned surface. Headless checks of the data (the pixel A/B is tools/perf/monster_merge_check.gd):
## same triangle count, the skeleton and the body's own binds untouched, a socketed weapon becomes a 100% bind to
## its socket bone whose rest pose puts every vertex exactly where the BoneAttachment3D drew it, the archer's nocked
## arrow (shown / hidden by fighter_view) stays its own node, and a second instance reuses the same merged mesh.

const Merge := preload("res://client/monster_mesh_merge.gd")


func run(ctx) -> void:
	_goblin(ctx)
	_archer(ctx)
	_mismatch(ctx)
	lod_checks(ctx)


static func _tris(model: Node) -> int:
	var n := 0
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count(): n += mi.mesh.surface_get_array_index_len(s) / 3
	return n


func _goblin(ctx) -> void:
	var path := "res://art/monsters/goblin/goblin.glb"
	var a: Node3D = load(path).instantiate()
	var b: Node3D = load(path).instantiate()
	var skel_a: Skeleton3D = a.find_children("*", "Skeleton3D", true, false)[0]
	var skel_b: Skeleton3D = b.find_children("*", "Skeleton3D", true, false)[0]
	var body_a: MeshInstance3D = b.find_child("goblin", true, false)
	var binds_before := body_a.skin.get_bind_count()
	var dagger: MeshInstance3D = a.find_child("dagger_R", true, false)
	var socket := dagger.get_parent() as BoneAttachment3D
	# Where the dagger's first vertex is drawn at rest, in skeleton space.
	var bone := skel_a.find_bone(socket.bone_name)
	var first: Vector3 = (dagger.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0]
	var expected := skel_a.get_bone_global_rest(bone) * dagger.transform * first
	var folded := Merge.merge(b, path)
	var body: MeshInstance3D = b.find_child("goblin", true, false)
	ctx.check("monster merge: the goblin's two daggers join its body (3 meshes -> 1)", folded == 2 and b.find_children("*", "MeshInstance3D", true, false).size() == 1)
	ctx.check("monster merge: the same triangles are drawn", _tris(a) == _tris(b))
	ctx.check("monster merge: the skeleton is untouched (bones and rests)", skel_b.get_bone_count() == skel_a.get_bone_count() and range(skel_a.get_bone_count()).all(func(i): return skel_a.get_bone_rest(i).is_equal_approx(skel_b.get_bone_rest(i)) and skel_a.get_bone_name(i) == skel_b.get_bone_name(i)))
	var skin: Skin = body.skin
	var source_skin: Skin = a.find_child("goblin", true, false).skin
	ctx.check("monster merge: the body's own binds are kept in order (its weights still point at them)", skin.get_bind_count() >= binds_before and range(binds_before).all(func(i): return skin.get_bind_pose(i).is_equal_approx(source_skin.get_bind_pose(i)) and skin.get_bind_name(i) == source_skin.get_bind_name(i)))
	var arrays: Array = body.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var source_body: Array = a.find_child("goblin", true, false).mesh.surface_get_arrays(0)
	var body_vertices: int = (source_body[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	ctx.check("monster merge: the body's own vertices, bones and weights are unchanged", positions.slice(0, body_vertices) == source_body[Mesh.ARRAY_VERTEX] and bones.slice(0, body_vertices * 4) == source_body[Mesh.ARRAY_BONES] and weights.slice(0, body_vertices * 4) == source_body[Mesh.ARRAY_WEIGHTS])
	# The first appended vertex belongs to the first folded dagger (find order: L then R); find R's by position.
	var found := false
	for i in range(body_vertices, positions.size()):
		if positions[i].is_equal_approx(expected):
			var bind := bones[i * 4]
			var pose_at_rest := skel_a.get_bone_global_rest(skel_a.find_bone(skin.get_bind_name(bind))) * skin.get_bind_pose(bind)
			found = is_equal_approx(weights[i * 4], 1.0) and (pose_at_rest * positions[i]).is_equal_approx(expected) and str(skin.get_bind_name(bind)) == str(socket.bone_name)
			break
	ctx.check("monster merge: a dagger vertex is bound 100%% to its socket bone and sits where the socket drew it", found)
	var c: Node3D = load(path).instantiate()
	Merge.merge(c, path)
	ctx.check("monster merge: a second goblin shares the merged mesh and skin (built once per file)", c.find_child("goblin", true, false).mesh == body.mesh and c.find_child("goblin", true, false).skin == body.skin)
	a.free(); b.free(); c.free()


func _archer(ctx) -> void:
	var path := "res://art/monsters/goblin_archer/goblin_archer.glb"
	var b: Node3D = load(path).instantiate()
	var before := _tris(b)
	var folded := Merge.merge(b, path, "arrow")
	ctx.check("monster merge: the archer's skinned bow joins the body, the nocked arrow stays its own node", folded == 1 and b.find_child("arrow", true, false) != null and b.find_child("bow", true, false) == null and _tris(b) == before)
	b.free()


## QA 2026-12-12: a piece whose attributes do not fit the body (one the body lacks, a type mismatch) is skipped: it
## stays its own node, and the shared skin gets no socket bind for it.
func _mismatch(ctx) -> void:
	var path := "res://art/monsters/goblin/goblin.glb"
	var b: Node3D = load(path).instantiate()
	var body: MeshInstance3D = b.find_child("goblin", true, false)
	var binds_before := body.skin.get_bind_count()
	var dagger: MeshInstance3D = b.find_child("dagger_R", true, false)
	var arrays: Array = dagger.mesh.surface_get_arrays(0)
	var body_arrays: Array = body.mesh.surface_get_arrays(0)
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var extra_slot := Mesh.ARRAY_TEX_UV2 if body_arrays[Mesh.ARRAY_TEX_UV2] == null else Mesh.ARRAY_COLOR
	ctx.check("monster merge (mismatch): the goblin body lacks a vertex channel to test with", body_arrays[extra_slot] == null)
	if extra_slot == Mesh.ARRAY_TEX_UV2:
		var uv := PackedVector2Array(); uv.resize(n); arrays[extra_slot] = uv
	else:
		var c := PackedColorArray(); c.resize(n); arrays[extra_slot] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, dagger.mesh.surface_get_material(0))
	dagger.mesh = mesh
	var key := path + "#mismatch"
	var folded := Merge.merge(b, key)
	var merged: Dictionary = Merge._cache[key + "|"]  # (cache key: model path + "|" + keep)
	ctx.check("monster merge (mismatch): the dagger with a channel the body lacks stays its own node, the other one folds",
		folded == 1 and b.find_child("dagger_R", true, false) != null and b.find_child("dagger_L", true, false) == null)
	ctx.check("monster merge (mismatch): the skin got a bind for the folded dagger only (no orphan socket bind)", (merged["skin"] as Skin).get_bind_count() <= binds_before + 1)
	ctx.check("monster merge (mismatch): _appended refuses an attribute the body lacks and a type mismatch (null)",
		Merge._appended(body_arrays, arrays) == null and not Merge._compatible(body_arrays, arrays, body.mesh.surface_get_format(0), mesh.surface_get_format(0)))
	Merge._cache.erase(key + "|")
	b.free()


## client/mesh_lod.gd: a stage kit mesh gains index-only LOD levels on the same vertices (full mesh up close), is built
## once, and its ink brush hull takes the same levels; skinned meshes and small meshes are left alone.
static func lod_checks(ctx) -> void:
	var MeshLod := preload("res://client/mesh_lod.gd")
	var InkStyle := preload("res://client/ink_style.gd")
	var box := BoxMesh.new()
	ctx.check("mesh lod: a small or primitive mesh is left as it is", MeshLod.with_lods(box) == box)
	var sphere := SphereMesh.new()
	sphere.radial_segments = 64
	sphere.rings = 32
	var source := ArrayMesh.new()
	source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sphere.get_mesh_arrays())
	var lod := MeshLod.with_lods(source)
	var lods: Dictionary = lod.get_meta(MeshLod.LODS_META, {})
	ctx.check("mesh lod: a dense static mesh gets LOD levels with fewer triangles", lod != source and not lods.is_empty() and lods.values().all(func(i): return i.size() < source.surface_get_array_index_len(0)))
	ctx.check("mesh lod: the full-detail surface is unchanged (same vertices and indices)", lod.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] and lod.surface_get_arrays(0)[Mesh.ARRAY_INDEX] == source.surface_get_arrays(0)[Mesh.ARRAY_INDEX])
	ctx.check("mesh lod: built once (the same mesh again gives the same LOD mesh, a LOD mesh stays itself)", MeshLod.with_lods(source) == lod and MeshLod.with_lods(lod) == lod)
	var hull := InkStyle.outline_mesh(lod)
	ctx.check("mesh lod: the ink brush hull keeps the line on and has the same vertex count", hull.get_surface_count() == 1 and (hull.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == (lod.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	var goblin: Node = load("res://art/monsters/goblin/goblin.glb").instantiate()
	var skinned: Mesh = goblin.find_child("goblin", true, false).mesh
	ctx.check("mesh lod: a skinned monster body is never LODed", MeshLod.with_lods(skinned) == skinned)
	goblin.free()
