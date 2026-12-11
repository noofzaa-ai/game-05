extends RefCounted
## The Stats tab's numbers (logic/build/card_stats.gd, Boss 2026-12-11) are what a REAL fight uses: a Gravestroke card
## (greatsword) at level 30 with 4 crit-rate jewellery pieces, a PEN ring, the Pharaoh card in its weapon, a fire element
## node and the two-hand PEN grip on the tree is put in a goblin-wave GameSim; the hero's live attack stats (the same
## damage.gd attack_stats the hits use), max HP, DEF are compared with the window's totals, and every breakdown adds up
## to its total. Then the client tab shows the same totals (1280x720 and 844x390).

const F := preload("res://tests/online_fixture.gd")
const FightTest := preload("res://tests/test_build_fight.gd")
const CardStats := preload("res://logic/build/card_stats.gd")
const CardBuild := preload("res://logic/build/card_build.gd")
const CardDeck := preload("res://logic/card_deck.gd")
const Damage := preload("res://logic/build/damage.gd")
const ItemSystem := preload("res://logic/item_system.gd")
const CardTokens := preload("res://client/card_tokens.gd")

const CLS := "greatsword"
const LEVEL := 30


static func dress(f: Dictionary) -> Dictionary:
	var p = f.profile
	var deck: Dictionary = p.card_deck
	CardDeck.set_squad(deck, [CLS])
	deck["cards"][CLS]["progress"] = {"level": LEVEL, "xp": 0}
	var b := CardBuild.with_node(CardBuild.empty(), CLS, LEVEL, "might_grip_greatsword", "fire")
	b["skills"] = [{"id": "wide_reap", "runes": []}, {"id": "clean_stroke", "runes": [{"id": "deep_cut", "tier": 1}]}]
	CardDeck.set_build(deck, CLS, b)
	var worn = p.loadout_of(CLS)
	var rng := F.rng(5)
	var n := 0
	for pair in [["earring", 0], ["earring", 1], ["bracelet", 0], ["bracelet", 1], ["ring", 0]]:
		var item = ItemSystem.create_item(f.rules, "stats-test-%d" % n, str(pair[0]), 0, rng, "", "boss_mummy_high_wizard_" + str(pair[0]))
		item.beat_stat = "PEN" if pair[0] == "ring" else "CRIRATE"
		item.main_stat = item.beat_stat
		worn.equip(item, int(pair[1]))
		n += 1
	var weapon = worn.item_at("weapon", 0)
	weapon.cards = ["card_mummy_boss"]
	return b


func run(ctx) -> void:
	var f := F.make(31)
	var b := dress(f)
	ctx.check("card stats: the test build allocates the fire element node and the two-hand grip %s" % [b],
		(b["nodes"] as Array).has("might_grip_greatsword") and CardBuild.elements_of(b).values().has("fire"))
	var view := CardStats.of(f.profile, f.rules, f.camp, CLS)
	ctx.check("card stats: computed %s" % [view.get("error", "")], view.get("ok", false))
	var g: Dictionary = FightTest._squad(f, CLS, 99)
	var sim = g.sim
	var h = sim.build.hero_of(1)
	ctx.check("card stats: the card fights with its build", h != null)
	if h == null or not view.get("ok", false):
		return
	var drules: Dictionary = sim.build.drules
	var st := Damage.attack_stats(h["atk"], h["atk"]["mods"], h["kit"], [], drules, Damage.types_of(drules))
	var s: Dictionary = view["stats"]
	var near := func(a: float, c: float) -> bool: return absf(a - c) < 0.01
	ctx.check("card stats: crit rate = the fight's (base %s + sheet + tree): %s vs %s" % [drules.base_crit_rate, s.crit_rate.total, float(st.crit_rate) + float(drules.base_crit_rate)],
		near.call(float(s.crit_rate.total), float(st.crit_rate) + float(drules.base_crit_rate)))
	ctx.check("card stats: 4 crit jewellery + Pharaoh 12 are in the crit rate (> 5 + 12)", float(s.crit_rate.total) > 17.0)
	ctx.check("card stats: crit damage = the fight's (%s vs %s)" % [s.crit_damage.total, st.crit_damage], near.call(float(s.crit_damage.total), float(st.crit_damage)))
	ctx.check("card stats: PENETRATION = the fight's (%s vs %s)" % [s.pen.total, st.pen], near.call(float(s.pen.total), float(st.pen)))
	ctx.check("card stats: PEN has the ring line and the two-hand grip node",
		(s.pen.sources as Array).any(func(x): return x.kind == "item" and x.slot == "ring") and (s.pen.sources as Array).any(func(x): return x.kind == "node" and x.node == "might_grip_greatsword"))
	for id in ["damage_bonus", "flat_damage", "atk", "matk"]:
		ctx.check("card stats: %s = the fight's (%s vs %s)" % [id, s[id].total, st[id]], near.call(float(s[id].total), float(st[id])))
	for el in CardStats.elements():
		ctx.check("card stats: element %s = the fight's (%s vs %s)" % [el, s["element_" + el].total, st.element_bonus[el]], near.call(float(s["element_" + el].total), float(st.element_bonus[el])))
	ctx.check("card stats: the fire node shows as fire element damage", float(s.element_fire.total) > 0.0 and float(s.element_frost.total) == 0.0)
	ctx.check("card stats: HP = the fighter's max HP (%s vs %s)" % [s.hp.total, sim.fighters[1].max_hp()], near.call(float(s.hp.total), float(sim.fighters[1].max_hp())))
	var hd: Dictionary = sim.build._hero_defence(h)
	ctx.check("card stats: DEF / MDEF = the fight's defence (%s/%s vs %s/%s)" % [s.def.total, s.mdef.total, hd.def, hd.mdef],
		near.call(float(s.def.total), float(hd.def)) and near.call(float(s.mdef.total), float(hd.mdef)))
	var bad: Array = []
	for id in s:
		var sum := 0.0
		for x in s[id].sources:
			sum += float(x.value)
		if not near.call(sum, float(s[id].total)):
			bad.append("%s %s != %s" % [id, sum, s[id].total])
	ctx.check("card stats: every breakdown adds up to its total %s" % [bad], bad.is_empty())
	var pharaoh: Array = (s.crit_rate.sources as Array).filter(func(x): return x.kind == "card" and x.card == "card_mummy_boss")
	ctx.check("card stats: the crit breakdown lists the Pharaoh card +12", pharaoh.size() == 1 and near.call(float(pharaoh[0].value), 12.0))
	ctx.check("card stats: the crit breakdown lists 4 jewellery lines", (s.crit_rate.sources as Array).filter(func(x): return x.kind == "item").size() == 4)
	await _ui(ctx, ctx)


