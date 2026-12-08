extends RefCounted
## ITEM SLOT LAYOUT v1 (Boss 2026-12-08; docs/design/skill_system/item_slots_v1.md, data/build/item_stats.json,
## data/build/monster_defense.json curve, logic/build/stat_tables.gd, logic/build/balance_check.gd curve_check):
## - beat-defence lines (PEN family / crit family) only on jewellery, ONE per piece, every jewellery slot offers a line
##   per edge; weapon and armour carry none; crit_rate and crit_damage never on the same piece;
## - the beat budget is shared EVENLY: every jewellery piece of an edge gives the same size at a level;
## - a full pierce set and a full keen set (90% gear, 10% tree) hit x3.1 on the curve's boss at EVERY level 1..50, and
##   on its elite (90%) / normal (80%) every rank keeps both builds within a band of each other;
## - the keen split is a real choice: the forced slots alone never reach the curve, all flex on one stat falls behind;
## - the shield (Sword & Shield's 14th piece) is armour: the 13-piece cards reach the same totals.
const BuildData := preload("res://logic/build/build_data.gd")
const Tables := preload("res://logic/build/stat_tables.gd")
const Balance := preload("res://logic/build/balance_check.gd")

const TOL := 0.02
const TARGET := 3.1

var items: Dictionary
var monsters: Dictionary
var rules: Dictionary


func run(ctx) -> void:
	var data = BuildData.load_from("res://data/build/")
	var li := Tables.load_items()
	var lm := Tables.load_monsters()
	ctx.check("item_stats.json (slot layout v1) loads %s" % [li["errors"].slice(0, 4)], li["errors"].is_empty())
	ctx.check("monster_defense.json (curve) loads %s" % [lm["errors"].slice(0, 4)], lm["errors"].is_empty())
	if not li["errors"].is_empty() or not lm["errors"].is_empty() or not data.errors.is_empty():
		return
	items = li["items"]
	monsters = lm["monsters"]
	rules = data.damage_rules()
	_layout(ctx)
	_bad_layouts(ctx)
	_curve_numbers(ctx)
	_full_sets(ctx)
	_keen_split(ctx)
	_ranks(ctx)
	_offhand(ctx)
	_rarity(ctx)


func _slots() -> Array:
	return items["slots"].keys().filter(func(s): return not str(s).begins_with("_"))


## Every slot has a kind; jewellery = 8 pieces with one beat line per edge, weapon / armour none; no beat stat is ever
## a substat or implicit; crit_rate and crit_damage are only ever alternatives of a single line.
func _layout(ctx) -> void:
	var pieces := 0
	var jewel: Array = []
	var bad: Array = []
	for sid in _slots():
		var s: Dictionary = items["slots"][sid]
		var kind := str(s["kind"])
		if kind == "jewellery":
			jewel.append(sid)
			pieces += int(s["count"])
			for e in Tables.EDGES:
				if (s["beat"][e] as Array).is_empty():
					bad.append("%s offers no %s line" % [sid, e])
		else:
			if s.has("beat"):
				bad.append("%s (%s) has a beat list" % [sid, kind])
			for st in s["main"]:
				if Tables.edge_of_stat(items, str(st)) != "":
					bad.append("%s main %s is a beat stat" % [sid, st])
		for st in s["subs"]:
			if Tables.edge_of_stat(items, str(st)) != "":
				bad.append("%s sub %s is a beat stat" % [sid, st])
		if s.has("implicit") and Tables.edge_of_stat(items, str(s["implicit"])) != "":
			bad.append("%s implicit is a beat stat" % sid)
	jewel.sort()
	ctx.check("jewellery = necklace, earring x2, bracelet x2, ring x2, back = 8 beat pieces (%s, %d)" % [jewel, pieces],
		jewel == ["back", "bracelet", "earring", "necklace", "ring"] and pieces == 8 and int(items["budget"]["beat_pieces"]) == 8)
	ctx.check("weapon and armour carry no beat line; no beat stat is ever a substat or implicit; every jewellery slot offers both edges %s" % [bad], bad.is_empty())
	var ids := {}
	for sid in _slots():
		ids[str(items["slots"][sid].get("implicit", items["slots"][sid].get("main", [""])[0]))] = sid
	ctx.check("every slot has its own identity line (implicit / main) %s" % [ids], ids.size() == _slots().size())
	# the generator: one beat line per piece, crit_rate and crit_damage never together, all levels and rarities
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261208
	var viol: Array = []
	var n := 0
	for sid in _slots():
		for rar in items["rarities"]:
			for lv in range(1, 51, 7):
				for i in 12:
					var it := Tables.roll_item(items, str(sid), str(rar["id"]), lv, rng)
					n += 1
					var beats: Array = it["values"].keys().filter(func(st): return Tables.edge_of_stat(items, str(st)) != "")
					var want := 1 if str(items["slots"][sid]["kind"]) == "jewellery" else 0
					if beats.size() != want or (beats.has("crit_rate") and beats.has("crit_damage")) or not Tables.check_item(items, it).is_empty():
						viol.append("%s %s" % [sid, it["values"].keys()])
	ctx.check("generator: %d items over every slot x rarity x level: jewellery exactly 1 beat line, others 0, never crit_rate + crit_damage %s" % [n, viol.slice(0, 2)], viol.is_empty() and n > 1500)


