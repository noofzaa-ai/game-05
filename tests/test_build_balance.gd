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
		"band list of the wrong length": func(d): d["stats"]["pen"]["main"].pop_back(),
		"value falling band to band": func(d): d["stats"]["pen"]["main"][2] = 1,
		"substat not below the main stat": func(d): d["stats"]["pen"]["sub"][0] = 999,
		"unknown group": func(d): d["stats"]["pen"]["group"] = "magic",
		"unknown set": func(d): d["stats"]["pen"]["set"] = "holy",
		"typed flag on an untyped stat": func(d): d["stats"]["pen"]["typed"] = true,
		"missing core stat": func(d): d["stats"].erase("mpen"),
		"gear levels not rising": func(d): d["bands"][1]["gear_level"] = 1,
		"unknown slot": func(d): d["slots"]["cape"] = {"main": ["pen"]},
		"slot rolling an unknown stat": func(d): d["slots"]["ring"]["main"].append("haste"),
		"hybrid factor 1 (as good as two full lines)": func(d): d["hybrid"]["factor"] = 1.0,
		"hybrid on an unknown rarity": func(d): d["hybrid"]["rarities"].append("mythic"),
		"crit budget using more slots than the PEN budget": func(d): d["budget"]["crit_mains"]["crit_rate"] = 9,
		"missing edges block": func(d): d.erase("edges"),
		"a stat in both edges": func(d): d["edges"]["families"]["keen"].append("pen"),
		"PEN family moved to keen": func(d): d["edges"]["families"]["pierce"].erase("pen"),
		"attack stat given an edge": func(d): d["edges"]["families"]["pierce"].append("atk"),
		"defence stat given an edge": func(d): d["edges"]["families"]["keen"].append("crit_guard"),
		"edge weight 0": func(d): d["edges"]["weights"]["keen"] = 0,
		"keen weapon implicit that is a PEN stat": func(d): d["edges"]["weapon_implicit"]["keen"]["physical"] = "pen",
		"pierce weapon implicit missing a set": func(d): d["edges"]["weapon_implicit"]["pierce"].erase("magic"),
		"hybrid line pairing PEN with crit": func(d): d["hybrid"]["pairs"].append(["pen", "crit_rate"]),
		"slot that cannot drop keen": func(d): d["slots"]["necklace"]["main"] = ["pen", "mpen"],
		"path points missing a band": func(d): d["budget"]["path_points"]["crit_rate"].pop_back(),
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
		"band DEF falling": func(d): d["bands"]["band3"]["def"] = 10,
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


