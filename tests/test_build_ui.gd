extends RefCounted
## The character screen's Build tab (client/build_tab.gd, client/build_tree_view.gd; build system step 3): the screen
## opens on the hub, the Build bookmark switches to it, a tree node allocates through the real card_build command (and
## refunds), a skill and a rune are picked from the pickers (a locked one cannot be chosen), the VFX preview opens and
## closes, every tap target is >= 44 px at the phone size, and the tree draws with one big layer that a pan never
## re-records. Runs at 844x390 (phone landscape) and 1280x720 on the in-memory GameState profile (never saved).

const CardBuild := preload("res://logic/build/card_build.gd")
const Deck := preload("res://logic/card_deck.gd")
const CardTokens := preload("res://client/card_tokens.gd")


func run(ctx) -> void:
	var tree: SceneTree = ctx
	var gs = tree.root.get_node("GameState")
	gs.ensure_profile()
	var saved_deck: Dictionary = gs.profile.card_deck.duplicate(true)
	gs.profile.card_deck["cards"]["sword_shield"]["progress"] = {"level": 30, "xp": 0}
	Deck.set_build(gs.profile.card_deck, "sword_shield", CardBuild.empty())
	for size in [Vector2i(844, 390), Vector2i(1280, 720)]:
		await _screen(ctx, tree, gs, size)
	gs.profile.card_deck = saved_deck


