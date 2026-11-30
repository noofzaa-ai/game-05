extends RefCounted
## The one typed damage pipeline of the build system (docs/adr/0002-build-system.md, design v1 8.2 / v3).
## Every hit (basic, skill, zone pulse, echo) goes through resolve(). Steps, in this fixed order:
##   1 base       per type: ATK x power x split[type]
##   2 convert    a) forward "from -> to" in DAMAGE_TYPES order, only to LATER types (no loops), <= 100% out of a type;
##                b) "any -> to" (Element runes) once over every other type; see convert_types()
##   3 gain_as    "gain X% of <from> as extra <to>" from the post-conversion amounts; the extra never converts again
##   4 scale      per portion: (1 + sum increased) x product(more) of "damage" mods matching the portion's tags
##                (hit tags + every type the portion has been: converted damage is scaled by both, PoE-style)
##   5 crit       chance = base + adds, clamp 0..crit_chance_max (0 when cannot_crit); multiplier
##                (base crit_damage + adds) / 100, never below 1
##   6 mitigate   physical x (1 - DEF/(DEF+k)); element x (1 - eff/100), eff = max(min(res, resist_max) - pen,
##                resist_min); a type the target is immune to deals 0 and is never pierced
##   7 taken      target's damage_taken mods (increased + more), total reduction capped at max_taken_reduction
##   8 total      sum of portions, rounded, at least min_damage when anything got through
## RNG: exactly one randf() for the crit (always drawn, even when the hit cannot crit) and one per ailment entry, so
## the random stream never depends on build choices. Pure rules: no nodes, no client, no GameState.

const Vocab := preload("res://logic/build/vocab.gd")
const Mods := preload("res://logic/build/modifiers.gd")