## THE ITEM RULE (Boss 2026-12-03): every item is pierce XOR keen. The generator never mixes PEN-type and crit-type
## lines on one item (every slot x rarity x band, many seeds, both edges appear in every slot); check_item rejects a
## hand-made mixed item and accepts legal ones; attack lines are edge-free.
func _items(ctx) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203
	var bad: Array = []
	var seen := {}
	var keen_imp := {}
	var n := 0
	for slot in items["slots"]:
		if str(slot).begins_with("_"):
			continue
		for rar in items["rarities"]:
			for band in (items["bands"] as Array).size():
				for i in 25:
					var it := Tables.roll_item(items, str(slot), str(rar["id"]), band, rng)
					n += 1
					seen["%s|%s" % [slot, it["edge"]]] = true
					var errs := Tables.check_item(items, it)
					var fams := {}
					for st in it["values"]:
						var e := Tables.edge_of_stat(items, str(st))
						if e != "":
							fams[e] = true
					if not errs.is_empty() or fams.size() > 1 or (fams.size() == 1 and not fams.has(it["edge"])):
						bad.append("%s %s" % [it, errs])
					if it.has("implicit"):
						keen_imp["%s|%s" % [it["edge"], it["implicit"]]] = true
	ctx.check("generator: %d items, none carries PEN-type and crit-type lines together %s" % [n, bad.slice(0, 2)], bad.is_empty() and n > 1000)
	var every := true
	for slot in items["slots"]:
		if not str(slot).begins_with("_"):
			every = every and seen.has("%s|pierce" % slot) and seen.has("%s|keen" % slot)
	ctx.check("generator: every slot drops both pierce and keen items", every)
	ctx.check("generator: weapon implicit follows the edge (pierce -> PEN/MPEN, keen -> crit_rate) %s" % [keen_imp.keys()],
		keen_imp.has("pierce|pen") and keen_imp.has("pierce|mpen") and keen_imp.has("keen|crit_rate") and not keen_imp.has("keen|pen") and not keen_imp.has("pierce|crit_rate"))
	var fixed := Tables.roll_item(items, "necklace", "legendary", 3, rng, "keen")
	ctx.check("generator: a forced edge is respected (%s)" % [fixed["edge"]], fixed["edge"] == "keen" and Tables.check_item(items, fixed).is_empty())
	var cases := {
		"PEN main + crit sub": [{"slot": "necklace", "edge": "pierce", "main": "pen", "subs": ["crit_rate"]}, false],
		"crit main + MPEN sub": [{"slot": "earring", "edge": "keen", "main": "crit_damage", "subs": ["mpen"]}, false],
		"keen weapon with a PEN implicit": [{"slot": "weapon", "edge": "keen", "main": "atk", "implicit": "pen", "subs": []}, false],
		"pierce item rolling element_pen + crit_damage": [{"slot": "ring", "edge": "pierce", "main": "element_pen", "subs": ["crit_damage"]}, false],
		"keen item with element_pen (a PEN-type line)": [{"slot": "ring", "edge": "keen", "main": "flat_damage", "subs": ["element_pen"]}, false],
		"hybrid line PEN+crit": [{"slot": "back", "edge": "pierce", "main": "pen", "subs": [["pen", "crit_rate"]]}, false],
		"no edge": [{"slot": "necklace", "main": "pen", "subs": []}, false],
		"keen item: crit lines + ATK/MATK hybrid line + defence": [{"slot": "bracelet", "edge": "keen", "main": "crit_rate", "subs": ["crit_damage", ["atk", "matk"], "max_hp"]}, true],
		"pierce weapon: MATK + MPEN implicit + PEN/MPEN hybrid": [{"slot": "weapon", "edge": "pierce", "main": "matk", "implicit": "mpen", "subs": [["pen", "mpen"], "atk"]}, true],
		"keen weapon: ATK + crit_rate implicit": [{"slot": "weapon", "edge": "keen", "main": "atk", "implicit": "crit_rate", "subs": ["crit_damage"]}, true],
	}
	for what in cases:
		var errs := Tables.check_item(items, cases[what][0])
		ctx.check("item rule: %s -> %s %s" % [what, "legal" if cases[what][1] else "rejected", errs], errs.is_empty() == bool(cases[what][1]))


func _profiles(ctx) -> void:
	var chief := Tables.profile(monsters, "goblin_chief")
	ctx.check("profile: the goblin chief IS the band-1 average boss (DEF = MDEF = 100)", chief["def"] == 100.0 and chief["mdef"] == 100.0 and chief["tags"].has("boss"))
	var grunt := Tables.profile(monsters, "goblin")
	ctx.check("profile: a normal goblin is softer than its boss (rank x0.6)", grunt["def"] == 60.0 and grunt["crit_resist"] == 0.0 and grunt["tags"].is_empty())
	var ph := Tables.profile(monsters, "mummy_boss")
	var wiz := Tables.profile(monsters, "mummy_high_wizard")
	ctx.check("profile: the pyramid pair are opposite walls (Pharaoh DEF > MDEF, Wizard MDEF > DEF)", ph["def"] > ph["mdef"] * 1.5 and wiz["mdef"] > wiz["def"] * 1.5)
	ctx.check("profile: mummies are weak to fire (family resist < 0)", float(ph["element_resist"].get("fire", 0)) < 0)
	var orc := Tables.profile(monsters, "orc_warlock")
	ctx.check("profile: the orc warlock is armoured but has no crit protection", orc["def"] > 360.0 and orc["mdef"] > 360.0 and orc["crit_resist"] == 0.0 and orc["crit_guard"] == 0.0)
	var boss_atk := Tables.monster_attack(monsters, "goblin_chief")
	var grunt_atk := Tables.monster_attack(monsters, "goblin")
	var knight_atk := Tables.monster_attack(monsters, "goblin_knight")
	ctx.check("monsters crit: a boss crits more than an elite, an elite more than a normal (%s / %s / %s)" % [boss_atk["crit_rate"], knight_atk["crit_rate"], grunt_atk["crit_rate"]],
		boss_atk["crit_rate"] > knight_atk["crit_rate"] and knight_atk["crit_rate"] > grunt_atk["crit_rate"] and boss_atk["crit_damage"] > grunt_atk["crit_damage"] and boss_atk["crit_rate"] > 0.0)
	var last_rate := -1.0
	var rising := true
	for band in ["band1", "band2", "band3", "band4"]:
		var r := float(monsters["bands"][band]["attack"]["crit_rate"])
		rising = rising and r > last_rate and float(monsters["bands"][band]["crit_guard"]) > 0.0
		last_rate = r
	ctx.check("monster crit rate rises band to band", rising)
	var warden := Tables.profile(monsters, "grove_warden")
	ctx.check("profile: the grove warden is crit-proof (high crit resist and guard)", warden["crit_resist"] >= 50.0 and warden["crit_guard"] >= 25.0)
	for id in monsters["monsters"]:
		var p := Tables.profile(monsters, str(id))
		if p["def"] <= 0.0 or p["mdef"] <= 0.0:
			ctx.check("profile %s has DEF and MDEF > 0" % id, false)


