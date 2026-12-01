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


func _balance(ctx, r: Dictionary) -> void:
	for b in r["bands"]:
		var avg: Dictionary = b["avg"]
		ctx.check("%s average boss: pure PEN vs pure crit within 10%% (crit %.2f)" % [b["band"], avg["crit"]], absf(float(avg["crit"]) - 1.0) <= 0.10)
		ctx.check("%s average boss: pure magic = pure PEN on an even boss (%.2f)" % [b["band"], avg["magic"]], absf(float(avg["magic"]) - 1.0) <= 0.02)
		ctx.check("%s average boss: hybrid 85-95%% of pure (%.2f)" % [b["band"], avg["hybrid"]], float(avg["hybrid"]) >= 0.85 and float(avg["hybrid"]) <= 0.95)
		ctx.check("%s average boss: half-and-half mixed never beats a focused build (%.2f)" % [b["band"], avg["mixed"]], float(avg["mixed"]) < 1.0)
		ctx.check("%s: a focused PEN build beats the band boss's DEF (A > 1.5 on the average boss: %.2f)" % [b["band"], b["a_pen"]], float(b["a_pen"]) > 1.5)
		var cc: Dictionary = b["crit_chance"]
		ctx.check("%s average boss (guard %d): focused crit build reaches 100%% chance (crit_rate %d)" % [b["band"], b["boss_guard"], b["stats"]["crit"]["crit_rate"]], float(cc["crit"]) >= 100.0)
		ctx.check("%s: a PEN build sits near base crit (%d%% rate, %d%% chance on the boss)" % [b["band"], b["stats"]["pen"]["crit_rate"], cc["pen"]], float(b["stats"]["pen"]["crit_rate"]) <= 10.0)
		ctx.check("%s: half-and-half never reaches 100%% crit (%d%%)" % [b["band"], cc["mixed"]], float(cc["mixed"]) < 90.0)
		var v: Dictionary = b["variants"]
		ctx.check("%s: crit_damage without crit_rate is dead weight (x%.2f of pure PEN)" % [b["band"], v["crit_dmg_only"]["ratio"]], float(v["crit_dmg_only"]["ratio"]) < 0.3)
		ctx.check("%s: a crit build at ~2/3 chance falls clearly behind (x%.2f at %d%%)" % [b["band"], v["crit_half_rate"]["ratio"], v["crit_half_rate"]["chance"]],
			float(v["crit_half_rate"]["chance"]) < 100.0 and float(v["crit_half_rate"]["ratio"]) <= 0.92)
	var prev_rate := 0.0
	var prev_guard := -1.0
	var more := true
	for b in r["bands"]:
		var rate := float(b["stats"]["crit"]["crit_rate"])
		more = more and rate > prev_rate and float(b["boss_guard"]) > prev_guard and rate - prev_rate >= float(b["boss_guard"]) - maxf(prev_guard, 0.0)
		prev_rate = rate
		prev_guard = float(b["boss_guard"])
	ctx.check("later bands: boss crit_guard rises and the crit build's crit_rate rises at least as fast", more)
	for id in r["bosses"]:
		var x: Dictionary = r["bosses"][id]
		ctx.check("boss %s: the focused crit build reaches 100%% chance (rate %d - guard %d)" % [id, x["crit_rate"], x["crit_guard"]], float(x["crit_chance"]) >= 100.0)
		if x["favours"] == "none":
			var lo := 2.0
			var hi := 0.0
			for n in ["pen", "crit", "magic"]:
				lo = minf(lo, float(x["ratios"][n]))
				hi = maxf(hi, float(x["ratios"][n]))
			ctx.check("boss %s favours no build: PEN, crit, magic within 10%% (%s)" % [id, x["ratios"]], hi / lo <= 1.10)
		else:
			ctx.check("boss %s is won by the build it favours (%s; winner %s %s)" % [id, x["favours"], x["winner"], x["ratios"]], x["winner"] == x["favours"])
	for id in r["pairs"]:
		var x: Dictionary = r["pairs"][id]
		ctx.check("boss pair %s is won by %s (winner %s %s)" % [id, x["favours"], x["winner"], x["ratios"]], x["winner"] == x["favours"])
	var favoured := {}
	for id in r["bosses"]:
		favoured[r["bosses"][id]["winner"]] = true
	ctx.check("no build wins every boss: PEN, crit and magic each win at least one (%s)" % [favoured.keys()], favoured.has("pen") and favoured.has("crit") and favoured.has("magic"))
	for d in r["defense"]:
		for who in ["boss", "normal"]:
			var x: Dictionary = d[who]
			ctx.check("%s %s: monsters hit through the same formula incl. crits; a tank takes clearly less (x%.2f, %d%% crit) than a damage hero (x%.2f, %d%% crit)" % [d["band"], who, x["tank_a"], x["tank_chance"], x["light_a"], x["light_chance"]],
				float(x["tank_a"]) < float(x["light_a"]) * 0.8 and float(x["tank_a"]) >= 0.2 and float(x["light_a"]) <= 1.5 and float(x["tank_chance"]) < float(x["light_chance"]))
		ctx.check("%s: monster crits make player crit_guard/crit_resist matter (boss vs damage hero: x%.2f with crits > x%.2f without)" % [d["band"], d["boss"]["light_a"], d["boss"]["light_a_nocrit"]],
			float(d["boss"]["light_a"]) > float(d["boss"]["light_a_nocrit"]) + 0.05)
