extends RefCounted
## Damage model v2 DRAFT tables (Boss 2026-12-01; docs/design/skill_system/stats_items_monsters.md):
##   data/build/item_stats.json       gear bands, rarities, per-stat main/sub/implicit values, slot rolls, hybrid lines,
##                                    EDGES (Boss 2026-12-03: every item is pierce XOR keen; check_item / roll_item)
##   data/build/monster_defense.json  defensive profiles: band average x family x rank x monster override
## Strict loaders (same rule as build_data.gd: an unknown key / stat / id or a wrong value is a load error) and the
## helpers the balance check uses: profile() turns a monster id into a damage.gd target block, gear_stats() turns a
## build plan into an attacker stat block. Not wired into live fights (Phase 0/1 only).
## Pure rules: no nodes, no client, no GameState.

const Vocab := preload("res://logic/build/vocab.gd")

const ITEM_PATH := "res://data/build/item_stats.json"
const MONSTER_PATH := "res://data/build/monster_defense.json"
## Stats an item may roll: the damage-model attack/defence stats + typed element stats + a few non-damage ones.
const ITEM_STATS: Array[String] = ["atk", "matk", "pen", "mpen", "crit_rate", "crit_damage", "damage_bonus", "flat_damage",
	"element_bonus", "element_pen", "status_chance", "max_hp", "def", "mdef", "crit_resist", "crit_guard",
	"damage_reduction", "flat_reduction", "element_resist", "status_resist", "attack_speed", "move_speed"]
const GROUPS: Array[String] = ["offense", "defense", "utility"]
const STAT_SETS: Array[String] = ["physical", "magic", "both"]
const SLOTS: Array[String] = ["weapon", "necklace", "earring", "bracelet", "back", "ring", "shirt", "pants", "armband", "shoes", "offhand"]
const PROFILE_STATS: Array[String] = ["def", "mdef", "crit_resist", "crit_guard", "damage_reduction", "status_resist"]
const ADD_STATS: Array[String] = ["crit_resist", "crit_guard", "damage_reduction", "status_resist"]
const MODIFIER_KEYS: Array[String] = ["mul_def", "mul_mdef", "add_crit_resist", "add_crit_guard", "add_damage_reduction", "add_status_resist",
	"add_attack_crit_rate", "add_attack_crit_damage"]
## A monster's attacking stats against players (bands.<id>.attack); crit_rate / crit_damage take the add_attack_* modifiers.
const MONSTER_ATTACK: Array[String] = ["pen", "mpen", "crit_rate", "crit_damage"]
const FAVOURS: Array[String] = ["pen", "crit", "magic", "hybrid", "none"]
const RANKS: Array[String] = ["normal", "elite", "boss"]
## The beat-defence axis (Boss 2026-12-03): no hybrid. pierce = PEN family, keen = crit family; one per item.
const EDGES: Array[String] = ["pierce", "keen"]


## Returns {items, errors}.
static func load_items(path: String = ITEM_PATH, types: Array = Vocab.DAMAGE_TYPES) -> Dictionary:
	var errors: Array[String] = []
	var raw = _read(path, errors)
	if raw is Dictionary:
		check_items(raw, errors, types)
	return {"items": raw if raw is Dictionary else {}, "errors": errors}


## Returns {monsters, errors}.
static func load_monsters(path: String = MONSTER_PATH, types: Array = Vocab.DAMAGE_TYPES) -> Dictionary:
	var errors: Array[String] = []
	var raw = _read(path, errors)
	if raw is Dictionary:
		check_monsters(raw, errors, types)
	return {"monsters": raw if raw is Dictionary else {}, "errors": errors}


