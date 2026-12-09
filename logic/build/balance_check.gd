extends RefCounted
## Damage model v2 balance sanity (Boss 2026-12-01; build axes 2026-12-03): the 3 x 2 BUILD GRID
##   ATTACK axis {physical, magic, hybrid} x BEAT-DEFENCE axis {pierce (PEN gear), keen (crit gear)}
## built from data/build/item_stats.json (epic mid rolls, the same slot budget for each). Every item has one edge, so a
## hero is pierce XOR keen: there is no PEN+crit "mixed" build. Measures EXPECTED damage per hit (damage.gd expected(),
## no RNG) against every band's average boss and every boss profile in data/build/monster_defense.json, plus boss
## pairs (time to kill both, equal HP). Ratios are relative to physical_pierce. Used by tests/test_build_balance.gd
## (locks the targets) and tools/balance/build_balance.gd (prints).
## Pure rules: no nodes, no client, no GameState.

const Damage := preload("res://logic/build/damage.gd")
const Vocab := preload("res://logic/build/vocab.gd")
const Tables := preload("res://logic/build/stat_tables.gd")

const ATTACKS: Array[String] = ["physical", "magic", "hybrid"]
const EDGES: Array[String] = ["pierce", "keen"]
const BUILDS: Array[String] = ["physical_pierce", "physical_keen", "magic_pierce", "magic_keen", "hybrid_pierce", "hybrid_keen"]
const BASE := "physical_pierce"


## Weapon + jewellery lines of one grid cell's gear (attack x edge), slot layout v2 (Boss 2026-12-08): the weapon's
## ATK / MATK main + the budget.beat_pieces jewellery beat lines (pierce: all PEN, the one pierce stat for both sets;
## keen: keen_split crit_rate / crit_damage pieces). Armour carries no beat line. Hybrid wears physical gear.
static func cell_lines(items: Dictionary, attack: String, edge: String, split: Dictionary = {}) -> Dictionary:
	var bud: Dictionary = items["budget"]
	var set := "magic" if attack == "magic" else "physical"
	var lines := {}
	lines["matk" if set == "magic" else "atk"] = {"main": 1}
	if edge == "pierce":
		lines["pen"] = {"main": int(bud["beat_pieces"])}
	else:
		var ks: Dictionary = split if not split.is_empty() else bud["keen_split"]
		for st in ks:
			lines[st] = {"main": int(ks[st])}
	return lines


## A grid cell's attacker block at ITEM LEVEL `level`: the hero base PEN (every fighter) + gear lines + the skill tree's
## damage points (A/B/C v3, Boss 2026-12-09): `spread` {b, c} = how many of the card's damage points (Tables.damage_points_at)
## go to B (damage_bonus) and C (element damage, on `element`); the rest stay on A (pen for pierce, crit_damage for keen),
## each point worth item_stats budget.tree.yield. {} = the plain build (everything on A). `monsters` = the curve ({} = shipped).
static func cell_stats(items: Dictionary, attack: String, edge: String, level: float, split: Dictionary = {}, monsters: Dictionary = {},
		spread: Dictionary = {}, element: String = "fire") -> Dictionary:
	var st := Tables.gear_stats_at(items, level, cell_lines(items, attack, edge, split), monsters)
	st["pen"] = float(st["pen"]) + Tables.hero_base_pen(monsters)
	var y: Dictionary = items["budget"]["tree"]["yield"]
	var n := Tables.damage_points_at(items, level)
	var b := mini(int(spread.get("b", 0)), n)
	var c := mini(int(spread.get("c", 0)), n - b)
	var a := n - b - c
	if edge == "pierce":
		st["pen"] = float(st["pen"]) + a * float(y["pen"])
	else:
		st["crit_damage"] = float(st["crit_damage"]) + a * float(y["crit_damage"])
	st["damage_bonus"] = b * float(y["damage_bonus"])
	st["element_bonus"] = {element: c * float(y["element_bonus"])}
	return st


## The named spreads of a card's damage points at `level` (A/B/C v3): plain (all A), balanced (a third each), the piles
## (all B, all C) and the pairs (A+B, A+C, B+C half each). Returns {name: {b, c}}.
static func spreads(items: Dictionary, level: float) -> Dictionary:
	var n := Tables.damage_points_at(items, level)
	var t := int(round(n / 3.0))
	return {"plain": {"b": 0, "c": 0}, "balanced": {"b": t, "c": t}, "all_b": {"b": n, "c": 0}, "all_c": {"b": 0, "c": n},
		"a_b": {"b": n / 2, "c": 0}, "a_c": {"b": 0, "c": n / 2}, "b_c": {"b": n / 2, "c": n - n / 2}}


