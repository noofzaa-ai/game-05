extends RefCounted
## Damage model v2 tables (Boss 2026-12-01; docs/design/skill_system/stats_items_monsters.md,
## docs/design/skill_system/item_slots_v1.md section v2):
##   data/build/item_stats.json       slot layout v2 (Boss 2026-12-08 FINAL): per-stat Lv1 values + per_level growth
##                                    (item level 1..50), slots (weapon / jewellery / armour), rarities, edges, the curve
##                                    budget. Beat lines (pen, crit_rate, crit_damage) only on
##                                    jewellery, ONE per piece, FIXED by item level and DERIVED from the boss curve
##                                    (value_at / need_at): no rarity, no random range
##   data/build/monster_defense.json  the boss CURVE v3 (Boss 2026-12-09, A x B x C): DEF by level, crit_guard =
##                                    crit_resist +15 per zone, damage_reduction (vs B) and element_resist (vs C, every
##                                    portion) rising with level; x family x rank x monster override
## ONE pierce stat (Boss 2026-12-08): `pen` works against DEF on a physical hit and MDEF on a magic hit.
## Strict loaders (same rule as build_data.gd: an unknown key / stat / id or a wrong value is a load error) and the
## helpers the balance check uses: profile() turns a monster id into a damage.gd target block, gear_stats() turns a
## build plan into an attacker stat block. LIVE: monster profiles (live_fight.gd) and the jewellery beat values
## (logic/beat_lines.gd) come from here.
## Pure rules: no nodes, no client, no GameState.

const Vocab := preload("res://logic/build/vocab.gd")

const ITEM_PATH := "res://data/build/item_stats.json"
const MONSTER_PATH := "res://data/build/monster_defense.json"
## Stats an item may roll: the damage-model attack/defence stats + typed element stats + a few non-damage ones.
const ITEM_STATS: Array[String] = ["atk", "matk", "pen", "crit_rate", "crit_damage", "damage_bonus", "flat_damage",
	"element_bonus", "status_chance", "max_hp", "def", "mdef", "crit_resist", "crit_guard",
	"damage_reduction", "flat_reduction", "element_resist", "status_resist", "attack_speed", "move_speed"]
const GROUPS: Array[String] = ["offense", "defense", "utility"]
const STAT_SETS: Array[String] = ["physical", "magic", "both"]
const SLOTS: Array[String] = ["weapon", "necklace", "earring", "bracelet", "back", "ring", "shirt", "pants", "armband", "shoes", "offhand"]
const SLOT_KINDS: Array[String] = ["weapon", "jewellery", "armour"]
const PROFILE_STATS: Array[String] = ["def", "mdef", "crit_resist", "crit_guard", "damage_reduction", "status_resist"]
const ADD_STATS: Array[String] = ["crit_resist", "crit_guard", "damage_reduction", "status_resist"]
## Stats the curve gives (scaled by mul_*), the rest come from the band block (moved by add_*). Curve v3 (Boss 2026-12-09):
## damage_reduction (pair B's defence) is a curve stat too; element_resist (pair C's, the same % on EVERY portion incl.
## neutral) comes from the curve x mul_element_resist, plus the family / monster per-element flavour (profile()).
const CURVE_STATS: Array[String] = ["def", "mdef", "crit_resist", "crit_guard", "damage_reduction"]
const CURVE_KEYS: Array[String] = ["def_lv1", "def_per_level", "pen_margin", "guard_points", "guard_per_level_after", "resist_mul",
	"plain_total", "reduction_points", "reduction_per_level_after", "element_resist_points", "element_resist_per_level_after",
	"keen_chance", "base_crit_rate", "base_crit_damage", "hero_base_pen", "levels"]
## The beat stats whose per-piece value comes from the curve (item_stats stats.<id>.curve = true).
const CURVE_BEATS: Array[String] = ["pen", "crit_rate", "crit_damage"]
## item_stats budget.tree (A/B/C v3, Boss 2026-12-09): damage_share of a card's tree points goes to damage; yield = what
## one point buys on the real tree (tests/test_build_tree.gd measures it): pen / crit_damage = the A share a plain build
## takes from the tree, damage_bonus (B, far nodes) / element_bonus (C, chosen element nodes) = what a spread buys instead.
const TREE_KEYS: Array[String] = ["damage_share", "yield", "points_by_level"]
const TREE_YIELDS: Array[String] = ["pen", "crit_damage", "damage_bonus", "element_bonus"]
const MODIFIER_KEYS: Array[String] = ["mul_def", "mul_mdef", "mul_crit_resist", "mul_crit_guard", "mul_damage_reduction",
	"mul_element_resist", "add_crit_resist", "add_crit_guard", "add_damage_reduction", "add_status_resist", "add_attack_crit_rate",
	"add_attack_crit_damage"]
## A monster's attacking stats against players (bands.<id>.attack); crit_rate / crit_damage take the add_attack_* modifiers.
const MONSTER_ATTACK: Array[String] = ["pen", "crit_rate", "crit_damage"]
const FAVOURS: Array[String] = ["pen", "crit", "magic", "hybrid", "none"]
const RANKS: Array[String] = ["normal", "elite", "boss"]
## The beat-defence axis (Boss 2026-12-03): no hybrid. pierce = PEN family, keen = crit family; one per item.
const EDGES: Array[String] = ["pierce", "keen"]
## Boss 2026-12-08: crit_rate (chance) and crit_damage (size) never share a piece.
const KEEN_PAIR: Array[String] = ["crit_rate", "crit_damage"]