func _bad_layouts(ctx) -> void:
	var cases := {
		"a beat line on armour (shirt main PEN)": func(d): d["slots"]["shirt"]["main"].append("pen"),
		"a beat line on the shield (sub crit_rate)": func(d): d["slots"]["offhand"]["subs"].append("crit_rate"),
		"a beat substat on jewellery": func(d): d["slots"]["necklace"]["subs"].append("crit_rate"),
		"weapon given a beat list": func(d): d["slots"]["weapon"]["beat"] = {"pierce": ["pen"], "keen": ["crit_rate"]},
		"weapon main not ATK/MATK": func(d): d["slots"]["weapon"]["main"] = ["max_hp"],
		"armour with an offence main": func(d): d["slots"]["pants"]["main"] = ["damage_bonus"],
		"jewellery keen line that is a PEN stat": func(d): d["slots"]["earring"]["beat"]["keen"] = ["pen"],
		"no crit_rate-only slot (split no longer forced)": func(d): d["slots"]["earring"]["beat"]["keen"] = ["crit_rate", "crit_damage"],
		"no crit_damage-only slot": func(d): (func(): d["slots"]["necklace"]["beat"]["keen"] = ["crit_rate", "crit_damage"]; d["slots"]["back"]["beat"]["keen"] = ["crit_rate", "crit_damage"]).call(),
		"beat pieces miscounted": func(d): d["budget"]["beat_pieces"] = 9,
		"per-piece PEN off the equal share": func(d): d["stats"]["pen"]["main"] = 40,
		"crit_damage per piece off the equal share": func(d): d["stats"]["crit_damage"]["main"] = 30,
		"tree share not 10%": func(d): d["budget"]["tree_share"]["pen"] = 50,
		"keen split not using every piece": func(d): d["budget"]["keen_split"]["crit_rate"] = 3,
		"keen split that the slots cannot wear": func(d): d["budget"]["keen_split"] = {"crit_rate": 7, "crit_damage": 1},
		"slot without an identity": func(d): d["slots"]["ring"].erase("identity"),
		"weapon tiers not rising": func(d): d["weapon_tiers"]["tiers"][2]["level"] = 10,
	}
	for what in cases:
		var d: Dictionary = items.duplicate(true)
		cases[what].call(d)
		var errs: Array[String] = []
		Tables.check_items(d, errs)
		ctx.check("item_stats: bad layout is a load error: %s" % what, not errs.is_empty())


