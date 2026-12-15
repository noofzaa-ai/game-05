extends SceneTree
## Fixed review cameras for the hub lighting pass, plus per-view primitives, draws and frame time.
## Godot --path . --position -3000,0 --resolution 1600x900 --script res://tools/maps/hub_sky/capture_lighting.gd -- --out=after
## Output: art_source/hub_sky/lighting/<out>/<view>.png and a timing table on stdout.
## Loaded at run time, not preloaded: the hub view uses the GameState autoload, which a --script main loop only
## registers after its own script has compiled (a preload here fails with "Identifier not found: GameState").
const SCENE_PATH := "res://client/hub_sky/hub_sky_scene.tscn"
var root_dir := "res://art_source/hub_sky/lighting/"  ## -- --root=ink writes under art_source/hub_sky/ink/
## name: [camera position, look-at, fov, player position]
const VIEWS := {
	"spawn": [Vector3(0, 8.2, -25.6), Vector3(0, 0.4, -13.0), 52.0, Vector3(0, 0, -19)],
	"plaza_centre": [Vector3(-7, 10.5, -11), Vector3(2, 0, 6), 55.0, Vector3(0, 0, 0)],
	"banner_press": [Vector3(2.6, 4.3, 9.5), Vector3(0, 2.6, 19.5), 50.0, Vector3(0.8, 0, 15.2)],
	"rim_falls": [Vector3(6, 4.5, -38), Vector3(-14, -11, -13), 58.0, Vector3(0, 0, -30)],
	"overview": [Vector3(8, 59, 50), Vector3(0, -5.5, -1.5), 40.0, Vector3(0, 0, -19)],
	"house_close": [Vector3(-11.2, 2.6, 5.0), Vector3(-18.6, 3.4, 8.3), 50.0, Vector3(-12.5, 0, 5.4)],
	"roof_close": [Vector3(-12.6, 10.5, 2.4), Vector3(-18.6, 6.2, 8.3), 50.0, Vector3(-12.5, 0, 5.4)],
	"press_close": [Vector3(2.2, 3.4, 12.4), Vector3(0, 2.7, 19.0), 48.0, Vector3(1.2, 0, 15.0)],
	"press_trim": [Vector3(-2.2, 4.0, 14.2), Vector3(-2.6, 2.9, 19.3), 45.0, Vector3(-1.5, 0, 15.5)],
	# Ink round 2 (far-distance fade): from the north pier across the whole island, landmarks at ~12-62 m.
	"far_rim": [Vector3(-3.0, 12.5, -42.0), Vector3(2.0, 1.0, 10.0), 50.0, Vector3(0, 0, -30)],
}
const Mask := preload("res://tools/maps/hub_sky/ink_mask.gd")
var out := "after"
var only: PackedStringArray = []  ## -- --only=far_rim,spawn
var mask := false  ## -- --mask: also save <view>_inkmask.png (hub hull pixels keyed with their camera depth)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		if arg.begins_with("--root="):
			root_dir = "res://art_source/hub_sky/%s/" % arg.substr(7)
		if arg.begins_with("--only="):
			only = arg.substr(7).split(",")
		if arg == "--mask":
			mask = true
	_run.call_deferred()


func _run() -> void:
	var dir := root_dir + out + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1600, 900)
	root.content_scale_size = Vector2i(1280, 720)
	var hub: Node3D = (load(SCENE_PATH) as PackedScene).instantiate()
	root.add_child(hub)
	while not hub.ready_to_walk:
		await physics_frame
	for i in 10:
		await physics_frame
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	# The game's own opening camera, as a player sees it.
	await _settle(30)
	if only.is_empty() or "spawn_default" in only:
		await _save(dir + "spawn_default.png")
		if mask:
			await Mask.save(hub, root, dir + "spawn_default_inkmask.png")
		print("VIEW spawn_default ", _stats(await _timing(vp)))
	hub.set_physics_process(false)
	var sun := hub.get_node("DirectionalLight3D") as DirectionalLight3D
	var game_shadow := sun.directional_shadow_max_distance
	for view in VIEWS:
		if not only.is_empty() and not view in only:
			continue
		var v: Array = VIEWS[view]
		hub.player.position = v[3]
		hub.facing = Vector2(0, 1)
		hub._pose(0.5, 0.0)
		sun.directional_shadow_max_distance = 140.0 if view == "overview" else game_shadow
		hub.camera.position = v[0]
		hub.camera.look_at(v[1])
		hub.camera.fov = v[2]
		await _settle(8)
		await _save(dir + view + ".png")
		if mask:
			await Mask.save(hub, root, dir + view + "_inkmask.png")
		var t: Dictionary = await _timing(vp)
		var art := hub.get_node("ArtScene") as Node3D
		art.visible = false
		var bare: Dictionary = await _timing(vp, 12)
		art.visible = true
		print("VIEW ", view, " ", _stats(t), " map_prims=%d map_draws=%d" % [t.prims - bare.prims, t.draws - bare.draws])
	hub.queue_free()
	await process_frame
	quit()


func _settle(frames: int) -> void:
	for i in frames:
		await RenderingServer.frame_post_draw


func _timing(vp: RID, n := 120) -> Dictionary:
	var cpu := 0.0
	var gpu := 0.0
	var wall := 0.0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		wall += ms
		worst = maxf(worst, ms)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	return {"wall": wall / n, "worst": worst, "cpu": cpu / n, "gpu": gpu / n,
		"prims": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}


func _stats(t: Dictionary) -> String:
	return "prims=%d draws=%d frame=%.2fms worst=%.2fms render_cpu=%.2fms gpu=%.2fms" % [t.prims, t.draws, t.wall, t.worst, t.cpu, t.gpu]


func _save(path: String) -> void:
	var image := root.get_texture().get_image()
	var err := image.save_png(path)
	if err != OK:
		push_error("save failed " + path)