## The shipped monster table, read lazily for value_at() of curve beat lines when the caller passes none.
static var _monsters_cache: Dictionary = {}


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
	_keys(d, ["version", "levels", "bands", "rarities", "roll_spread", "stats", "hybrid", "edges", "slots", "budget"], "item_stats", errors, true)
	var lv = d.get("levels")
	if not lv is Dictionary or not _num(lv.get("min")) or not _num(lv.get("max")) or float(lv["min"]) < 1 or float(lv["max"]) <= float(lv["min"]):
		errors.append("item_stats.levels must be {min >= 1, max > min}")
		lv = {"min": 1, "max": 50}
	var bands = d.get("bands")
	if not bands is Array or bands.is_empty():
		errors.append("item_stats.bands must be a non-empty list")
	else:
		var last := 0.0
		for b in bands:
			if not b is Dictionary or not b.get("id") is String or not _num(b.get("gear_level")) or float(b["gear_level"]) <= last \
					or float(b["gear_level"]) > float(lv["max"]):
				errors.append("item_stats.bands: each band needs an id and a rising gear_level within levels (%s)" % [b])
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
	var fam: Dictionary = d.get("edges", {}).get("families", {}) if d.get("edges") is Dictionary and d["edges"].get("families") is Dictionary else {}
	var beat := {}
	for e in fam:
		for st in fam[e]:
			beat[str(st)] = true
	for id in stats:
		if str(id).begins_with("_"):
			continue
		var label := "item_stats.stats.%s" % id
		if not ITEM_STATS.has(str(id)):
			errors.append("%s: unknown stat" % label)
			continue
		var s = stats[id]
		if not s is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(s, ["group", "set", "typed", "curve", "main", "sub", "implicit", "per_level"], label, errors)
		if not GROUPS.has(str(s.get("group", ""))):
			errors.append("%s.group must be one of %s" % [label, GROUPS])
		if not STAT_SETS.has(str(s.get("set", ""))):
			errors.append("%s.set must be one of %s" % [label, STAT_SETS])
		if bool(s.get("typed", false)) != Vocab.TYPED_STATS.has(str(id)):
			errors.append("%s.typed must be true exactly for %s" % [label, Vocab.TYPED_STATS])
		# Boss 2026-12-08 v2: the beat lines pen / crit_rate / crit_damage are DERIVED from the boss curve (no number here)
		if bool(s.get("curve", false)) != CURVE_BEATS.has(str(id)):
			errors.append("%s.curve must be true exactly for %s (their per-piece value comes from the boss curve)" % [label, CURVE_BEATS])
			continue
		if bool(s.get("curve", false)):
			for k in ["main", "sub", "implicit", "per_level"]:
				if s.has(k):
					errors.append("%s: a curve beat line has no %s (fixed by item level from the curve, no roll)" % [label, k])
			if str(s.get("set", "")) != "both":
				errors.append("%s.set must be both (one pierce stat for physical and magic hits)" % label)
			continue
		if not _num(s.get("main")) or float(s.get("main", 0)) <= 0:
			errors.append("%s.main must be a positive Lv1 value" % label)
		if not _num(s.get("per_level")) or float(s.get("per_level", -1)) < 0:
			errors.append("%s.per_level must be a number >= 0 (values never fall with level)" % label)
		if beat.has(str(id)):
			if s.has("sub") or s.has("implicit"):
				errors.append("%s: a beat-defence stat is only ever a jewellery main (no sub / implicit)" % label)
		else:
			if not _num(s.get("sub")) or float(s.get("sub", 0)) <= 0:
				errors.append("%s.sub must be a positive Lv1 value" % label)
			elif _num(s.get("main")) and float(s["sub"]) >= float(s["main"]):
				errors.append("%s: a substat must be smaller than the main stat" % label)
			if s.has("implicit") and (not _num(s["implicit"]) or float(s["implicit"]) <= 0 or float(s["implicit"]) >= float(s.get("main", 0))):
				errors.append("%s.implicit must be positive and below the main" % label)
	for need in ["atk", "matk", "pen", "crit_rate", "crit_damage", "def", "mdef", "max_hp"]:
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
			elif beat.has(str(pair[0])) or beat.has(str(pair[1])):
				errors.append("item_stats.hybrid.pairs: %s holds a beat-defence stat (one beat line per piece)" % [pair])
		for r in hyb.get("rarities", []):
			if not rar_ids.has(r):
				errors.append("item_stats.hybrid.rarities: unknown rarity %s" % r)
	else:
		errors.append("item_stats.hybrid must be an object")
	_check_edges(d, stats, errors)
	_check_slots(d, stats, beat, errors)
	_check_budget(d, stats, errors)


## The edges block: both families present, disjoint, offence stats only, never ATK/MATK (the attack axis is
## edge-free); weights > 0.
static func _check_edges(d: Dictionary, stats: Dictionary, errors: Array[String]) -> void:
	var ed = d.get("edges")
	if not ed is Dictionary:
		errors.append("item_stats.edges must be an object")
		return
	_keys(ed, ["families", "weights"], "item_stats.edges", errors, true)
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
	for need in [["pen", "pierce"], ["crit_rate", "keen"], ["crit_damage", "keen"]]:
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


