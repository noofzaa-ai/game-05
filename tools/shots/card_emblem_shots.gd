extends SceneTree
## The card emblems (Boss 2026-12-09, Set B brush marks) where a card's emblem shows outside the fight: the hub squad
## tray, and the card editor's CardView badge. Run windowed:
##   godot --path . --script res://tools/shots/card_emblem_shots.gd -- <out_dir> <W>x<H>
func _initialize():
	call_deferred("run")


func run():
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "res://build/fight_hud/v2"
	var dims := (str(args[1]) if args.size() > 1 else "1280x720").split("x")
	var size := Vector2i(int(dims[0]), int(dims[1]))
	root.size = size
	DisplayServer.window_set_size(size)
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(2.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/hub_%dx%d.png" % [out, size.x, size.y])
	if screen.has_method("_open_editor"):
		screen._open_editor("magic")
		await create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/card_editor_%dx%d.png" % [out, size.x, size.y])
	print("EMBLEM SHOTS done")
	quit()
