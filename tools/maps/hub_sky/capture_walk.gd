extends SceneTree
## 30 s walkthrough with the hub's own follow camera, then a crane out past the rim.
## Godot --path . --position -3000,0 --resolution 1280x720 --fixed-fps 30 --script res://tools/maps/hub_sky/capture_walk.gd -- --out=after
## Frames: art_source/hub_sky/lighting/<out>_frames/%04d.jpg, then encode with ffmpeg at 30 fps.
## Loaded at run time, not preloaded: the hub view uses the GameState autoload, which a --script main loop only
## registers after its own script has compiled (a preload here fails with "Identifier not found: GameState").
const SCENE_PATH := "res://client/hub_sky/hub_sky_scene.tscn"
var FRAMES := 900  ## -- --frames=600 for a 20 s cut (the crane takes the last 150 frames)
var CRANE_START := 750


func _initialize() -> void:
	_run.call_deferred()


func _ring(bearing: float, r: float) -> Vector3:
	var b := deg_to_rad(bearing)
	return Vector3(r * sin(b), 0, -r * cos(b))


func _run() -> void:
	var out := "after"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--frames="):
			FRAMES = int(arg.substr(9))
			CRANE_START = FRAMES - 150
	var dir := "res://art_source/hub_sky/%s_frames/" % out
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	root.size = Vector2i(1280, 720)
	var hub: Node3D = (load(SCENE_PATH) as PackedScene).instantiate()
	root.add_child(hub)
	while not hub.ready_to_walk:
		await physics_frame
	var route := [Vector3(0, 0, 15.2), _ring(150, 14.6), _ring(120, 14.6), _ring(90, 14.6), _ring(62, 14.6), _ring(36, 14.6)]
	var index := -1
	var wait_until := 30
	var cam: Camera3D = hub.camera
	var crane_from := Transform3D()
	for frame in FRAMES:
		await process_frame
		var p: Vector3 = hub.player.position
		if index >= 0 and wait_until < 0 and (p.distance_to(route[index]) < 0.6 or hub.cursor >= hub.path.size()):
			wait_until = frame + (24 if index == 0 else 2)
		if frame == wait_until and index < route.size() - 1:
			index += 1
			hub.walk_to(route[index])
			wait_until = -1
		if frame == CRANE_START:
			crane_from = cam.global_transform
			hub.set_physics_process(false)
			hub._pose(0.0, 0.0)
		if frame >= CRANE_START:
			var t := smoothstep(0.0, 1.0, float(frame - CRANE_START) / float(FRAMES - CRANE_START - 20))
			var goal := Transform3D(Basis(), Vector3(31, 9.5, -30)).looking_at(Vector3(4, -7, -4))
			cam.global_transform = crane_from.interpolate_with(goal, t)
			hub.model.apply_pose(1.0 / 30.0)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image.save_jpg(dir + "%04d.jpg" % frame, 0.92) != OK:
			push_error("Frame write failed")
			break
		if frame % 150 == 0:
			print("frame ", frame, " ", p, " leg ", index)
	hub.queue_free()
	await process_frame
	quit()
