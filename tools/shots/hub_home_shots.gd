extends SceneTree
## Sky Island hub home review shots (client/hub_home.gd). Run windowed and off-screen, once per size:
##   godot --path . --position -3000,0 --resolution 1280x720 --script res://tools/shots/hub_home_shots.gd
##   godot --path . --position -3000,0 --resolution 844x390 --script res://tools/shots/hub_home_shots.gd
## Output: art_source/hub_sky/ui/<W>x<H>_<view>.png. The profile's tutorial is marked done (the island is home).
const OUT := "res://art_source/hub_sky/ui/"
var home
var tag := ""
var gs


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUT + tag + "_" + name + ".png")
	root.get_texture().get_image().save_png(path)
	print("HUBHOME shot ", path)


func _open(what: String, frames: int = 20) -> void:
	home.open_target(what)
	for i in frames:
		await process_frame


func _close() -> void:
	home.cards.tutorial_close_panels()
	if home.view == "cards":
		home.show_island()
	for i in 6:
		await process_frame


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var size := DisplayServer.window_get_size()
	tag = "%dx%d" % [size.x, size.y]
	gs = root.get_node("GameState")
	gs.hub_spot = {}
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
	print("HUBHOME view=", home.view, " canvas=", home._ui.get_viewport_rect().size, " phone=", home._phone, " s=", home._s)
	await _shot("home")
	# walk the Summoner to the Blacksmith door: the Enter plate shows over it
	home.world.player.position = home.sites["smith"].door + Vector3(0.4, 0, 0.9)
	home.world.departure = 1.0
	for i in 30:
		await physics_frame
	print("HUBHOME near=", home.near, " prompt=", home._prompt.visible, " text=", home._prompt.text)
	await _shot("near_smith")
	await _open("blacksmith")
	await _shot("panel_blacksmith")
	await _close()
	await _open("shop")
	await _shot("panel_shop")
	await _close()
	await _open("storage")
	await _shot("panel_vault")
	await _close()
	await _open("tailor")
	await _shot("panel_tailor")
	await _close()
	await _open("quests")
	await _shot("panel_quests")
	await _close()
	await _open("gacha")
	await _shot("panel_gacha")
	await _close()
	await _open("fight", 30)
	await _shot("fight_map")
	await _close()
	await _open("cards", 40)
	await _shot("my_cards")
	await _close()
	# back from a fight: a new home scene puts the Summoner on the spot they left (here: by the shop, facing west)
	home.world.path.clear()
	home.world.player.position = home.sites["shop"].door + Vector3(0.5, 0, 0.5)
	home.world.facing = Vector2.LEFT
	for i in 4:
		await process_frame
	home.queue_free()
	await process_frame
	home = load("res://scenes/hub_home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	while not home.world.ready_to_walk:
		await physics_frame
	for i in 30:
		await process_frame
	print("HUBHOME back at ", home.world.player.position, " facing ", home.world.facing)
	await _shot("back_from_fight")
	# a new player: the island first, My Cards pulsing with its line
	home.queue_free()
	await process_frame
	gs.hub_spot = {}
	gs.profile.tutorial = {"version": 1, "step": "", "tour_done": false, "unlock_seen": false}
	home = load("res://scenes/hub_home.tscn").instantiate()
	root.add_child(home)
	current_scene = home
	while not home.world.ready_to_walk:
		await physics_frame
	for i in 40:
		await process_frame
	await _shot("new_player")
	home._cards_button.pressed.emit()
	for i in 40:
		await process_frame
	await _shot("new_player_cards_tutorial")
	quit()
