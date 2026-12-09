extends RefCounted
## Damage model v2 draft tables + balance targets (Boss 2026-12-01; logic/build/stat_tables.gd, balance_check.gd,
## data/build/item_stats.json, data/build/monster_defense.json, docs/design/skill_system/stats_items_monsters.md):
## the shipped tables load clean and bad data is a load error; the balance check (expected damage, no RNG) holds:
## pure PEN vs pure crit within 10% on every band's average boss, pure magic = pure PEN on an even boss, hybrid
## 85-95% of pure on average bosses, every boss is won by the build it says it favours, and the mixed-defence boss
## pair is won by the hybrid. Monsters hit players through the same pair A (a tank's DEF matters).
## Boss 2026-12-01 crit rework: crit and PEN are separate paths; a focused crit build reaches 100% chance on EVERY boss
## (crit_rate uncapped, beats crit_guard; later bands need more), a PEN build sits at base crit, crit_damage without
## crit_rate is dead weight and a half-rate crit build loses value (all-or-nothing, intended). Monsters crit players.
## Boss 2026-12-03 build axes: ATTACK {physical, magic, hybrid} x BEAT-DEFENCE {pierce, keen}, NO pierce+keen hybrid,
## forced by GEAR: every item rolls one edge and never carries PEN-type and crit-type lines together (check_item,
## roll_item, the edges block); the balance check measures the full 3 x 2 grid.
const BuildData := preload("res://logic/build/build_data.gd")
const Tables := preload("res://logic/build/stat_tables.gd")
const Balance := preload("res://logic/build/balance_check.gd")

var items: Dictionary
var monsters: Dictionary


func run(ctx) -> void:
	var data = BuildData.load_from("res://data/build/")
	var li := Tables.load_items()
	var lm := Tables.load_monsters()
	ctx.check("item_stats.json loads without errors %s" % [li["errors"]], li["errors"].is_empty())
	ctx.check("monster_defense.json loads without errors %s" % [lm["errors"]], lm["errors"].is_empty())
	items = li["items"]
	monsters = lm["monsters"]
	_bad(ctx)
	_items(ctx)
	_profiles(ctx)
	if li["errors"].is_empty() and lm["errors"].is_empty() and data.errors.is_empty():
		_balance(ctx, Balance.report(items, monsters, data.damage_rules()))