## The best spread of a cell's damage points on `target` (every b / c split; A takes the rest): {b, c, total}.
static func best_spread(items: Dictionary, attack: String, edge: String, level: float, target: Dictionary, rules: Dictionary,
		monsters: Dictionary = {}, cards: Array = [], card_db: Dictionary = {}, element: String = "fire") -> Dictionary:
	var n := Tables.damage_points_at(items, level)
	var best := {"b": 0, "c": 0, "total": -1.0}
	for b in n + 1:
		for c in n - b + 1:
			var t := spread_total(items, attack, edge, level, {"b": b, "c": c}, target, rules, monsters, cards, card_db, element)
			if t > float(best["total"]) + 0.000001:
				best = {"b": b, "c": c, "total": t}
	return best


## Expected damage per hit / the set's attack (the A x B x C total) of a cell with `spread` on `target`, its hits in
## element `element` (fire by default: C applies; the target's element resist on that element), optional weapon cards.
static func spread_total(items: Dictionary, attack: String, edge: String, level: float, spread: Dictionary, target: Dictionary,
		rules: Dictionary, monsters: Dictionary = {}, cards: Array = [], card_db: Dictionary = {}, element: String = "fire") -> float:
	var base := cell_stats(items, attack, edge, level, {}, monsters, spread, element)
	var st := with_cards(base, cards, card_db) if not cards.is_empty() else base
	var hit := {"power": 1.0, "tags": ["spell" if attack == "magic" else "attack"], "split": {element: 1.0}}
	return float(Damage.expected(hit, st, target, rules)["expected"]) * float(st.get("_mul", 1.0)) / float(base["matk" if attack == "magic" else "atk"])


## The attacker blocks of the 6 grid cells at band index `band` (or item level `level` when > 0):
## {cell: {stats, spell_share, attack, edge}}. spell_share = the fraction of hits that are spells. Hybrid = the
## physical gear of its edge + the tree's hybrid keystone (Tempered Ink: ATK counts as MATK at hybrid_share; PEN is one stat) +
## hybrid_detour_more, half attacks, half spells.
static func builds(items: Dictionary, band: int, level: float = 0.0) -> Dictionary:
	var bud: Dictionary = items["budget"]
	var lv := level if level > 0.0 else float(Tables.band_level(items, band))
	var out := {}
	for edge in EDGES:
		for attack in ATTACKS:
			var st := cell_stats(items, attack, edge, lv)
			var share := 1.0 if attack == "magic" else 0.0
			if attack == "hybrid":
				share = 0.5
				var hs := float(bud["hybrid_share"])
				st["mods"] = [
					{"stat": "stat_as", "from": "atk", "to": "matk", "value": hs},
					{"stat": "damage", "kind": "more", "value": float(bud["hybrid_detour_more"])},
				]
			out["%s_%s" % [attack, edge]] = {"stats": st, "spell_share": share, "attack": attack, "edge": edge}
	return out


## The keen split as a real choice (Boss 2026-12-08 v2: any jewellery piece rolls crit_rate or crit_damage, so every
## split is wearable). Lopsided sets at band index `band` (physical keen):
##   max_damage  2 crit_rate + 6 crit_damage
##   max_rate    6 crit_rate + 2 crit_damage
##   one_off     3 crit_rate + 5 crit_damage (one piece moved off crit_rate, the nearest mistake)
static func crit_variants(items: Dictionary, band: int, level: float = 0.0) -> Dictionary:
	var lv := level if level > 0.0 else float(Tables.band_level(items, band))
	var n := int(items["budget"]["beat_pieces"])
	var ks: Dictionary = items["budget"]["keen_split"]
	var out := {}
	for v in [["max_damage", 2], ["max_rate", n - 2], ["one_off", int(ks["crit_rate"]) - 1]]:
		var split := {"crit_rate": int(v[1]), "crit_damage": n - int(v[1])}
		out[v[0]] = {"stats": cell_stats(items, "physical", "keen", lv, split), "spell_share": 0.0, "split": split}
	return out


