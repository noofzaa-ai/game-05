extends SceneTree
## Banner Press stills, and with --clip a 20s pull (12 fps, frames for ffmpeg).
## Windowed, off-screen. Stretch stays on, so 844x390 is the phone canvas.
##   godot --path . --position -3000,0 --resolution 1280x720 --script res://tools/shots/hub_gacha_shots.gd
##   godot --path . --position -3000,0 --resolution 844x390 --script res://tools/shots/hub_gacha_shots.gd
##   godot --path . --position -3000,0 --resolution 1280x720 --script res://tools/shots/hub_gacha_shots.gd -- --clip
## Stills: art_source/hub_sky/grok/<W>x<H>_gacha_*.png
## Clip frames: the directory printed as GACHA_CLIP_DIR (deleted after ffmpeg).

const OUT := "res://art_source/hub_sky/grok/"
const Profile := preload("res://logic/profile.gd")
const FRAMES := "C:/Users/wanwi/AppData/Local/Temp/hub_gacha_frames"
const FPS := 12
const CLIP_S := 20


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var size := DisplayServer.window_get_size()
	var path := ProjectSettings.globalize_path("%s%dx%d_%s.png" % [OUT, size.x, size.y, name])
	root.get_texture().get_image().save_png(path)
	print("GACHA shot ", path)


## Rolls x10 through the local command until one result includes a legendary. The client never grants.
func _legendary_pull(gs) -> Dictionary:
	var session = gs.session
	for seed in 400:
		gs.profile.gacha["coins"] = 10
		gs.profile.gacha["owned"] = {}
		gs.profile.gacha["pity"] = {}
		gs.profile.gacha["shards"] = {}
		session._command_rng.seed = seed
		var result: Dictionary = session.command({"type": "gacha_pull", "box": "summoner", "count": 10})
		for row in result.get("pulls", []):
			if row is Dictionary and str(row.get("rarity", "")) == "legendary":
				print("GACHA seed ", seed)
				return result
	push_error("no legendary in 400 seeds")
	return {}


func _clear_frames() -> void:
	DirAccess.make_dir_recursive_absolute(FRAMES)
	var dir := DirAccess.open(FRAMES)
	if dir == null:
		return
	for name in dir.get_files():
		if name.ends_with(".png"):
			dir.remove(name)


func _run() -> void:
	var clip := OS.get_cmdline_user_args().has("--clip")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var gs = root.get_node("GameState")
	gs.hub_spot = {}
	gs.ensure_profile()
	gs.profile.tutorial = Profile.done_tutorial()
	gs.profile.gacha["coins"] = 0
	gs.profile.gacha["owned"] = {}
	gs.profile.gacha["pity"] = {}
	gs.profile.gacha["shards"] = {}
	var home = load("res://scenes/hub_home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	while not home.world.ready_to_walk:
		await physics_frame
	for i in 20:
		await process_frame
	if clip:
		await _clip(gs, home)
		return
	await _shot("gacha_popup")
	home._hide_banner()
	home.open_building("gacha")
	for i in 8:
		await process_frame
	var panel = home.cards._panels["gacha"]
	panel.reduced_motion = true
	await _shot("gacha_summoner")
	panel.select_box("card")
	for i in 4:
		await process_frame
	await _shot("gacha_card")
	panel.select_box("summoner")
	gs.profile.gacha["coins"] = 11
	panel.refresh()
	var one: Dictionary = gs.session.command({"type": "gacha_pull", "box": "summoner", "count": 1})
	panel.set_process(false)
	panel.show_pull_frame(one.get("pulls", []), 0.45)
	for i in 3:
		await process_frame
	await _shot("gacha_reveal")
	panel._end_reveal()
	var ten := _legendary_pull(gs)
	panel.refresh()
	panel.show_summary_frame(ten.get("pulls", []))
	for i in 3:
		await process_frame
	await _shot("gacha_summary")
	panel._end_reveal()
	panel.refresh()
	panel._sheet.visible = false
	panel._rates_button.pressed.emit()
	for i in 3:
		await process_frame
	await _shot("gacha_rates")
	print("GACHA_SHOTS DONE")
	quit()


func _clip(gs, home) -> void:
	home._hide_banner()
	home.open_building("gacha")
	for i in 8:
		await process_frame
	var panel = home.cards._panels["gacha"]
	panel.set_process(false)
	panel.reduced_motion = false
	var ten := _legendary_pull(gs)
	panel.refresh()
	panel.start_reveal(ten.get("pulls", []))
	_clear_frames()
	var count := CLIP_S * FPS
	for f in count:
		panel.reveal_tick(1.0 / float(FPS))
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/frame_%04d.png" % [FRAMES, f])
		if f % 24 == 0:
			print("GACHA frame ", f)
	print("GACHA_CLIP_DIR ", FRAMES)
	print("GACHA_CLIP_FRAMES ", count)
	quit()
