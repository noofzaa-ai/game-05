extends RefCounted
## Composes one skill from its data definition + socketed runes (docs/adr/0002-build-system.md).
## A skill definition (data/build/skills.json) = delivery + payload + tags + weapon requirement + cooldown.
## compile() applies the runes in the fixed stage order Shape -> Element -> Power/Tempo -> Affliction -> Ward -> Trigger
## (ties: category order in Vocab.RUNE_CATEGORIES, then rune id), re-resolving the skill's tags after every rune so a
## later rune's needs see what an earlier one added (a Shape rune that adds `area`, an Element rune that makes it `fire`).
## plan_strikes() lists the strike instances of one cast (projectiles x chain x repeats), cut at the hits-per-cast cap.
## strike_hits() turns one strike into its PART hits (Boss 2026-12-01): a skill with a weapon part (Edge Cast, Fletched
## Spell rune: op weapon_part) strikes twice per strike: the weapon part (physical: ATK/PEN vs DEF, tags attack + kit
## delivery, neutral, no ailments) then the main part (the skill's own set: a spell stays magic: MATK/MPEN vs MDEF).
## Each part is a separate damage.gd hit with its own crit roll; parts share one strike slot (the hit cap counts
## strikes). Hybrid stat_as nodes (ATK counts as MATK) are how a spellblade scales the spell part.
## Triggered casts: `trigger_allowed()` refuses an event raised by a triggered cast, so trigger chains cannot form.
## Pure rules: no nodes, no client, no GameState.

const Vocab := preload("res://logic/build/vocab.gd")
const Damage := preload("res://logic/build/damage.gd")

## kit: the weapon kit tags of the hero ([] = no weapon). build_mods: tree/gear mods (only `convert` ones matter here,
## for resolving the damage-type tags). Returns {ok, errors, skill}.
static func compile(skill_id: String, def: Dictionary, runes: Array, rune_defs: Dictionary, kit: Array, rules: Dictionary, build_mods: Array = []) -> Dictionary:
	var errors: Array[String] = []
	var label := "skill %s" % skill_id
	if not requirement_met(str(def.get("requires", "none")), kit):
		errors.append("%s needs a %s weapon" % [label, def.get("requires")])
	var s := {
		"id": skill_id,
		"requires": str(def.get("requires", "none")),
		"base_tags": (def.get("tags", []) as Array).duplicate(),
		"delivery": (def.get("delivery", {}) as Dictionary).duplicate(true),
		"payload": (def.get("payload", {}) as Dictionary).duplicate(true),
		"buff": (def.get("buff", {}) as Dictionary).duplicate(true),
		"cooldown": float(def.get("cooldown", 0.0)),
		"mods": [],
		"runes": [],
		"repeat": {"count": 0, "value": 1.0},
		"cannot_crit": false,
		"on_hit": {},
		"on_cast": {},
		"trigger": {},
		"manual": true,
		"weapon_part": {},
	}
	if s["payload"].has("ailments"):
		s["payload"]["ailments"] = (s["payload"]["ailments"] as Array).duplicate(true)
	else:
		s["payload"]["ailments"] = []
	s["tags"] = resolve_tags(s, build_mods, rules.get("types", Vocab.DAMAGE_TYPES))

	var max_runes := int(rules.get("max_runes_per_skill", 3))
	if runes.size() > max_runes:
		errors.append("%s has %d runes (max %d)" % [label, runes.size(), max_runes])
	var seen_categories := {}
	var ordered: Array = []
	for rune_id in runes:
		if not rune_defs.has(rune_id):
			errors.append("%s: unknown rune %s" % [label, rune_id])
			continue
		var category := str(rune_defs[rune_id]["category"])
		if seen_categories.has(category):
			errors.append("%s: two %s runes (%s, %s)" % [label, category, seen_categories[category], rune_id])
			continue
		seen_categories[category] = rune_id
		ordered.append(str(rune_id))
	ordered = order_runes(ordered, rune_defs)

	for rune_id in ordered:
		var r: Dictionary = rune_defs[rune_id]
		var why := rune_fits(r, s["tags"])
		if why != "":
			errors.append("%s: rune %s %s" % [label, rune_id, why])
			continue
		for op in r.get("ops", []):
			if str(op.get("op", "")) == "weapon_part" and not kit.has(str(op.get("kit", ""))):
				errors.append("%s: rune %s needs a %s weapon" % [label, rune_id, op.get("kit", "")])
				continue
			var err := _apply_op(s, op, rules)
			if err != "":
				errors.append("%s: rune %s %s" % [label, rune_id, err])
		for mod in r.get("mods", []):
			s["mods"].append((mod as Dictionary).duplicate(true))
		s["runes"].append(rune_id)
		s["tags"] = resolve_tags(s, build_mods, rules.get("types", Vocab.DAMAGE_TYPES))

	var floor_s := float(rules.get("cooldown_floor_s", 1.0))
	s["cooldown"] = maxf(s["cooldown"], floor_s) if s["cooldown"] > 0.0 else 0.0
	var caps: Dictionary = rules.get("caps", {})
	var d: Dictionary = s["delivery"]
	if d.get("type") == "projectile":
		d["count"] = mini(int(d.get("count", 1)), int(caps.get("projectiles_per_cast", 12)))
	s["hit_cap"] = int(caps.get("hits_per_cast", 24))
	return {"ok": errors.is_empty(), "errors": errors, "skill": s}