## Jewellery pieces that can ONLY carry crit_rate / ONLY crit_damage on a keen item: {crit_rate: n, crit_damage: n}.
static func keen_forced(items: Dictionary) -> Dictionary:
	var out := {"crit_rate": 0, "crit_damage": 0}
	for sid in items["slots"]:
		var s = items["slots"][sid]
		if str(sid).begins_with("_") or not s is Dictionary or str(s.get("kind", "")) != "jewellery":
			continue
		var keen: Array = s.get("beat", {}).get("keen", [])
		if keen.size() == 1 and out.has(str(keen[0])):
			out[str(keen[0])] += int(s.get("count", 1))
	return out


## Expected damage per hit of a build (power 1, neutral element) on a target, mixing attacks and spells.
static func expected(build: Dictionary, target: Dictionary, rules: Dictionary) -> float:
	var share := float(build["spell_share"])
	var out := 0.0
	if share < 1.0:
		out += (1.0 - share) * float(Damage.expected({"power": 1.0, "tags": ["attack"]}, build["stats"], target, rules)["expected"])
	if share > 0.0:
		out += share * float(Damage.expected({"power": 1.0, "tags": ["spell"]}, build["stats"], target, rules)["expected"])
	return out


## Damage rate against a pair of equal-HP targets (2 / time to kill both). A build that casts both kinds aims its
## spells at the target with the lower MDEF-relative toughness and its attacks at the other until one falls, then
## everything at the survivor; a single-kind build kills them one after the other.
static func pair_rate(build: Dictionary, a: Dictionary, b: Dictionary, rules: Dictionary) -> float:
	var share := float(build["spell_share"])
	if share <= 0.0 or share >= 1.0:
		return 2.0 / (1.0 / expected(build, a, rules) + 1.0 / expected(build, b, rules))
	var st: Dictionary = build["stats"]
	var atk_a := float(Damage.expected({"power": 1.0, "tags": ["attack"]}, st, a, rules)["expected"])
	var atk_b := float(Damage.expected({"power": 1.0, "tags": ["attack"]}, st, b, rules)["expected"])
	var sp_a := float(Damage.expected({"power": 1.0, "tags": ["spell"]}, st, a, rules)["expected"])
	var sp_b := float(Damage.expected({"power": 1.0, "tags": ["spell"]}, st, b, rules)["expected"])
	# spells where they gain most relative to attacks
	var spells_on_a := sp_a / maxf(atk_a, 0.0001) >= sp_b / maxf(atk_b, 0.0001)
	var rate_a := share * sp_a if spells_on_a else (1.0 - share) * atk_a
	var rate_b := (1.0 - share) * atk_b if spells_on_a else share * sp_b
	var ta := 1.0 / rate_a
	var tb := 1.0 / rate_b
	var t := minf(ta, tb)
	var rest := 0.0
	if ta <= tb:
		rest = (1.0 - rate_b * t) / expected(build, b, rules)
	else:
		rest = (1.0 - rate_a * t) / expected(build, a, rules)
	return 2.0 / (t + rest)