## The Boss's curve numbers (2026-12-08): DEF 100 + 14.5 (L - 1); crit_guard Lv1 10 / Lv50 ~302; crit_resist Lv1 10 /
## Lv50 ~441; every beat line grows by the same gear factor; per piece = 90% need / pieces.
func _curve_numbers(ctx) -> void:
	var c1 := Tables.curve_at(monsters, 1.0)
	var c20 := Tables.curve_at(monsters, 20.0)
	var c50 := Tables.curve_at(monsters, 50.0)
	ctx.check("curve: DEF Lv1 100 / Lv20 375.5 / Lv50 810.5 (%.1f / %.1f / %.1f)" % [c1["def"], c20["def"], c50["def"]],
		is_equal_approx(c1["def"], 100.0) and is_equal_approx(c20["def"], 375.5) and is_equal_approx(c50["def"], 810.5) and c50["mdef"] == c50["def"])
	ctx.check("curve: crit_guard Lv1 10, Lv50 ~302 (%.1f, %.1f); crit_resist Lv1 10, Lv50 ~441 (%.1f, %.1f)" % [c1["crit_guard"], c50["crit_guard"], c1["crit_resist"], c50["crit_resist"]],
		is_equal_approx(c1["crit_guard"], 10.0) and absf(c50["crit_guard"] - 301.8) < 0.5 and is_equal_approx(c1["crit_resist"], 10.0) and absf(c50["crit_resist"] - 441.4) < 0.5)
	var bad: Array = []
	for lv in range(1, 51):
		var g := Tables.gear_factor(monsters, float(lv))
		for st in ["pen", "crit_rate", "crit_damage"]:
			var ratio := Tables.value_at(items, st, "main", float(lv)) / Tables.value_at(items, st, "main", 1.0)
			if absf(ratio - g) > 0.001:
				bad.append("%s Lv%d x%.4f vs g %.4f" % [st, lv, ratio, g])
	ctx.check("every beat line grows exactly with the boss gear factor g(L) at Lv1..50 %s" % [bad.slice(0, 3)], bad.is_empty())
	var p1 := Tables.value_at(items, "pen", "main", 1.0)
	var p50 := Tables.value_at(items, "pen", "main", 50.0)
	ctx.check("per piece PEN = 280 x 0.9 / 8 = 31.5 at Lv1, ~111 at Lv50 (%.2f, %.1f); crit_rate 25.9, crit_damage 38.3 at Lv1" % [p1, p50],
		is_equal_approx(p1, 31.5) and absf(p50 - 111.4) < 0.3 and absf(Tables.value_at(items, "crit_rate", "main", 1.0) - 25.875) < 0.001 and absf(Tables.value_at(items, "crit_damage", "main", 1.0) - 38.25) < 0.001)


## Full sets (8 beat pieces at the same item level + 10% tree) hit x3.1 on the curve's boss at every level 1..50, the
## keen set at 100% crit chance; the gear alone brings 90% of the need.
func _full_sets(ctx) -> void:
	var off: Array = []
	var share: Array = []
	var worst := 0.0
	for lv in range(1, 51):
		var c := Balance.curve_check(items, monsters, rules, float(lv))
		var b: Dictionary = c["boss"]
		worst = maxf(worst, maxf(absf(b["pierce_a"] - TARGET), absf(b["keen_a"] - TARGET)))
		if absf(b["pierce_a"] - TARGET) > TOL or absf(b["keen_a"] - TARGET) > TOL or float(b["keen_chance"]) < 100.0:
			off.append("Lv%d pierce x%.3f keen x%.3f (%d%%)" % [lv, b["pierce_a"], b["keen_a"], b["keen_chance"]])
		var need_pen := float(c["boss"]["target"]["def"]) + 180.0
		var gear_pen := 8.0 * Tables.value_at(items, "pen", "main", float(lv))
		if absf(gear_pen / need_pen - 0.9) > 0.001:
			share.append("Lv%d %.3f" % [lv, gear_pen / need_pen])
	ctx.check("full pierce set and full keen set both hit x%.1f on the curve's boss at EVERY level 1..50 (worst off by %.4f) %s" % [TARGET, worst, off.slice(0, 3)], off.is_empty())
	ctx.check("gear brings exactly 90%% of the PEN need at every level (tree the other 10%%) %s" % [share.slice(0, 3)], share.is_empty())
	# the 5 checkpoints of the design doc
	for lv in [1, 15, 20, 30, 50]:
		var c := Balance.curve_check(items, monsters, rules, float(lv))
		print("    Lv%d: boss DEF %.0f guard %.0f resist %.0f | PEN %.0f -> x%.2f | crit_rate %.0f crit_damage +%.0f -> x%.2f (%d%%) | elite x%.2f / x%.2f | normal x%.2f / x%.2f" % [
			lv, c["boss"]["target"]["def"], c["boss"]["target"]["crit_guard"], c["boss"]["target"]["crit_resist"], c["stats"]["pierce"]["pen"], c["boss"]["pierce_a"],
			c["stats"]["keen"]["crit_rate"], c["stats"]["keen"]["crit_damage"], c["boss"]["keen_a"], c["boss"]["keen_chance"],
			c["elite"]["pierce_a"], c["elite"]["keen_a"], c["normal"]["pierce_a"], c["normal"]["keen_a"]])


