extends RefCounted
## ITEM SLOT LAYOUT v2 (Boss 2026-12-08 FINAL; docs/design/skill_system/item_slots_v1.md section v2,
## data/build/item_stats.json, data/build/monster_defense.json curve v2, logic/build/stat_tables.gd, balance_check.gd):
## - beat lines only on jewellery, ONE per piece, any jewellery slot rolls pen / crit_rate / crit_damage (a ring may roll
##   element_pen); weapon and armour carry none; ONE pierce stat (no MPEN);
## - beat values are FIXED by item level and derived from the boss curve (no rarity, no random range);
## - a full pierce set hits x3.1 on the curve's boss at EVERY level 1..50; a full 4 + 4 keen set lands at 87-91% crit
##   (jewellery + tree alone), 100% with the Pharaoh card at its zone level and beyond;
## - every boss: pierce vs keen differ by <= 0.5x (physical and magic), with 0, 1 or 2 of the best weapon cards each;
## - the shield (Sword & Shield's 14th piece) is armour: the 13-piece cards reach the same totals.
const BuildData := preload("res://logic/build/build_data.gd")
const Tables := preload("res://logic/build/stat_tables.gd")
const Balance := preload("res://logic/build/balance_check.gd")
const Cards := preload("res://logic/boss_cards.gd")

const TOL := 0.02
const TARGET := 3.1
const GAP := 0.5

var items: Dictionary
var monsters: Dictionary
var rules: Dictionary


func run(ctx) -> void:
	var data = BuildData.load_from("res://data/build/")
	var li := Tables.load_items()
	var lm := Tables.load_monsters()
	ctx.check("item_stats.json (slot layout v2) loads %s" % [li["errors"].slice(0, 4)], li["errors"].is_empty())
	ctx.check("monster_defense.json (curve v2) loads %s" % [lm["errors"].slice(0, 4)], lm["errors"].is_empty())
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
	_cards(ctx)
	_ranks(ctx)
	_offhand(ctx)
	_rarity(ctx)


func _slots() -> Array:
	return items["slots"].keys().filter(func(s): return not str(s).begins_with("_"))


## Every slot has a kind; jewellery = 8 pieces, each able to roll pen / crit_rate / crit_damage (ring + element_pen),
## weapon / armour none; no beat stat is ever a substat or implicit; one beat line per generated piece.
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
			var all: Array = (s["beat"]["pierce"] as Array) + (s["beat"]["keen"] as Array)
			for st in ["pen", "crit_rate", "crit_damage"]:
				if not all.has(st):
					bad.append("%s cannot roll %s" % [sid, st])
			if all.has("element_pen") != (sid == "ring"):
				bad.append("%s element_pen (ring only)" % sid)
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
	ctx.check("every jewellery slot rolls PEN, crit_rate or crit_damage (ring also element_pen); weapon / armour none; no beat sub / implicit %s" % [bad], bad.is_empty())
	ctx.check("ONE pierce stat: no MPEN anywhere in the item stats (Boss 2026-12-08)", not items["stats"].has("mpen") and str(items["stats"]["pen"]["set"]) == "both")
	var ids := {}
	for sid in _slots():
		ids[str(items["slots"][sid].get("implicit", items["slots"][sid].get("main", [""])[0]))] = sid
	ctx.check("every slot has its own identity line (implicit / main) %s" % [ids], ids.size() == _slots().size())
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
					if beats.size() != want or not Tables.check_item(items, it).is_empty():
						viol.append("%s %s" % [sid, it["values"].keys()])
	ctx.check("generator: %d items over every slot x rarity x level: jewellery exactly 1 beat line, others 0 %s" % [n, viol.slice(0, 2)], viol.is_empty() and n > 1500)