## THE SLOT LAYOUT (Boss 2026-12-08 v2): every known slot present with a kind. Jewellery: a beat list per edge (each
## stat of that edge's family); EVERY jewellery slot offers pen, crit_rate and crit_damage (the piece rolls ONE of
## them); no main / no beat stat in subs or implicit. Weapon / armour: main choices, no beat list, no beat stat anywhere.
static func _check_slots(d: Dictionary, stats: Dictionary, beat: Dictionary, errors: Array[String]) -> void:
	var slots = d.get("slots")
	if not slots is Dictionary:
		errors.append("item_stats.slots must be an object")
		return
	var fam: Dictionary = d.get("edges", {}).get("families", {}) if d.get("edges") is Dictionary else {}
	var jewel_pieces := 0
	for sid in slots:
		if str(sid).begins_with("_"):
			continue
		var label := "item_stats.slots.%s" % sid
		if not SLOTS.has(str(sid)):
			errors.append("%s: unknown slot" % label)
			continue
		var s = slots[sid]
		if not s is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(s, ["kind", "count", "main", "beat", "implicit", "subs", "classes", "identity"], label, errors)
		var kind := str(s.get("kind", ""))
		if not SLOT_KINDS.has(kind):
			errors.append("%s.kind must be one of %s" % [label, SLOT_KINDS])
			continue
		if not _num(s.get("count")) or int(s.get("count", 0)) < 1:
			errors.append("%s.count must be >= 1" % label)
		if not s.get("identity") is String or str(s.get("identity", "")).is_empty():
			errors.append("%s.identity must say what the slot is for" % label)
		for st in (s.get("subs", []) as Array) + [s.get("implicit", "")] + (s.get("main", []) as Array):
			if str(st) == "damage_bonus":
				errors.append("%s: damage_bonus (pair B) is on no item (Boss 2026-12-09: B only from far tree nodes)" % label)
		for st in s.get("subs", []):
			if not stats.has(st):
				errors.append("%s.subs: %s is not in stats" % [label, st])
			elif beat.has(str(st)):
				errors.append("%s.subs: %s is a beat-defence stat (never a substat)" % [label, st])
		if (s.get("subs", []) as Array).is_empty():
			errors.append("%s.subs must not be empty" % label)
		if s.has("implicit"):
			var imp := str(s["implicit"])
			if not stats.has(imp) or not (stats[imp] as Dictionary).has("implicit"):
				errors.append("%s.implicit: %s has no implicit value in stats" % [label, imp])
			elif beat.has(imp):
				errors.append("%s.implicit: %s is a beat-defence stat" % [label, imp])
			if (s.get("subs", []) as Array).has(imp):
				errors.append("%s: the implicit %s is also in subs" % [label, imp])
		if kind == "jewellery":
			jewel_pieces += int(s.get("count", 1))
			if s.has("main"):
				errors.append("%s: jewellery has no main list (its main is its one beat line)" % label)
			var bl = s.get("beat")
			if not bl is Dictionary:
				errors.append("%s.beat must be an object {pierce: [...], keen: [...]}" % label)
				continue
			_keys(bl, EDGES, label + ".beat", errors, true)
			for e in EDGES:
				var list = bl.get(e, [])
				if not list is Array or list.is_empty():
					errors.append("%s.beat.%s: a jewellery slot must offer a line for every edge" % [label, e])
					continue
				for st in list:
					if not (fam.get(e, []) as Array).has(st):
						errors.append("%s.beat.%s: %s is not a %s stat" % [label, e, st, e])
			for st in CURVE_BEATS:
				if not (bl.get("pierce", []) as Array).has(st) and not (bl.get("keen", []) as Array).has(st):
					errors.append("%s.beat: every jewellery slot rolls pen, crit_rate or crit_damage (missing %s)" % [label, st])
		else:
			if s.has("beat"):
				errors.append("%s: %s carries no beat-defence line (jewellery only)" % [label, kind])
			var mains = s.get("main", [])
			if not mains is Array or mains.is_empty():
				errors.append("%s.main must be a non-empty list" % label)
				continue
			for st in mains:
				if not stats.has(st):
					errors.append("%s.main: %s is not in stats" % [label, st])
				elif beat.has(str(st)):
					errors.append("%s.main: %s is a beat-defence stat (jewellery only)" % [label, st])
				elif kind == "weapon" and not ["atk", "matk"].has(str(st)):
					errors.append("%s.main: a weapon's main is ATK or MATK" % label)
				elif kind == "armour" and str(stats[st].get("group", "")) == "offense":
					errors.append("%s.main: armour carries defence / HP / utility only (%s)" % [label, st])
			if kind == "armour":
				for st in s.get("subs", []):
					if stats.has(st) and str(stats[st].get("group", "")) == "offense":
						errors.append("%s.subs: armour carries defence / HP / utility only (%s)" % [label, st])
	for sid in SLOTS:
		if not slots.has(sid):
			errors.append("item_stats.slots is missing %s" % sid)
	var bud = d.get("budget", {})
	if bud is Dictionary and _num(bud.get("beat_pieces")) and jewel_pieces != int(bud["beat_pieces"]):
		errors.append("item_stats.budget.beat_pieces (%s) must equal the jewellery pieces worn (%d)" % [bud["beat_pieces"], jewel_pieces])