## The full report: {bands: [{band, avg: {build: ratio}, stats: {build: {pen, crit_rate, crit_damage}}}],
## bosses: {id: {band, favours, ratios: {build: ratio}, winner}}, pairs: {id: {favours, ratios, winner}},
## defense: [{band, tank_a, light_a}]}. Cells = BUILDS (3 x 2 grid); ratios are relative to physical_pierce.
static func report(items: Dictionary, monsters: Dictionary, rules: Dictionary) -> Dictionary:
	var band_ids: Array = []
	for b in items["bands"]:
		band_ids.append(str(b["id"]))
	var out := {"bands": [], "bosses": {}, "pairs": {}, "defense": []}
	var by_band := {}
	for i in band_ids.size():
		var bs := builds(items, i)
		by_band[band_ids[i]] = bs
		var avg := Tables.band_average(monsters, band_ids[i])
		avg["status_resist"] = {"all": avg.get("status_resist", 0.0)}
		var stats := {}
		for n in BUILDS:
			var st: Dictionary = bs[n]["stats"]
			stats[n] = {"pen": st.get("pen", 0.0), "crit_rate": float(rules.get("base_crit_rate", 5.0)) + float(st.get("crit_rate", 0.0)),
				"crit_damage": float(rules.get("base_crit_damage", 150.0)) + float(st.get("crit_damage", 0.0))}
		var pen_avg := expected(bs[BASE], avg, rules)
		var variants := {}
		var cv := crit_variants(items, i)
		for n in cv:
			variants[n] = {"ratio": expected(cv[n], avg, rules) / pen_avg, "chance": _chance(cv[n]["stats"], avg, rules), "split": cv[n]["split"]}
		out["bands"].append({"band": band_ids[i], "avg": _ratios(bs, func(b): return expected(b, avg, rules)), "stats": stats,
			"crit_chance": _chances(bs, avg, rules),
			"boss_guard": float(avg["crit_guard"]), "variants": variants,
			"a_pen": float(Damage.expected({"power": 1.0, "tags": ["attack"]}, bs[BASE]["stats"], avg, rules)["expected"]) / float(bs[BASE]["stats"]["atk"])})
		out["defense"].append(_defense(items, monsters, rules, i, band_ids[i]))
	for id in monsters["monsters"]:
		var mon: Dictionary = monsters["monsters"][id]
		if str(mon["rank"]) != "boss":
			continue
		var prof := Tables.profile(monsters, str(id))
		var bs: Dictionary = by_band[prof["band"]]
		var r := _ratios(bs, func(b): return expected(b, prof, rules))
		out["bosses"][id] = {"band": prof["band"], "favours": str(mon.get("favours", "none")), "ratios": r, "winner": _winner(r),
			"crit_guard": float(prof["crit_guard"]), "crit_resist": float(prof["crit_resist"]),
			"crit_rate": float(rules.get("base_crit_rate", 5.0)) + float(bs["physical_keen"]["stats"]["crit_rate"]),
			"crit_chance": _chance(bs["physical_keen"]["stats"], prof, rules), "chances": _chances(bs, prof, rules)}
	for id in monsters.get("pairs", {}):
		if str(id).begins_with("_"):
			continue
		var pair: Dictionary = monsters["pairs"][id]
		var a := Tables.profile(monsters, str(pair["monsters"][0]))
		var b := Tables.profile(monsters, str(pair["monsters"][1]))
		var bs: Dictionary = by_band[a["band"]]
		var r := _ratios(bs, func(x): return pair_rate(x, a, b, rules))
		out["pairs"][id] = {"favours": str(pair["favours"]), "ratios": r, "winner": _winner(r)}
	return out


## THE CURVE CHECK (Boss 2026-12-08 v2, A/B/C v3 2026-12-09) at item / monster level `level`: a full pierce set and a full
## 4 + 4 keen set (jewellery + the tree's A share, PLAIN: no B / C, no cards) on the average boss, an elite (rank elite)
## and a normal (rank normal) of the curve. A neutral hit: pierce lands on plain_total (A = target_a_at x B x C);
## keen lands at keen_chance % crit (its crits hit x target_a), so a little under it.
## Returns {level, boss: {pierce_a, keen_a, keen_chance}, elite: {...}, normal: {...}, stats: {pierce, keen}}.
static func curve_check(items: Dictionary, monsters: Dictionary, rules: Dictionary, level: float) -> Dictionary:
	var pierce := cell_stats(items, "physical", "pierce", level, {}, monsters)
	var keen := cell_stats(items, "physical", "keen", level, {}, monsters)
	var out := {"level": level, "stats": {"pierce": pierce, "keen": keen}}
	var base := Tables.curve_at(monsters, level)
	for rank in ["boss", "elite", "normal"]:
		var r: Dictionary = monsters["ranks"][rank]
		var t := {"status_resist": {"all": 0.0}, "element_resist": {}}
		for st in Tables.CURVE_STATS:
			t[st] = float(base[st]) * float(r.get("mul_" + st, 1.0))
		for el in Vocab.DAMAGE_TYPES:
			t["element_resist"][el] = float(base["element_resist"]) * float(r.get("mul_element_resist", 1.0))
		var h := {"power": 1.0, "tags": ["attack"]}
		var atk := float(pierce["atk"])
		out[rank] = {"target": t, "pierce_a": float(Damage.expected(h, pierce, t, rules)["expected"]) / atk,
			"keen_a": float(Damage.expected(h, keen, t, rules)["expected"]) / atk, "keen_chance": _chance(keen, t, rules)}
	return out