func _bad_layouts(ctx) -> void:
	var cases := {
		"a beat line on armour (shirt main PEN)": func(d): d["slots"]["shirt"]["main"].append("pen"),
		"a beat line on the shield (sub crit_rate)": func(d): d["slots"]["offhand"]["subs"].append("crit_rate"),
		"a beat substat on jewellery": func(d): d["slots"]["necklace"]["subs"].append("crit_rate"),
		"weapon given a beat list": func(d): d["slots"]["weapon"]["beat"] = {"pierce": ["pen"], "keen": ["crit_rate"]},
		"weapon main not ATK/MATK": func(d): d["slots"]["weapon"]["main"] = ["max_hp"],
		"armour with an offence main": func(d): d["slots"]["pants"]["main"] = ["damage_bonus"],
		"jewellery keen line that is a PEN stat": func(d): d["slots"]["earring"]["beat"]["keen"] = ["pen"],
		"a jewellery slot that cannot roll crit_damage": func(d): d["slots"]["earring"]["beat"]["keen"] = ["crit_rate"],
		"a jewellery slot that cannot roll PEN": func(d): d["slots"]["back"]["beat"]["pierce"] = ["element_pen"],
		"beat pieces miscounted": func(d): d["budget"]["beat_pieces"] = 9,
		"a fixed PEN number (values come from the curve)": func(d): d["stats"]["pen"]["main"] = 40,
		"a beat line growing on its own": func(d): d["stats"]["crit_damage"]["per_level"] = 0.05,
		"keen split not using every piece": func(d): d["budget"]["keen_split"]["crit_rate"] = 3,
		"gear share over 100%": func(d): d["budget"]["gear_share"] = 1.2,
		"slot without an identity": func(d): d["slots"]["ring"].erase("identity"),
		"per-zone weapon tiers back (Boss 2026-12-08: weapon tiers are levels 1 / 15 in the catalog)": func(d): d["weapon_tiers"] = {},
	}
	for what in cases:
		var d: Dictionary = items.duplicate(true)
		cases[what].call(d)
		var errs: Array[String] = []
		Tables.check_items(d, errs)
		ctx.check("item_stats: bad layout is a load error: %s" % what, not errs.is_empty())


## The Boss's curve v2 (2026-12-08): DEF 100 + 14.5 (L - 1) unchanged; crit_guard = crit_resist = 15 / 30 / 45 / 60 at
## the four zones (Lv1 / 15 / 20 / 30); per-piece beat values are FIXED by level and derived from the curve.
func _curve_numbers(ctx) -> void:
	var c1 := Tables.curve_at(monsters, 1.0)
	var c20 := Tables.curve_at(monsters, 20.0)
	var c50 := Tables.curve_at(monsters, 50.0)
	ctx.check("curve: DEF Lv1 100 / Lv20 375.5 / Lv50 810.5 (%.1f / %.1f / %.1f)" % [c1["def"], c20["def"], c50["def"]],
		is_equal_approx(c1["def"], 100.0) and is_equal_approx(c20["def"], 375.5) and is_equal_approx(c50["def"], 810.5) and c50["mdef"] == c50["def"])
	var g := []
	for lv in [1, 15, 20, 30]:
		var c := Tables.curve_at(monsters, float(lv))
		g.append([c["crit_guard"], c["crit_resist"]])
	ctx.check("curve: crit_guard = crit_resist = +15 per zone (Goblin 15, Pyramid 30, Orc 45, Grove 60: %s)" % [g], g == [[15.0, 15.0], [30.0, 30.0], [45.0, 45.0], [60.0, 60.0]])
	var rising := true
	var last := -1.0
	for lv in range(1, 51):
		var v := Tables.guard_at(monsters, float(lv))
		rising = rising and v >= last
		last = v
	ctx.check("curve: crit_guard never falls with level (Lv50 %.0f)" % last, rising)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var same := true
	for lv in [1, 15, 20, 30, 50]:
		for st in ["pen", "crit_rate", "crit_damage"]:
			var want := Tables.value_at(items, st, "main", float(lv))
			for rar in ["normal", "legendary"]:
				var it := Tables.roll_item(items, "necklace", rar, lv, rng, "pierce" if st == "pen" else "keen")
				if it["main"] == st and absf(float(it["values"][st]) - want) > 0.0001:
					same = false
	ctx.check("beat lines are FIXED by item level: every rarity rolls the same value (no random range, Boss 2026-12-08)", same)
	# Lv30 (guard 60): PEN (521 + 180 - hero base 60) x 0.9 / 8 = 72.1; crit_rate (89 - 5 + 60) x 0.9 / 4 = 32.4;
	# crit_damage (310 + 60 - 150) x 0.9 / 4 = 49.5
	ctx.check("per piece Lv30: PEN 72.1, crit_rate 32.4, crit_damage 49.5 (%.1f, %.1f, %.1f)" % [
		Tables.value_at(items, "pen", "main", 30.0), Tables.value_at(items, "crit_rate", "main", 30.0), Tables.value_at(items, "crit_damage", "main", 30.0)],
		absf(Tables.value_at(items, "pen", "main", 30.0) - 72.1) < 0.1 and absf(Tables.value_at(items, "crit_rate", "main", 30.0) - 32.4) < 0.1
		and absf(Tables.value_at(items, "crit_damage", "main", 30.0) - 49.5) < 0.1)
	var rows: Array = []
	for lv in [1, 15, 20, 30, 50]:
		rows.append("Lv%d %.1f/%.1f/%.1f" % [lv, Tables.value_at(items, "pen", "main", float(lv)), Tables.value_at(items, "crit_rate", "main", float(lv)), Tables.value_at(items, "crit_damage", "main", float(lv))])
	print("    per piece PEN / crit_rate / crit_damage: ", ", ".join(rows))


