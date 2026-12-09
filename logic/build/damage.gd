extends RefCounted
## The one typed damage pipeline of the build system, DAMAGE MODEL v2 (Boss 2026-12-01, PEN/CRIT model;
## docs/adr/0002-build-system.md, docs/design/skill_system/stats_items_monsters.md). Every hit (basic, skill, zone
## pulse, echo; player OR monster, the same formula both ways) goes through resolve(). Two separate axes:
##   SET      physical (ATK / PEN vs DEF) or magic (MATK / PEN vs MDEF; ONE pen stat, Boss 2026-12-08). ONE set per hit, never "the better one"
##            (Boss 2026-12-01): hit.set when given (a skill PART sets it: weapon part = physical, spell part = magic;
##            logic/build/skill_build.gd strike_hits), else `spell` tag -> magic (a spell stays magic even when a
##            node makes it also count as `attack` for modifiers), else `attack` -> physical, else rules.default_set.
##            A spellblade skill is several hits (parts), each resolved here on its own with its own crit roll.
##   ELEMENT  neutral / fire / frost / storm / blight (rules.types, data-driven). Drives pair C, ailments and tags only.
## Steps, in this fixed order:
##   1 base       per element: SET_ATK x power x split[type]
##   2 convert    forward along rules.types only (neutral -> fire -> frost -> storm -> blight), <= 100% out of a type;
##                then "any -> to" (Element runes) once; see convert_types()
##   3 gain_as    "gain X% of <from> as extra <to>" from post-conversion amounts; never re-converted, never chained
##   4 scale      per portion: (1 + sum increased) x product(more) of "damage" mods matching the portion's tags
##   5 crit roll  chance = base_crit_rate + crit_rate - target crit_guard, clamp 0..crit_rate_max (0 if cannot_crit);
##                ONE randf() always drawn
##   6 pairs      every pair = attacker stat minus target stat FIRST, then a multiplier floored at pair_floor (0.2 =
##                at most 80% reduction); pairs multiply (order irrelevant):
##                A penetrate  non-crit: d = (PEN - DEF) / 100; d < pen_knee -> d + 1, else d x pen_slope + pen_offset
##                             (continuous at the knee); crit: (crit_damage - crit_resist) / 100 and IGNORES DEF/MDEF.
##                             Both paths share one cap a_cap (<= 0 = no cap). A applies to the WHOLE hit (every
##                             element portion): toughness is DEF/MDEF only, elements never touch it.
##                B bonus      1 + (damage_bonus - damage_reduction) / 100
##                C element    per portion: 1 + (element_bonus[el] - element_resist[el]) / 100 (Boss 2026-12-09: ONE element
##                             stat, "element damage"; no element pen; a negative resist = a weakness). ATTUNEMENT (PO
##                             default 2026-12-09, so every build meets C): a NEUTRAL portion counts as the attacker's
##                             strongest element (most element damage, ties in rules.types order) for pair C only (type,
##                             tags and ailments stay neutral); with no element damage at all it meets the target's
##                             neutral resist (the boss curve resists every portion, stat_tables.gd profile).
##                             An element in the target's `immune` list -> that portion deals 0.
##   7 flat       + max(0, flat_damage - flat_reduction) x B x C (amount-weighted C of the hit), NOT x A
##   8 total      sum, rounded, at least min_damage when anything got through
## No final bonus% / final reduction% (removed by the Boss). Ailments: chance + status_chance - target status_resist
## (all + that ailment); an ailment in the target's `immune` list = 0; one randf() per ailment entry, always drawn.
## Pure rules: no nodes, no client, no GameState.

const Vocab := preload("res://logic/build/vocab.gd")
const Mods := preload("res://logic/build/modifiers.gd")