static func check_items(d: Dictionary, errors: Array[String], types: Array = Vocab.DAMAGE_TYPES) -> void:
	_keys(d, ["version", "bands", "rarities", "roll_spread", "stats", "hybrid", "edges", "slots", "budget"], "item_stats", errors, true)
	var bands = d.get("bands")
	var n := 0
	if not bands is Array or bands.is_empty():
		errors.append("item_stats.bands must be a non-empty list")
	else:
		n = bands.size()
		var last := 0.0
		for b in bands:
			if not b is Dictionary or not b.get("id") is String or not _num(b.get("gear_level")) or float(b["gear_level"]) <= last:
				errors.append("item_stats.bands: each band needs an id and a rising gear_level (%s)" % [b])
				continue
			_keys(b, ["id", "zone", "gear_level"], "item_stats.bands." + str(b["id"]), errors)
			last = float(b["gear_level"])
	var rar = d.get("rarities")
	var rar_ids: Array = []
	if not rar is Array or rar.is_empty():
		errors.append("item_stats.rarities must be a non-empty list")
	else:
		for r in rar:
			if not r is Dictionary or not r.get("id") is String or not _num(r.get("substats")) or not _num(r.get("roll_mul")) or float(r["roll_mul"]) <= 0:
				errors.append("item_stats.rarities: bad entry %s" % [r])
				continue
			_keys(r, ["id", "substats", "roll_mul"], "item_stats.rarities." + str(r["id"]), errors)
			rar_ids.append(r["id"])
	if not _num(d.get("roll_spread")) or float(d.get("roll_spread", -1)) < 0 or float(d.get("roll_spread", 1)) >= 1:
		errors.append("item_stats.roll_spread must be in [0, 1)")
	var stats = d.get("stats")
	if not stats is Dictionary:
		errors.append("item_stats.stats must be an object")
		stats = {}
	for id in stats:
		var label := "item_stats.stats.%s" % id
		if not ITEM_STATS.has(str(id)):
			errors.append("%s: unknown stat" % label)
			continue
		var s = stats[id]
		if not s is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(s, ["group", "set", "typed", "main", "sub", "implicit"], label, errors)
		if not GROUPS.has(str(s.get("group", ""))):
			errors.append("%s.group must be one of %s" % [label, GROUPS])
		if not STAT_SETS.has(str(s.get("set", ""))):
			errors.append("%s.set must be one of %s" % [label, STAT_SETS])
		if bool(s.get("typed", false)) != Vocab.TYPED_STATS.has(str(id)):
			errors.append("%s.typed must be true exactly for %s" % [label, Vocab.TYPED_STATS])
		for key in ["main", "sub", "implicit"]:
			if key == "implicit" and not s.has(key):
				continue
			var list = s.get(key)
			if not list is Array or list.size() != n:
				errors.append("%s.%s must list one value per band (%d)" % [label, key, n])
				continue
			var prev := -INF
			for v in list:
				if not _num(v) or float(v) <= 0 or float(v) < prev:
					errors.append("%s.%s must be positive and never fall band to band %s" % [label, key, list])
					break
				prev = float(v)
		if s.get("main") is Array and s.get("sub") is Array and s["main"].size() == n and s["sub"].size() == n:
			for i in n:
				if _num(s["main"][i]) and _num(s["sub"][i]) and float(s["sub"][i]) >= float(s["main"][i]):
					errors.append("%s: a substat must be smaller than the main stat (band %d)" % [label, i])
	for need in ["atk", "matk", "pen", "mpen", "crit_rate", "crit_damage", "def", "mdef"]:
		if not stats.has(need):
			errors.append("item_stats.stats is missing %s" % need)
	var hyb = d.get("hybrid")
	if hyb is Dictionary:
		_keys(hyb, ["factor", "pairs", "rarities"], "item_stats.hybrid", errors, true)
		if not _num(hyb.get("factor")) or float(hyb.get("factor", 0)) <= 0.5 or float(hyb.get("factor", 1)) >= 1:
			errors.append("item_stats.hybrid.factor must be in (0.5, 1): two half stats must beat one, never match two full")
		for pair in hyb.get("pairs", []):
			if not pair is Array or pair.size() != 2 or not stats.has(pair[0]) or not stats.has(pair[1]):
				errors.append("item_stats.hybrid.pairs: bad pair %s" % [pair])
		for r in hyb.get("rarities", []):
			if not rar_ids.has(r):
				errors.append("item_stats.hybrid.rarities: unknown rarity %s" % r)
	else:
		errors.append("item_stats.hybrid must be an object")
	_check_edges(d, stats, errors)
	var slots = d.get("slots")
	if slots is Dictionary:
		for sid in slots:
			if str(sid).begins_with("_"):
				continue
			if not SLOTS.has(str(sid)):
				errors.append("item_stats.slots: unknown slot %s" % sid)
				continue
			_keys(slots[sid], ["main", "implicit"], "item_stats.slots." + str(sid), errors)
			for key in ["main", "implicit"]:
				for st in slots[sid].get(key, []):
					if not stats.has(st):
						errors.append("item_stats.slots.%s.%s: %s is not in stats" % [sid, key, st])
			if slots[sid].get("main", []).is_empty():
				errors.append("item_stats.slots.%s.main must not be empty" % sid)
		for sid in SLOTS:
			if not slots.has(sid):
				errors.append("item_stats.slots is missing %s" % sid)
		# every slot can drop with either edge: at least one main that is not the other edge's family
		if errors.is_empty():
			for sid in slots:
				if str(sid).begins_with("_") or not slots[sid] is Dictionary:
					continue
				for e in EDGES:
					if allowed_mains(d, str(sid), e).is_empty():
						errors.append("item_stats.slots.%s: no main stat a %s item may roll" % [sid, e])
	else:
		errors.append("item_stats.slots must be an object")
	var budget = d.get("budget")
	if budget is Dictionary:
		_keys(budget, ["offense_mains", "offense_subs", "crit_mains", "crit_subs", "path_points", "hybrid_share", "hybrid_detour_more", "tank_lines", "light_lines"], "item_stats.budget", errors, true)
		for key in ["crit_mains", "crit_subs"]:
			for st in budget.get(key, {}):
				if not ["crit_rate", "crit_damage"].has(st):
					errors.append("item_stats.budget.%s: %s is not a crit stat" % [key, st])
		var pp = budget.get("path_points", {})
		if pp is Dictionary:
			_keys(pp, ["pen", "crit_rate"], "item_stats.budget.path_points", errors, true)
			for st in ["pen", "crit_rate"]:
				if not pp.get(st) is Array or pp[st].size() != n:
					errors.append("item_stats.budget.path_points.%s must list one value per band (%d)" % [st, n])
		else:
			errors.append("item_stats.budget.path_points must be an object")
		for key in ["tank_lines", "light_lines"]:
			var lines = budget.get(key, {})
			if not lines is Dictionary:
				errors.append("item_stats.budget.%s must be an object" % key)
				continue
			for st in lines:
				if not stats.has(st) or str(stats[st].get("group", "")) != "defense":
					errors.append("item_stats.budget.%s: %s is not a defence stat" % [key, st])
		var cm := 0
		for st in budget.get("crit_mains", {}):
			cm += int(budget["crit_mains"][st])
		if cm != int(budget.get("offense_mains", -1)):
			errors.append("item_stats.budget: crit_mains must use exactly offense_mains slots (fair comparison)")
		var cs := 0
		for st in budget.get("crit_subs", {}):
			cs += int(budget["crit_subs"][st])
		if cs != int(budget.get("offense_subs", -1)):
			errors.append("item_stats.budget: crit_subs must use exactly offense_subs lines (fair comparison)")
	else:
		errors.append("item_stats.budget must be an object")