## Full sets (8 beat pieces at the same item level + the tree's 10% + the hero base PEN), no cards: pierce hits x3.1
## on the curve's boss at every level 1..50; the 4 + 4 keen set lands at 87-91% crit (its crits hit x3.1).
func _full_sets(ctx) -> void:
	var off: Array = []
	var share: Array = []
	var worst := 0.0
	for lv in range(1, 51):
		var c := Balance.curve_check(items, monsters, rules, float(lv))
		var b: Dictionary = c["boss"]
		worst = maxf(worst, absf(b["pierce_a"] - TARGET))
		if absf(b["pierce_a"] - TARGET) > TOL or float(b["keen_chance"]) < 87.0 or float(b["keen_chance"]) > 91.0 or b["keen_a"] > b["pierce_a"]:
			off.append("Lv%d pierce x%.3f keen x%.3f (%d%%)" % [lv, b["pierce_a"], b["keen_a"], b["keen_chance"]])
		var need := Tables.need_at(monsters, float(lv))
		var gear_pen := 8.0 * Tables.value_at(items, "pen", "main", float(lv))
		if absf(gear_pen / float(need["pen"]) - 0.9) > 0.001:
			share.append("Lv%d %.3f" % [lv, gear_pen / float(need["pen"])])
	ctx.check("no cards: full pierce set hits x%.1f on the curve's boss at EVERY level 1..50 (worst off by %.4f); the 4+4 keen set lands at 87-91%% crit, below pierce %s" % [TARGET, worst, off.slice(0, 3)], off.is_empty())
	ctx.check("gear brings exactly 90%% of the PEN need at every level (tree the other 10%%) %s" % [share.slice(0, 3)], share.is_empty())
	for lv in [1, 15, 20, 30, 50]:
		var c := Balance.curve_check(items, monsters, rules, float(lv))
		print("    Lv%d: boss DEF %.0f guard %.0f resist %.0f | PEN %.0f -> x%.2f | crit_rate %.0f crit_damage +%.0f -> x%.2f (%d%%) | elite x%.2f / x%.2f | normal x%.2f / x%.2f" % [
			lv, c["boss"]["target"]["def"], c["boss"]["target"]["crit_guard"], c["boss"]["target"]["crit_resist"], c["stats"]["pierce"]["pen"], c["boss"]["pierce_a"],
			c["stats"]["keen"]["crit_rate"], c["stats"]["keen"]["crit_damage"], c["boss"]["keen_a"], c["boss"]["keen_chance"],
			c["elite"]["pierce_a"], c["elite"]["keen_a"], c["normal"]["pierce_a"], c["normal"]["keen_a"]])


## The keen split is still a decision (any jewellery rolls either crit line): the 4 + 4 split is the best keen set on
## the curve's boss with the Pharaoh card; 5 + 3 (the "easy route") reaches 100% from gear alone at about 84% of pierce.
func _keen_split(ctx) -> void:
	var ph := _card("card_mummy_boss")
	var best := {}
	var easy: Array = []
	for lv in [1, 15, 20, 30, 50]:
		var t := _target(lv, "boss")
		var best_a := -1.0
		var best_r := -1
		for r in range(1, 8):
			var st := Balance.with_cards(Balance.cell_stats(items, "physical", "keen", float(lv), {"crit_rate": r, "crit_damage": 8 - r}, monsters), ["c"], {"c": ph})
			var a := _a(st, t)
			if a > best_a + 0.0001:
				best_a = a
				best_r = r
		best[lv] = best_r
		var e := Balance.cell_stats(items, "physical", "keen", float(lv), {"crit_rate": 5, "crit_damage": 3}, monsters)
		var p := Balance.cell_stats(items, "physical", "pierce", float(lv), {}, monsters)
		easy.append([lv, Balance._chance(e, t, rules), _a(e, t) / _a(p, t)])
	ctx.check("with the Pharaoh card the 4 crit_rate + 4 crit_damage split is the best keen set at every checkpoint %s" % [best], best.values().all(func(r): return r == 4))
	var easy_ok := easy.all(func(x): return float(x[1]) >= 100.0 and float(x[2]) >= 0.78 and float(x[2]) <= 0.9)
	ctx.check("the easy route 5 + 3: 100%% crit from gear alone, ~84%% of pierce (%s)" % [easy], easy_ok)


