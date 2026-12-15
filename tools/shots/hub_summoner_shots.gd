extends SceneTree
## Creation and wardrobe stills (Boss 2026-12-15). Windowed, off-screen. Stretch stays on, so 844x390 is the phone canvas.
##   godot --path . --position -3000,0 --resolution 1280x720 --script res://tools/shots/hub_summoner_shots.gd -- --no-auto-quality
##   godot --path . --position -3000,0 --resolution 844x390 --script res://tools/shots/hub_summoner_shots.gd -- --no-auto-quality
## Stills: art_source/hub_sky/grok/<W>x<H>_summoner_{create,wardrobe}.png

const OUT := "res://art_source/hub_sky/grok/"
const Profile := preload("res://logic/profile.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var size := DisplayServer.window_get_size()
	var path := ProjectSettings.globalize_path("%s%dx%d_%s.png" % [OUT, size.x, size.y, name])
	root.get_texture().get_image().save_png(path)
	print("SUMMONER shot ", path)


func _press(node: Node, child_name: String) -> void:
	var button := node.find_child(child_name, true, false)
	if button != null and button.has_signal("pressed"):
		button.pressed.emit()
		for i in 8:
			await process_frame


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var gs = root.get_node("GameState")
	gs.hub_spot = {}
	gs.ensure_profile()
	gs.profile.tutorial = {"version": 1, "step": "", "tour_done": false, "unlock_seen": false}
	gs.profile.appearance = {}
	gs.profile.gacha["owned"] = {}
	var home = load("res://scenes/hub_home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	while not home.world.ready_to_walk:
		await physics_frame
	for i in 8:
		await process_frame
	var creator = home._creator
	if creator == null or not creator.visible:
		push_error("creation did not open")
		quit(1)
		return
	await _press(creator, "Hair_a")
	await _press(creator, "Eye_13")
	await _press(creator, "Skin_tan")
	await _shot("summoner_create")
	var made = await creator.confirm()
	if made != true:
		push_error("confirm failed")
		quit(1)
		return
	for i in 8:
		await process_frame
	home.cards.reduced_motion = true
	home.open_target("tailor")
	for i in 6:
		await process_frame
	var panel = home.cards._panels.get("tailor")
	if panel == null:
		push_error("tailor did not open")
		quit(1)
		return
	panel.reduced_motion = true
	panel.select_category("summoner")
	for i in 8:
		await process_frame
	var academy := panel.find_child("Outfit_academy", true, false) as Control
	if academy != null:
		panel._scroll.ensure_control_visible(academy)
	await _shot("summoner_wardrobe")
	gs.profile.gacha["owned"]["summoner"] = ["royal"]
	panel.refresh()
	for i in 4:
		await process_frame
	var royal := panel.find_child("Outfit_royal", true, false) as Control
	if royal != null:
		panel._scroll.ensure_control_visible(royal)
	for i in 6:
		await process_frame
	await _shot("summoner_wardrobe_royal")
	print("SUMMONER shots done")
	quit(0)