## hit: {power, split: {element: share}, tags: [...], set?: physical|magic, mods: [...] (skill-local), cannot_crit?,
##   ailments?: [{type, chance, value}]}
## attacker: stat block {atk, matk, pen, crit_rate, crit_damage, damage_bonus, flat_damage, status_chance,
##   element_bonus: {el: %} (element damage), mods: [...]} (missing = 0; crit_rate/crit_damage add on top of the
##   rules base). Build/gear/tree mods in `mods` add to these.
## target: {def, mdef, crit_resist, crit_guard, damage_reduction, flat_reduction, element_resist: {el: %},
##   status_resist: {all | <ailment>: %}, immune: [elements / ailments], tags: [...], mods: [...]}
## rules: data/build/rules.json "damage" block.
## Returns {total, raw_total, by_type, crit, crit_chance, set, pairs: {a, b, c: {el: x}}, ailments: [{type, magnitude}], tags}.
static func resolve(hit: Dictionary, attacker: Dictionary, target: Dictionary, rules: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	return _compute(hit, attacker, target, rules, rng.randf() * 100.0, rng)


## Expected (average) damage of one hit with no RNG: crit chance x the crit total + the rest x the non-crit total,
## unrounded. For balance tools and tests (tools/balance/build_balance.gd); ailments are not rolled.
## Returns {expected, crit_chance, crit_total, normal_total, set}.
static func expected(hit: Dictionary, attacker: Dictionary, target: Dictionary, rules: Dictionary) -> Dictionary:
	var c := _compute(hit, attacker, target, rules, 0.0, null)
	var n := _compute(hit, attacker, target, rules, 100.0, null)
	var p := float(n["crit_chance"]) / 100.0
	var crit_total := float(c["raw_total"]) if c["crit"] else float(n["raw_total"])
	return {"expected": p * crit_total + (1.0 - p) * float(n["raw_total"]), "crit_chance": n["crit_chance"],
		"crit_total": crit_total, "normal_total": n["raw_total"], "set": n["set"]}


## roll: the crit roll in 0..100 (crit when roll < chance; 0 = crit whenever chance > 0, 100 = never). rng: for the
## ailment rolls (null = no ailments, the expected() path).
static func _compute(hit: Dictionary, attacker: Dictionary, target: Dictionary, rules: Dictionary, roll: float, rng: RandomNumberGenerator) -> Dictionary:
	var types := types_of(rules)
	var mods: Array = []
	mods.append_array(attacker.get("mods", []))
	mods.append_array(hit.get("mods", []))
	var hit_tags: Array = _non_type_tags(hit.get("tags", []), types)
	var target_tags: Array = target.get("tags", [])
	# conversion on a unit hit first: the element tags it ends with select the stat mods (a fire mod needs fire)
	var unit := convert_types(base_by_type(hit, 1.0, types), mods, hit_tags, target_tags, types)
	unit = gain_as(unit, mods, hit_tags, target_tags)
	var all_tags := hit_tags.duplicate()
	for p in unit:
		for t in p["history"]:
			if not all_tags.has(t):
				all_tags.append(t)
	var atk := attack_stats(attacker, mods, all_tags, target_tags, rules, types)
	var def := defense_stats(target, all_tags, types)
	var set := choose_set(hit, hit_tags, rules)
	var set_def: Dictionary = Vocab.SETS[set]

	# 1-4 base (set ATK), convert, gain, scale
	var portions: Array = []
	for p in unit:
		var q: Dictionary = p.duplicate(true)
		q["amount"] = float(p["amount"]) * float(atk[set_def["atk"]]) * Mods.multiplier(mods, "damage", portion_tags(hit_tags, p), target_tags)
		portions.append(q)

	# 5 crit (one roll, always drawn)
	var chance := clampf(float(rules.get("base_crit_rate", 5.0)) + float(atk["crit_rate"]) - float(def["crit_guard"]),
		0.0, float(rules.get("crit_rate_max", 100.0)))
	if bool(hit.get("cannot_crit", false)):
		chance = 0.0
	var crit := roll < chance

	# 6 pairs
	var a := crit_multiplier(float(atk["crit_damage"]), float(def["crit_resist"]), rules) if crit \
		else pen_multiplier(float(atk[set_def["pen"]]), float(def[set_def["def"]]), rules)
	var b := bonus_multiplier(float(atk["damage_bonus"]), float(def["damage_reduction"]), rules)
	var immune: Array = target.get("immune", [])
	var c := {}
	var by_type := {}
	for t in types:
		by_type[t] = 0.0
		c[t] = 0.0 if immune.has(t) else element_multiplier(t, atk, def, rules)
	var tuned := attuned_element(atk, types)
	if tuned != "" and not immune.has(Vocab.NEUTRAL):
		c[Vocab.NEUTRAL] = float(c[tuned])
	var raw_total := 0.0
	var c_weighted := 0.0
	var c_amount := 0.0
	for p in portions:
		var type: String = p["type"]
		var amount := float(p["amount"]) * a * b * float(c[type])
		by_type[type] = float(by_type[type]) + amount
		raw_total += amount
		c_weighted += float(p["amount"]) * float(c[type])
		c_amount += float(p["amount"])
	# 7 flat: x B x C, never x A (an all-immune hit gets none: its C is 0)
	var flat := maxf(0.0, float(atk["flat_damage"]) - float(def["flat_reduction"]))
	if flat > 0.0 and c_amount > 0.0:
		raw_total += flat * b * (c_weighted / c_amount)
	# 8 total
	var total := roundf(raw_total)
	if raw_total > 0.0:
		total = maxf(float(rules.get("min_damage", 1.0)), total)

	# ailments: chance + status_chance - status_resist; immune = 0; magnitude = value x final hit; one roll each
	var ailments: Array = []
	for ail in hit.get("ailments", []) if rng != null else []:
		var a_roll := rng.randf() * 100.0
		if raw_total > 0.0 and a_roll < ailment_chance(ail, atk, target):
			ailments.append({"type": str(ail["type"]), "magnitude": float(ail.get("value", 0.0)) * total})
	return {"total": total, "raw_total": raw_total, "by_type": by_type, "crit": crit, "crit_chance": chance, "set": set,
		"pairs": {"a": a, "b": b, "c": c}, "ailments": ailments, "tags": all_tags}


## The element list in processing order (rules.types; the vocab default when absent).
static func types_of(rules: Dictionary) -> Array:
	var t = rules.get("types")
	return t if t is Array and not (t as Array).is_empty() else Vocab.DAMAGE_TYPES


## Effective attacker stats for one hit: authored value + matching mods (atk/matk: (base + add) x mult; the rest add),
## crit_damage on top of rules.base_crit_damage, then `stat_as` shares computed from those values (a share never
## feeds another share, so "ATK as MATK" + "MATK as ATK" cannot loop).
static func attack_stats(attacker: Dictionary, mods: Array, tags: Array, target_tags: Array, rules: Dictionary, types: Array) -> Dictionary:
	var s := {}
	for stat in ["atk", "matk"]:
		s[stat] = Mods.apply(float(attacker.get(stat, 0.0)), mods, stat, tags, target_tags)
	for stat in ["pen", "crit_rate", "crit_damage", "damage_bonus", "flat_damage", "status_chance"]:
		s[stat] = float(attacker.get(stat, 0.0)) + Mods.added(mods, stat, tags, target_tags)
	s["crit_damage"] = float(s["crit_damage"]) + float(rules.get("base_crit_damage", 150.0))
	var shares := {}
	for mod in mods:
		if str(mod.get("stat", "")) == "stat_as" and Mods.matches(mod, tags, target_tags):
			var to := str(mod.get("to", ""))
			shares[to] = float(shares.get(to, 0.0)) + float(s.get(str(mod.get("from", "")), 0.0)) * float(mod.get("value", 0.0))
	for stat in Vocab.SHARE_STATS:
		if shares.has(stat):
			s[stat] = float(s[stat]) + float(shares[stat])
	var per := {}
	var authored: Dictionary = attacker.get("element_bonus", {})
	for t in types:
		per[t] = float(authored.get(t, 0.0)) + Mods.added(mods, "element_bonus", tags, target_tags, t)
	s["element_bonus"] = per
	return s


## Effective target stats: authored value + the target's own mods (def/mdef: (base + add) x mult; the rest add).
static func defense_stats(target: Dictionary, tags: Array, types: Array) -> Dictionary:
	var tm: Array = target.get("mods", [])
	var s := {}
	for stat in ["def", "mdef"]:
		s[stat] = Mods.apply(float(target.get(stat, 0.0)), tm, stat, tags)
	for stat in ["crit_resist", "crit_guard", "damage_reduction", "flat_reduction"]:
		s[stat] = float(target.get(stat, 0.0)) + Mods.added(tm, stat, tags)
	var per := {}
	var authored: Dictionary = target.get("element_resist", {})
	for t in types:
		per[t] = float(authored.get(t, 0.0)) + Mods.added(tm, "element_resist", tags, [], t)
	s["element_resist"] = per
	return s


## physical / magic for a hit (see the file header): hit.set, else spell -> magic, else attack -> physical, else
## rules.default_set. Never compares the two sets against the target (Boss 2026-12-01: no "higher" rule).
static func choose_set(hit: Dictionary, hit_tags: Array, rules: Dictionary) -> String:
	var explicit := str(hit.get("set", ""))
	if Vocab.SETS.has(explicit):
		return explicit
	if hit_tags.has(Vocab.SETS["magic"]["tag"]):
		return "magic"
	if hit_tags.has(Vocab.SETS["physical"]["tag"]):
		return "physical"
	return str(rules.get("default_set", "physical"))


## Pair A, non-crit path: PEN vs DEF (or PEN vs MDEF on a magic hit), floored, capped.
static func pen_multiplier(pen: float, def: float, rules: Dictionary) -> float:
	var d := (pen - def) / 100.0
	var a := d + 1.0 if d < float(rules.get("pen_knee", 1.5)) else d * float(rules.get("pen_slope", 2.0)) + float(rules.get("pen_offset", -0.5))
	return _cap_a(maxf(float(rules.get("pair_floor", 0.2)), a), rules)


## Pair A, crit path: crit damage vs crit resist (ignores DEF/MDEF). Same floor and cap as the PEN path.
static func crit_multiplier(crit_damage: float, crit_resist: float, rules: Dictionary) -> float:
	return _cap_a(maxf(float(rules.get("pair_floor", 0.2)), (crit_damage - crit_resist) / 100.0), rules)


## Pair B: damage bonus vs damage reduction.
static func bonus_multiplier(bonus: float, reduction: float, rules: Dictionary) -> float:
	return maxf(float(rules.get("pair_floor", 0.2)), 1.0 + (bonus - reduction) / 100.0)


## Pair C for one portion: element damage vs element resist (Boss 2026-12-09: one element stat, no element pen; a
## negative resist = a weakness). neutral: no element damage, but the target's neutral resist (if any) still applies
## (an attuned attacker uses its element instead, see attuned_element).
static func element_multiplier(type: String, atk: Dictionary, def: Dictionary, rules: Dictionary) -> float:
	var res := float(def["element_resist"].get(type, 0.0))
	var bonus := 0.0 if type == Vocab.NEUTRAL else float(atk["element_bonus"].get(type, 0.0))
	return maxf(float(rules.get("pair_floor", 0.2)), 1.0 + (bonus - res) / 100.0)


## The attacker's strongest element (most element damage > 0; ties in `types` order), "" when it has none. A neutral
## portion uses this element for pair C (attunement, see the header).
static func attuned_element(atk: Dictionary, types: Array) -> String:
	var best := ""
	var most := 0.0
	for t in types:
		if t == Vocab.NEUTRAL:
			continue
		var v := float(atk["element_bonus"].get(t, 0.0))
		if v > most:
			most = v
			best = t
	return best


## Ailment chance in %: authored chance + status_chance - (status_resist.all + status_resist[type] + target mods);
## an ailment in the target's `immune` list -> 0. Separate from damage.
static func ailment_chance(ail: Dictionary, atk: Dictionary, target: Dictionary) -> float:
	var type := str(ail.get("type", ""))
	if target.get("immune", []).has(type):
		return 0.0
	var sr: Dictionary = target.get("status_resist", {})
	var resist := float(sr.get("all", 0.0)) + float(sr.get(type, 0.0))
	for mod in target.get("mods", []):
		if str(mod.get("stat", "")) == "status_resist" and str(mod.get("kind", "")) == "add" \
				and (not mod.has("ailment") or str(mod["ailment"]) == type):
			resist += float(mod.get("value", 0.0))
	return float(ail.get("chance", 100.0)) + float(atk.get("status_chance", 0.0)) - resist


static func _cap_a(a: float, rules: Dictionary) -> float:
	var cap := float(rules.get("a_cap", 8.0))
	return a if cap <= 0.0 else minf(cap, a)


## Step 1: the hit's base damage as portions [{type, amount, history}] in element order.
static func base_by_type(hit: Dictionary, atk: float, types: Array = Vocab.DAMAGE_TYPES) -> Array:
	var split: Dictionary = hit.get("split", {Vocab.NEUTRAL: 1.0})
	var out: Array = []
	for t in types:
		var share := float(split.get(t, 0.0))
		if share > 0.0:
			out.append({"type": t, "amount": atk * float(hit.get("power", 0.0)) * share, "history": [t]})
	return out


## Step 2: conversion, two passes.
## 2a forward: {stat: "convert", from, to, value (0..1)} moves damage only to a LATER element in rules.types (the loader
##    rejects the rest; here a backward entry is ignored, so a loop can never form). Out of one type at most 100%
##    (shares scaled down proportionally when they add up to more).
## 2b any: {stat: "convert", to, value} with no `from` (Element runes) moves that share of every OTHER type into `to`,
##    in one pass (converted damage is not converted again). Per portion at most 100% total.
static func convert_types(portions: Array, mods: Array, tags: Array, target_tags: Array = [], types: Array = Vocab.DAMAGE_TYPES) -> Array:
	var work: Array = portions.duplicate(true)
	for i in types.size():
		var from: String = types[i]
		var shares := {}
		for mod in mods:
			if str(mod.get("stat", "")) != "convert" or str(mod.get("from", "")) != from or not Mods.matches(mod, tags, target_tags):
				continue
			var to := str(mod.get("to", ""))
			if types.find(to) > i:
				shares[to] = float(shares.get(to, 0.0)) + float(mod.get("value", 0.0))
		work = _split(work, from, shares, types)
	var any := {}
	for mod in mods:
		if str(mod.get("stat", "")) == "convert" and not mod.has("from") and Mods.matches(mod, tags, target_tags):
			var to := str(mod.get("to", ""))
			any[to] = float(any.get(to, 0.0)) + float(mod.get("value", 0.0))
	if any.is_empty():
		return work
	var out: Array = []
	for p in work:
		var shares := {}
		for to in any:
			if to != p["type"]:
				shares[to] = any[to]
		out.append_array(_split([p], p["type"], shares, types))
	return out


## Splits every portion of type `from` by `shares` {to: fraction}; total capped at 1 (scaled), remainder kept.
static func _split(portions: Array, from: String, shares: Dictionary, types: Array = Vocab.DAMAGE_TYPES) -> Array:
	var total_share := 0.0
	for to in shares:
		total_share += float(shares[to])
	if total_share <= 0.0:
		return portions
	var scale := 1.0 if total_share <= 1.0 else 1.0 / total_share
	var next: Array = []
	for p in portions:
		if p["type"] != from:
			next.append(p)
			continue
		var kept := float(p["amount"]) * (1.0 - minf(1.0, total_share))
		if kept > 0.0:
			next.append({"type": from, "amount": kept, "history": p["history"].duplicate()})
		for to in types:
			if shares.has(to) and float(shares[to]) > 0.0:
				var history: Array = p["history"].duplicate()
				history.append(to)
				next.append({"type": to, "amount": float(p["amount"]) * float(shares[to]) * scale, "history": history})
	return next


## Step 3: "gain as extra". Mods: {stat: "gain_as", from, to, value}. Reads the post-conversion amount of `from` and
## adds a new portion of `to` (history: the source portion's history + to). Extras do not feed other extras.
static func gain_as(portions: Array, mods: Array, tags: Array, target_tags: Array = []) -> Array:
	var extras: Array = []
	for mod in mods:
		if str(mod.get("stat", "")) != "gain_as" or not Mods.matches(mod, tags, target_tags):
			continue
		for p in portions:
			if p["type"] == str(mod.get("from", "")):
				var history: Array = p["history"].duplicate()
				if not history.has(str(mod["to"])):
					history.append(str(mod["to"]))
				extras.append({"type": str(mod["to"]), "amount": float(p["amount"]) * float(mod.get("value", 0.0)), "history": history})
	var out: Array = portions.duplicate()
	out.append_array(extras)
	return out


## Tags a damage portion is scaled with: the hit's non-type tags + every type the portion has been.
static func portion_tags(hit_tags: Array, portion: Dictionary) -> Array:
	var out := hit_tags.duplicate()
	for t in portion["history"]:
		if not out.has(t):
			out.append(t)
	return out


static func _non_type_tags(tags: Array, types: Array = Vocab.DAMAGE_TYPES) -> Array:
	return tags.filter(func(t): return not types.has(str(t)))