## The edges block: both families present, disjoint, offence stats only, never ATK/MATK (the attack axis is
## edge-free); weights > 0; weapon_implicit per edge and set names a stat of that edge's family with implicit values;
## hybrid pairs never cross edges.
static func _check_edges(d: Dictionary, stats: Dictionary, errors: Array[String]) -> void:
	var ed = d.get("edges")
	if not ed is Dictionary:
		errors.append("item_stats.edges must be an object")
		return
	_keys(ed, ["families", "weights", "weapon_implicit"], "item_stats.edges", errors, true)
	var fam = ed.get("families", {})
	if not fam is Dictionary:
		errors.append("item_stats.edges.families must be an object")
		return
	_keys(fam, EDGES, "item_stats.edges.families", errors, true)
	var seen := {}
	for e in EDGES:
		var list = fam.get(e, [])
		if not list is Array or list.is_empty():
			errors.append("item_stats.edges.families.%s must be a non-empty list" % e)
			continue
		for st in list:
			if ["atk", "matk"].has(str(st)):
				errors.append("item_stats.edges.families.%s: %s is an attack stat (the attack axis is edge-free)" % [e, st])
			elif not stats.has(st):
				errors.append("item_stats.edges.families.%s: %s is not in stats" % [e, st])
			elif str(stats[st].get("group", "")) != "offense":
				errors.append("item_stats.edges.families.%s: %s is not an offence stat" % [e, st])
			if seen.has(st):
				errors.append("item_stats.edges.families: %s is in both edges (an item must be pierce XOR keen)" % st)
			seen[st] = e
	for need in [["pen", "pierce"], ["mpen", "pierce"], ["crit_rate", "keen"], ["crit_damage", "keen"]]:
		if str(seen.get(need[0], "")) != need[1]:
			errors.append("item_stats.edges.families: %s must be %s" % need)
	var w = ed.get("weights", {})
	if not w is Dictionary:
		errors.append("item_stats.edges.weights must be an object")
	else:
		_keys(w, EDGES, "item_stats.edges.weights", errors, true)
		for e in EDGES:
			if not _num(w.get(e)) or float(w.get(e, 0)) <= 0:
				errors.append("item_stats.edges.weights.%s must be > 0" % e)
	var wi = ed.get("weapon_implicit", {})
	if not wi is Dictionary:
		errors.append("item_stats.edges.weapon_implicit must be an object")
	else:
		_keys(wi, EDGES, "item_stats.edges.weapon_implicit", errors, true)
		for e in EDGES:
			var per = wi.get(e, {})
			if not per is Dictionary:
				errors.append("item_stats.edges.weapon_implicit.%s must be an object" % e)
				continue
			_keys(per, ["physical", "magic"], "item_stats.edges.weapon_implicit." + e, errors, true)
			for set in ["physical", "magic"]:
				var st := str(per.get(set, ""))
				if not (fam.get(e, []) as Array).has(st):
					errors.append("item_stats.edges.weapon_implicit.%s.%s: %s is not a %s stat" % [e, set, st, e])
				elif not stats.has(st) or not (stats[st] as Dictionary).has("implicit"):
					errors.append("item_stats.edges.weapon_implicit.%s.%s: %s has no implicit values" % [e, set, st])
	var hyb = d.get("hybrid", {})
	if hyb is Dictionary:
		for pair in hyb.get("pairs", []):
			if pair is Array and pair.size() == 2 and str(seen.get(pair[0], "")) != str(seen.get(pair[1], "")):
				errors.append("item_stats.hybrid.pairs: %s crosses edges (PEN-type and crit-type never share an item)" % [pair])


