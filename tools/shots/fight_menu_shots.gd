extends SceneTree
## Evidence shots of the fight menu (client/fight_menu.gd): a REAL auto-battle fight (goblin_waves, 2 cards), the gear
## in the HUD, then the open menu, then the retreat confirm step. Run windowed (not headless), off-screen:
##   godot --path . --position -3000,0 --script res://tools/shots/fight_menu_shots.gd -- <out_dir> <W>x<H> <tag> [th]
## In-memory profile only (never saved). The player's audio file is untouched (no slider is moved).

func _initialize() -> void:
	call_deferred("run")


func _shot(out: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s.png" % [out, name]
	root.get_texture().get_image().save_png(path)
	print("SHOT ", path)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "res://build/fight_menu"
	var dims := (str(args[1]) if args.size() > 1 else "1280x720").split("x")
	var tag := str(args[2]) if args.size() > 2 else "shot"
	if args.size() > 3 and str(args[3]) == "th":
		preload("res://client/card_tokens.gd").language = "th"
	var size := Vector2i(int(dims[0]), int(dims[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	var Profile := preload("res://logic/profile.gd")
	gs.profile.tutorial = Profile.done_tutorial()
	Deck.set_squad(gs.profile.card_deck, ["greatsword", "magic"])
	gs.squad_size = 2
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		quit(1)
		return
	var menu = null
	for i in 60 * 30:
		await process_frame
		var stage = current_scene
		if stage != null and stage.get("_fight_menu") != null and i > 60 * 6:
			menu = stage._fight_menu
			break
	if menu == null:
		print("NO MENU")
		quit(1)
		return
	await _shot(out, "%s_%dx%d_1_hud" % [tag, size.x, size.y])
	menu.open()
	for i in 10: await process_frame
	await _shot(out, "%s_%dx%d_2_menu" % [tag, size.x, size.y])
	var retreat: Button = menu.panel.find_child("Retreat", true, false)
	# the fight is mid-wave: Retreat is disabled. Show the confirm step as it looks between stages too.
	var j = gs.journey
	var saved_state = j.state
	j.state = "choosing"
	menu._confirming = true
	menu._build_panel()
	for i in 6: await process_frame
	await _shot(out, "%s_%dx%d_3_confirm_between_stages" % [tag, size.x, size.y])
	j.state = saved_state
	menu.close()
	quit()