## WEAPON CARDS vs the pierce / keen gap (Boss 2026-12-08: "no build ever differs from the other by more than 0.5x on
## any boss, with or without cards"; A/B/C v3 2026-12-09: B / C from the tree count too). For every boss (rank boss) at
## its band level and both sets (physical: ATK vs DEF, magic: MATK vs MDEF): the full pierce set and the full 4 + 4 keen
## set with the BEST 0, 1 and 2 DISTINCT cards of `cards` ({id: {stat, value}}, logic/boss_cards.gd damage_cards()) for
## EACH build, each with its tree damage points spread as `spread` ({} = plain, "best" = that build's best spread on
## that boss with those cards). Totals = expected damage per hit / the set's attack (A x B x C) of a fire hit. Card
## stats: attack_pct and attack_speed multiply, pen / crit_rate / crit_damage add; the rest (HP, DEF, ...) do not change it.
## Returns [{boss, side, pierce: [a0, a1, a2], keen: [...], gap: [pierce - keen ...], keen_chance: [c0, c1, c2],
## best: {pierce: [ids], keen: [ids]}}].
static func card_gaps(items: Dictionary, monsters: Dictionary, rules: Dictionary, cards: Dictionary, spread = {}) -> Array:
	var ids: Array = cards.keys()
	ids.sort()
	var combos: Array = [[[]], [], []]
	for a in ids.size():
		combos[1].append([ids[a]])
		for b in range(a + 1, ids.size()):
			combos[2].append([ids[a], ids[b]])
	var out: Array = []
	var boss_ids: Array = monsters["monsters"].keys()
	boss_ids.sort()
	for id in boss_ids:
		if str(monsters["monsters"][id]["rank"]) != "boss":
			continue
		var prof := Tables.profile(monsters, str(id))
		var lv := float(monsters["bands"][prof["band"]]["level"])
		var el := plain_element(prof)
		for side in ["physical", "magic"]:
			var row := {"boss": str(id), "side": side, "level": lv, "pierce": [], "keen": [], "gap": [], "keen_chance": [], "best": {"pierce": [], "keen": []}}
			for edge in EDGES:
				for k in 3:
					var best := -1.0
					var best_ids: Array = []
					var best_ch := 0.0
					for combo in combos[k]:
						var sp: Dictionary = {}
						if str(spread) == "best":
							sp = best_spread(items, side, edge, lv, prof, rules, monsters, combo, cards, el)
						elif spread is String:
							sp = spreads(items, lv)[spread]
						else:
							sp = spread
						var base := cell_stats(items, side, edge, lv, {}, monsters, sp, el)
						var st := with_cards(base, combo, cards)
						var hit := {"power": 1.0, "tags": ["spell" if side == "magic" else "attack"], "split": {el: 1.0}}
						var ex: Dictionary = Damage.expected(hit, st, prof, rules)
						var a := float(ex["expected"]) * float(st.get("_mul", 1.0)) / float(base["matk" if side == "magic" else "atk"])
						if a > best + 0.000001:
							best = a
							best_ids = combo
							best_ch = float(ex["crit_chance"])
					row[edge].append(best)
					row["best"][edge].append(best_ids)
					if edge == "keen":
						row["keen_chance"].append(best_ch)
			for k in 3:
				row["gap"].append(float(row["pierce"][k]) - float(row["keen"][k]))
			out.append(row)
	return out


## The element a balance row hits a profile with: the first element (rules order) with the LOWEST resist that is not a
## family weakness (resist >= the profile's neutral resist), i.e. the plain curve resist; weaknesses are a family bonus
## measured separately. "fire" when none qualifies.
static func plain_element(prof: Dictionary) -> String:
	var res: Dictionary = prof.get("element_resist", {})
	var base := float(res.get("neutral", 0.0))
	var best := ""
	for el in ["fire", "frost", "storm", "blight"]:
		var v := float(res.get(el, base))
		if v >= base and (best == "" or v < float(res.get(best, base))):
			best = el
	return best if best != "" else "fire"


## Attacker block `st` with the weapon cards `ids` of `cards` applied (see card_gaps). `_mul` = the speed multiplier.
static func with_cards(st: Dictionary, ids: Array, cards: Dictionary) -> Dictionary:
	var out := st.duplicate(true)
	for id in ids:
		var c: Dictionary = cards[id]
		var v := float(c["value"])
		match str(c["stat"]):
			"attack_pct":
				out["atk"] = float(out.get("atk", 0.0)) * (1.0 + v / 100.0)
				out["matk"] = float(out.get("matk", 0.0)) * (1.0 + v / 100.0)
			"attack_speed":
				out["_mul"] = float(out.get("_mul", 1.0)) * (1.0 + v / 100.0)
			"pen", "crit_rate", "crit_damage":
				out[str(c["stat"])] = float(out.get(str(c["stat"]), 0.0)) + v
	return out


