extends RefCounted
const F := preload("res://tests/online_fixture.gd")
const Cards := preload("res://logic/boss_cards.gd")
const Loot := preload("res://logic/boss_loot.gd")
const Commands := preload("res://logic/commands.gd")
const Profile := preload("res://logic/profile.gd")
const Stats := preload("res://logic/stats.gd")
const Bridge := preload("res://logic/build/stat_bridge.gd")
const ID := "card_goblin_chief"

func run(ctx) -> void:
	var f := F.make()
	var p = f.profile
	var weapon = p.loadout_of("sword_shield").item_at("weapon", 0)
	var armour = p.loadout_of("sword_shield").item_at("body", 0)
	if armour == null:
		for item in p.loadout_of("sword_shield").items():
			if item.slot != "weapon": armour = item; break
	ctx.check("boss cards: five data cards, 1% each, placeholder attack", Cards.entries().size() == 5 and Cards.entries().values().all(func(e): return float(e.drop_chance) == 0.01 and float(e.effect.attack) == 10.0))
	p.boss_cards[ID] = 2
	ctx.check("boss cards: weapon only", not Cards.socket(p, armour, ID).ok)
	ctx.check("boss cards: reject unknown card", not Cards.socket(p, weapon, "forged").ok)
	var before := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("sword_shield").items()), {}, weapon.weapon_type)
	ctx.check("boss cards: camp socket command", Commands.apply(f, {"type": "boss_card_socket", "item": weapon.id, "boss_card": ID}, F.rng()).ok)
	ctx.check("boss cards: consumes one copy", p.boss_cards[ID] == 1 and weapon.boss_card == ID)
	ctx.check("boss cards: one per weapon", not Cards.socket(p, weapon, ID).ok and p.boss_cards[ID] == 1)
	var after := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("sword_shield").items()), {}, weapon.weapon_type)
	ctx.check("boss cards: physical bonus reaches live fight sheet", is_equal_approx(after.atk - before.atk, 10.0) and after.matk == before.matk)
	var saved: Dictionary = p.to_dict()
	var restored = Profile.from_dict(saved, f.rules, f.camp)
	ctx.check("boss cards: profile socket and collection round trip", restored != null and restored.boss_cards[ID] == 1 and restored.boss_card_collection[ID] and restored.loadout_of("sword_shield").item_at("weapon", 0).boss_card == ID)
	f.location = "rest"
	ctx.check("boss cards: server refuses outside camp", not Commands.apply(f, {"type": "boss_card_unsocket", "item": weapon.id}, F.rng()).ok)
	f.location = "camp"
	ctx.check("boss cards: server refuses forged fields", not Commands.apply(f, {"type": "boss_card_unsocket", "item": weapon.id, "attack": 100000}, F.rng()).ok)
	ctx.check("boss cards: server refuses foreign item", not Commands.apply(f, {"type": "boss_card_socket", "item": "foreign", "boss_card": ID}, F.rng()).ok)
	var runner := preload("res://server/profile/runner.gd").new()
	var rejected := runner.execute({"v": 1, "state": {"profile": p.to_dict(), "rng_state": "77"}, "seed": "00000000000004d", "name": "", "command": {"type": "boss_card_socket", "item": "foreign", "boss_card": ID}})
	ctx.check("boss cards: profile server refuses foreign weapon", not rejected.ok and rejected.get("error", "") == "item_not_owned")
	ctx.check("boss cards: server allow-list", "boss_card_socket" in preload("res://server/profile/runner.gd").ALLOWED and "boss_card_unsocket" in preload("res://server/profile/runner.gd").ALLOWED)
	ctx.check("boss cards: unsocket returns copy", Commands.apply(f, {"type": "boss_card_unsocket", "item": weapon.id}, F.rng()).ok and p.boss_cards[ID] == 2 and weapon.boss_card.is_empty())
	ctx.check("boss cards: empty socket rejected", not Cards.unsocket(p, weapon).ok)
	Cards.socket(p, weapon, ID)
	Loot.release(p, weapon)
	ctx.check("boss cards: sale/discard release hook returns card", p.boss_cards[ID] == 2 and weapon.boss_card.is_empty())
	var sale = weapon.duplicate_item()
	sale.id = "boss-card-sale-test"
	p.stash.items.append(sale)
	Cards.socket(p, sale, ID)
	var shop := preload("res://logic/shop.gd")
	var price := shop.item_sell_price(sale, f.rules)
	var sold := Commands.apply(f, {"type": "shop_sell", "item": sale.id, "expected_price": price}, F.rng())
	ctx.check("boss cards: actual sell command returns socket", sold.ok and p.boss_cards[ID] == 2 and not p.stash.items.has(sale))
	var magic = p.loadout_of("magic").item_at("weapon", 0)
	Cards.socket(p, magic, ID)
	var magic_gear := Stats.totals(f.rules, p.loadout_of("magic").items())
	var magic_after := Bridge.hero_sheet(magic_gear, {}, magic.weapon_type)
	Cards.unsocket(p, magic)
	var magic_before := Bridge.hero_sheet(Stats.totals(f.rules, p.loadout_of("magic").items()), {}, magic.weapon_type)
	ctx.check("boss cards: magic adds MATK only", is_equal_approx(magic_after.matk - magic_before.matk, 10.0) and magic_after.atk == magic_before.atk)
	saved = p.to_dict()
	saved.boss_cards["unknown"] = 900
	saved.boss_card_collection["unknown"] = true
	var corrupt: Dictionary = weapon.to_dict()
	corrupt["boss_card"] = "unknown"
	ctx.check("boss cards: unknown item socket repaired", preload("res://logic/item.gd").from_dict(corrupt).boss_card.is_empty())
	restored = Profile.from_dict(saved, f.rules, f.camp)
	ctx.check("boss cards: unknown saved ids dropped", not restored.boss_cards.has("unknown") and not restored.boss_card_collection.has("unknown"))
	# A destroyed socketed weapon is repaired without losing its card on reload.
	Cards.socket(p, weapon, ID)
	weapon.destroyed = true
	var destroyed_copy = Profile.from_dict(p.to_dict(), f.rules, f.camp)
	ctx.check("boss cards: destroyed weapon returns card on repair", destroyed_copy.boss_cards[ID] == 2 and destroyed_copy.loadout_of("sword_shield").item_at("weapon", 0).boss_card.is_empty())
	weapon.destroyed = false
	Cards.unsocket(p, weapon)
	_drops(ctx, f)
	_live(ctx)
	# UI test is awaited so the real ready/layout path runs under the normal SceneTree runner.
	var handbook_profile = F.make().profile
	handbook_profile.boss_cards[ID] = 1
	handbook_profile.boss_card_collection[ID] = true
	await _handbook(ctx, handbook_profile)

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
		ctx.check("boss cards: actual boss loot grant includes Pyramid pair", summary.get("boss_cards", {}).size() == 2)

func _live(ctx) -> void:
	var g := F.make(31)
	var item = g.profile.loadout_of("sword_shield").item_at("weapon", 0)
	g.profile.boss_cards[ID] = 1
	Cards.socket(g.profile, item, ID)
	g = preload("res://tests/test_build_fight.gd")._squad(g, "sword_shield", 12345)
	var sim = g.sim
	var hero = sim.build.hero_of(1) if sim.build != null else null
	ctx.check("boss cards: GameSim build fighter includes bonus", hero != null and is_equal_approx(float(hero.sheet.atk), float(sim.fighters[1].stats.ATK) + 10.0))

func _handbook(ctx, profile) -> void:
	var screen = load("res://client/boss_cards_screen.gd").new()
	screen.setup(profile)
	ctx.root.add_child(screen)
	await ctx.process_frame
	ctx.check("boss cards: handbook opens five cards", screen.cards.size() == 5)
	ctx.check("boss cards: owned vs missing", screen.cards.any(func(card): return not card.locked) and screen.cards.any(func(card): return card.locked))
	screen.open_card(ID)
	await ctx.process_frame
	screen.queue_free()