## The edge a stat belongs to ("pierce" / "keen"), "" when edge-free (attack, defence, utility ...).
static func edge_of_stat(items: Dictionary, stat: String) -> String:
	var fam: Dictionary = items.get("edges", {}).get("families", {})
	for e in EDGES:
		if (fam.get(e, []) as Array).has(stat):
			return e
	return ""


static func other_edge(edge: String) -> String:
	return "keen" if edge == "pierce" else "pierce"


## Main stats slot `slot` may roll on an item of edge `edge` (the other edge's family removed).
static func allowed_mains(items: Dictionary, slot: String, edge: String) -> Array:
	var out: Array = []
	for st in items["slots"][slot].get("main", []):
		if edge_of_stat(items, str(st)) != other_edge(edge):
			out.append(st)
	return out


## Substat pool of a `slot` item of edge `edge` with main `main`: every stat except the main and the other edge's family.
static func allowed_subs(items: Dictionary, slot: String, edge: String, main: String) -> Array:
	var out: Array = []
	var ids: Array = items["stats"].keys()
	ids.sort()
	for st in ids:
		if str(st) == main or edge_of_stat(items, str(st)) == other_edge(edge):
			continue
		out.append(st)
	return out


## THE ITEM RULE (Boss 2026-12-03): an item {slot, edge, main, implicit?, subs: [stat | [stat, stat] (hybrid line)]}
## is pierce XOR keen: every defence-beating line follows its edge. Returns error strings ([] = a legal item).
static func check_item(items: Dictionary, item: Dictionary) -> Array:
	var edge := str(item.get("edge", ""))
	if not EDGES.has(edge):
		return ["item edge must be one of %s (got '%s')" % [EDGES, edge]]
	var slot := str(item.get("slot", ""))
	if not items["slots"].has(slot) or slot.begins_with("_"):
		return ["unknown slot %s" % slot]
	var errs: Array = []
	var lines: Array = []
	var main := str(item.get("main", ""))
	if not (items["slots"][slot].get("main", []) as Array).has(main):
		errs.append("%s cannot roll main %s" % [slot, main])
	lines.append(main)
	if item.has("implicit"):
		var imp := str(item["implicit"])
		if not (items["slots"][slot].get("implicit", []) as Array).has(imp):
			errs.append("%s has no implicit %s" % [slot, imp])
		lines.append(imp)
	for s in item.get("subs", []):
		if s is Array:
			lines.append_array(s)
		else:
			lines.append(s)
	for st in lines:
		var e := edge_of_stat(items, str(st))
		if e != "" and e != edge:
			errs.append("%s item carries %s (a %s line): PEN-type and crit-type lines never share an item" % [edge, st, e])
	return errs