## The curve budget (v2): gear_share in (0, 1], beat_pieces = the jewellery pieces, keen_split fills them (at least one
## of each) and the slots can wear it. The per-piece values themselves are derived (value_at), never authored.
static func _check_budget(d: Dictionary, stats: Dictionary, errors: Array[String]) -> void:
	var b = d.get("budget")
	if not b is Dictionary:
		errors.append("item_stats.budget must be an object")
		return
	_keys(b, ["beat_pieces", "tree", "keen_split", "hybrid_share", "hybrid_detour_more", "tank_lines", "light_lines"], "item_stats.budget", errors, true)
	var tr = b.get("tree")
	if not tr is Dictionary:
		errors.append("item_stats.budget.tree must be an object (A/B/C v3)")
		return
	_keys(tr, TREE_KEYS, "item_stats.budget.tree", errors, true)
	if not _num(tr.get("damage_share")) or float(tr.get("damage_share", 0)) <= 0 or float(tr.get("damage_share", 2)) > 1:
		errors.append("item_stats.budget.tree.damage_share must be in (0, 1]")
	var y = tr.get("yield", {})
	if not y is Dictionary:
		errors.append("item_stats.budget.tree.yield must be an object")
	else:
		_keys(y, TREE_YIELDS, "item_stats.budget.tree.yield", errors, true)
		for st in TREE_YIELDS:
			if not _num(y.get(st)) or float(y.get(st, 0)) <= 0:
				errors.append("item_stats.budget.tree.yield.%s must be > 0 (what one tree point buys)" % st)
	var pl = tr.get("points_by_level", {})
	if not pl is Dictionary or not _num(pl.get("per_level")) or not pl.get("bonus_levels") is Array or not _num(pl.get("cap")):
		errors.append("item_stats.budget.tree.points_by_level must be {per_level, bonus_levels, cap} (= sim_rules.json level, tested)")
	if not _num(b.get("beat_pieces")) or int(b.get("beat_pieces", 0)) < 2:
		errors.append("item_stats.budget.beat_pieces must be >= 2")
		return
	var split = b.get("keen_split", {})
	if not split is Dictionary:
		errors.append("item_stats.budget.keen_split must be an object")
		return
	_keys(split, KEEN_PAIR, "item_stats.budget.keen_split", errors, true)
	if not errors.is_empty():
		return
	var n := int(b["beat_pieces"])
	if int(split["crit_rate"]) + int(split["crit_damage"]) != n or int(split["crit_rate"]) < 1 or int(split["crit_damage"]) < 1:
		errors.append("item_stats.budget.keen_split must use every beat piece, at least one of each (fair comparison)")
		return
	# keen_split must be wearable: rate-capable pieces >= rate pieces, damage-capable >= damage pieces
	var slots: Dictionary = d.get("slots", {}) if d.get("slots") is Dictionary else {}
	var can := {"crit_rate": 0, "crit_damage": 0}
	for sid in slots:
		var s = slots[sid]
		if str(sid).begins_with("_") or not s is Dictionary or str(s.get("kind", "")) != "jewellery":
			continue
		for st in KEEN_PAIR:
			if (s.get("beat", {}).get("keen", []) as Array).has(st):
				can[st] += int(s.get("count", 1))
	for st in KEEN_PAIR:
		if int(can[st]) < int(split[st]):
			errors.append("item_stats.budget.keen_split.%s = %d but only %d jewellery pieces can carry it" % [st, split[st], can[st]])
	for key in ["tank_lines", "light_lines"]:
		var lines = b.get(key, {})
		if not lines is Dictionary:
			errors.append("item_stats.budget.%s must be an object" % key)
			continue
		for st in lines:
			if not stats.has(st) or str(stats[st].get("group", "")) != "defense":
				errors.append("item_stats.budget.%s: %s is not a defence stat" % [key, st])


## The edge a stat belongs to ("pierce" / "keen"), "" when edge-free (attack, defence, utility ...).
static func edge_of_stat(items: Dictionary, stat: String) -> String:
	var fam: Dictionary = items.get("edges", {}).get("families", {})
	for e in EDGES:
		if (fam.get(e, []) as Array).has(stat):
			return e
	return ""


static func other_edge(edge: String) -> String:
	return "keen" if edge == "pierce" else "pierce"


static func slot_kind(items: Dictionary, slot: String) -> String:
	return str(items["slots"][slot].get("kind", ""))


## Main stats slot `slot` may roll: jewellery -> its beat list for `edge`; weapon / armour -> its main list (no edge).
static func allowed_mains(items: Dictionary, slot: String, edge: String) -> Array:
	var s: Dictionary = items["slots"][slot]
	if str(s.get("kind", "")) == "jewellery":
		return (s.get("beat", {}).get(edge, []) as Array).duplicate()
	return (s.get("main", []) as Array).duplicate()


