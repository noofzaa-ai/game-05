extends RefCounted
## One hero's build in the new system (docs/adr/0002-build-system.md): card + held weapon family + up to 4 skills with
## runes + tree allocation -> compiled skills and the build's mods. cast() resolves one cast's strikes against
## targets through the typed damage pipeline with a caller-owned RNG (the sim RNG later), so the same seed gives the
## same result. Phase 0: not wired into live fights; the practice yard / tests drive it.
## Pure rules: no nodes, no client, no GameState.

const SkillBuild := preload("res://logic/build/skill_build.gd")
const Damage := preload("res://logic/build/damage.gd")
const PassiveTree := preload("res://logic/build/tree.gd")

const MAX_SKILLS := 4  ## SimInput.skill_slot 0..3, the wire stays the same


## spec: {card, weapon, skills: [{id, runes: [...]}], tree: [node ids], points}
## Returns {ok, errors, card, kit, mods, skills: [compiled skill]}.
static func assemble(data, spec: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var card_id := str(spec.get("card", ""))
	var card: Dictionary = data.cards.get(card_id, {})
	if card.is_empty():
		errors.append("unknown card %s" % card_id)
	var weapon := str(spec.get("weapon", card.get("default_weapon", "")))
	var kit: Array = data.kit_of(weapon) if weapon != "" else []
	if weapon != "" and kit.is_empty():
		errors.append("unknown weapon family %s" % weapon)
	var mods: Array = []
	if not card.is_empty():
		var why := PassiveTree.check_allocation(data, str(card["start"]), spec.get("tree", []), int(spec.get("points", 0)))
		if why != "":
			errors.append("tree: " + why)
		else:
			mods = PassiveTree.mods_of(data, spec.get("tree", []), spec.get("elements", {}))
	var picked: Array = spec.get("skills", [])
	if picked.size() > MAX_SKILLS:
		errors.append("%d skills (max %d)" % [picked.size(), MAX_SKILLS])
	var compiled: Array = []
	var seen := {}
	for entry in picked:
		var id := str(entry.get("id", ""))
		if seen.has(id):
			errors.append("skill %s twice" % id)
			continue
		seen[id] = true
		if not data.skills.has(id):
			errors.append("unknown skill %s" % id)
			continue
		var result := SkillBuild.compile(id, data.skills[id], entry.get("runes", []), data.runes, kit, data.skill_rules(), mods)
		errors.append_array(result["errors"])
		compiled.append(result["skill"])
	return {"ok": errors.is_empty(), "errors": errors, "card": card_id, "kit": kit, "mods": mods, "skills": compiled}


## Resolves every strike of one cast of `skill` (compiled). stats: the hero's stat block (damage.gd resolve() attacker:
## atk, matk, pen, crit_rate, crit_damage, ...; gear goes here); build_mods: tree/buff mods. targets: defender
## blocks (def, mdef, crit_resist, ..., element_resist, immune, tags, mods); strike i hits targets[i % size] (Phase 0
## stand-in for real geometry). Every strike resolves its PARTS in order (weapon part, then main part: SkillBuild
## strike_hits), each with its own crit draw. Returns {total, hits: [resolve() results + part]}.
static func cast(data, skill: Dictionary, stats: Dictionary, build_mods: Array, targets: Array, rng: RandomNumberGenerator, triggered: bool = false) -> Dictionary:
	var hits: Array = []
	var total := 0.0
	if targets.is_empty():
		return {"total": 0.0, "hits": hits}
	var strikes := SkillBuild.plan_strikes(skill, data.skill_rules())
	var attacker: Dictionary = stats.duplicate()
	attacker["mods"] = build_mods
	for i in strikes.size():
		for hit in SkillBuild.strike_hits(skill, strikes[i], triggered, data.skill_rules()):
			var r := Damage.resolve(hit, attacker, targets[i % targets.size()], data.damage_rules(), rng)
			r["part"] = hit["part"]
			hits.append(r)
			total += float(r["total"])
	return {"total": total, "hits": hits}
