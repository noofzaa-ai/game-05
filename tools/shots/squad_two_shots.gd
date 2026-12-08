extends SceneTree
## Hub tray with SQUAD_MAX 2 (director 2026-12-08) and a fight with two build cards. Run windowed:
##   godot --path . --script res://tools/shots/squad_two_shots.gd -- <tray_one|tray_two|fight> <out.png>
## In-memory profile only (never saved).
func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := str(args[0])
	var out := str(args[1])
	var size := Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	gs.profile.unlocks[preload("res://logic/unlocks.gd").flag()] = true
	match kind:
		"tray_one":
			Deck.set_squad(gs.profile.card_deck, ["sword_shield"])
		"tray_two", "fight":
			Deck.set_squad(gs.profile.card_deck, ["sword_shield", "magic"])
	if kind == "fight":
		for cls in ["sword_shield", "magic"]:
			gs.profile.card_deck["cards"][cls]["progress"] = {"level": 30, "xp": 0}
		Deck.set_build(gs.profile.card_deck, "sword_shield", {"nodes": [], "skills": [{"id": "clean_stroke", "runes": []}, {"id": "rending_cut", "runes": []}]})
		Deck.set_build(gs.profile.card_deck, "magic", {"nodes": [], "skills": [{"id": "ember_bolt", "runes": [{"id": "fork", "tier": 1}]}, {"id": "mending_ink", "runes": []}]})
		gs.start_journey("goblin_waves", 4242)
		var seen := {}
		for i in 60 * 40:
			await process_frame
			var session = gs.get_session()
			if session != null:
				for e in session.events:
					if str(e.get("type", "")) == "build_cast":
						seen[int(e["player"])] = true
			if seen.size() >= 2 and i > 300:
				break
		print("CASTERS ", seen.keys())
	else:
		var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
		root.add_child(screen)
		await create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("SHOT ", out, " squad ", gs.profile.card_deck["squad"])
	quit()
