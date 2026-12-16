extends SceneTree
## Dock opening-shot sweep (tech-artist 2026-12-15): renders the home screen at the spawn for a list of opening arms.
##   godot --path . --position -3000,0 --resolution 1280x720 --script res://tools/maps/hub_sky/spawn_sweep.gd -- --tag=x
## Output: art_source/hub_sky/orbit/sweep/<tag>_<i>.png (+ top.png, an overhead of the dock end).
## Each variant: [back, up, lead, spawn z offset, facing x, facing z].
const OUT := "res://art_source/hub_sky/orbit/sweep/"
const VARIANTS := [[6.9, 8.6, 2.6, 0.0, 0.0, 1.0], [4.8, 4.2, 3.4, 0.0, 0.0, 1.0]]  # the old opening arm, the new one


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tag := "x"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.substr(6)
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	gs.skip_banner_press = true
	var home = load("res://scenes/hub_home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	var world = home.world
	while not world.ready_to_walk:
		await physics_frame
	var spawn: Vector3 = world.get_node("Markers/hub_spawn").position
	for i in VARIANTS.size():
		var v: Array = VARIANTS[i]
		world.open_back = v[0]
		world.open_up = v[1]
		world.open_lead = v[2]
		world.player.position = spawn + Vector3(0, 0, v[3])
		world.arm = 1.0
		world.facing = Vector2(v[4], v[5]).normalized()
		world._pose(0.1, 0.0)
		world._follow(0.0)
		for f in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var cam: Camera3D = world.camera
		var feet := cam.unproject_position(world.player.position)
		var head := cam.unproject_position(world.player.position + Vector3.UP * 1.3)
		print("SWEEP %d %s cam=%s pitch=%.1f summoner %.0f px tall, feet %.0f px down" % [i, v, cam.global_position, rad_to_deg(-cam.global_rotation.x), feet.y - head.y, feet.y])
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "%s_%d.png" % [tag, i]))
	home._ui_layer.visible = false
	var top := Camera3D.new()
	world.add_child(top)
	top.projection = Camera3D.PROJECTION_ORTHOGONAL
	top.size = 34.0
	top.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)), Vector3(0, 60, -16))
	top.current = true
	for f in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "%s_top.png" % tag))
	quit()