func _bad(ctx) -> void:
	var item_cases := {
		"unknown item stat": func(d): d["stats"]["luck"] = d["stats"]["atk"].duplicate(true),
		"per_level below 0": func(d): d["stats"]["atk"]["per_level"] = -0.1,
		"missing Lv1 main value": func(d): d["stats"]["atk"].erase("main"),
		"substat not below the main stat": func(d): d["stats"]["atk"]["sub"] = 999,
		"beat stat given a substat value": func(d): d["stats"]["pen"]["sub"] = 5,
		"curve beat line given a fixed number (no roll, Boss 2026-12-08)": func(d): d["stats"]["crit_rate"]["main"] = 20,
		"curve beat line not flagged curve": func(d): d["stats"]["crit_damage"].erase("curve"),
		"MPEN back as a stat (one pierce stat)": func(d): d["stats"]["mpen"] = {"group": "offense", "set": "magic", "curve": true},
		"unknown group": func(d): d["stats"]["pen"]["group"] = "magic",
		"unknown set": func(d): d["stats"]["pen"]["set"] = "holy",
		"pen limited to one set": func(d): d["stats"]["pen"]["set"] = "physical",
		"typed flag on an untyped stat": func(d): d["stats"]["pen"]["typed"] = true,
		"missing core stat": func(d): d["stats"].erase("crit_damage"),
		"gear levels not rising": func(d): d["bands"][1]["gear_level"] = 1,
		"unknown slot": func(d): d["slots"]["cape"] = {"kind": "armour", "count": 1, "main": ["def"], "subs": ["max_hp"], "identity": "x"},
		"slot rolling an unknown stat": func(d): d["slots"]["shirt"]["main"].append("haste"),
		"hybrid factor 1 (as good as two full lines)": func(d): d["hybrid"]["factor"] = 1.0,
		"hybrid on an unknown rarity": func(d): d["hybrid"]["rarities"].append("mythic"),
		"hybrid line holding a beat stat": func(d): d["hybrid"]["pairs"].append(["pen", "crit_rate"]),
		"missing edges block": func(d): d.erase("edges"),
		"a stat in both edges": func(d): d["edges"]["families"]["keen"].append("pen"),
		"PEN family moved to keen": func(d): d["edges"]["families"]["pierce"].erase("pen"),
		"attack stat given an edge": func(d): d["edges"]["families"]["pierce"].append("atk"),
		"defence stat given an edge": func(d): d["edges"]["families"]["keen"].append("crit_guard"),
		"edge weight 0": func(d): d["edges"]["weights"]["keen"] = 0,
		"jewellery that cannot drop keen": func(d): d["slots"]["necklace"]["beat"]["keen"] = [],
		"tank lines naming an offence stat": func(d): d["budget"]["tank_lines"]["pen"] = {"main": 1},
		"unknown key": func(d): d["colour"] = "red",
	}
	for what in item_cases:
		var d: Dictionary = items.duplicate(true)
		item_cases[what].call(d)
		var errs: Array[String] = []
		Tables.check_items(d, errs)
		ctx.check("item_stats: bad data is a load error: %s" % what, not errs.is_empty())
	var mon_cases := {
		"unknown family": func(d): d["monsters"]["goblin"]["family"] = "dragon",
		"unknown rank": func(d): d["monsters"]["goblin"]["rank"] = "king",
		"boss without favours": func(d): d["monsters"]["goblin_chief"].erase("favours"),
		"unknown favours word": func(d): d["monsters"]["goblin_chief"]["favours"] = "luck",
		"resist on physical (not an element)": func(d): d["families"]["goblin"]["element_resist"]["physical"] = 20,
		"resist on neutral": func(d): d["families"]["goblin"]["element_resist"]["neutral"] = 20,
		"resist over 100": func(d): d["families"]["goblin"]["element_resist"]["fire"] = 150,
		"mul_def 0": func(d): d["monsters"]["goblin"]["mul_def"] = 0,
		"unknown modifier key": func(d): d["monsters"]["goblin"]["final_reduction"] = 10,
		"band level falling": func(d): d["bands"]["band3"]["level"] = 10,
		"curve without DEF growth": func(d): d["curve"].erase("def_per_level"),
		"curve DEF at 0": func(d): d["curve"]["def_lv1"] = 0,
		"curve guard falling zone to zone": func(d): d["curve"]["guard_points"][2][1] = 10,
		"curve keen chance over 100": func(d): d["curve"]["keen_chance"] = 120,
		"monster attack with MPEN (one pierce stat)": func(d): d["bands"]["band1"]["attack"]["mpen"] = 20,
		"rank crit_guard mul below 0": func(d): d["ranks"]["normal"]["mul_crit_guard"] = -0.5,
		"family on an unknown band": func(d): d["families"]["goblin"]["band"] = "band9",
		"pair with an unknown monster": func(d): d["pairs"]["pyramid_finale"]["monsters"][1] = "sphinx",
		"band missing an attack block": func(d): d["bands"]["band1"].erase("attack"),
		"attack block without crit_rate": func(d): d["bands"]["band1"]["attack"].erase("crit_rate"),
		"unknown attack modifier": func(d): d["ranks"]["boss"]["add_attack_pen"] = 5,
	}
	for what in mon_cases:
		var d: Dictionary = monsters.duplicate(true)
		mon_cases[what].call(d)
		var errs: Array[String] = []
		Tables.check_monsters(d, errs)
		ctx.check("monster_defense: bad data is a load error: %s" % what, not errs.is_empty())