## The edge of gear lines {stat: ...}: "pierce" / "keen" / "" (no edge line) / "both" (illegal: one edge per item, and
## a sim gear profile is one edge per hero).
static func edge_of_lines(items: Dictionary, lines: Dictionary) -> String:
	var found := ""
	for st in lines:
		var e := edge_of_stat(items, str(st))
		if e == "":
			continue
		if found != "" and found != e:
			return "both"
		found = e
	return found


## THE GEAR GENERATOR: one item of `slot` / `rarity` at band index `band`, rolled with `rng`. The edge is rolled first
## (edges.weights) unless `edge` is given; main, weapon implicit (edges.weapon_implicit by the main's set) and substats
## come only from what that edge allows. Values = mid x (1 +- roll_spread) x rarity roll_mul.
## Returns {slot, rarity, edge, main, implicit?, subs, values: {stat: value}}.
static func roll_item(items: Dictionary, slot: String, rarity: String, band: int, rng: RandomNumberGenerator, edge: String = "") -> Dictionary:
	var ed: Dictionary = items["edges"]
	if edge == "":
		var total := 0.0
		for e in EDGES:
			total += float(ed["weights"][e])
		var r := rng.randf() * total
		edge = EDGES[EDGES.size() - 1]
		for e in EDGES:
			r -= float(ed["weights"][e])
			if r < 0.0:
				edge = e
				break
	var rar := {}
	for x in items["rarities"]:
		if str(x["id"]) == rarity:
			rar = x
	var mul := float(rar.get("roll_mul", 1.0))
	var spread := float(items["roll_spread"])
	var mains := allowed_mains(items, slot, edge)
	var main := str(mains[rng.randi_range(0, mains.size() - 1)])
	var out := {"slot": slot, "rarity": rarity, "edge": edge, "main": main, "subs": [], "values": {}}
	out["values"][main] = value(items, main, "main", band) * mul * (1.0 + spread * (rng.randf() * 2.0 - 1.0))
	if not (items["slots"][slot].get("implicit", []) as Array).is_empty():
		var set := "magic" if str(items["stats"][main].get("set", "")) == "magic" else "physical"
		var imp := str(ed["weapon_implicit"][edge][set])
		out["implicit"] = imp
		out["values"][imp] = float(out["values"].get(imp, 0.0)) + value(items, imp, "implicit", band) * mul * (1.0 + spread * (rng.randf() * 2.0 - 1.0))
	var pool := allowed_subs(items, slot, edge, main)
	for i in int(rar.get("substats", 0)):
		if pool.is_empty():
			break
		var st := str(pool[rng.randi_range(0, pool.size() - 1)])
		pool.erase(st)
		out["subs"].append(st)
		out["values"][st] = float(out["values"].get(st, 0.0)) + value(items, st, "sub", band) * mul * (1.0 + spread * (rng.randf() * 2.0 - 1.0))
	return out


