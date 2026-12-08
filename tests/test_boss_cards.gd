extends RefCounted
const F := preload("res://tests/online_fixture.gd")
const Cards := preload("res://logic/boss_cards.gd")
const Loot := preload("res://logic/boss_loot.gd")
const Commands := preload("res://logic/commands.gd")
const Profile := preload("res://logic/profile.gd")
const Stats := preload("res://logic/stats.gd")
const Bridge := preload("res://logic/build/stat_bridge.gd")
const ID := "card_goblin_chief"
const PH := "card_mummy_boss"
const HW := "card_mummy_high_wizard"

func run(ctx) -> void:
	var f := F.make()
	var p = f.profile
	var weapon = p.loadout_of("sword_shield").item_at("weapon", 0)
	var armour = p.loadout_of("sword_shield").item_at("body", 0)
	if armour == null:
		for item in p.loadout_of("sword_shield").items():
			if item.slot != "weapon": armour = item; break
	# Boss 2026-12-08 (item slots v2): five gold cards, 1% per won run, the new fixed effects; two sockets, no duplicates
	var want := {"card_goblin_chief": ["attack_pct", 3.0], "card_mummy_boss": ["crit_rate", 12.0], "card_mummy_high_wizard": ["pen", 5.0],
		"card_orc_warlock": ["crit_damage", 20.0], "card_grove_warden": ["pen", 5.0]}
	var eff_ok := Cards.entries().size() == 5
	for id in want:
		var e: Dictionary = Cards.entries().get(id, {})
		eff_ok = eff_ok and not e.is_empty() and float(e.drop_chance) == 0.01 and str(e.effect.stat) == want[id][0] and float(e.effect.value) == want[id][1] and str(e.tier) == "gold"
	ctx.check("boss cards: five gold cards, 1%% each: Chief ATK/MATK +3%%, Pharaoh crit +12, High Wizard PEN +5, Warlock crit dmg +20, Warden PEN +5", eff_ok)
	ctx.check("boss cards: a weapon has 2 sockets (both open), the same card twice is refused", Cards.sockets() == 2 and not bool(Cards.rules().allow_duplicates))
	ctx.check("boss cards: card data is sound (stat words, chances, silver weaker than gold) %s" % [Cards.problems()], Cards.problems().is_empty())
	p.boss_cards[ID] = 2
	p.boss_cards[PH] = 1
	ctx.check("boss cards: weapon only", not Cards.socket(p, armour, ID).ok)
	ctx.check("boss cards: reject unknown card", not Cards.socket(p, weapon, "forged").ok)
	var before := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("sword_shield").items()), {}, weapon.weapon_type)
	ctx.check("boss cards: camp socket command", Commands.apply(f, {"type": "boss_card_socket", "item": weapon.id, "boss_card": ID}, F.rng()).ok)
	ctx.check("boss cards: consumes one copy", p.boss_cards[ID] == 1 and weapon.cards == [ID])
	ctx.check("boss cards: the same card twice in one weapon is refused", not Cards.socket(p, weapon, ID).ok and p.boss_cards[ID] == 1)
	ctx.check("boss cards: second socket takes another card", Commands.apply(f, {"type": "boss_card_socket", "item": weapon.id, "boss_card": PH}, F.rng()).ok and weapon.cards == [ID, PH] and not p.boss_cards.has(PH))
	p.boss_cards[HW] = 1
	ctx.check("boss cards: a third card is refused (2 sockets)", not Cards.socket(p, weapon, HW).ok and p.boss_cards[HW] == 1)
	var after := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("sword_shield").items()), {}, weapon.weapon_type)
	ctx.check("boss cards: both effects reach the live fight sheet (ATK x1.03, crit_rate +12)",
		is_equal_approx(after.atk, before.atk * 1.03) and is_equal_approx(after.crit_rate - before.crit_rate, 12.0) and after.matk == before.matk)
	var saved: Dictionary = p.to_dict()
	var restored = Profile.from_dict(saved, f.rules, f.camp)
	ctx.check("boss cards: profile sockets and collection round trip", restored != null and restored.boss_cards[ID] == 1 and restored.boss_card_collection[ID] and restored.loadout_of("sword_shield").item_at("weapon", 0).cards == [ID, PH])
	f.location = "rest"
	ctx.check("boss cards: server refuses outside camp", not Commands.apply(f, {"type": "boss_card_unsocket", "item": weapon.id}, F.rng()).ok)
	f.location = "camp"
	ctx.check("boss cards: server refuses forged fields", not Commands.apply(f, {"type": "boss_card_unsocket", "item": weapon.id, "attack": 100000}, F.rng()).ok)
	ctx.check("boss cards: server refuses foreign item", not Commands.apply(f, {"type": "boss_card_socket", "item": "foreign", "boss_card": ID}, F.rng()).ok)
	var runner := preload("res://server/profile/runner.gd").new()
	var rejected := runner.execute({"v": 1, "state": {"profile": p.to_dict(), "rng_state": "77"}, "seed": "00000000000004d", "name": "", "command": {"type": "boss_card_socket", "item": "foreign", "boss_card": ID}})
	ctx.check("boss cards: profile server refuses foreign weapon", not rejected.ok and rejected.get("error", "") == "item_not_owned")
	ctx.check("boss cards: server allow-list", "boss_card_socket" in preload("res://server/profile/runner.gd").ALLOWED and "boss_card_unsocket" in preload("res://server/profile/runner.gd").ALLOWED)
	ctx.check("boss cards: unsocket a named card returns that copy", Commands.apply(f, {"type": "boss_card_unsocket", "item": weapon.id, "boss_card": ID}, F.rng()).ok and p.boss_cards[ID] == 2 and weapon.cards == [PH])
	ctx.check("boss cards: unsocket without a name takes the last card", Commands.apply(f, {"type": "boss_card_unsocket", "item": weapon.id}, F.rng()).ok and p.boss_cards[PH] == 1 and weapon.cards.is_empty())
	ctx.check("boss cards: empty socket rejected", not Cards.unsocket(p, weapon).ok)
	Cards.socket(p, weapon, ID)
	Cards.socket(p, weapon, PH)
	Loot.release(p, weapon)
	ctx.check("boss cards: sale/discard release hook returns both cards", p.boss_cards[ID] == 2 and p.boss_cards[PH] == 1 and weapon.cards.is_empty())
	var sale = weapon.duplicate_item()
	sale.id = "boss-card-sale-test"
	p.stash.items.append(sale)
	Cards.socket(p, sale, ID)
	var shop := preload("res://logic/shop.gd")
	var price := shop.item_sell_price(sale, f.rules)
	var sold := Commands.apply(f, {"type": "shop_sell", "item": sale.id, "expected_price": price}, F.rng())
	ctx.check("boss cards: actual sell command returns socket", sold.ok and p.boss_cards[ID] == 2 and not p.stash.items.has(sale))
	var magic = p.loadout_of("magic").item_at("weapon", 0)
	var magic_before := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("magic").items()), {}, magic.weapon_type)
	Cards.socket(p, magic, ID)
	p.boss_cards[HW] = 1
	Cards.socket(p, magic, HW)
	var magic_after := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("magic").items()), {}, magic.weapon_type)
	Cards.unsocket(p, magic)
	Cards.unsocket(p, magic)
	ctx.check("boss cards: on a staff the Chief card adds MATK +3%% and the High Wizard card the one PEN +5 (no MPEN)",
		is_equal_approx(magic_after.matk, magic_before.matk * 1.03) and is_equal_approx(magic_after.pen - magic_before.pen, 5.0) and not magic_after.has("mpen"))
	saved = p.to_dict()
	saved.boss_cards["unknown"] = 900
	saved.boss_card_collection["unknown"] = true
	var corrupt: Dictionary = weapon.to_dict()
	corrupt["cards"] = ["unknown", ID, ID, PH, HW]
	ctx.check("boss cards: load repair keeps known, distinct cards up to 2 sockets", preload("res://logic/item.gd").from_dict(corrupt).cards == [ID, PH])
	var old_save: Dictionary = weapon.to_dict()
	old_save.erase("cards")
	old_save["boss_card"] = ID
	ctx.check("boss cards: an old single boss_card loads into socket 1", preload("res://logic/item.gd").from_dict(old_save).cards == [ID])
	restored = Profile.from_dict(saved, f.rules, f.camp)
	ctx.check("boss cards: unknown saved ids dropped", not restored.boss_cards.has("unknown") and not restored.boss_card_collection.has("unknown"))
	# A destroyed socketed weapon is repaired without losing its card on reload.
	Cards.socket(p, weapon, ID)
	weapon.destroyed = true
	var destroyed_copy = Profile.from_dict(p.to_dict(), f.rules, f.camp)
	ctx.check("boss cards: destroyed weapon returns card on repair", destroyed_copy.boss_cards[ID] == 2 and destroyed_copy.loadout_of("sword_shield").item_at("weapon", 0).cards.is_empty())
	weapon.destroyed = false
	Cards.unsocket(p, weapon)
	_drops(ctx, f)
	_silver(ctx, f)
	_live(ctx)
	# UI test is awaited so the real ready/layout path runs under the normal SceneTree runner.
	var handbook_profile = F.make().profile
	handbook_profile.boss_cards[ID] = 1
	handbook_profile.boss_card_collection[ID] = true
	await _handbook(ctx, handbook_profile)