## THE ITEM RULE (Boss 2026-12-03 / 2026-12-08): jewellery is pierce XOR keen with ONE beat line; weapon and armour
## have no edge and no beat line. The generator never breaks it (every slot x rarity x level, many seeds, both edges on
## every jewellery slot); check_item rejects hand-made bad items and accepts legal ones; attack lines are edge-free.
## (tests/test_item_slots.gd checks the slot layout and the curve.)
func _items(ctx) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203
	var bad: Array = []
	var seen := {}
	var n := 0
	for slot in items["slots"]:
		if str(slot).begins_with("_"):
			continue
		for rar in items["rarities"]:
			for lv in [1, 15, 20, 30, 50]:
				for i in 25:
					var it := Tables.roll_item(items, str(slot), str(rar["id"]), lv, rng)
					n += 1
					seen["%s|%s" % [slot, it["edge"]]] = true
					var errs := Tables.check_item(items, it)
					var fams := {}
					for st in it["values"]:
						var e := Tables.edge_of_stat(items, str(st))
						if e != "":
							fams[e] = true
					var jewel := Tables.slot_kind(items, str(slot)) == "jewellery"
					if not errs.is_empty() or fams.size() > 1 or (fams.size() == 1 and not fams.has(it["edge"])) or (jewel != (fams.size() == 1)):
						bad.append("%s %s" % [it, errs])
	ctx.check("generator: %d items, jewellery carries exactly one beat line of its edge, weapon/armour none %s" % [n, bad.slice(0, 2)], bad.is_empty() and n > 1000)
	var every := true
	for slot in items["slots"]:
		if str(slot).begins_with("_"):
			continue
		if Tables.slot_kind(items, str(slot)) == "jewellery":
			every = every and seen.has("%s|pierce" % slot) and seen.has("%s|keen" % slot)
		else:
			every = every and seen.has("%s|" % slot) and seen.size() > 0
	ctx.check("generator: every jewellery slot drops both pierce and keen items; weapon / armour drop without an edge", every)
	var fixed := Tables.roll_item(items, "necklace", "legendary", 30, rng, "keen")
	ctx.check("generator: a forced edge is respected (%s)" % [fixed["edge"]], fixed["edge"] == "keen" and Tables.check_item(items, fixed).is_empty())
	var cases := {
		"PEN main + crit sub": [{"slot": "necklace", "edge": "pierce", "main": "pen", "subs": ["crit_rate"]}, false],
		"crit_rate main + crit_damage sub (never together)": [{"slot": "bracelet", "edge": "keen", "main": "crit_rate", "subs": ["crit_damage"]}, false],
		"crit main + PEN sub": [{"slot": "earring", "edge": "keen", "main": "crit_rate", "subs": ["pen"]}, false],
		"a ring rolling element pen (gone, Boss 2026-12-09)": [{"slot": "ring", "edge": "pierce", "main": "element_pen", "subs": []}, false],
		"earring rolling crit_damage (v2: any jewellery rolls any of the three)": [{"slot": "earring", "edge": "keen", "main": "crit_damage", "subs": []}, true],
		"necklace rolling crit_rate (v2)": [{"slot": "necklace", "edge": "keen", "main": "crit_rate", "subs": []}, true],
		"weapon with a damage_bonus sub (B is tree-only, Boss 2026-12-09)": [{"slot": "weapon", "main": "matk", "subs": ["damage_bonus"]}, false],
		"weapon with an edge": [{"slot": "weapon", "edge": "pierce", "main": "atk", "subs": []}, false],
		"weapon with a PEN sub": [{"slot": "weapon", "main": "atk", "subs": ["pen"]}, false],
		"armour with a crit_rate main": [{"slot": "shirt", "main": "crit_rate", "subs": []}, false],
		"shield with a PEN sub": [{"slot": "offhand", "main": "def", "implicit": "damage_reduction", "subs": ["pen"]}, false],
		"jewellery without an edge": [{"slot": "necklace", "main": "pen", "subs": []}, false],
		"keen bracelet: crit_rate + ATK/MATK hybrid line + HP": [{"slot": "bracelet", "edge": "keen", "main": "crit_rate", "implicit": "attack_speed", "subs": [["atk", "matk"], "max_hp"]}, true],
		"pierce ring: PEN + element damage implicit": [{"slot": "ring", "edge": "pierce", "main": "pen", "implicit": "element_bonus", "subs": ["atk"]}, true],
		"weapon: MATK + flat damage": [{"slot": "weapon", "main": "matk", "subs": ["flat_damage", "max_hp"]}, true],
		"shield: DEF + DR implicit + HP": [{"slot": "offhand", "main": "def", "implicit": "damage_reduction", "subs": ["max_hp"]}, true],
	}
	for what in cases:
		var errs := Tables.check_item(items, cases[what][0])
		ctx.check("item rule: %s -> %s %s" % [what, "legal" if cases[what][1] else "rejected", errs], errs.is_empty() == bool(cases[what][1]))