## The client tab on the in-memory GameState profile shows the logic totals.
func _ui(ctx, tree: SceneTree) -> void:
	var gs = tree.root.get_node("GameState")
	gs.ensure_profile()
	var saved_deck: Dictionary = gs.profile.card_deck.duplicate(true)
	for size in [Vector2i(844, 390), Vector2i(1280, 720)]:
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
		ctx.check("%s: the character screen has a Stats bookmark" % tag, ch.find_child("StatsTab", true, false) != null)
		ch.select_tab("stats")
		await tree.process_frame
		var tab = ch._stats_tab
		ctx.check("%s: the Stats tab shows, the other pages hide" % tag, tab.is_visible_in_tree() and not ch._equip_page.visible and not ch._build_tab.visible)
		var want := CardStats.of(gs.profile, gs.item_rules, gs.camp_data, "sword_shield")
		ctx.check("%s: the tab's crit rate / PEN are the logic totals" % tag, want.ok and is_equal_approx(tab.total_of("crit_rate"), float(want.stats.crit_rate.total)) and is_equal_approx(tab.total_of("pen"), float(want.stats.pen.total)))
		# a plain list only (Boss 2026-12-11): every stat row in order, no breakdown panel, no group headers
		ctx.check("%s: one row per stat, in order, nothing else in the list" % tag, tab._rows.size() == tab.all_ids().size() and tab._list.get_child_count() == tab._rows.size()
			and tab.find_child("StatsDetail", true, false) == null and not tab.has_method("select_stat"))
		# crit rate over the cap (Boss 2026-12-11 decision 1b): "100% (131)" on the row; <= cap unchanged
		var Tab = load("res://client/stats_tab.gd")  # (load, not preload: the shot script preloads this test before autoloads exist)
		ctx.check("%s: crit over the cap reads capped + raw" % tag, Tab.shown_value("crit_rate", 131.0, 100.0) == "100% (131)" and is_equal_approx(Tab.wasted("crit_rate", 131.0, 100.0), 31.0))
		ctx.check("%s: crit at / under the cap and other stats are unchanged" % tag, Tab.shown_value("crit_rate", 100.0, 100.0) == "100%"
			and Tab.shown_value("crit_rate", 42.0, 100.0) == "42%" and Tab.wasted("crit_rate", 100.0, 100.0) == 0.0 and Tab.shown_value("pen", 130.2, 100.0) == "130.2")
		var orig_crit: float = tab.data.stats.crit_rate.total
		tab.data.stats.crit_rate.total = 131.0
		tab._refresh_rows()
		ctx.check("%s: over the cap the crit row shows 100%% (131)" % tag, tab._row_value["crit_rate"].text == "100% (131)")
		tab.data.stats.crit_rate.total = 42.0
		tab._refresh_rows()
		ctx.check("%s: under the cap the crit row shows its plain value" % tag, tab._row_value["crit_rate"].text == "42%")
		tab.data.stats.crit_rate.total = orig_crit
		tab._refresh_rows()
		var small: Array = []
		for id in tab._rows:
			var r: Control = tab._rows[id]
			if r.size.y < 44.0:
				small.append(id)
		ctx.check("%s: every stat row is >= 44 px tall %s" % [tag, small], small.is_empty())
		var clipped: Array = []
		for id in tab._row_value:
			var l: Label = tab._row_value[id]
			if l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x > l.size.x + 1.0:
				clipped.append(id)
		ctx.check("%s: no stat value is cut off %s" % [tag, clipped], clipped.is_empty())
		holder.queue_free()
		await tree.process_frame
	gs.profile.card_deck = saved_deck