static func check_monsters(d: Dictionary, errors: Array[String], types: Array = Vocab.DAMAGE_TYPES) -> void:
	_keys(d, ["version", "bands", "ranks", "families", "monsters", "pairs"], "monster_defense", errors, true)
	var bands: Dictionary = d.get("bands", {}) if d.get("bands") is Dictionary else {}
	if bands.is_empty():
		errors.append("monster_defense.bands must be a non-empty object")
	var last := -1.0
	for b in bands:
		var label := "monster_defense.bands.%s" % b
		var v = bands[b]
		if not v is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(v, PROFILE_STATS + ["attack"], label, errors, true)
		for st in PROFILE_STATS:
			if not _num(v.get(st)) or float(v.get(st, -1)) < 0:
				errors.append("%s.%s must be a number >= 0" % [label, st])
		if _num(v.get("def")):
			if float(v["def"]) <= last:
				errors.append("%s.def must rise band to band" % label)
			last = float(v["def"])
		var atk = v.get("attack")
		if atk is Dictionary:
			_keys(atk, ["pen", "mpen", "crit_rate", "crit_damage"], label + ".attack", errors, true)
			for st in atk:
				if not str(st).begins_with("_") and (not _num(atk[st]) or float(atk[st]) < 0):
					errors.append("%s.attack.%s must be a number >= 0" % [label, st])
	var ranks: Dictionary = d.get("ranks", {}) if d.get("ranks") is Dictionary else {}
	for r in RANKS:
		if not ranks.has(r):
			errors.append("monster_defense.ranks is missing %s" % r)
	for r in ranks:
		if not RANKS.has(str(r)):
			errors.append("monster_defense.ranks: unknown rank %s" % r)
			continue
		_check_modifier(ranks[r], "monster_defense.ranks." + str(r), errors, types, [])
	var families: Dictionary = d.get("families", {}) if d.get("families") is Dictionary else {}
	for f in families:
		var label := "monster_defense.families.%s" % f
		var fam = families[f]
		if not fam is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		if not bands.has(str(fam.get("band", ""))):
			errors.append("%s.band: unknown band %s" % [label, fam.get("band", "")])
		_check_modifier(fam, label, errors, types, ["band", "zone", "note", "element_resist"])
	var monsters: Dictionary = d.get("monsters", {}) if d.get("monsters") is Dictionary else {}
	if monsters.is_empty():
		errors.append("monster_defense.monsters must be a non-empty object")
	for m in monsters:
		var label := "monster_defense.monsters.%s" % m
		var mon = monsters[m]
		if not mon is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		if not families.has(str(mon.get("family", ""))):
			errors.append("%s.family: unknown family %s" % [label, mon.get("family", "")])
		if not ranks.has(str(mon.get("rank", ""))):
			errors.append("%s.rank: unknown rank %s" % [label, mon.get("rank", "")])
		if mon.has("favours") and not FAVOURS.has(str(mon["favours"])):
			errors.append("%s.favours must be one of %s" % [label, FAVOURS])
		if str(mon.get("rank", "")) == "boss" and not mon.has("favours"):
			errors.append("%s: a boss must say which build it favours (%s)" % [label, FAVOURS])
		_check_modifier(mon, label, errors, types, ["family", "rank", "favours", "note", "element_resist"])
	var pairs = d.get("pairs", {})
	if pairs is Dictionary:
		for p in pairs:
			if str(p).begins_with("_"):
				continue
			var pr = pairs[p]
			if not pr is Dictionary or not pr.get("monsters") is Array or pr["monsters"].size() < 2:
				errors.append("monster_defense.pairs.%s needs 2+ monsters" % p)
				continue
			_keys(pr, ["monsters", "favours"], "monster_defense.pairs." + str(p), errors, true)
			for m in pr["monsters"]:
				if not monsters.has(m):
					errors.append("monster_defense.pairs.%s: unknown monster %s" % [p, m])
			if not FAVOURS.has(str(pr.get("favours", ""))):
				errors.append("monster_defense.pairs.%s.favours must be one of %s" % [p, FAVOURS])
	# every profile must resolve to sane numbers
	if errors.is_empty():
		for m in monsters:
			var prof := profile(d, str(m), types)
			for st in ["def", "mdef", "crit_resist", "crit_guard", "damage_reduction"]:
				if float(prof[st]) < 0:
					errors.append("monster_defense.monsters.%s resolves to %s < 0" % [m, st])