static func requirement_met(requires: String, kit: Array) -> bool:
	match requires:
		"none":
			return true
		"weapon":
			return not kit.is_empty()
		_:
			return kit.has(requires)


## Rune ids sorted by stage, then category order, then id.
static func order_runes(ids: Array, rune_defs: Dictionary) -> Array:
	var out := ids.duplicate()
	out.sort_custom(func(a, b):
		var ca := str(rune_defs[a]["category"])
		var cb := str(rune_defs[b]["category"])
		var sa := int(Vocab.RUNE_STAGE[ca])
		var sb := int(Vocab.RUNE_STAGE[cb])
		if sa != sb:
			return sa < sb
		var ia := Vocab.RUNE_CATEGORIES.find(ca)
		var ib := Vocab.RUNE_CATEGORIES.find(cb)
		if ia != ib:
			return ia < ib
		return str(a) < str(b))
	return out


## "" when the rune may go on a skill with these tags, else the reason.
static func rune_fits(rune: Dictionary, tags: Array) -> String:
	var any: Array = rune.get("needs_any", [])
	if not any.is_empty() and not any.any(func(t): return tags.has(t)):
		return "needs one of %s" % [any]
	for t in rune.get("needs_all", []):
		if not tags.has(t):
			return "needs %s" % t
	for t in rune.get("needs_none", []):
		if tags.has(t):
			return "cannot go on a %s skill" % t
	return ""


## Authored non-type tags + `damaging` (payload with power) + the damage types left after the skill's (and build's)
## conversion, in element order (rules.types). A skill converted 100% to fire loses `neutral` and gains `fire`.
static func resolve_tags(s: Dictionary, build_mods: Array = [], types: Array = Vocab.DAMAGE_TYPES) -> Array:
	var tags: Array = []
	for t in s["base_tags"]:
		if not types.has(str(t)) and not tags.has(t):
			tags.append(t)
	var payload: Dictionary = s["payload"]
	if float(payload.get("power", 0.0)) > 0.0:
		tags.append("damaging")
		var mods: Array = build_mods.duplicate()
		mods.append_array(s["mods"])
		var unit := Damage.base_by_type({"power": 1.0, "split": payload.get("split", {Vocab.NEUTRAL: 1.0})}, 1.0, types)
		var portions := Damage.gain_as(Damage.convert_types(unit, _convert_only(mods), tags, [], types), _convert_only(mods), tags)
		for t in types:
			if portions.any(func(p): return p["type"] == t and float(p["amount"]) > 0.000001):
				tags.append(t)
	return tags


static func _convert_only(mods: Array) -> Array:
	return mods.filter(func(m): return ["convert", "gain_as"].has(str(m.get("stat", ""))) and (m.get("against", []) as Array).is_empty())


static func _apply_op(s: Dictionary, op: Dictionary, rules: Dictionary) -> String:
	var d: Dictionary = s["delivery"]
	match str(op["op"]):
		"add_projectiles", "add_pierce", "add_chain":
			if d.get("type") != "projectile":
				return "needs a projectile delivery"
			var key: String = {"add_projectiles": "count", "add_pierce": "pierce", "add_chain": "chain"}[str(op["op"])]
			d[key] = int(d.get(key, 1 if key == "count" else 0)) + int(op["value"])
		"add_tags":
			for t in op["tags"]:
				if not s["base_tags"].has(t):
					s["base_tags"].append(t)
		"set_delivery":
			var nd: Dictionary = (op.get("params", {}) as Dictionary).duplicate(true)
			nd["type"] = str(op["delivery"])
			s["delivery"] = nd
		"repeat":
			s["repeat"] = {"count": int(s["repeat"]["count"]) + int(op["count"]), "value": float(op["value"])}
		"cooldown_mul":
			s["cooldown"] = float(s["cooldown"]) * maxf(float(rules.get("cooldown_floor_mul", 0.4)), float(op["value"]))
		"cannot_crit":
			s["cannot_crit"] = true
		"ailment":
			s["payload"]["ailments"].append({"type": str(op["type"]), "chance": float(op.get("chance", 100.0)), "value": float(op.get("value", 0.0))})
		"leech", "knockback":
			s["on_hit"][str(op["op"])] = float(s["on_hit"].get(str(op["op"]), 0.0)) + float(op["value"])
		"shield_on_cast":
			s["on_cast"]["shield"] = float(s["on_cast"].get("shield", 0.0)) + float(op["value"])
		"trigger":
			s["trigger"] = {"event": str(op["event"])}
			s["manual"] = false
		"weapon_part":
			s["weapon_part"] = {"power": float(op["power"]), "kit": str(op["kit"])}
		_:
			return "has unknown op %s" % op["op"]
	return ""


