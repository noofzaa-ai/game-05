extends SceneTree
## Evidence shots for the character screen's Stats tab (Boss 2026-12-11). Run windowed (not headless):
##   godot --path . --script res://tools/shots/stats_tab_shots.gd -- <top|scrolled> <out.png> [WxH] [th]
## The Great Sword card at level 30 (in-memory profile, never saved): 4 crit-rate jewellery + a PEN ring (level-15 boss
## pieces), the Pharaoh card in the weapon, the two-hand PEN grip and fire element nodes (tests/test_card_stats.gd dress),
## plus a frost element node (crit rate over the cap: "100% (131)"). scrolled = the list scrolled to its end.
## `th` = Thai menus and words.
func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var stat := str(args[0])
	var out := str(args[1])
	var size := Vector2i(1280, 720)
	if args.size() > 2 and str(args[2]).contains("x"):
		size = Vector2i(int(args[2].split("x")[0]), int(args[2].split("x")[1]))
	var CardTokens = preload("res://client/card_tokens.gd")
	if args.has("th"):
		CardTokens.language = "th"
		var lo = preload("res://client/language_options.gd")
		lo._loaded = true
		lo._value = "th"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	var CardBuild := preload("res://logic/build/card_build.gd")
	var b: Dictionary = preload("res://tests/test_card_stats.gd").dress({"profile": gs.profile, "rules": gs.item_rules})
	b = CardBuild.with_node(b, "greatsword", 30, "might_grips_of_weight_m5", "frost") if CardBuild.allocate_problem(b, "greatsword", 30, "might_grips_of_weight_m5").is_empty() else b
	preload("res://logic/card_deck.gd").set_build(gs.profile.card_deck, "greatsword", b)
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(1.0).timeout
	screen.open_character("greatsword")
	await create_timer(0.8).timeout
	var ch = screen._character
	ch.select_tab("stats")
	await process_frame
	if stat == "scrolled":  # the end of the list (phone: the element rows)
		var sc: ScrollContainer = ch._stats_tab._scroll
		sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)
	await create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("SHOT ", out)
	quit()
