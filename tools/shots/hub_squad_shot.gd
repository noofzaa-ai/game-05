extends SceneTree
## Screenshot: the hub (card deck screen) with the squad tray. godot --path . --script res://tools/shots/hub_squad_shot.gd -- 1280x720 OUT.png
func _initialize():
	call_deferred("run")

func run():
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(int(args[0].split("x")[0]), int(args[0].split("x")[1]))
	root.size = size
	DisplayServer.window_set_size(size)
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	if args.has("old"):  # an old save (races, a 3-card squad), loaded through the deck repair
		var Deck := preload("res://logic/card_deck.gd")
		var old: Dictionary = gs.profile.card_deck.duplicate(true)
		for pair in [["sword_shield", "human"], ["greatsword", "viking"], ["longbow", "elf"]]:
			old["cards"][pair[0]]["race"] = pair[1]
		old["squad"] = Deck.STARTER_SQUAD.duplicate()
		gs.profile.card_deck = Deck.repaired(old)
		gs.profile.tutorial["step"] = "done"
		gs.profile.tutorial["tour_done"] = true
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(2.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[1])
	print("SQUAD ", gs.profile.card_deck.get("squad"))
	quit()