## SILVER monster cards (Boss 2026-12-08; data/items/monster_cards.json): one per normal monster / mini-boss, weaker than
## the gold card of the same stat, the same sockets; a drop per KILL at drop_chance x the player's loot factor.
func _silver(ctx, f: Dictionary) -> void:
	var silver: Array = Cards.entries_all().keys().filter(func(id): return str(Cards.entries_all()[id].get("tier", "")) == "silver")
	var monsters := ["goblin", "goblin_archer", "goblin_mage", "goblin_knight", "mummy", "mummy_archer", "mummy_mage", "mummy_knight",
		"orc_grunt", "orc_archer", "orc_mage", "grove_sapling", "grove_spore_archer", "grove_moss_druid", "grove_thorn_guard", "grove_bramble_knight"]
	var have := monsters.all(func(m): return not Cards.monster_card(m).is_empty())
	ctx.check("silver cards: one per normal monster / mini-boss of the 4 zones (16) %s" % [silver.size()], silver.size() == 16 and have)
	var ranks_ok := true
	for id in silver:
		var e: Dictionary = Cards.entries_all()[id]
		var mini := ["goblin_knight", "mummy_knight", "grove_thorn_guard", "grove_bramble_knight"].has(str(e.monster))
		ranks_ok = ranks_ok and str(e.rank) == ("miniboss" if mini else "normal") and float(e.drop_chance) == (0.01 if mini else 0.002)
	ctx.check("silver cards: mini-bosses 1%% per kill (100 kills), normals 0.2%% (500 kills)", ranks_ok)
	ctx.check("silver cards: no boss and no unknown monster has one", Cards.monster_card("goblin_chief").is_empty() and Cards.monster_card("orc_warlock").is_empty() and Cards.monster_card("dragon").is_empty())
	# exact per-kill draw: one rng draw vs chance x factor
	var p = f.profile
	var exact := true
	var drops := 0
	for k in 4000:
		var rng := F.rng(5000 + k)
		var oracle := F.rng(5000 + k)
		var got := Cards.grant_kill(p, "goblin_knight", 0.5, rng)
		var expect := oracle.randf() < 0.01 * 0.5
		exact = exact and (got == "card_goblin_knight") == expect
		drops += 1 if not got.is_empty() else 0
	ctx.check("silver cards: per-kill draw = drop_chance x loot factor, exactly (%d drops in 4000 kills at x0.5)" % drops, exact and drops > 5 and drops < 40)
	ctx.check("silver cards: a dropped card is owned and in the collection", int(p.boss_cards.get("card_goblin_knight", 0)) == drops and bool(p.boss_card_collection.get("card_goblin_knight", false)))
	ctx.check("silver cards: zero factor never drops", Cards.grant_kill(p, "goblin", 0.0, F.rng(1)).is_empty())
	# the same socket path: a silver card + a gold card in one weapon
	var w = p.loadout_of("greatsword").item_at("weapon", 0)
	p.boss_cards["card_goblin_archer"] = 1
	p.boss_cards[ID] = int(p.boss_cards.get(ID, 0)) + 1
	var before := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("greatsword").items()), {}, w.weapon_type)
	ctx.check("silver cards: socket beside a gold card", Cards.socket(p, w, "card_goblin_archer").ok and Cards.socket(p, w, ID).ok and w.cards.size() == 2)
	var after := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("greatsword").items()), {}, w.weapon_type)
	ctx.check("silver cards: the Goblin Archer's crit_rate +4 reaches the fight sheet", is_equal_approx(after.crit_rate - before.crit_rate, 4.0))
	Cards.release(p, w)
	# real kills in a GameSim: _give_drop rolls the silver card (factor raised so the test needs few kills)
	var g := F.make(77)
	var gs = preload("res://tests/test_build_fight.gd")._squad(g, "sword_shield", 4242)
	var sim = gs.sim
	var prof = sim.runs[1].profile
	var before_n := int(prof.boss_cards.get("card_goblin_knight", 0))
	sim.loot_factor = 100.0  # 1% x 100 = a sure drop
	var got := 0
	for k in 3:
		var eid := 900 + k
		sim.add_enemy(eid, Vector3(30.0 + k, 0.0, 30.0), "goblin_knight", 1)
		sim.events.clear()
		sim._give_drop(eid, 1)
		for e in sim.events:
			if str(e.get("type", "")) == "loot" and str(e.get("card", "")) == "card_goblin_knight":
				got += 1
	ctx.check("silver cards: a goblin_knight kill in a GameSim drops its card into the profile and the loot event (%d of 3)" % got,
		got == 3 and int(prof.boss_cards.get("card_goblin_knight", 0)) == before_n + 3)