## The strike instances of one cast: [{repeat, projectile, chain, mul}] in a fixed order (repeat, projectile, chain),
## cut at the skill's hit_cap. mul = repeat damage factor x chain falloff^jump.
static func plan_strikes(s: Dictionary, rules: Dictionary) -> Array:
	var d: Dictionary = s["delivery"]
	var count := int(d.get("count", 1)) if d.get("type") == "projectile" else 1
	var chain := int(d.get("chain", 0)) if d.get("type") == "projectile" else 0
	var falloff := float(rules.get("chain_falloff", 0.15))
	var out: Array = []
	if float(s["payload"].get("power", 0.0)) <= 0.0:
		return out
	for r in int(s["repeat"]["count"]) + 1:
		var rmul := 1.0 if r == 0 else float(s["repeat"]["value"])
		for p in count:
			for c in chain + 1:
				if out.size() >= int(s["hit_cap"]):
					return out
				out.append({"repeat": r, "projectile": p, "chain": c, "mul": rmul * pow(1.0 - falloff, c)})
	return out


## The hit dictionary for logic/build/damage.gd resolve() of one strike of a compiled skill.
static func strike_hit(s: Dictionary, strike: Dictionary, triggered: bool, rules: Dictionary) -> Dictionary:
	var tags: Array = s["tags"].duplicate()
	var mods: Array = s["mods"].duplicate()
	if triggered:
		tags.append("triggered")
		mods.append({"stat": "damage", "kind": "more", "value": float(rules.get("triggered_more", -0.2))})
	return {
		"power": float(s["payload"].get("power", 0.0)) * float(strike.get("mul", 1.0)),
		"split": s["payload"].get("split", {Vocab.NEUTRAL: 1.0}),
		"tags": tags,
		"mods": mods,
		"cannot_crit": s["cannot_crit"],
		"ailments": s["payload"]["ailments"],
	}


## The part hits of one strike in Vocab.PART_ORDER (weapon, main) = the resolve order AND the RNG draw order: per
## part one crit draw, then that part's ailment draws (damage.gd). Each hit carries `part` and an explicit `set`.
## Weapon part: power = weapon_part.power x strike mul, neutral split, tags attack + melee (melee kit) or projectile
## (bow kit) + triggered, the skill's rune mods (more/less apply to both parts), no ailments (those ride the spell).
static func strike_hits(s: Dictionary, strike: Dictionary, triggered: bool, rules: Dictionary) -> Array:
	var main := strike_hit(s, strike, triggered, rules)
	main["part"] = "main"
	main["set"] = "magic" if (main["tags"] as Array).has(Vocab.SETS["magic"]["tag"]) else ("physical" if (main["tags"] as Array).has(Vocab.SETS["physical"]["tag"]) else str(rules.get("default_set", "physical")))
	var wp: Dictionary = s.get("weapon_part", {})
	if wp.is_empty():
		return [main]
	var tags: Array = [Vocab.SETS["physical"]["tag"], "melee" if str(wp["kit"]) == "melee" else "projectile"]
	if triggered:
		tags.append("triggered")
	var weapon := {
		"part": "weapon",
		"set": "physical",
		"power": float(wp["power"]) * float(strike.get("mul", 1.0)),
		"split": {Vocab.NEUTRAL: 1.0},
		"tags": tags,
		"mods": main["mods"].duplicate(),
		"cannot_crit": s["cannot_crit"],
		"ailments": [],
	}
	return [weapon, main]


## May `s` fire from `event` ({type, triggered: bool, tick}) given the tick it last fired (-1 = never)?
## Events raised by a triggered cast never trigger anything (no trigger chains); min interval from rules.
static func trigger_allowed(s: Dictionary, event: Dictionary, last_fire_tick: int, rules: Dictionary) -> bool:
	if s["trigger"].is_empty() or str(s["trigger"]["event"]) != str(event.get("type", "")):
		return false
	if bool(event.get("triggered", false)):
		return false
	var min_ticks := int(round(float(rules.get("min_trigger_interval_s", 1.0)) * float(rules.get("ticks_per_second", 60))))
	return last_fire_tick < 0 or int(event.get("tick", 0)) - last_fire_tick >= min_ticks