func _profiles(ctx) -> void:
	var chief := Tables.profile(monsters, "goblin_chief")
	ctx.check("profile: the goblin chief IS the band-1 average boss (DEF = MDEF = 100)", chief["def"] == 100.0 and chief["mdef"] == 100.0 and chief["tags"].has("boss"))
	var grunt := Tables.profile(monsters, "goblin")
	ctx.check("profile: a normal goblin is 80%% of its boss on DEF, crit_guard and crit_resist (%s)" % [grunt], is_equal_approx(grunt["def"], 80.0) and is_equal_approx(grunt["crit_resist"], chief["crit_resist"] * 0.8) and is_equal_approx(grunt["crit_guard"], chief["crit_guard"] * 0.8) and grunt["tags"].is_empty())
	var ph := Tables.profile(monsters, "mummy_boss")
	var wiz := Tables.profile(monsters, "mummy_high_wizard")
	ctx.check("profile: the pyramid pair are opposite walls within the 0.5x gap (Pharaoh DEF > MDEF, Wizard MDEF > DEF; Boss 2026-12-08)", ph["def"] > ph["mdef"] and wiz["mdef"] > wiz["def"])
	ctx.check("profile: mummies are weak to fire (fire resist below the curve's resist on every other portion)", float(ph["element_resist"]["fire"]) < float(ph["element_resist"]["neutral"]) - 20.0)
	var orc := Tables.profile(monsters, "orc_warlock")
	var orc_avg := Tables.band_average(monsters, "band3")
	ctx.check("profile: the orc warlock is armoured (DEF/MDEF x1.05) but thin on crit protection (x0.85; Boss 2026-12-08) (%s)" % [orc], is_equal_approx(orc["def"], orc_avg["def"] * 1.05) and is_equal_approx(orc["mdef"], orc_avg["mdef"] * 1.05) and is_equal_approx(orc["crit_resist"], orc_avg["crit_resist"] * 0.85) and is_equal_approx(orc["crit_guard"], orc_avg["crit_guard"] * 0.85))
	var boss_atk := Tables.monster_attack(monsters, "goblin_chief")
	var grunt_atk := Tables.monster_attack(monsters, "goblin")
	var knight_atk := Tables.monster_attack(monsters, "goblin_knight")
	ctx.check("monsters crit: a boss crits more than an elite, an elite more than a normal (%s / %s / %s)" % [boss_atk["crit_rate"], knight_atk["crit_rate"], grunt_atk["crit_rate"]],
		boss_atk["crit_rate"] > knight_atk["crit_rate"] and knight_atk["crit_rate"] > grunt_atk["crit_rate"] and boss_atk["crit_damage"] > grunt_atk["crit_damage"] and boss_atk["crit_rate"] > 0.0)
	var last_rate := -1.0
	var rising := true
	for band in ["band1", "band2", "band3", "band4"]:
		var r := float(monsters["bands"][band]["attack"]["crit_rate"])
		rising = rising and r > last_rate and float(Tables.band_average(monsters, band)["crit_guard"]) > 0.0
		last_rate = r
	ctx.check("monster crit rate rises band to band", rising)
	var warden := Tables.profile(monsters, "grove_warden")
	var grove_avg := Tables.band_average(monsters, "band4")
	ctx.check("profile: the grove warden is crit-proof (crit_guard / crit_resist x1.06 of its band's average boss; Boss 2026-12-08)", is_equal_approx(warden["crit_resist"], grove_avg["crit_resist"] * 1.06) and is_equal_approx(warden["crit_guard"], grove_avg["crit_guard"] * 1.06))
	for id in monsters["monsters"]:
		var p := Tables.profile(monsters, str(id))
		if p["def"] <= 0.0 or p["mdef"] <= 0.0:
			ctx.check("profile %s has DEF and MDEF > 0" % id, false)