## damage.gd target block for monster `id`: band x family x rank x monster. tags: [family, rank] (+ boss/elite tags).
static func profile(d: Dictionary, id: String, types: Array = Vocab.DAMAGE_TYPES) -> Dictionary:
	var mon: Dictionary = d["monsters"][id]
	var fam: Dictionary = d["families"][mon["family"]]
	var rank: Dictionary = d["ranks"][mon["rank"]]
	var band: Dictionary = d["bands"][fam["band"]]
	var out := {}
	for st in ["def", "mdef"]:
		var key: String = "mul_" + st
		out[st] = float(band[st]) * float(fam.get(key, 1.0)) * float(rank.get(key, 1.0)) * float(mon.get(key, 1.0))
	for st in ADD_STATS:
		var key: String = "add_" + st
		out[st] = maxf(0.0, float(band[st]) + float(fam.get(key, 0.0)) + float(rank.get(key, 0.0)) + float(mon.get(key, 0.0)))
	var res := {}
	for t in types:
		var v := float(fam.get("element_resist", {}).get(t, 0.0)) + float(mon.get("element_resist", {}).get(t, 0.0))
		if v != 0.0:
			res[t] = v
	out["element_resist"] = res
	out["status_resist"] = {"all": out["status_resist"]}
	var tags: Array = []
	if mon["rank"] == "boss" or mon["rank"] == "elite":
		tags.append(str(mon["rank"]))
	out["tags"] = tags
	out["band"] = str(fam["band"])
	return out


## The attacker block of monster `id` against players: band attack + family/rank/monster add_attack_* (never < 0).
## crit_damage is on top of the rules base (like gear). Same formula as players (damage.gd resolve()).
static func monster_attack(d: Dictionary, id: String) -> Dictionary:
	var mon: Dictionary = d["monsters"][id]
	var fam: Dictionary = d["families"][mon["family"]]
	var rank: Dictionary = d["ranks"][mon["rank"]]
	var atk: Dictionary = d["bands"][fam["band"]]["attack"]
	var out := {}
	for st in MONSTER_ATTACK:
		var key: String = "add_attack_" + st
		out[st] = maxf(0.0, float(atk[st]) + float(fam.get(key, 0.0)) + float(rank.get(key, 0.0)) + float(mon.get(key, 0.0)))
	return out


## The epic mid-roll value of `stat` at band index `band` (kind: main / sub / implicit).
static func value(items: Dictionary, stat: String, kind: String, band: int) -> float:
	return float(items["stats"][stat][kind][band])


## An attacker stat block from gear lines. lines: {stat: {main: n, sub: n, implicit: n}} (counts of epic mid rolls).
static func gear_stats(items: Dictionary, band: int, lines: Dictionary) -> Dictionary:
	var out := {"atk": 0.0, "matk": 0.0, "pen": 0.0, "mpen": 0.0, "crit_rate": 0.0, "crit_damage": 0.0}
	for stat in lines:
		var total := 0.0
		for kind in lines[stat]:
			total += float(lines[stat][kind]) * value(items, str(stat), str(kind), band)
		out[stat] = float(out.get(stat, 0.0)) + total
	return out


static func _check_modifier(m, label: String, errors: Array[String], types: Array, extra: Array) -> void:
	if not m is Dictionary:
		errors.append("%s must be an object" % label)
		return
	_keys(m, MODIFIER_KEYS + extra, label, errors)
	for key in MODIFIER_KEYS:
		if not m.has(key):
			continue
		if not _num(m[key]) or (key.begins_with("mul_") and float(m[key]) <= 0):
			errors.append("%s.%s must be a number (mul_ > 0)" % [label, key])
	var er = m.get("element_resist", {})
	if not er is Dictionary:
		errors.append("%s.element_resist must be an object" % label)
		return
	for t in er:
		if not types.has(str(t)) or str(t) == Vocab.NEUTRAL:
			errors.append("%s.element_resist: %s is not an element" % [label, t])
		elif not _num(er[t]) or absf(float(er[t])) > 100:
			errors.append("%s.element_resist.%s must be in -100..100" % [label, t])


static func _read(path: String, errors: Array[String]):
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		errors.append("%s is missing or not valid JSON" % path)
	return parsed


static func _keys(d: Dictionary, allowed: Array, label: String, errors: Array[String], required: bool = false) -> void:
	for key in d:
		if str(key).begins_with("_"):
			continue
		if not allowed.has(str(key)):
			errors.append("%s: unknown key '%s'" % [label, key])
	if required:
		for key in allowed:
			if not d.has(key):
				errors.append("%s: missing key '%s'" % [label, key])


static func _num(v) -> bool:
	return v is float or v is int