func _screen(ctx, tree: SceneTree, gs, size: Vector2i) -> void:
	var tag := "%dx%d" % [size.x, size.y]
	var holder := Control.new()
	holder.size = Vector2(size)
	tree.root.add_child(holder)
	var hub = load("res://client/card_deck_screen.gd").new()
	hub.auto_wire = false
	hub.size = Vector2(size)
	holder.add_child(hub)
	hub.show_deck(gs.profile.card_deck, null)
	await tree.process_frame
	hub.open_character("sword_shield")
	await tree.process_frame
	var ch = hub._character
	ctx.check("%s: the character screen has a Build bookmark" % tag, ch.find_child("BuildTab", true, false) != null)
	ch.select_tab("build")
	await tree.process_frame
	var tab = ch._build_tab
	ctx.check("%s: the Build tab shows, the Equipment page hides" % tag, tab.is_visible_in_tree() and not ch._equip_page.visible)
	ctx.check("%s: the tree view fits the tab" % tag, tab.tree_view.size.x > 100.0 and tab.tree_view.size.y > 100.0)
	tab.tree_view.fit_all()
	await tree.process_frame
	# allocate the node next to the start through the real command (the session is GameState's LocalSession)
	tab.select_node("spirit_t1")
	await tree.process_frame
	ctx.check("%s: a node next to the start shows Allocate (1)" % tag, not tab._act_main.disabled and tab._act_main.text.contains("1"))
	await tab._on_main()
	await tree.process_frame
	ctx.check("%s: the node is allocated in the saved build" % tag, CardBuild.of(gs.profile.card_deck, "sword_shield")["nodes"] == ["spirit_t1"])
	tab.select_node("spirit_t3")
	ctx.check("%s: a node two steps away costs its path (2)" % tag, tab._act_main.text.contains("2"))
	await tab._on_main()
	# the path crosses an element node (spirit_t2, Boss 2026-12-09): the element picker opens first, nothing is sent yet
	ctx.check("%s: allocating across an element node opens the element picker (5 element plates incl. neutral)" % tag, tab._element.visible and tab._element_buttons.size() == 5
		and (CardBuild.of(gs.profile.card_deck, "sword_shield")["nodes"] as Array).size() == 1)
	await tab.pick_element("frost")
	ctx.check("%s: the path is allocated" % tag, (CardBuild.of(gs.profile.card_deck, "sword_shield")["nodes"] as Array).size() == 3)
	ctx.check("%s: the pick is saved with the build" % tag, CardBuild.of(gs.profile.card_deck, "sword_shield").get("elements", {}) == {"spirit_t2": "frost"} and not tab._element.visible)
	ctx.check("%s: the tree shows the node's element" % tag, tab.tree_view._elements == {"spirit_t2": "frost"})
	tab.select_node("spirit_t2")
	ctx.check("%s: the element node's details name its element" % tag, tab._detail_body.text.contains(CardTokens.t("build_element_frost")))
	tab.select_node("spirit_t2")
	ctx.check("%s: refunding a middle node is refused (it would disconnect)" % tag, tab._act_second.disabled and tab._detail_note.text != "")
	tab.select_node("spirit_t3")
	await tab._on_second()
	ctx.check("%s: refunding the tip works" % tag, (CardBuild.of(gs.profile.card_deck, "sword_shield")["nodes"] as Array).size() == 2)
	tab.select_node("start_might")
	ctx.check("%s: another card's start cannot be allocated" % tag, tab._act_main.disabled)
	# pan / zoom: a pan never re-records the big layer
	await tree.process_frame  # (let the redraw the refund queued happen first)
	var before: int = tab.tree_view.redraws
	tab.tree_view.pan += Vector2(30, 20)
	tab.tree_view._apply_view()
	await tree.process_frame
	ctx.check("%s: a pan does not re-record the tree layer" % tag, tab.tree_view.redraws == before)
	var z0: float = tab.tree_view.zoom
	tab.tree_view.zoom_by(1.5, tab.tree_view.size * 0.5)
	ctx.check("%s: zoom changes about the pointer" % tag, tab.tree_view.zoom > z0)
	ctx.check("%s: the tap finder hits the start node at its screen spot" % tag, tab.tree_view.node_at(tab.tree_view.screen_of("start_spirit")) == "start_spirit")
	# skills + runes
	tab.show_view("skills")
	await tree.process_frame
	ctx.check("%s: the skills page shows" % tag, tab._skills_page.visible and not tab.tree_view.visible)
	tab.open_skill_picker(0)
	ctx.check("%s: the skill picker opens with all 50 skills" % tag, tab._picker.visible and tab._picker_cells.filter(func(c): return c.visible).size() == 50)
	tab._highlight("heavy_draw")
	ctx.check("%s: a bow skill on a blade is locked with its reason" % tag, tab._picker_choose.disabled and tab._picker_note.text.contains("bow"))
	tab._highlight("clean_stroke")
	ctx.check("%s: an open skill can be chosen" % tag, not tab._picker_choose.disabled)
	await tab._choose_picked()
	ctx.check("%s: the skill is saved in slot 1" % tag, CardBuild.of(gs.profile.card_deck, "sword_shield")["skills"].size() == 1 and not tab._picker.visible)
	tab.open_rune_picker(0, 0)
	tab._highlight("fork")
	ctx.check("%s: a rune that does not fit is locked" % tag, tab._picker_choose.disabled)
	tab._highlight("deep_cut")
	await tab._choose_picked()
	var saved: Dictionary = CardBuild.of(gs.profile.card_deck, "sword_shield")
	ctx.check("%s: the rune is socketed with a tier" % tag, saved["skills"][0]["runes"] == [{"id": "deep_cut", "tier": 1}])
	ctx.check("%s: the Ink meter counts it" % tag, tab._ink_label.text.begins_with("Ink 1 /"))
	# preview
	tab.select_skill(0)
	tab.open_preview(0)
	await tree.process_frame
	ctx.check("%s: the preview opens with the skill and its runes" % tag, tab.preview != null and tab.preview_view.recipe == "clean_stroke" and tab.preview_view.runes == ["deep_cut"] and tab.preview_view.summary != "")
	var close: Button = tab.preview.find_child("PreviewClose", true, false)
	close.pressed.emit()
	await tree.process_frame
	ctx.check("%s: Close closes the preview" % tag, tab.preview == null)
	# touch targets
	if size.x < 1000:
		var small: Array = []
		for b in [tab._act_main, tab._act_second, tab._act_third, tab._view_tabs["tree"], tab._view_tabs["skills"], tab._skill_rows[0]["skill"], tab._skill_rows[0]["sockets"][0], tab._reset, tab._fit]:
			if b.size.y < 44.0 or b.size.x < 44.0:
				small.append(b.name)
		ctx.check("%s: every build tap target is >= 44 px %s" % [tag, small], small.is_empty())
	ch.close()
	holder.queue_free()
	await tree.process_frame
	Deck.set_build(gs.profile.card_deck, "sword_shield", CardBuild.empty())