func _drops(ctx, f: Dictionary) -> void:
	for zone in ["goblin_base", "pyramid", "orc_camp", "elder_tree"]:
		var entry := Loot.boss(zone)
		var ids: Array = entry.get("card_drops", [])
		ctx.check("boss cards: %s table" % zone, ids.size() == (2 if zone == "pyramid" else 1) and ids.all(func(id): return Cards.entries().has(id) and Cards.entries()[id].zone == zone))
		var rng := F.rng(9891)
		var oracle := F.rng(9891)
		var exact := true
		for i in 1200:
			var summary := {}
			Cards.grant(f.profile, entry, 0.75, rng, summary)
			for id in ids:
				var expected := oracle.randf() < 0.0075
				exact = exact and summary.boss_cards.has(id) == expected
		ctx.check("boss cards: fixed RNG exact 1%% x per-player factor %s" % zone, exact)
	var summary := {}
	Cards.grant(f.profile, Loot.boss("pyramid"), 0.0, F.rng(), summary)
	ctx.check("boss cards: zero factor never drops", summary.boss_cards.is_empty())
	var data
	# Use the actual zone journey identifier, rather than assuming it equals the map id.
	var zone = preload("res://logic/world_zones.gd").zone("pyramid")
	if zone is Dictionary and zone.has("journey"):
		data = preload("res://logic/journey_data.gd").load_by_id(str(zone.journey), f.combat.enemies.keys())
	if data != null:
		summary = Loot.grant(f.profile, f.rules, f.loot, data, false, 100.0, F.rng(12))
		ctx.check("boss cards: actual boss loot grant includes Pyramid pair %s" % [summary.get("boss_cards", "no summary: %s" % [summary.keys()])], summary.get("boss_cards", {}).size() == 2)