## Substat pool of a `slot` item with main `main`: the slot's subs minus the main (always edge-free).
static func allowed_subs(items: Dictionary, slot: String, _edge: String, main: String) -> Array:
	var out: Array = []
	for st in items["slots"][slot].get("subs", []):
		if str(st) != main:
			out.append(st)
	return out


## THE ITEM RULE (Boss 2026-12-03 / 2026-12-08; no damage_bonus on any item, 2026-12-09). An item {slot, edge?, main, implicit?, subs: [stat | [stat, stat]]}:
## jewellery has an edge and EXACTLY ONE beat line, its main, from the slot's beat list for that edge; weapon and armour
## have no edge and no beat line; no substat or implicit is ever a beat stat; crit_rate and crit_damage never share a
## piece. Returns error strings ([] = a legal item).
static func check_item(items: Dictionary, item: Dictionary) -> Array:
	var slot := str(item.get("slot", ""))
	if not items["slots"].has(slot) or slot.begins_with("_"):
		return ["unknown slot %s" % slot]
	var s: Dictionary = items["slots"][slot]
	var kind := str(s.get("kind", ""))
	var edge := str(item.get("edge", ""))
	var errs: Array = []
	if kind == "jewellery":
		if not EDGES.has(edge):
			return ["jewellery edge must be one of %s (got '%s')" % [EDGES, edge]]
	elif edge != "":
		errs.append("%s has no edge (only jewellery rolls pierce / keen)" % slot)
	var main := str(item.get("main", ""))
	if not allowed_mains(items, slot, edge).has(main):
		errs.append("%s (%s) cannot roll main %s" % [slot, edge if edge != "" else kind, main])
	var lines: Array = [main]
	if item.has("implicit"):
		var imp := str(item["implicit"])
		if str(s.get("implicit", "")) != imp:
			errs.append("%s has no implicit %s" % [slot, imp])
		lines.append(imp)
	for sub in item.get("subs", []):
		var parts: Array = sub if sub is Array else [sub]
		for st in parts:
			lines.append(st)
			if not (s.get("subs", []) as Array).has(st):
				errs.append("%s cannot roll substat %s" % [slot, st])
	var beats: Array = []
	for st in lines:
		var e := edge_of_stat(items, str(st))
		if e == "":
			continue
		beats.append(st)
		if e != edge:
			errs.append("%s item carries %s (a %s line): PEN-type and crit-type lines never share an item" % [edge if edge != "" else kind, st, e])
	if beats.size() > 1:
		errs.append("%s carries %d beat-defence lines %s (one per piece)" % [slot, beats.size(), beats])
	if beats.has("crit_rate") and beats.has("crit_damage"):
		errs.append("%s carries crit_rate AND crit_damage (never on the same piece)" % slot)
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


## The item level of band index `band` (item_stats.bands gear_level).
static func band_level(items: Dictionary, band: int) -> int:
	return int(items["bands"][band]["gear_level"])


## THE GEAR GENERATOR: one item of `slot` / `rarity` at ITEM LEVEL `level`, rolled with `rng`. Jewellery rolls an edge
## first (edges.weights) unless `edge` is given, then its one beat line (fixed value, no roll); weapon / armour have no
## edge. The implicit and substats are edge-free and roll mid x (1 +- roll_spread) x rarity roll_mul.
## Returns {slot, rarity, level, edge, main, implicit?, subs, values: {stat: value}}.
static func roll_item(items: Dictionary, slot: String, rarity: String, level: int, rng: RandomNumberGenerator, edge: String = "") -> Dictionary:
	var s: Dictionary = items["slots"][slot]
	var jewel := str(s.get("kind", "")) == "jewellery"
	if not jewel:
		edge = ""
	elif edge == "":
		var w: Dictionary = items["edges"]["weights"]
		var total := 0.0
		for e in EDGES:
			total += float(w[e])
		var r := rng.randf() * total
		edge = EDGES[EDGES.size() - 1]
		for e in EDGES:
			r -= float(w[e])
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
	var out := {"slot": slot, "rarity": rarity, "level": level, "edge": edge, "main": main, "subs": [], "values": {}}
	var roll := func(): return mul * (1.0 + spread * (rng.randf() * 2.0 - 1.0))
	out["values"][main] = value_at(items, main, "main", level) * (1.0 if jewel else float(roll.call()))
	if s.has("implicit"):
		var imp := str(s["implicit"])
		out["implicit"] = imp
		out["values"][imp] = float(out["values"].get(imp, 0.0)) + value_at(items, imp, "implicit", level) * float(roll.call())
	var pool := allowed_subs(items, slot, edge, main)
	for i in int(rar.get("substats", 0)):
		if pool.is_empty():
			break
		var st := str(pool[rng.randi_range(0, pool.size() - 1)])
		pool.erase(st)
		out["subs"].append(st)
		out["values"][st] = float(out["values"].get(st, 0.0)) + value_at(items, st, "sub", level) * float(roll.call())
	return out


