extends RefCounted
## Damage model v2 balance sanity (Boss 2026-12-01): builds a max-PEN, max-crit, mixed, pure-magic and hybrid hero
## from data/build/item_stats.json (epic mid rolls, the same slot budget for each) and measures their EXPECTED damage
## per hit (damage.gd expected(): no RNG) against every band's average boss and every boss profile in
## data/build/monster_defense.json, plus boss pairs (time to kill both, each with equal HP). Ratios are relative to the
## pure PEN build. Used by tests/test_build_balance.gd (locks the targets) and tools/balance/build_balance.gd (prints).
## Pure rules: no nodes, no client, no GameState.

const Damage := preload("res://logic/build/damage.gd")
const Tables := preload("res://logic/build/stat_tables.gd")

const BUILDS: Array[String] = ["pen", "crit", "mixed", "magic", "hybrid"]


## The attacker blocks of the 5 builds at band index `band`: {name: {stats, spell_share}}. spell_share = the fraction
## of its hits that are spells (the rest are attacks).
static func builds(items: Dictionary, band: int) -> Dictionary:
	var bud: Dictionary = items["budget"]
	var m := int(bud["offense_mains"])
	var s := int(bud["offense_subs"])
	var pts_pen := float(bud["path_points"]["pen"][band])
	var pts_cr := float(bud["path_points"]["crit_rate"][band])
	var phys_weapon := {"atk": {"main": 1}, "pen": {"implicit": 1}}
	var pen := Tables.gear_stats(items, band, _merge(phys_weapon, {"pen": {"main": m, "sub": s}}))
	pen["pen"] = float(pen["pen"]) + pts_pen
	var crit_lines := phys_weapon.duplicate(true)
	for st in bud["crit_mains"]:
		crit_lines[st] = {"main": int(bud["crit_mains"][st]), "sub": int(bud["crit_subs"].get(st, 0))}
	var crit := Tables.gear_stats(items, band, crit_lines)
	crit["crit_rate"] = float(crit["crit_rate"]) + pts_cr
	var half_m := m / 2
	var half_s := s / 2
	var mixed := Tables.gear_stats(items, band, _merge(phys_weapon, {"pen": {"main": half_m, "sub": half_s},
		"crit_rate": {"main": m - half_m - 1, "sub": s - half_s - 2}, "crit_damage": {"main": 1, "sub": 2}}))
	mixed["pen"] = float(mixed["pen"]) + pts_pen * 0.5
	mixed["crit_rate"] = float(mixed["crit_rate"]) + pts_cr * 0.5
	var magic := Tables.gear_stats(items, band, {"matk": {"main": 1}, "mpen": {"implicit": 1, "main": m, "sub": s}})
	magic["mpen"] = float(magic["mpen"]) + pts_pen
	var share := float(bud["hybrid_share"])
	var hybrid := pen.duplicate()
	hybrid["mods"] = [
		{"stat": "stat_as", "from": "atk", "to": "matk", "value": share},
		{"stat": "stat_as", "from": "pen", "to": "mpen", "value": share},
		{"stat": "damage", "kind": "more", "value": float(bud["hybrid_detour_more"])},
	]
	return {
		"pen": {"stats": pen, "spell_share": 0.0},
		"crit": {"stats": crit, "spell_share": 0.0},
		"mixed": {"stats": mixed, "spell_share": 0.0},
		"magic": {"stats": magic, "spell_share": 1.0},
		"hybrid": {"stats": hybrid, "spell_share": 0.5},
	}


