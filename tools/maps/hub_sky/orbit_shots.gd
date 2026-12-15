extends SceneTree
## Summoner card orbit + dock spawn camera review shots (tech-artist, 2026-12-15). Run windowed and off-screen:
##   godot --path . --position -3000,0 --resolution 1280x720 --script res://tools/maps/hub_sky/orbit_shots.gd -- --tag=after
##   godot --path . --position -3000,0 --resolution 844x390 --script res://tools/maps/hub_sky/orbit_shots.gd -- --tag=after
##   godot --path . --position -3000,0 --resolution 1280x720 --fixed-fps 30 --script res://tools/maps/hub_sky/orbit_shots.gd -- --walk
##   godot --path . --position -3000,0 --resolution 1280x720 --script res://tools/maps/hub_sky/orbit_shots.gd -- --ring   (doors: camera collision)
## Output: art_source/hub_sky/orbit/<WxH>_<tag>_home.png (the home screen at the dock spawn, UI on),
## <WxH>_<tag>_spawn_noui.png, closeup_cards*.png (1280 only, incl. the reduced-motion fan), walk_frames/%04d.jpg (--walk; encode with ffmpeg).
const OUT := "res://art_source/hub_sky/orbit/"
var home
var size_tag := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String, settle: int = 6) -> void:
	for i in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUT + name + ".png")
	root.get_texture().get_image().save_png(path)
	print("ORBIT shot ", path)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var size := DisplayServer.window_get_size()
	size_tag = "%dx%d" % [size.x, size.y]
	var tag := "after"
	var walk := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			tag = arg.substr(6)
		elif arg == "--walk":
			walk = true
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	gs.skip_banner_press = true
	home = load("res://scenes/hub_home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	while not home.world.ready_to_walk:
		await physics_frame
	for i in 40:
		await process_frame
	var world = home.world
	var cam: Camera3D = world.camera
	var feet := cam.unproject_position(world.player.position)
	var head := cam.unproject_position(world.player.position + Vector3.UP * 1.3)
	var vp := root.get_visible_rect().size
	print("ORBIT camera ", cam.global_position, " pitch ", rad_to_deg(-cam.global_rotation.x), " player ", world.player.position,
		" summoner px height %.0f of %.0f (%.1f%%), feet at %.1f%% down" % [feet.y - head.y, vp.y, 100.0 * (feet.y - head.y) / vp.y, 100.0 * feet.y / vp.y])
	if world.has_node("Summoner/CardOrbit"):
		await _cost(world.get_node("Summoner/CardOrbit"))
	if walk:
		await _walk(world)
		quit()
		return
	if "--ring" in OS.get_cmdline_user_args():
		await _ring(world)
		quit()
		return
	await _shot("%s_%s_home" % [size_tag, tag])
	home._ui_layer.visible = false
	await _shot("%s_%s_spawn_noui" % [size_tag, tag])
	if size.x == 1280 and world.has_node("Summoner/CardOrbit"):
		# Close-up: a side camera at chest height a couple of metres from the Summoner.
		var p: Vector3 = world.player.position
		var close := Camera3D.new()
		world.add_child(close)
		close.fov = 34.0
		close.global_position = p + Vector3(2.1, 1.45, 1.6)
		close.look_at(p + Vector3.UP * 0.85)
		close.current = true
		for i in 25:
			await process_frame
		await _shot("closeup_cards", 1)
		for i in 33:
			await process_frame
		await _shot("closeup_cards_b", 1)
		var orbit = world.get_node("Summoner/CardOrbit")
		orbit.reduced_motion = true
		await _shot("closeup_cards_reduced_motion", 4)
		orbit.reduced_motion = false
		cam.current = true
	home._ui_layer.visible = true
	quit()


## Frame draws/primitives with the card orbit shown and hidden (same frame otherwise).
func _cost(orbit: Node3D) -> void:
	var on := await _counters()
	orbit.visible = false
	var off := await _counters()
	orbit.visible = true
	print("ORBIT cost draws %d -> %d (+%d), primitives %d -> %d (+%d)" % [off.x, on.x, on.x - off.x, off.y, on.y, on.y - off.y])


func _counters() -> Vector2i:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


## 10 s at 30 fps: a stroll from the dock into the plaza and a turn, through the hub's own follow camera, UI on.
func _walk(world) -> void:
	var dir := OUT + "walk_frames/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var route := [Vector3(1.5, 0, -10.0), Vector3(-4.0, 0, -4.0), Vector3(-1.0, 0, 2.0)]
	var index := -1
	var wait_until := 20
	for frame in 300:
		await process_frame
		if index >= 0 and wait_until < 0 and world.cursor >= world.path.size():
			wait_until = frame + 8
		if frame == wait_until and index < route.size() - 1:
			index += 1
			home.world.walk_to(route[index])
			wait_until = -1
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(ProjectSettings.globalize_path(dir + "%04d.jpg" % frame), 0.92)
		if frame % 60 == 0:
			print("ORBIT walk frame ", frame, " ", world.player.position, " leg ", index)


## Restored spots on the ring path (in front of each building door, settled north-up camera): camera collision check.
func _ring(world) -> void:
	home._ui_layer.visible = true
	for id in ["shop", "smith", "tailor", "vault", "gacha", "cards"]:
		if not home.sites.has(id):
			continue
		var door: Vector3 = home.sites[id].door
		world.player.position = Vector3(door.x, 0, door.z)
		world.departure = 1.0
		world._follow(0.0)
		for i in 40:
			await physics_frame
		var cam: Camera3D = world.camera
		var focus: Vector3 = world.player.position + Vector3.UP * 0.65
		var feet := cam.unproject_position(world.player.position)
		var head := cam.unproject_position(world.player.position + Vector3.UP * 1.3)
		print("ORBIT ring %s at %s: arm %.1f m, pitch %.1f deg (lift %.1f), summoner %.0f px tall" % [id, door,
			cam.global_position.distance_to(focus), rad_to_deg(asin((cam.global_position.y - focus.y) / cam.global_position.distance_to(focus))),
			rad_to_deg(world.lift), feet.y - head.y])
		await _shot("%s_ring_%s" % [size_tag, id])