static func check_monsters(d: Dictionary, errors: Array[String], types: Array = Vocab.DAMAGE_TYPES) -> void:
	_keys(d, ["version", "curve", "bands", "ranks", "families", "monsters", "pairs"], "monster_defense", errors, true)
	var cv = d.get("curve")
	if not cv is Dictionary:
		errors.append("monster_defense.curve must be an object")
		cv = {}
	else:
		_keys(cv, CURVE_KEYS, "monster_defense.curve", errors, true)
		for k in CURVE_KEYS:
			if not k in ["levels", "guard_points", "reduction_points", "element_resist_points"] and not _num(cv.get(k)):
				errors.append("monster_defense.curve.%s must be a number" % k)
		for k in ["def_lv1", "def_per_level", "pen_margin", "resist_mul", "plain_total", "keen_chance"]:
			if _num(cv.get(k)) and float(cv[k]) <= 0:
				errors.append("monster_defense.curve.%s must be > 0" % k)
		if _num(cv.get("keen_chance")) and float(cv["keen_chance"]) > 100:
			errors.append("monster_defense.curve.keen_chance must be <= 100 (a crit chance in %)")
		if _num(cv.get("hero_base_pen")) and (float(cv["hero_base_pen"]) < 0 or float(cv["hero_base_pen"]) >= float(cv.get("def_lv1", 0)) + float(cv.get("pen_margin", 0))):
			errors.append("monster_defense.curve.hero_base_pen must be >= 0 and below the Lv1 PEN need")
		var gp = cv.get("guard_points")
		var gp_ok: bool = gp is Array and not (gp as Array).is_empty()
		var gp_last := 0.0
		var gv_last := -1.0
		if gp_ok:
			for pt in gp:
				if not pt is Array or pt.size() != 2 or not _num(pt[0]) or not _num(pt[1]) or float(pt[0]) <= gp_last or float(pt[1]) < gv_last:
					gp_ok = false
					break
				gp_last = float(pt[0])
				gv_last = float(pt[1])
		if not gp_ok:
			errors.append("monster_defense.curve.guard_points must be [[level, crit_guard], ...] with rising levels and never-falling values")
		for key in ["reduction_points", "element_resist_points"]:
			if not _points_ok(cv.get(key)) or float(cv[key][cv[key].size() - 1][1]) >= 100.0:
				errors.append("monster_defense.curve.%s must be [[level, %%], ...] with rising levels, never-falling values below 100" % key)
		for key in ["reduction_per_level_after", "element_resist_per_level_after"]:
			if _num(cv.get(key)) and float(cv[key]) < 0.0:
				errors.append("monster_defense.curve.%s must be >= 0" % key)
		var lv = cv.get("levels")
		if not lv is Dictionary or not _num(lv.get("min")) or not _num(lv.get("max")) or float(lv["max"]) <= float(lv.get("min", 0)):
			errors.append("monster_defense.curve.levels must be {min, max > min}")
	var bands: Dictionary = d.get("bands", {}) if d.get("bands") is Dictionary else {}
	var real_bands := 0
	var last := 0.0
	for b in bands:
		if str(b).begins_with("_"):
			continue
		real_bands += 1
		var label := "monster_defense.bands.%s" % b
		var v = bands[b]
		if not v is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(v, ["level", "status_resist", "attack"], label, errors, true)
		if not _num(v.get("level")) or float(v.get("level", 0)) <= last:
			errors.append("%s.level must rise band to band" % label)
		else:
			last = float(v["level"])
		for st in ["status_resist"]:
			if not _num(v.get(st)) or float(v.get(st, -1)) < 0:
				errors.append("%s.%s must be a number >= 0" % [label, st])
		var atk = v.get("attack")
		if atk is Dictionary:
			_keys(atk, MONSTER_ATTACK, label + ".attack", errors, true)
			for st in atk:
				if not str(st).begins_with("_") and (not _num(atk[st]) or float(atk[st]) < 0):
					errors.append("%s.attack.%s must be a number >= 0" % [label, st])
	if real_bands == 0:
		errors.append("monster_defense.bands must be a non-empty object")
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


## THE BOSS CURVE v2 (Boss 2026-12-08): the average boss's def / mdef / crit_guard / crit_resist at monster level L.
## g = the PEN gear factor (DEF + pen_margin) / (DEF(1) + pen_margin) (kept for reports).
static func gear_factor(d: Dictionary, level: float) -> float:
	var c: Dictionary = d["curve"]
	var def1 := float(c["def_lv1"])
	return (def1 + float(c["def_per_level"]) * (level - 1.0) + float(c["pen_margin"])) / (def1 + float(c["pen_margin"]))


## crit_guard of the average boss at level L: guard_points linear between points (the first value below the first
## point), + guard_per_level_after per level past the last point (Boss 2026-12-08: +15 per zone).
static func guard_at(d: Dictionary, level: float) -> float:
	var c: Dictionary = d["curve"]
	return curve_points_at(c["guard_points"], float(c["guard_per_level_after"]), level)


## A [[level, value], ...] list read at `level`: linear between points, the first value below the first point, +
## `after` per level past the last point.
static func curve_points_at(pts: Array, after: float, level: float) -> float:
	if level <= float(pts[0][0]):
		return float(pts[0][1])
	for i in range(1, pts.size()):
		var a: Array = pts[i - 1]
		var b: Array = pts[i]
		if level <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (level - float(a[0])) / (float(b[0]) - float(a[0])))
	var last: Array = pts[pts.size() - 1]
	return float(last[1]) + after * (level - float(last[0]))