## Crit-path diagnostics at band index `band` (Boss 2026-12-01: the crit path is all-or-nothing):
##   crit_dmg_only  every crit line spent on crit_damage, no crit_rate (only the base 5%): crit damage is dead weight
##   crit_half_rate the crit build with half its crit_rate lines moved to crit_damage (chance well under 100%)
static func crit_variants(items: Dictionary, band: int) -> Dictionary:
	var bud: Dictionary = items["budget"]
	var m := int(bud["offense_mains"])
	var s := int(bud["offense_subs"])
	var phys_weapon := {"atk": {"main": 1}, "pen": {"implicit": 1}}
	var only := Tables.gear_stats(items, band, _merge(phys_weapon, {"crit_damage": {"main": m, "sub": s}}))
	var cm: Dictionary = bud["crit_mains"]
	var cs: Dictionary = bud["crit_subs"]
	var rm := int(cm["crit_rate"]) / 2
	var rs := int(cs["crit_rate"]) / 2
	var half := Tables.gear_stats(items, band, _merge(phys_weapon, {"crit_rate": {"main": int(cm["crit_rate"]) - rm, "sub": int(cs["crit_rate"]) - rs},
		"crit_damage": {"main": int(cm["crit_damage"]) + rm, "sub": int(cs["crit_damage"]) + rs}}))
	half["crit_rate"] = float(half["crit_rate"]) + float(bud["path_points"]["crit_rate"][band])
	return {"crit_dmg_only": {"stats": only, "spell_share": 0.0}, "crit_half_rate": {"stats": half, "spell_share": 0.0}}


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


## The full report: {bands: [{band, avg: {build: ratio}, stats: {build: {pen, mpen, crit_rate, crit_damage}}}],
## bosses: {id: {band, favours, ratios: {build: ratio}, winner}}, pairs: {id: {favours, ratios, winner}},
## defense: [{band, tank_a, light_a}]}. Ratios are relative to the pure PEN build.
static func report(items: Dictionary, monsters: Dictionary, rules: Dictionary) -> Dictionary:
	var band_ids: Array = []
	for b in items["bands"]:
		band_ids.append(str(b["id"]))
	var out := {"bands": [], "bosses": {}, "pairs": {}, "defense": []}
	var by_band := {}
	for i in band_ids.size():
		var bs := builds(items, i)
		by_band[band_ids[i]] = bs
		var avg: Dictionary = (monsters["bands"][band_ids[i]] as Dictionary).duplicate(true)
		avg.erase("attack")
		avg["status_resist"] = {"all": avg.get("status_resist", 0.0)}
		var stats := {}
		for n in BUILDS:
			var st: Dictionary = bs[n]["stats"]
			stats[n] = {"pen": st.get("pen", 0.0), "mpen": st.get("mpen", 0.0), "crit_rate": float(rules.get("base_crit_rate", 5.0)) + float(st.get("crit_rate", 0.0)),
				"crit_damage": float(rules.get("base_crit_damage", 150.0)) + float(st.get("crit_damage", 0.0))}
		var pen_avg := expected(bs["pen"], avg, rules)
		var variants := {}
		var cv := crit_variants(items, i)
		for n in cv:
			variants[n] = {"ratio": expected(cv[n], avg, rules) / pen_avg, "chance": _chance(cv[n]["stats"], avg, rules)}
		out["bands"].append({"band": band_ids[i], "avg": _ratios(bs, func(b): return expected(b, avg, rules)), "stats": stats,
			"crit_chance": {"crit": _chance(bs["crit"]["stats"], avg, rules), "mixed": _chance(bs["mixed"]["stats"], avg, rules), "pen": _chance(bs["pen"]["stats"], avg, rules)},
			"boss_guard": float(avg["crit_guard"]), "variants": variants,
			"a_pen": float(Damage.expected({"power": 1.0, "tags": ["attack"]}, bs["pen"]["stats"], avg, rules)["expected"]) / float(bs["pen"]["stats"]["atk"])})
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
			"crit_rate": float(rules.get("base_crit_rate", 5.0)) + float(bs["crit"]["stats"]["crit_rate"]),
			"crit_chance": _chance(bs["crit"]["stats"], prof, rules)}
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


## The final crit chance % of attacker stats `st` on `target` (clamped 0..crit_rate_max).
static func _chance(st: Dictionary, target: Dictionary, rules: Dictionary) -> float:
	return clampf(float(rules.get("base_crit_rate", 5.0)) + float(st.get("crit_rate", 0.0)) - float(target.get("crit_guard", 0.0)),
		0.0, float(rules.get("crit_rate_max", 100.0)))


static func _ratios(bs: Dictionary, f: Callable) -> Dictionary:
	var base := float(f.call(bs["pen"]))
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