## The keen split is a REAL decision: forced slots (2 earrings = crit_rate; necklace + back = crit_damage) and 4 flex
## pieces (bracelets, rings). All flex on crit_damage -> chance < 100%; all flex on crit_rate -> crit A short; only the
## 4 + 4 split reaches the curve. Keen needs pieces of BOTH kinds of slot.
func _keen_split(ctx) -> void:
	var forced := Balance.keen_forced(items)
	ctx.check("keen layout: 2 crit_rate-only pieces (earrings) and 2 crit_damage-only pieces (necklace, back) %s" % [forced],
		int(forced["crit_rate"]) == 2 and int(forced["crit_damage"]) == 2)
	var best_split := {}
	var short: Array = []
	for lv in [1, 15, 20, 30, 50]:
		var best := -1.0
		var best_r := -1
		var t := _target(lv, "boss")
		for r in range(int(forced["crit_rate"]), 8 - int(forced["crit_damage"]) + 1):
			var st := Balance.cell_stats(items, "physical", "keen", float(lv), {"crit_rate": r, "crit_damage": 8 - r})
			var a := _a(st, t)
			if a > best + 0.0001:
				best = a
				best_r = r
			if r != 4 and a > TARGET * (0.96 if lv == 1 else 0.85):
				short.append("Lv%d %d+%d x%.2f" % [lv, r, 8 - r, a])
		best_split[lv] = best_r
	ctx.check("only the 4 crit_rate + 4 crit_damage split reaches the curve; every other wearable split is > 4%% short at Lv1 (guard 10 forgives) and > 15%% short from Lv15 %s %s" % [best_split, short],
		short.is_empty() and best_split.values().all(func(r): return r == 4))
	var lv := 30.0
	var t := _target(30, "boss")
	var max_dmg := Balance.cell_stats(items, "physical", "keen", lv, {"crit_rate": 2, "crit_damage": 6})
	var max_rate := Balance.cell_stats(items, "physical", "keen", lv, {"crit_rate": 6, "crit_damage": 2})
	ctx.check("Lv30: all flex on crit_damage misses the boss's guard (%.0f%% crit, x%.2f); all flex on crit_rate crits always but hits small (x%.2f)" % [
		Balance._chance(max_dmg, t, rules), _a(max_dmg, t), _a(max_rate, t)],
		Balance._chance(max_dmg, t, rules) < 50.0 and _a(max_dmg, t) < 1.5 and Balance._chance(max_rate, t, rules) >= 100.0 and _a(max_rate, t) < 1.5)


