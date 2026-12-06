extends SceneTree
## Evidence shots for the race / ultimate / combo / old-tree removal (Boss 2026-12-06). Run windowed (not headless):
##   godot --path . --script res://tools/shots/remove_old_shots.gd -- <hub_new|hub_old|tutorial|fight> <out.png> [WxH]
## In-memory profiles only (never saved). hub_new = a brand new player (tutorial welcome step), hub_old = an old save with
## races, old tree points and a 3-card squad loaded through the repair, tutorial = the tutorial's first step on the hub,
## fight = a squad fight a few seconds in.
func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := str(args[0])
	var out := str(args[1])
	var size := Vector2i(1920, 1080)
	if args.size() > 2 and str(args[2]).contains("x"):
		size = Vector2i(int(args[2].split("x")[0]), int(args[2].split("x")[1]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	var Profile := preload("res://logic/profile.gd")
	match kind:
		"hub_new", "tutorial":
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			var fresh = Profile.new_player(gs.item_rules, gs.camp_data, rng)
			fresh.name = "Newcomer"
			fresh.created = true
			gs.profile.card_deck = fresh.card_deck
			gs.profile.tutorial = fresh.tutorial if kind == "tutorial" else Profile.done_tutorial()
			gs.profile.unlocks = fresh.unlocks
		"hub_old":
			var old: Dictionary = gs.profile.to_dict()
			var races := {"sword_shield": "human", "greatsword": "viking", "longbow": "elf", "magic": "runeborn"}
			for card in races:
				old["card_deck"]["cards"][card]["race"] = races[card]
				old["card_deck"]["cards"][card]["skill_tree"] = {"class": ["x"], "race": ["y"], "combo": []}
				old["card_deck"]["cards"][card]["progress"] = {"level": 12, "xp": 30}
			old["card_deck"]["squad"] = ["greatsword", "longbow", "sword_shield"]
			old.erase("tutorial")
			var loaded = Profile.from_dict(JSON.parse_string(JSON.stringify(old)), gs.item_rules, gs.camp_data)
			gs.profile.card_deck = loaded.card_deck
			gs.profile.tutorial = loaded.tutorial
			gs.profile.unlocks = loaded.unlocks
	print("SQUAD ", gs.profile.card_deck.get("squad"), " STEP ", gs.profile.tutorial.get("step"))
	if kind == "fight":
		gs.profile.card_deck["squad"] = ["sword_shield"]
		gs.profile.tutorial = Profile.done_tutorial()
		gs.start_stage(gs.Mode.PVE, "goblin_base_gate")
		for i in 420:
			await process_frame
	else:
		var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
		root.add_child(screen)
		await create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("SHOT ", out)
	quit()