## hit: {power, split: {type: share}, tags: [...], mods: [...] (skill-local), cannot_crit?, ailments?: [{type, chance, value}]}
## attacker: {atk, mods: [...]} (tree/gear/status mods)
## target: {defense, resist: {element: %}, immune: [types], tags: [...], mods: [...]} (target-side mods: damage_taken, resist)
## rules: data/build/rules.json "damage" block.
## Returns {total, by_type: {type: float}, crit: bool, crit_chance, ailments: [{type, magnitude}], tags}.
static func resolve(hit: Dictionary, attacker: Dictionary, target: Dictionary, rules: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var mods: Array = []
	mods.append_array(attacker.get("mods", []))
	mods.append_array(hit.get("mods", []))
	var hit_tags: Array = _non_type_tags(hit.get("tags", []))
	var target_tags: Array = target.get("tags", [])
	var portions := convert_types(base_by_type(hit, float(attacker.get("atk", 0.0))), mods, hit_tags, target_tags)
	portions = gain_as(portions, mods, hit_tags, target_tags)

	# 4 scale
	for p in portions:
		p["amount"] = float(p["amount"]) * Mods.multiplier(mods, "damage", portion_tags(hit_tags, p), target_tags)

	# 5 crit (one roll, always drawn)
	var all_tags := hit_tags.duplicate()
	for p in portions:
		for t in p["history"]:
			if not all_tags.has(t):
				all_tags.append(t)
	var chance := float(rules.get("base_crit_chance", 5.0)) + Mods.added(mods, "crit_chance", all_tags, target_tags)
	chance = clampf(chance, 0.0, float(rules.get("crit_chance_max", 100.0)))
	if bool(hit.get("cannot_crit", false)):
		chance = 0.0
	var roll := rng.randf() * 100.0
	var crit := roll < chance
	if crit:
		var crit_mul := maxf(1.0, (float(rules.get("base_crit_damage", 150.0)) + Mods.added(mods, "crit_damage", all_tags, target_tags)) / 100.0)
		for p in portions:
			p["amount"] = float(p["amount"]) * crit_mul

	# 6 mitigate + 7 taken
	var target_mods: Array = target.get("mods", [])
	var by_type := {}
	for t in Vocab.DAMAGE_TYPES:
		by_type[t] = 0.0
	for p in portions:
		var type: String = p["type"]
		var amount := float(p["amount"]) * mitigation(type, attacker, target, rules, mods, all_tags)
		var ptags := portion_tags(hit_tags, p)
		amount *= taken_multiplier(target_mods, ptags, rules)
		by_type[type] = float(by_type[type]) + amount
	var raw_total := 0.0
	for t in Vocab.DAMAGE_TYPES:
		raw_total += float(by_type[t])
	var total := roundf(raw_total)
	if raw_total > 0.0:
		total = maxf(float(rules.get("min_damage", 1.0)), total)

	# ailments: magnitude = value x final hit; one roll each, always drawn
	var ailments: Array = []
	for a in hit.get("ailments", []):
		var a_roll := rng.randf() * 100.0
		var a_chance := float(a.get("chance", 100.0)) + Mods.added(mods, "ailment_chance", all_tags, target_tags)
		if raw_total > 0.0 and a_roll < a_chance:
			ailments.append({"type": str(a["type"]), "magnitude": float(a.get("value", 0.0)) * total})
	return {"total": total, "by_type": by_type, "crit": crit, "crit_chance": chance, "ailments": ailments, "tags": all_tags}


## Step 1: the hit's base damage as portions [{type, amount, history}] in DAMAGE_TYPES order.
static func base_by_type(hit: Dictionary, atk: float) -> Array:
	var split: Dictionary = hit.get("split", {"physical": 1.0})
	var out: Array = []
	for t in Vocab.DAMAGE_TYPES:
		var share := float(split.get(t, 0.0))
		if share > 0.0:
			out.append({"type": t, "amount": atk * float(hit.get("power", 0.0)) * share, "history": [t]})
	return out


## Step 2: conversion, two passes.
## 2a forward: {stat: "convert", from, to, value (0..1)} moves damage only to a LATER type in DAMAGE_TYPES (the loader
##    rejects the rest; here a backward entry is ignored, so a loop can never form). Out of one type at most 100%
##    (shares scaled down proportionally when they add up to more).
## 2b any: {stat: "convert", to, value} with no `from` (Element runes) moves that share of every OTHER type into `to`,
##    in one pass (converted damage is not converted again). Per portion at most 100% total.
static func convert_types(portions: Array, mods: Array, tags: Array, target_tags: Array = []) -> Array:
	var work: Array = portions.duplicate(true)
	for i in Vocab.DAMAGE_TYPES.size():
		var from: String = Vocab.DAMAGE_TYPES[i]
		var shares := {}
		for mod in mods:
			if str(mod.get("stat", "")) != "convert" or str(mod.get("from", "")) != from or not Mods.matches(mod, tags, target_tags):
				continue
			var to := str(mod.get("to", ""))
			if Vocab.DAMAGE_TYPES.find(to) > i:
				shares[to] = float(shares.get(to, 0.0)) + float(mod.get("value", 0.0))
		work = _split(work, from, shares)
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
		out.append_array(_split([p], p["type"], shares))
	return out


## Splits every portion of type `from` by `shares` {to: fraction}; total capped at 1 (scaled), remainder kept.
static func _split(portions: Array, from: String, shares: Dictionary) -> Array:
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
		for to in Vocab.DAMAGE_TYPES:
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


## Mitigation factor for one damage type.
static func mitigation(type: String, attacker: Dictionary, target: Dictionary, rules: Dictionary, attacker_mods: Array = [], tags: Array = []) -> float:
	if target.get("immune", []).has(type):
		return 0.0
	if type == "physical":
		var def := maxf(0.0, float(target.get("defense", 0.0)))
		var k := float(rules.get("defense_constant", 100.0))
		return 1.0 - def / (def + k)
	return 1.0 - effective_resist(type, attacker_mods, target, rules, tags) / 100.0


## Effective resist of the target against `type` after the cap and the attacker's penetration.
static func effective_resist(type: String, attacker_mods: Array, target: Dictionary, rules: Dictionary, tags: Array = []) -> float:
	var res := float(target.get("resist", {}).get(type, 0.0)) + Mods.added(target.get("mods", []), "resist", [], [], type)
	res = minf(res, float(rules.get("resist_max", 75.0)))
	var pen := Mods.added(attacker_mods, "penetration", tags, target.get("tags", []), type)
	return maxf(res - pen, float(rules.get("resist_min", -50.0)))


## Damage-taken multiplier on the target, with the total reduction capped (never below 1 - max_taken_reduction).
static func taken_multiplier(target_mods: Array, tags: Array, rules: Dictionary) -> float:
	var mul := Mods.multiplier(target_mods, "damage_taken", tags)
	return maxf(1.0 - float(rules.get("max_taken_reduction", 0.75)), mul)


## Tags a damage portion is scaled with: the hit's non-type tags + every type the portion has been.
static func portion_tags(hit_tags: Array, portion: Dictionary) -> Array:
	var out := hit_tags.duplicate()
	for t in portion["history"]:
		if not out.has(t):
			out.append(t)
	return out


static func _non_type_tags(tags: Array) -> Array:
	return tags.filter(func(t): return not Vocab.DAMAGE_TYPES.has(str(t)))
