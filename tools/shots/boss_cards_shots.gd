extends SceneTree
## Windowed proof: -- all|tilt|handbook|socket|drop|album_silver|silver|silver_miniboss|drop_silver out.png 844x390
## Run each silver kind at both 1280x720 and 844x390.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := str(args[0]) if args.size() > 0 else "all"
	var out := str(args[1]) if args.size() > 1 else "res://build/boss_cards/all_1280x720.png"
	var pixels := Vector2i(1280, 720)
	if args.size() > 2:
		var bits := str(args[2]).split("x")
		pixels = Vector2i(int(bits[0]), int(bits[1]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(pixels)
	root.size = pixels
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	var entries := preload("res://logic/boss_cards.gd").entries_all()
	gs.profile.boss_cards.clear()
	gs.profile.boss_card_collection.clear()
	var n := 0
	for id in entries:
		if kind not in ["handbook", "album_silver"] or n < 2 or id == "card_goblin_knight" or id == "card_goblin":
			gs.profile.boss_cards[id] = 1
			gs.profile.boss_card_collection[id] = true
		n += 1
	var weapon = gs.profile.loadout_of("sword_shield").item_at("weapon", 0)
	if kind == "socket": preload("res://logic/boss_cards.gd").socket(gs.profile, weapon, "card_goblin_chief")
	var screen = load("res://client/boss_cards_screen.gd").new()
	if kind in ["drop", "drop_silver"]: screen.heading = preload("res://client/card_tokens.gd").t("boss_drop")
	screen.setup(gs.profile, weapon if kind == "socket" else null)
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await create_timer(1.0).timeout
	if kind in ["silver", "silver_miniboss", "drop_silver"]:
		screen.open_card("card_goblin_knight" if kind == "silver_miniboss" else "card_goblin")
	if kind in ["tilt", "drop"]:
		screen.open_card("card_goblin_chief")
		if kind == "tilt":
			screen.detail_card._pointer = Vector2(0.9, -0.5)
			screen.detail_card._has_pointer = true
			screen.detail_card._tilt = screen.detail_card._pointer
			# Freeze an exaggerated turn for review of the same live perspective material.
			screen.detail_card._update_warp()
	await create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	root.get_texture().get_image().save_png(out)
	print("SHOT ", out)
	quit()