## BOSS CARDS (Boss 2026-12-08): two sockets; the Pharaoh card fills the 4 + 4 keen set to 100% crit at its zone level and
## beyond; per boss the pierce vs keen gap stays <= 0.5x with 0, 1 or 2 of the best cards (physical AND magic); the best
## two cards lift both builds to about the same ceiling (~106% of the plain curve on the average boss).
func _cards(ctx) -> void:
	var gold := Cards.damage_cards({"tier": "gold"})
	var all := Cards.damage_cards()
	var ph := _card("card_mummy_boss")
	var full: Array = []
	for lv in [15, 20, 30, 50]:
		var st := Balance.with_cards(Balance.cell_stats(items, "physical", "keen", float(lv), {}, monsters), ["c"], {"c": ph})
		full.append([lv, Balance._chance(st, _target(lv, "boss"), rules)])
	ctx.check("4 + 4 keen + the Pharaoh card = 100%% crit on the curve's boss at its zone level (15) and beyond %s" % [full], full.all(func(x): return float(x[1]) >= 100.0))
	for set in [["gold cards", gold], ["gold + silver cards", all]]:
		var rows := Balance.card_gaps(items, monsters, rules, set[1])
		var bad: Array = []
		for r in rows:
			for k in 3:
				if absf(float(r["gap"][k])) > GAP:
					bad.append("%s %s %d cards: pierce x%.2f keen x%.2f" % [r["boss"], r["side"], k, r["pierce"][k], r["keen"][k]])
		ctx.check("%s: every boss (physical and magic), 0 / 1 / 2 of the best cards each: |pierce - keen| <= %.1fx %s" % [set[0], GAP, bad.slice(0, 3)], bad.is_empty() and rows.size() == 10)
		if set[0] == "gold cards":
			for r in rows:
				print("    %-18s %-8s pierce %.2f / %.2f / %.2f  keen %.2f / %.2f / %.2f (%d%% / %d%% / %d%%)  gap %+.2f / %+.2f / %+.2f  best %s | %s" % [
					r["boss"], r["side"], r["pierce"][0], r["pierce"][1], r["pierce"][2], r["keen"][0], r["keen"][1], r["keen"][2],
					r["keen_chance"][0], r["keen_chance"][1], r["keen_chance"][2], r["gap"][0], r["gap"][1], r["gap"][2], r["best"]["pierce"][2], r["best"]["keen"][2]])
			var chief: Array = rows.filter(func(r): return r["boss"] == "goblin_chief" and r["side"] == "physical")
			var c: Dictionary = chief[0]
			# ratios to the plain pierce set ON this boss (its damage_reduction 5 is in every number)
			var p0 := float(c["pierce"][0])
			ctx.check("average boss: the best two cards lift both builds to the same ceiling ~106%% of the plain curve (pierce x%.3f, keen x%.3f of plain pierce)" % [float(c["pierce"][2]) / p0, float(c["keen"][2]) / p0],
				absf(float(c["pierce"][2]) - float(c["keen"][2])) <= 0.05 * p0 and float(c["pierce"][2]) / p0 >= 1.03 and float(c["pierce"][2]) / p0 <= 1.09)
			ctx.check("average boss: one card (Pharaoh) brings keen up to plain pierce (keen x%.3f of it)" % [float(c["keen"][1]) / p0], absf(float(c["keen"][1]) / p0 - 1.0) <= 0.01)


func _card(id: String) -> Dictionary:
	return Cards.damage_cards()[id]


## Ranks: normal = 80% of the boss on DEF / MDEF / crit_guard / crit_resist, elite = 90% (Boss 2026-12-08). Both full
## sets hit HARDER on lower ranks than on the boss. Pierce clears trash faster (accepted by the Boss): keen/pierce on
## elites / normals stays 0.4-1.0 and the numbers are printed.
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
			if ratio < 0.4 or ratio > 1.0:
				bad.append("Lv%d %s keen/pierce %.2f" % [lv, rank, ratio])
	ctx.check("elites and normals: both sets hit harder than on the boss, keen/pierce stays 0.4-1.0 at every level %s" % [bad.slice(0, 4)], bad.is_empty())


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
			if it["values"].has("crit_rate"):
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