## The 3 x 2 grid (expected damage, no RNG; ratios vs physical_pierce; NO weapon cards here: tests/test_item_slots.gd
## checks the cards). Targets (Boss 2026-12-03, v2 2026-12-08): average boss: magic_pierce = physical_pierce, the keen
## cells (4 + 4 at 87-91% crit, short of 100: the Pharaoh card fills it) 0.85-0.95, hybrid cells 0.85-0.95 of their
## pure cell; every boss is won by a cell it favours; the mixed-defence pair is won by a hybrid cell; pierce sits near
## base crit; an under-capped keen build collapses.
func _balance(ctx, r: Dictionary) -> void:
	for b in r["bands"]:
		var avg: Dictionary = b["avg"]
		ctx.check("%s average boss: magic_pierce = physical_pierce (one PEN for both sets: %.3f)" % [b["band"], avg["magic_pierce"]], absf(float(avg["magic_pierce"]) - 1.0) <= 0.001)
		for n in ["physical_keen", "magic_keen"]:
			ctx.check("%s average boss: %s 0.85-0.95 of pierce without cards (%.2f)" % [b["band"], n, avg[n]], float(avg[n]) >= 0.85 and float(avg[n]) <= 0.95)
		for n in ["hybrid_pierce", "hybrid_keen"]:
			var pure := float(avg["physical_" + n.split("_")[1]])
			ctx.check("%s average boss: %s 85-95%% of its pure cell (%.2f)" % [b["band"], n, float(avg[n]) / pure], float(avg[n]) / pure >= 0.85 and float(avg[n]) / pure <= 0.95)
		ctx.check("%s: a focused pierce build beats the band boss's DEF (A > 1.5 on the average boss: %.2f)" % [b["band"], b["a_pen"]], float(b["a_pen"]) > 1.5)
		var cc: Dictionary = b["crit_chance"]
		for n in Balance.BUILDS:
			if str(n).ends_with("_keen"):
				ctx.check("%s average boss (guard %d): %s lands at 87-91%% crit chance from jewellery alone (%d%%)" % [b["band"], b["boss_guard"], n, cc[n]], float(cc[n]) >= 87.0 and float(cc[n]) <= 91.0)
			else:
				ctx.check("%s: %s sits at base crit (%d%% chance on the average boss)" % [b["band"], n, cc[n]], float(cc[n]) <= 5.0)
		var v: Dictionary = b["variants"]
		ctx.check("%s: keen with every flex piece on crit_damage falls clearly behind (x%.2f at %d%%, split %s)" % [b["band"], v["max_damage"]["ratio"], v["max_damage"]["chance"], v["max_damage"]["split"]],
			float(v["max_damage"]["chance"]) < 100.0 and float(v["max_damage"]["ratio"]) <= 0.8)
		ctx.check("%s: keen with every flex piece on crit_rate falls clearly behind (x%.2f, split %s)" % [b["band"], v["max_rate"]["ratio"], v["max_rate"]["split"]],
			float(v["max_rate"]["ratio"]) <= 0.8)
		ctx.check("%s: one flex piece moved off crit_rate already costs damage (x%.2f at %d%%)" % [b["band"], v["one_off"]["ratio"], v["one_off"]["chance"]],
			float(v["one_off"]["ratio"]) < 0.99)
	var prev_rate := 0.0
	var prev_guard := -1.0
	var more := true
	for b in r["bands"]:
		var rate := float(b["stats"]["physical_keen"]["crit_rate"])
		more = more and rate > prev_rate and float(b["boss_guard"]) > prev_guard and rate - prev_rate >= float(b["boss_guard"]) - maxf(prev_guard, 0.0) - 0.01
		prev_rate = rate
		prev_guard = float(b["boss_guard"])
	ctx.check("later bands: boss crit_guard rises and the keen build's crit_rate rises at least as fast", more)
	for id in r["bosses"]:
		var x: Dictionary = r["bosses"][id]
		for n in Balance.BUILDS:
			if str(n).ends_with("_keen"):
				ctx.check("boss %s: %s crits often without cards (guard %d: %d%%, 80-100)" % [id, n, x["crit_guard"], x["chances"][n]], float(x["chances"][n]) >= 80.0)
		if x["favours"] == "none":
			var lo := 2.0
			var hi := 0.0
			for n in ["physical_pierce", "physical_keen", "magic_pierce", "magic_keen"]:
				lo = minf(lo, float(x["ratios"][n]))
				hi = maxf(hi, float(x["ratios"][n]))
			ctx.check("boss %s favours no build: the 4 single-set cells within 10%% (%s)" % [id, x["ratios"]], hi / lo <= 1.10)
		else:
			ctx.check("boss %s is won by a cell it favours (%s; winner %s %s)" % [id, x["favours"], x["winner"], x["ratios"]], Balance.favours_cell(str(x["favours"]), str(x["winner"])))
	for id in r["pairs"]:
		var x: Dictionary = r["pairs"][id]
		ctx.check("boss pair %s is won by a %s cell (winner %s %s)" % [id, x["favours"], x["winner"], x["ratios"]], Balance.favours_cell(str(x["favours"]), str(x["winner"])))
		ctx.check("boss pair %s: hybrid_pierce > 1 (mixed defences reward the hybrid: %.2f)" % [id, x["ratios"]["hybrid_pierce"]], float(x["ratios"]["hybrid_pierce"]) > 1.0)
	var favoured := {}
	for id in r["bosses"]:
		var w := str(r["bosses"][id]["winner"])
		favoured[w.split("_")[0]] = true
		favoured[w.split("_")[1]] = true
	ctx.check("no cell wins every boss: physical, magic, pierce and keen each win at least one (%s)" % [favoured.keys()],
		favoured.has("physical") and favoured.has("magic") and favoured.has("pierce") and favoured.has("keen"))
	for d in r["defense"]:
		for who in ["boss", "normal"]:
			var x: Dictionary = d[who]
			ctx.check("%s %s: monsters hit through the same formula incl. crits; a tank takes clearly less (x%.2f, %d%% crit) than a damage hero (x%.2f, %d%% crit)" % [d["band"], who, x["tank_a"], x["tank_chance"], x["light_a"], x["light_chance"]],
				float(x["tank_a"]) < float(x["light_a"]) * 0.8 and float(x["tank_a"]) >= 0.2 and float(x["light_a"]) <= 1.5 and float(x["tank_chance"]) < float(x["light_chance"]))
		ctx.check("%s: monster crits make player crit_guard/crit_resist matter (boss vs damage hero: x%.2f with crits > x%.2f without)" % [d["band"], d["boss"]["light_a"], d["boss"]["light_a_nocrit"]],
			float(d["boss"]["light_a"]) > float(d["boss"]["light_a_nocrit"]) + 0.05)
