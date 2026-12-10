extends SceneTree
## Evidence shots for the in-game build screens (build system step 3). Run windowed (not headless):
##   godot --path . --script res://tools/shots/build_ui_shots.gd -- <kind> <out.png> [WxH] [th]
## kind: equipment | tree_out | tree_in | skills | rune_picker | skill_picker | preview | preview_1 | preview_2 (the open
## preview switched to the 2nd / 3rd equipped skill) | picker_preview (a picker entry's Preview) | element_picker |
## element_node. `th` = Thai descriptions (in memory, the setting is not saved). In-memory profile only (never saved):
## the Sword & Shield card at level 30 with a sample build sent through the real card_build command.
func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := str(args[0])
	var out := str(args[1])
	var size := Vector2i(1280, 720)
	if args.size() > 2 and str(args[2]).contains("x"):
		size = Vector2i(int(args[2].split("x")[0]), int(args[2].split("x")[1]))
	if args.has("th"):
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
	gs.profile.card_deck["cards"]["sword_shield"]["progress"] = {"level": 30, "xp": 0}
	var CardBuild := preload("res://logic/build/card_build.gd")
	var b := CardBuild.empty()
	if kind != "equipment":
		for n in ["spirit_mending_m2", "spirit_protector_m1", "bastion_spirit_s2", "conn_spirit_slow_ink_1"]:
			b = CardBuild.with_node(b, "sword_shield", 30, n, "fire")
		b["skills"] = [{"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 1}, {"id": "wide_stroke", "tier": 1}]},
			{"id": "stroke_flurry", "runes": [{"id": "kindle", "tier": 1}]}]
		if kind.begins_with("preview"):  # a third skill of another delivery (a shot) to switch to
			b["skills"].append({"id": "frost_lance", "runes": []})
		if kind == "mismatch":  # a bow skill kept from an earlier weapon: the row is dimmed with the reason (Boss 2026-12-08)
			b["skills"].append({"id": "heavy_draw", "runes": []})
			preload("res://logic/card_deck.gd").set_build(gs.profile.card_deck, "sword_shield", b)
		var r: Dictionary = gs.get_session().command({"type": "card_build", "class": "sword_shield", "build": b}) if gs.get_session() != null else {}
		if not r.get("ok", false):
			preload("res://logic/card_deck.gd").set_build(gs.profile.card_deck, "sword_shield", b)
		print("BUILD ok=", r.get("ok", false))
	var screen: Control = load("res://scenes/card_deck_screen.tscn").instantiate()
	root.add_child(screen)
	await create_timer(1.0).timeout
	screen.open_character("sword_shield")
	await create_timer(0.8).timeout
	var ch = screen._character
	if kind != "equipment":
		ch.select_tab("build")
		await process_frame
		var tab = ch._build_tab
		match kind:
			"tree_out":
				tab.show_view("tree")
				tab.tree_view.fit_all()
				tab.select_node("spirit_mending_m3")
			"element_picker":  # Boss 2026-12-09: allocating across a chosen element node asks its element first
				tab.show_view("tree")
				var target := ""
				var ids: Array = CardBuild.content().data.nodes.keys()
				ids.sort()
				for id in ids:  # the first node whose path crosses one element node and fits the points
					if CardBuild.allocate_problem(tab.build, "sword_shield", 30, id).is_empty() and CardBuild.element_nodes_on_path(tab.build, "sword_shield", id).size() == 1 and CardBuild.path_to(tab.build, "sword_shield", id).size() <= 2:
						target = id
						break
				tab.tree_view.focus_on(target, 2.6)
				tab.select_node(target)
				tab.begin_allocate(target)
			"element_node":  # the node shows its picked element (diamond in the element colour + letter, details line)
				tab.show_view("tree")
				await tab._send(CardBuild.with_node(tab.build, "sword_shield", 30, "spirit_t3", "storm"))
				tab.tree_view.focus_on("spirit_t2", 2.6)
				tab.select_node("spirit_t2")
			"tree_in":
				tab.show_view("tree")
				tab.tree_view.focus_on("start_spirit", 2.4)
				tab.select_node("living_ink")
			"skills", "mismatch":
				tab.show_view("skills")
				tab.select_skill(0)
			"rune_picker":
				tab.show_view("skills")
				tab.select_skill(0)
				tab.open_rune_picker(0, 2)
				tab._highlight("fork")  # a rune that does not fit: greyed, reason in the info pane
				await process_frame
				tab._picker_scroll.ensure_control_visible(tab._picker_grid.get_node("Pick_fork"))
			"skill_picker":
				tab.show_view("skills")
				tab.open_skill_picker(2)
				tab._highlight("heavy_draw")  # a bow skill on a blade: locked with the reason
				await process_frame
				tab._picker_scroll.ensure_control_visible(tab._picker_grid.get_node("Pick_heavy_draw"))
			"preview", "preview_1", "preview_2", "picker_preview":
				tab.show_view("skills")
				tab.select_skill(0)
				if kind == "picker_preview":
					tab.open_skill_picker(3)
					tab._highlight("wide_reap")
					tab.preview_picked()
				else:
					tab.open_preview(0)
					if kind != "preview":  # switch in place, as a tap on the chip does
						await create_timer(0.7).timeout
						tab.show_preview_index(int(kind.right(1)))
				var vfx = tab.preview_view
				for i in 120:  # catch the strike: the preview has just cast (landed) or a shot is mid-flight
					await process_frame
					if (vfx._phase == "landed" and vfx._clock > 0.04) or (vfx._phase == "flying" and i > 30):
						break
	if not kind.contains("preview"):
		await create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("SHOT ", out)
	quit()
