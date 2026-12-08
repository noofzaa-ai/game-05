extends SceneTree
## Measures the Build tab tree on a real window: draw calls and frame time while panning and zooming for 240 frames.
##   godot --path . --script res://tools/shots/build_tree_perf.gd -- [WxH]
func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var size := Vector2i(844, 390)
	if args.size() > 0 and str(args[0]).contains("x"):
		size = Vector2i(int(args[0].split("x")[0]), int(args[0].split("x")[1]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(1.0).timeout
	screen.open_character("sword_shield")
	await create_timer(0.5).timeout
	var ch = screen._character
	for label in ["equipment", "build"]:
		ch.select_tab(label)
		var tv = ch._build_tab.tree_view
		tv.fit_all()
		await create_timer(0.5).timeout
		var calls := 0.0
		var t0 := Time.get_ticks_usec()
		var redraw0: int = tv.redraws
		for i in 240:
			if label == "build":
				if i < 120:
					tv.pan += Vector2(2.0, 1.0) if (i / 30) % 2 == 0 else Vector2(-2.0, -1.0)
					tv._apply_view()
				else:
					tv.zoom_by(1.01 if i < 180 else 1.0 / 1.01, tv.size * 0.5)
			await process_frame
			calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 240.0
		print("PERF %s %s: %.2f ms/frame, %.0f draw calls/frame, layer re-records %d" % [label, size, ms, calls / 240.0, tv.redraws - redraw0])
	quit()