## The 3 x 2 grid (expected damage, no RNG; ratios vs physical_pierce). Targets (Boss 2026-12-03):
## average boss: the 4 single-set cells (physical/magic x pierce/keen) within 10% of each other, hybrid cells 0.85-0.95;
## every boss is won by a cell it favours; the mixed-defence pair is won by a hybrid cell; keen reaches 100% on every
## boss, pierce sits near base crit; an under-capped keen build collapses.
func _balance(ctx, r: Dictionary) -> void:
	for b in r["bands"]:
		var avg: Dictionary = b["avg"]
		for n in ["physical_keen", "magic_pierce", "magic_keen"]:
			ctx.check("%s average boss: %s within 10%% of physical_pierce (%.2f)" % [b["band"], n, avg[n]], absf(float(avg[n]) - 1.0) <= 0.10)
		for n in ["hybrid_pierce", "hybrid_keen"]:
			ctx.check("%s average boss: %s 85-95%% of pure (%.2f)" % [b["band"], n, avg[n]], float(avg[n]) >= 0.85 and float(avg[n]) <= 0.95)
		ctx.check("%s: a focused pierce build beats the band boss's DEF (A > 1.5 on the average boss: %.2f)" % [b["band"], b["a_pen"]], float(b["a_pen"]) > 1.5)
		var cc: Dictionary = b["crit_chance"]
		for n in Balance.BUILDS:
			if str(n).ends_with("_keen"):
				ctx.check("%s average boss (guard %d): %s reaches 100%% crit chance" % [b["band"], b["boss_guard"], n], float(cc[n]) >= 100.0)
			else:
				ctx.check("%s: %s sits at base crit (%d%% chance on the average boss)" % [b["band"], n, cc[n]], float(cc[n]) <= 5.0)
		var v: Dictionary = b["variants"]
		ctx.check("%s: crit_damage without crit_rate is dead weight (x%.2f of physical_pierce)" % [b["band"], v["crit_dmg_only"]["ratio"]], float(v["crit_dmg_only"]["ratio"]) < 0.3)
		ctx.check("%s: an under-capped keen build (half the crit_rate lines on crit_damage) falls clearly behind (x%.2f at %d%%)" % [b["band"], v["crit_half_rate"]["ratio"], v["crit_half_rate"]["chance"]],
			float(v["crit_half_rate"]["chance"]) < 100.0 and float(v["crit_half_rate"]["ratio"]) <= 0.85)
	var prev_rate := 0.0
	var prev_guard := -1.0
	var more := true
	for b in r["bands"]:
		var rate := float(b["stats"]["physical_keen"]["crit_rate"])
		more = more and rate > prev_rate and float(b["boss_guard"]) > prev_guard and rate - prev_rate >= float(b["boss_guard"]) - maxf(prev_guard, 0.0)
		prev_rate = rate
		prev_guard = float(b["boss_guard"])
	ctx.check("later bands: boss crit_guard rises and the keen build's crit_rate rises at least as fast", more)
	for id in r["bosses"]:
		var x: Dictionary = r["bosses"][id]
		for n in Balance.BUILDS:
			if str(n).ends_with("_keen"):
				ctx.check("boss %s: %s reaches 100%% chance (guard %d)" % [id, n, x["crit_guard"]], float(x["chances"][n]) >= 100.0)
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
