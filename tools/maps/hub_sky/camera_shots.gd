extends SceneTree
## Player hub camera review shots (Boss 2026-12-16 "camera locked, I only see the head"). Run windowed, off-screen:
##   godot --path . --position -3000,0 --resolution 1280x720 --script res://tools/maps/hub_sky/camera_shots.gd
##   godot --path . --position -3000,0 --resolution 844x390 --script res://tools/maps/hub_sky/camera_shots.gd
## Output: art_source/hub_camera/<WxH>_<name>.png: dock opening, default, closest, farthest, rotated 90, and beside a
## house where the collision lifts the arm and where it pulls in.
const OUT := "res://art_source/hub_camera/"
var home
var tag := ""


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String, settle: int = 20) -> void:
	for i in settle:
		await process_frame
	await RenderingServer.frame_post_draw
	var world = home.world
	var cam: Camera3D = world.camera
	var feet := cam.unproject_position(world.player.position)
	var head := cam.unproject_position(world.player.position + Vector3.UP * 1.3)
	var focus: Vector3 = world.player.position + Vector3.UP * 0.65
	var d: Vector3 = cam.global_position - focus
	var path := ProjectSettings.globalize_path(OUT + "%s_%s.png" % [tag, name])
	root.get_texture().get_image().save_png(path)
	print("CAM %s dodge %.0f pitch %.1f arm %.2f lift %.1f zoom %.2f yaw %.0f summoner %.0f px (feet y %.0f) -> %s" % [name,
		rad_to_deg(home.world.dodge), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length())), d.length(), rad_to_deg(world.lift), world.zoom,
		rad_to_deg(world.yaw), feet.y - head.y, feet.y, path])


func _place(at: Vector3, zoom: float, yaw: float) -> void:
	var world = home.world
	world.path.clear()
	world.player.position = at
	world.zoom = zoom
	world.yaw = yaw
	world._follow(0.0)
	# the Summoner turns to face the camera (as if walking toward it), so each still shows whether the face reads
	var to_cam: Vector3 = world.camera.global_position - at
	world.facing = Vector2(to_cam.x, to_cam.z).normalized()
	world._pose(0.0, 0.0)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var size := DisplayServer.window_get_size()
	tag = "%dx%d" % [size.x, size.y]
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	gs.skip_banner_press = true
	home = load("res://scenes/hub_home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	while not home.world.ready_to_walk:
		await physics_frame
	var world = home.world
	await _shot("01_dock_opening", 40)
	world.departure = 1.0
	var spawn: Vector3 = world.player.position
	_place(spawn, world.ZOOM_DEFAULT, 0.0)
	await _shot("02_default")
	_place(spawn, 0.0, 0.0)
	await _shot("03_closest")
	_place(spawn, 1.0, 0.0)
	await _shot("04_farthest")
	_place(spawn, world.ZOOM_DEFAULT, PI / 2)
	await _shot("05_rotated90")
	# beside a house: the door spot + yaw where the collision works hardest (lift, then pull-in)
	var best_lift := []
	var best_pull := []
	for id in ["smith", "tailor", "shop", "vault", "gacha", "cards", "tower"]:
		var door := world.get_node_or_null("Markers/hub_" + id) as Node3D
		if door == null:
			continue
		for k in 16:
			_place(Vector3(door.position.x, 0, door.position.z), world.ZOOM_DEFAULT, k * PI / 8.0)
			if best_lift.is_empty() or world.lift > best_lift[0]:
				best_lift = [world.lift, door.position, k * PI / 8.0, id]
			if best_pull.is_empty() or world.arm < best_pull[0]:
				best_pull = [world.arm, door.position, k * PI / 8.0, id]
	print("CAM lift case ", best_lift, " pull case ", best_pull)
	_place(Vector3(best_lift[1].x, 0, best_lift[1].z), world.ZOOM_DEFAULT, best_lift[2])
	await _shot("06_house_lift_" + best_lift[3])
	# Boss's case: at the Storage (vault) door, the default camera yaw puts the building behind the Summoner
	var vault := world.get_node("Markers/hub_vault") as Node3D
	_place(Vector3(vault.position.x, 0, vault.position.z), world.ZOOM_DEFAULT, 0.0)
	await _shot("07_door_vault_default_yaw")
	# the old worst pull-in: the Card Hall door with the camera turned into the hall
	var hall := world.get_node("Markers/hub_cards") as Node3D
	_place(Vector3(hall.position.x, 0, hall.position.z), world.ZOOM_DEFAULT, 1.5 * PI)
	await _shot("08_door_cardhall_facing_wall")
	# the everyday case: walking past a house with the camera at its default yaw (house between Summoner and camera)
	var best_walk := []
	for id in ["smith", "tailor", "shop", "vault", "gacha", "cards", "tower"]:
		var door := world.get_node_or_null("Markers/hub_" + id) as Node3D
		if door == null:
			continue
		for dx in [-3.0, -1.5, 0.0, 1.5, 3.0]:
			for dz in [-3.0, -1.5, 0.0, 1.5, 3.0]:
				var at := Vector3(door.position.x + dx, 0, door.position.z + dz)
				if not home.on_navmesh(at, 0.05):
					continue
				_place(at, world.ZOOM_DEFAULT, 0.0)
				var score: float = world.lift + absf(world.dodge) + (1.0 - world.arm) * 2.0
				if best_walk.is_empty() or score > best_walk[0]:
					best_walk = [score, at, id]
	print("CAM walk-past case ", best_walk)
	_place(best_walk[1], world.ZOOM_DEFAULT, 0.0)
	await _shot("09_house_default_yaw_" + best_walk[2])
	quit()