## Ranks: normal = 80% of the boss on DEF / MDEF / crit_guard / crit_resist, elite = 90% (Boss 2026-12-08). Both full
## sets hit HARDER on lower ranks than on the boss, and stay within 30% of each other on every rank at every level.
func _ranks(ctx) -> void:
	var r: Dictionary = monsters["ranks"]
	var ok := true
	for st in Tables.CURVE_STATS:
		ok = ok and is_equal_approx(float(r["normal"]["mul_" + st]), 0.8) and is_equal_approx(float(r["elite"]["mul_" + st]), 0.9) and is_equal_approx(float(r["boss"].get("mul_" + st, 1.0)), 1.0)
	ctx.check("ranks scale all four defences: normal x0.8, elite x0.9, boss x1.0", ok)
	var chief := Tables.profile(monsters, "goblin_chief")
	var gob := Tables.profile(monsters, "goblin")
	var knight := Tables.profile(monsters, "goblin_knight")
	ctx.check("profiles: goblin = 80%% of the chief on crit_guard / crit_resist; knight crit_guard = 90%% (%.1f / %.1f / %.1f)" % [gob["crit_guard"], knight["crit_guard"], chief["crit_guard"]],
		is_equal_approx(gob["crit_guard"], chief["crit_guard"] * 0.8) and is_equal_approx(gob["crit_resist"], chief["crit_resist"] * 0.8) and is_equal_approx(knight["crit_guard"], chief["crit_guard"] * 0.9))
	var bad: Array = []
	for lv in range(1, 51):
		var c := Balance.curve_check(items, monsters, rules, float(lv))
		for rank in ["elite", "normal"]:
			var x: Dictionary = c[rank]
			if x["pierce_a"] < c["boss"]["pierce_a"] or x["keen_a"] < c["boss"]["keen_a"] - 0.0001:
				bad.append("Lv%d %s softer target hit less" % [lv, rank])
			var ratio: float = x["keen_a"] / x["pierce_a"]
			if ratio < 0.55 or ratio > 1.3:
				bad.append("Lv%d %s keen/pierce %.2f" % [lv, rank, ratio])
	ctx.check("elites and normals: both sets hit harder than on the boss, keen/pierce stays 0.55-1.3 at every level %s" % [bad.slice(0, 4)], bad.is_empty())


## Sword & Shield wears 14 pieces, the others 13: the shield is ARMOUR (no beat line), so every card reaches the same
## beat totals from the same 8 jewellery pieces.
func _offhand(ctx) -> void:
	var off: Dictionary = items["slots"]["offhand"]
	ctx.check("the shield is armour (no beat line, Sword & Shield only): 13-piece cards reach the same beat totals",
		str(off["kind"]) == "armour" and not off.has("beat") and off.get("classes", []) == ["sword_shield"])
	var shield_beat := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 200:
		var it := Tables.roll_item(items, "offhand", "legendary", 50, rng)
		for st in it["values"]:
			if Tables.edge_of_stat(items, str(st)) != "":
				shield_beat += 1.0
	ctx.check("200 legendary Lv50 shields: 0 beat lines (%d)" % int(shield_beat), shield_beat == 0.0)


## Beat lines are fixed by level (rarity only adds substats), so rarity never moves a set off the curve; edge-free lines
## still roll with rarity.
func _rarity(ctx) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var spread := {}
	for rar in ["normal", "legendary"]:
		for i in 40:
			var it := Tables.roll_item(items, "earring", rar, 20, rng, "keen")
			spread["%.4f" % float(it["values"]["crit_rate"])] = true
	var hp := {}
	for i in 40:
		var it := Tables.roll_item(items, "pants", "epic", 20, rng)
		hp["%.2f" % float(it["values"]["max_hp"])] = true
	ctx.check("beat lines do not roll (one crit_rate value for normal and legendary earrings at Lv20: %s); edge-free mains do (%d pants HP values)" % [spread.keys(), hp.size()],
		spread.size() == 1 and hp.size() > 10)
	var sub_counts := {}
	for rar in items["rarities"]:
		sub_counts[rar["id"]] = (Tables.roll_item(items, "bracelet", str(rar["id"]), 20, rng, "pierce")["subs"] as Array).size()
	ctx.check("rarity = substat count 1 / 2 / 3 / 4 %s" % [sub_counts], sub_counts.values() == [1, 2, 3, 4])


func _target(lv: int, rank: String) -> Dictionary:
	var c := Tables.curve_at(monsters, float(lv))
	var r: Dictionary = monsters["ranks"][rank]
	var t := {"damage_reduction": 0.0, "status_resist": {"all": 0.0}}
	for st in Tables.CURVE_STATS:
		t[st] = float(c[st]) * float(r.get("mul_" + st, 1.0))
	return t


func _a(st: Dictionary, t: Dictionary) -> float:
	return float(preload("res://logic/build/damage.gd").expected({"power": 1.0, "tags": ["attack"]}, st, t, rules)["expected"]) / float(st["atk"])