func _live(ctx) -> void:
	var g := F.make(31)
	var item = g.profile.loadout_of("sword_shield").item_at("weapon", 0)
	g.profile.boss_cards[ID] = 1
	Cards.socket(g.profile, item, ID)
	g = preload("res://tests/test_build_fight.gd")._squad(g, "sword_shield", 12345)
	var sim = g.sim
	var hero = sim.build.hero_of(1) if sim.build != null else null
	ctx.check("boss cards: GameSim build fighter includes the Chief card (ATK x1.03)", hero != null and is_equal_approx(float(hero.sheet.atk), float(sim.fighters[1].stats.ATK) * 1.03))

func _handbook(ctx, profile) -> void:
	var screen = load("res://client/boss_cards_screen.gd").new()
	screen.setup(profile)
	ctx.root.add_child(screen)
	await ctx.process_frame
	ctx.check("boss cards: handbook opens all gold and silver cards", screen.cards.size() == Cards.entries_all().size())
	ctx.check("boss cards: owned vs missing", screen.cards.any(func(card): return not card.locked) and screen.cards.any(func(card): return card.locked))
	screen.open_card(ID)
	await ctx.process_frame
	screen.queue_free()
	await _silver_ui(ctx)

func _silver_ui(ctx) -> void:
	const T := preload("res://client/card_tokens.gd")
	var f := F.make()
	var p = f.profile
	var weapon = p.loadout_of("sword_shield").item_at("weapon", 0)
	var silver_id := "card_goblin"
	p.boss_cards[silver_id] = 1
	p.boss_cards[ID] = 1
	Cards.socket(p, weapon, ID)
	var screen = load("res://client/boss_cards_screen.gd").new()
	screen.setup(p, weapon)
	screen.size = Vector2(1280, 720)
	ctx.root.add_child(screen)
	await ctx.process_frame
	screen._back()  # close the automatically selected first socket before inspecting zone visibility
	var all: Dictionary = Cards.entries_all()
	var monster_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items/monster_cards.json")).cards
	var seen := {}
	var grouped := true
	var sorted := true
	for zone_id in screen.ZONE_IDS:
		screen.select_zone(zone_id)
		var last_rank := -1
		for id in screen.album_ids(zone_id):
			grouped = grouped and str(all[id].zone) == zone_id and not seen.has(id)
			seen[id] = true
			var rank := 0 if str(all[id].tier) == "gold" else (1 if str(all[id].get("rank", "")) == "miniboss" else 2)
			sorted = sorted and rank >= last_rank
			last_rank = rank
		for card in screen.cards:
			grouped = grouped and card.visible == (str(all[card.boss_card_id].zone) == zone_id)
	ctx.check("silver UI: every JSON monster card appears exactly once under its zone", grouped and monster_data.keys().all(func(id): return seen.has(id)) and seen.size() == all.size())
	ctx.check("silver UI: each zone orders gold, mini-boss, normal", sorted)
	var owned_ok := true
	for card in screen.cards:
		owned_ok = owned_ok and card.locked == (card.boss_card_id not in [ID, silver_id])
		if card.locked:
			owned_ok = owned_ok and card._name.text == "?" and card._frame.material == T.card_locked_material(card.card_tier == "silver")
	ctx.check("silver UI: owned cards and missing silhouettes keep their own metal", owned_ok)
	for pixels in [Vector2(1280, 720), Vector2(844, 390)]:
		screen.size = pixels
		if screen._detail != null: screen._back()
		screen.select_zone("goblin_base")
		screen._layout()
		ctx.check("silver UI: album scroll and 44px zone targets at %s" % pixels, screen._scroll.size.y > 0 and screen._tabs.get_child(0).custom_minimum_size.y >= 44)
		screen.open_card(silver_id)
		ctx.check("silver UI: live silver foil at %s" % pixels, screen.detail_card.card_tier == "silver" and screen.detail_card.boss_foil.silver and not screen.detail_card.locked)
	# Exercise the actual buttons through the same request -> logic -> refresh path as the hub.
	screen.socket_requested.connect(func(item_id, id):
		if item_id == weapon.id: Cards.socket(p, weapon, id))
	screen.unsocket_requested.connect(func(item_id, id):
		if item_id == weapon.id: Cards.unsocket(p, weapon, id))
	screen._action.pressed.emit()
	ctx.check("silver UI: socket button uses the next free weapon socket", weapon.cards == [ID, silver_id] and not p.boss_cards.has(silver_id))
	screen.open_card(silver_id)
	ctx.check("silver UI: remove action appears for socketed silver", screen._action.text == T.t("boss_unsocket") and not screen._action.disabled)
	screen._action.pressed.emit()
	ctx.check("silver UI: remove button returns the silver copy", weapon.cards == [ID] and int(p.boss_cards.get(silver_id, 0)) == 1)
	for lang in ["th", "en"]:
		T.language = lang
		ctx.check("silver UI: localized normal and mini drop info " + lang, screen._drop_rate(monster_data[silver_id]) == T.t("card_drop_kill") % "0.2" and screen._drop_rate(monster_data["card_goblin_knight"]) == T.t("card_drop_kill") % "1")
	T.language = "en"
	screen.heading = T.t("boss_drop")
	screen.open_card(silver_id)
	ctx.check("silver UI: drop popup uses silver foil and burst", screen._burst.silver and screen.detail_card.boss_foil.silver)
	screen.open_card(ID)
	ctx.check("silver UI: gold popup retains gold foil and burst", not screen._burst.silver and not screen.detail_card.boss_foil.silver)
	var gs = ctx.root.get_node("GameState")
	var saved_loot: Dictionary = gs.run_loot.duplicate(true)
	gs.run_loot = {}
	gs.note_run_loot(0, {}, [], silver_id)
	ctx.check("silver UI: kill-event card survives in the end-of-run display ledger", gs.run_loot.get("cards", {}).get(silver_id, 0) == 1)
	gs.run_loot = saved_loot
	screen.queue_free()
