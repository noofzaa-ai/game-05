extends SceneTree
## client/monster_mesh_merge.gd must not change how a monster looks. Windowed (run it off-screen):
##   godot --path . --position -3000,0 --script res://tools/perf/monster_merge_check.gd -- [--shots=<dir>]
## For every monster in data/combat/combat.json: the model as imported and the merged model side by side under the
## same 4 random bone poses (and the rest pose), rendered close up; prints "MERGE <type> meshes a->b draws a->b
## max_diff=<0..1> differing_px=<n>" per pose and saves <shots>/merge_<type>.png (left original, right merged).
const Merge := preload("res://client/monster_mesh_merge.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(512, 512)
	var combat = preload("res://logic/combat_data_loader.gd").load_default()
	var cam := Camera3D.new()
	root.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.5, 0.55)
	root.add_child(env)
	var worst := 0.0
	var done := {}
	var types: Array = combat.enemies.keys()
	types.sort_custom(func(x, y): return str(x).begins_with("goblin") and not str(y).begins_with("goblin"))
	for type in types:
		var path := str(combat.enemies[type].get("model", ""))
		if path.is_empty() or done.has(path) or not ResourceLoader.exists(path): continue
		done[path] = true
		var nock := str(combat.enemies[type].get("nock_mesh", ""))
		var a: Node3D = load(path).instantiate()
		var b: Node3D = load(path).instantiate()
		if a.find_children("*", "Skeleton3D", true, false).is_empty():
			print("MERGE %-20s no skeleton: skipped" % type)
			a.free(); b.free()
			continue
		var meshes_a := a.find_children("*", "MeshInstance3D", true, false).size()
		var folded := Merge.merge(b, path, nock)
		var meshes_b := b.find_children("*", "MeshInstance3D", true, false).size()
		root.add_child(a)
		var aabb := AABB()
		var first := true
		for mi in a.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = mi.global_transform * mi.get_aabb()
			aabb = box if first else aabb.merge(box)
			first = false
		var size := maxf(aabb.size.y, maxf(aabb.size.x, aabb.size.z))
		cam.position = aabb.get_center() + Vector3(0.0, size * 0.25, size * 1.6)
		cam.look_at(aabb.get_center())
		var sheet := Image.create(1024, 512 * 5, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(type)
		for pose in 5:
			var rotations := {}
			var skel: Skeleton3D = a.find_children("*", "Skeleton3D", true, false)[0]
			for bone in skel.get_bone_count():
				rotations[bone] = Quaternion.IDENTITY if pose == 0 else Quaternion(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(), rng.randf_range(-0.5, 0.5))
			var images := []
			for model in [a, b]:
				if model.get_parent() == null: root.add_child(model)
				for other in [a, b]: other.visible = other == model
				var s: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
				for bone in s.get_bone_count():
					s.set_bone_pose_rotation(bone, s.get_bone_rest(bone).basis.get_rotation_quaternion() * rotations[bone])
				for f in 4: await RenderingServer.frame_post_draw
				images.append(root.get_texture().get_image())
			images[0].convert(Image.FORMAT_RGBA8)
			images[1].convert(Image.FORMAT_RGBA8)
			var da: PackedByteArray = images[0].get_data()
			var db: PackedByteArray = images[1].get_data()
			var diff := 0.0
			var px := 0
			for i in range(0, da.size(), 4):
				var d := maxi(absi(da[i] - db[i]), maxi(absi(da[i + 1] - db[i + 1]), absi(da[i + 2] - db[i + 2])))
				diff = maxf(diff, d / 255.0)
				if d > 5: px += 1
			worst = maxf(worst, float(px))
			print("MERGE %-20s pose=%d meshes %d->%d folded=%d max_diff=%.3f differing_px=%d" % [type, pose, meshes_a, meshes_b, folded, diff, px])
			sheet.blit_rect(images[0], Rect2i(0, 0, 512, 512), Vector2i(0, 512 * pose))
			sheet.blit_rect(images[1], Rect2i(0, 0, 512, 512), Vector2i(512, 512 * pose))
		if not shots.is_empty():
			DirAccess.make_dir_recursive_absolute(shots)
			sheet.save_png(shots.path_join("merge_%s.png" % type))
		a.queue_free()
		b.queue_free()
		await process_frame
	print("MERGE done worst_differing_px=%d" % worst)
	quit()
