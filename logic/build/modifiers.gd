extends RefCounted
## Modifier language of the build system (docs/adr/0002-build-system.md). A modifier ("mod") is a plain Dictionary:
##   {stat, kind, value, tags?, not_tags?, against?, while?, kit?, type?, from?, to?}
## - `tags`: the mod applies only when EVERY listed tag is on the hit/skill (AND); empty = always.
## - `not_tags`: the mod does not apply when ANY listed tag is present.
## - `against`: tags the TARGET must carry (boss, elite, low_hp ...), for "vs X" mods.
## - `kind`: increased (summed, one bucket per stat) | more (each multiplies separately) | add (flat sum).
## - `type`: the damage type for resist / penetration.
## Mods never name a skill id: they target tags, so a new skill is scaled by the tree the moment it carries the tags.
## Sums always run in list order, so the same mod list gives bit-identical results on every machine.
## Pure rules: no nodes, no client, no GameState.


static func matches(mod: Dictionary, tags: Array, target_tags: Array = []) -> bool:
	for tag in mod.get("tags", []):
		if not tags.has(tag):
			return false
	for tag in mod.get("not_tags", []):
		if tags.has(tag):
			return false
	for tag in mod.get("against", []):
		if not target_tags.has(tag):
			return false
	## `while` (hero states) must all be among the hit tags; `kit` (held weapon) needs any one of its kit tags there.
	## Nothing raises them yet, so conditional tree lines stay off rather than always on.
	for state in mod.get("while", []):
		if not tags.has(state):
			return false
	var kit: Array = mod.get("kit", [])
	if not kit.is_empty() and not kit.any(func(k): return tags.has(k)):
		return false
	return true


## The mods of `stat` and `kind` that apply to `tags` (and `type` when given), in list order.
static func select(mods: Array, stat: String, kind: String, tags: Array, target_tags: Array = [], type: String = "") -> Array:
	var out: Array = []
	for mod in mods:
		if str(mod.get("stat", "")) != stat or str(mod.get("kind", "")) != kind:
			continue
		if type != "" and str(mod.get("type", "")) != type:
			continue
		if matches(mod, tags, target_tags):
			out.append(mod)
	return out


## Sum of the `increased` mods (0.2 = +20%).
static func increased(mods: Array, stat: String, tags: Array, target_tags: Array = []) -> float:
	var total := 0.0
	for mod in select(mods, stat, "increased", tags, target_tags):
		total += float(mod["value"])
	return total


## Product of (1 + value) over the `more` mods (0.3 = x1.3, -0.2 = x0.8). Each factor is floored at 0.
static func more(mods: Array, stat: String, tags: Array, target_tags: Array = []) -> float:
	var product := 1.0
	for mod in select(mods, stat, "more", tags, target_tags):
		product *= maxf(0.0, 1.0 + float(mod["value"]))
	return product


## Sum of the flat `add` mods (for resist / penetration pass the damage type).
static func added(mods: Array, stat: String, tags: Array, target_tags: Array = [], type: String = "") -> float:
	var total := 0.0
	for mod in select(mods, stat, "add", tags, target_tags, type):
		total += float(mod["value"])
	return total


## (1 + increased) x more, with the increased bucket floored at -100%.
static func multiplier(mods: Array, stat: String, tags: Array, target_tags: Array = []) -> float:
	return maxf(0.0, 1.0 + increased(mods, stat, tags, target_tags)) * more(mods, stat, tags, target_tags)


## base, then flat adds, then (1 + increased) x more: the usual order for a stat like max_hp or defense.
static func apply(base: float, mods: Array, stat: String, tags: Array = [], target_tags: Array = []) -> float:
	return (base + added(mods, stat, tags, target_tags)) * multiplier(mods, stat, tags, target_tags)