## Monsters attack players with the same formula, crits included (Boss 2026-12-01: monsters CAN crit). For every
## band: the band boss's attack block and a normal monster's (Tables.monster_attack), against a tank
## (budget.tank_lines: DEF + crit_resist + crit_guard) and a damage hero (budget.light_lines: a little DEF).
## Expected pair A x B of a physical monster hit (crit chance x crit A + the rest x PEN A); 1.0 = unmitigated.
static func _defense(items: Dictionary, monsters: Dictionary, rules: Dictionary, i: int, band_id: String) -> Dictionary:
	var bud: Dictionary = items["budget"]
	var tank := _player_def(items, i, bud["tank_lines"])
	var light := _player_def(items, i, bud["light_lines"])
	var boss_id := ""
	var normal_id := ""
	for id in monsters["monsters"]:
		var mon: Dictionary = monsters["monsters"][id]
		if str(monsters["families"][mon["family"]]["band"]) != band_id:
			continue
		if boss_id == "" and str(mon["rank"]) == "boss":
			boss_id = str(id)
		if normal_id == "" and str(mon["rank"]) == "normal":
			normal_id = str(id)
	var out := {"band": band_id, "tank": tank, "light": light}
	for who in [["boss", boss_id], ["normal", normal_id]]:
		if who[1] == "":
			continue
		var atk := Tables.monster_attack(monsters, who[1])
		var a := {"atk": 1.0, "pen": atk["pen"], "crit_rate": atk["crit_rate"], "crit_damage": atk["crit_damage"]}
		out[who[0]] = {"id": who[1], "attack": atk,
			"tank_a": _intake(a, tank, rules), "light_a": _intake(a, light, rules),
			"tank_chance": _chance(a, tank, rules), "light_chance": _chance(a, light, rules),
			"tank_a_nocrit": Damage.pen_multiplier(float(atk["pen"]), float(tank["def"]), rules),
			"light_a_nocrit": Damage.pen_multiplier(float(atk["pen"]), float(light["def"]), rules)}
	return out


static func _player_def(items: Dictionary, i: int, lines: Dictionary) -> Dictionary:
	var out := {"def": 0.0, "mdef": 0.0, "crit_resist": 0.0, "crit_guard": 0.0, "damage_reduction": 0.0}
	for st in lines:
		for kind in lines[st]:
			out[st] = float(out.get(st, 0.0)) + float(lines[st][kind]) * Tables.value(items, str(st), str(kind), i)
	return out


## Expected pair A of one physical hit (power 1, ATK 1, no B) of `a` on `target`: B is left out (player DR = 0 here).
static func _intake(a: Dictionary, target: Dictionary, rules: Dictionary) -> float:
	return float(Damage.expected({"power": 1.0, "tags": ["attack"]}, a, target, rules)["expected"])


## Crit chance % of every cell on `target`.
static func _chances(bs: Dictionary, target: Dictionary, rules: Dictionary) -> Dictionary:
	var out := {}
	for n in BUILDS:
		out[n] = _chance(bs[n]["stats"], target, rules)
	return out


## Does grid cell `cell` match a `favours` word of monster_defense.json (pen / crit / magic / hybrid / none)?
## pen = physical_pierce (PEN), crit = any keen cell, magic = any magic cell, hybrid = any hybrid cell.
static func favours_cell(favours: String, cell: String) -> bool:
	match favours:
		"pen":
			return cell == "physical_pierce"
		"crit":
			return cell.ends_with("_keen")
		"magic":
			return cell.begins_with("magic_")
		"hybrid":
			return cell.begins_with("hybrid_")
	return false


## The final crit chance % of attacker stats `st` on `target` (clamped 0..crit_rate_max).
static func _chance(st: Dictionary, target: Dictionary, rules: Dictionary) -> float:
	return clampf(float(rules.get("base_crit_rate", 5.0)) + float(st.get("crit_rate", 0.0)) - float(target.get("crit_guard", 0.0)),
		0.0, float(rules.get("crit_rate_max", 100.0)))


static func _ratios(bs: Dictionary, f: Callable) -> Dictionary:
	var base := float(f.call(bs[BASE]))
	var r := {}
	for n in BUILDS:
		r[n] = float(f.call(bs[n])) / base
	return r


static func _winner(r: Dictionary) -> String:
	var best := ""
	for n in BUILDS:
		if best == "" or float(r[n]) > float(r[best]) + 0.0001:
			best = n
	return best


static func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate(true)
	for k in b:
		if out.has(k):
			for kind in b[k]:
				out[k][kind] = int(out[k].get(kind, 0)) + int(b[k][kind])
		else:
			out[k] = (b[k] as Dictionary).duplicate()
	return out