static func _points_ok(pts) -> bool:
	if not pts is Array or (pts as Array).is_empty():
		return false
	var last_l := 0.0
	var last_v := -1.0
	for pt in pts:
		if not pt is Array or pt.size() != 2 or not _num(pt[0]) or not _num(pt[1]) or float(pt[0]) <= last_l or float(pt[1]) < last_v or float(pt[1]) < 0.0:
			return false
		last_l = float(pt[0])
		last_v = float(pt[1])
	return true


## The average boss at level L (curve v3, Boss 2026-12-09): DEF = MDEF, crit_guard / crit_resist, damage_reduction (vs
## pair B), element_resist (vs pair C: one % for every portion, neutral included) and g (the PEN gear factor).
static func curve_at(d: Dictionary, level: float) -> Dictionary:
	var c: Dictionary = d["curve"]
	var def := float(c["def_lv1"]) + float(c["def_per_level"]) * (level - 1.0)
	var guard := guard_at(d, level)
	return {"def": def, "mdef": def, "crit_guard": guard, "crit_resist": guard * float(c["resist_mul"]),
		"damage_reduction": curve_points_at(c["reduction_points"], float(c["reduction_per_level_after"]), level),
		"element_resist": curve_points_at(c["element_resist_points"], float(c["element_resist_per_level_after"]), level),
		"g": gear_factor(d, level)}


## THE A TARGET at level L (curve v3): the pair-A value whose product with the average boss's B (1 - DR) and C (1 - ER)
## is plain_total (a geared hero with no B / C investment lands on it; Boss 2026-12-09: ~x2.7 of the x3.1 target).
static func target_a_at(d: Dictionary, level: float) -> float:
	var cv := curve_at(d, level)
	return float(d["curve"]["plain_total"]) / ((1.0 - float(cv["damage_reduction"]) / 100.0) * (1.0 - float(cv["element_resist"]) / 100.0))


## PEN - DEF a hit needs for pair A = `a` (the inverse of damage.gd pen_multiplier with the shipped knee 1.5 / slope 2).
static func pen_margin_for(a: float) -> float:
	return (a - 1.0) * 100.0 if a < 2.5 else (a + 0.5) / 2.0 * 100.0


## What a FULL plain build needs at level L on the average boss (jewellery + the tree's A share), the hero base PEN
## excluded:
##   pen          = DEF + margin(target_a) - hero_base_pen      (pierce: A = target_a_at(L))
##   crit_rate    = keen_chance - base_crit_rate + crit_guard  (the 4 + 4 keen set lands at keen_chance %)
##   crit_damage  = target_a x 100 + crit_resist - base_crit_damage (a crit hits x target_a)
static func need_at(d: Dictionary, level: float) -> Dictionary:
	var c: Dictionary = d["curve"]
	var cv := curve_at(d, level)
	var ta := target_a_at(d, level)
	return {"pen": float(cv["def"]) + pen_margin_for(ta) - float(c["hero_base_pen"]),
		"crit_rate": float(c["keen_chance"]) - float(c["base_crit_rate"]) + float(cv["crit_guard"]),
		"crit_damage": ta * 100.0 + float(cv["crit_resist"]) - float(c["base_crit_damage"])}


## The per-piece value of curve beat line `stat` (pen / crit_rate / crit_damage) at item level L: (need - the tree's A
## share) / pieces (pen over beat_pieces, crit over keen_split); crit_rate has no tree share (Boss: the 4 + 4 keen set
## reaches keen_chance % from JEWELLERY alone). FIXED: no rarity, no roll (Boss 2026-12-08).
static func beat_value(items: Dictionary, monsters: Dictionary, stat: String, level: float) -> float:
	var b: Dictionary = items["budget"]
	var pieces := float(b["beat_pieces"]) if stat == "pen" else float(b["keen_split"][stat])
	return (float(need_at(monsters, level)[stat]) - tree_share_at(items, stat, level, monsters)) / pieces


## The average boss of band `band_id` (a damage.gd target block, no tags): the curve at the band's level + its DR / status.
static func band_average(d: Dictionary, band_id: String, types: Array = Vocab.DAMAGE_TYPES) -> Dictionary:
	var b: Dictionary = d["bands"][band_id]
	var out := curve_at(d, float(b["level"]))
	out.erase("g")
	var er := float(out["element_resist"])
	out["element_resist"] = {}
	for t in types:
		out["element_resist"][t] = er
	out["status_resist"] = float(b["status_resist"])
	return out


## damage.gd target block for monster `id`: the curve at its band's level (or `level` when > 0) x family x rank x
## monster (mul_* multiply, add_* add, never < 0). tags: [boss | elite].
static func profile(d: Dictionary, id: String, types: Array = Vocab.DAMAGE_TYPES, level: float = 0.0) -> Dictionary:
	var mon: Dictionary = d["monsters"][id]
	var fam: Dictionary = d["families"][mon["family"]]
	var rank: Dictionary = d["ranks"][mon["rank"]]
	var band: Dictionary = band_average(d, str(fam["band"]), types)
	var c := curve_at(d, level if level > 0.0 else float(d["bands"][fam["band"]]["level"]))
	for st in CURVE_STATS:
		band[st] = c[st]
	var out := {}
	for st in PROFILE_STATS:
		var mk: String = "mul_" + st
		var ak: String = "add_" + st
		var v := float(band[st]) * float(fam.get(mk, 1.0)) * float(rank.get(mk, 1.0)) * float(mon.get(mk, 1.0))
		out[st] = maxf(0.0, v + float(fam.get(ak, 0.0)) + float(rank.get(ak, 0.0)) + float(mon.get(ak, 0.0)))
	# element resist (curve v3): the curve's % on EVERY portion (neutral too) x family x rank x monster mul_element_resist,
	# then the family / monster per-element flavour adds (a weakness < 0 stays a weakness)
	var er := float(c["element_resist"]) * float(fam.get("mul_element_resist", 1.0)) * float(rank.get("mul_element_resist", 1.0)) * float(mon.get("mul_element_resist", 1.0))
	var res := {}
	for t in types:
		res[t] = er + float(fam.get("element_resist", {}).get(t, 0.0)) + float(mon.get("element_resist", {}).get(t, 0.0))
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


## The value of `stat` (kind: main / sub / implicit) at ITEM LEVEL `level`: Lv1 value x (1 + per_level x (L - 1)).
## Edge-free lines = the epic mid roll; curve beat lines (pen / crit_rate / crit_damage) = beat_value() from the boss
## curve of `monsters` (the shipped monster_defense.json when not given).
static func value_at(items: Dictionary, stat: String, kind: String, level: float, monsters: Dictionary = {}) -> float:
	var s: Dictionary = items["stats"][stat]
	if bool(s.get("curve", false)):
		return beat_value(items, monsters if not monsters.is_empty() else shipped_monsters(), stat, level)
	return float(s[kind]) * (1.0 + float(s.get("per_level", 0.0)) * (level - 1.0))


## The shipped data/build/monster_defense.json (cached; {} when it does not load).
static func shipped_monsters() -> Dictionary:
	if _monsters_cache.is_empty():
		var lm := load_monsters()
		_monsters_cache = lm["monsters"] if (lm["errors"] as Array).is_empty() else {}
	return _monsters_cache


## value_at() at band index `band`'s gear level (the sims and the zone tables).
static func value(items: Dictionary, stat: String, kind: String, band: int) -> float:
	return value_at(items, stat, kind, float(band_level(items, band)))


## The skill-tree A share of a curve beat `stat` at level `level` (A/B/C v3): a plain build spends all its damage points
## (damage_points_at) on A: pen (pierce) or crit_damage (keen) x the tree yield per point; crit_rate 0 (jewellery only).
static func tree_share_at(items: Dictionary, stat: String, level: float, _monsters: Dictionary = {}) -> float:
	var y: Dictionary = items["budget"]["tree"]["yield"]
	if not ["pen", "crit_damage"].has(stat):
		return 0.0
	return float(damage_points_at(items, level)) * float(y[stat])


## Tree points a card of level L has (budget.tree.points_by_level = data/build/sim_rules.json level.points_by_level:
## per_level per level after 1, +1 at each bonus level, capped; logic/build/card_build.gd points_at, tested equal).
static func tree_points_at(items: Dictionary, level: float) -> int:
	var pl: Dictionary = items["budget"]["tree"]["points_by_level"]
	var lv := clampi(int(level), 1, 50)
	var pts := (lv - 1) * int(pl["per_level"])
	for b in pl["bonus_levels"]:
		if lv >= int(b):
			pts += 1
	return mini(pts, int(pl["cap"]))


## The tree points a card of level L spends on damage (A, B or C): round(points x damage_share).
static func damage_points_at(items: Dictionary, level: float) -> int:
	return int(round(float(tree_points_at(items, level)) * float(items["budget"]["tree"]["damage_share"])))


## The hero base PEN every player fighter has (monster_defense.json curve.hero_base_pen; data/build/live_bridge.json
## hero.pen_base must match it, tested).
static func hero_base_pen(monsters: Dictionary = {}) -> float:
	var m := monsters if not monsters.is_empty() else shipped_monsters()
	return float(m["curve"]["hero_base_pen"])


## An attacker stat block from gear lines at band index `band`. lines: {stat: {main: n, sub: n, implicit: n}}.
static func gear_stats(items: Dictionary, band: int, lines: Dictionary) -> Dictionary:
	return gear_stats_at(items, float(band_level(items, band)), lines)


static func gear_stats_at(items: Dictionary, level: float, lines: Dictionary, monsters: Dictionary = {}) -> Dictionary:
	var out := {"atk": 0.0, "matk": 0.0, "pen": 0.0, "crit_rate": 0.0, "crit_damage": 0.0}
	for stat in lines:
		var total := 0.0
		for kind in lines[stat]:
			total += float(lines[stat][kind]) * value_at(items, str(stat), str(kind), level, monsters)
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
		# mul_def / mul_mdef > 0 (toughness always exists); mul_crit_* >= 0 (0 = no crit cover at all, e.g. the Orc Warlock)
		var floor_ok := float(m[key]) >= 0.0 if key.begins_with("mul_crit") else float(m[key]) > 0.0
		if not _num(m[key]) or (key.begins_with("mul_") and not floor_ok):
			errors.append("%s.%s must be a number (mul_def/mdef > 0, mul_crit_* >= 0)" % [label, key])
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
