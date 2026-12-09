extends RefCounted
## The build a class card keeps (build system step 3, Boss 2026-12-06): the round-tree nodes it allocated, up to 4 skills
## and up to 3 runes per skill (with tier). Saved on the card itself (logic/card_deck.gd card["build"]); a card without
## one has the empty build. Every rule comes from the build module: the tree (logic/build/tree.gd: connected to the
## card's start, other starts are walls), the card-level rules (data/build/sim_rules.json level: points, rune sockets,
## tier unlocks, Ink cap) and the compile (logic/build/sim/sim_content.gd compile_hero: skill weapon + attribute
## requirements, rune fit, one rune per category, tiers, Ink). The server checks a change with problems() through the
## `card_build` command (logic/commands.gd); a loaded build is cleaned with repaired() (bad data, not migration: the
## staging saves are wiped when this branch ships, director 2026-12-08).
##
## build = {"nodes": [tree node ids, sorted, the start not included], "skills": [{"id": skill id, "runes": [{"id", "tier"}]}],
##          "elements": {node id: fire | frost | storm | blight | neutral}} (optional; Boss 2026-12-09: every allocated CHOSEN
##          element-damage node needs its pick, picked when allocating, changed only by refund / reset; no key for others)
## Card mapping: a class card plays the build card whose default_outfit is the class (data/build/cards.json).
## Insight points stay off (design_v3 2.3: 0 until quests exist).
## Pure rules: no nodes, no client, no GameState.

const SimContent := preload("res://logic/build/sim/sim_content.gd")
const PassiveTree := preload("res://logic/build/tree.gd")

const MAX_SKILLS := 4
const MAX_RUNES := 4  ## shape cap (3 + the extra-rune keystones); the level/keystone rule is in problems()
const MAX_NODES := 600
const KEYS: Array[String] = ["nodes", "skills", "elements"]
const Vocab := preload("res://logic/build/vocab.gd")


static func content():
	return SimContent.load_default()


static func empty() -> Dictionary:
	return {"nodes": [], "skills": []}


## Is tree node `node` a CHOSEN element node (its element damage needs the player's pick)?
static func is_element_node(node: String) -> bool:
	return PassiveTree.is_chosen_node(content().data, node)


## The element picks of a build ({} when none).
static func elements_of(b: Dictionary) -> Dictionary:
	var e = b.get("elements", {})
	return (e as Dictionary).duplicate() if e is Dictionary else {}


## The chosen element nodes of `nodes` that have no pick in `elements` (sorted).
static func missing_elements(nodes: Array, elements: Dictionary) -> Array:
	var out: Array = []
	for n in nodes:
		if is_element_node(str(n)) and not Vocab.PICKABLE.has(str(elements.get(str(n), ""))):
			out.append(str(n))
	out.sort()
	return out


## The build card (data/build/cards.json id) class card `class_id` plays: the one whose default_outfit is the class.
static func build_card_of(class_id: String) -> String:
	var cards: Dictionary = content().data.cards
	var ids: Array = cards.keys()
	ids.sort()
	for id in ids:
		if str(cards[id].get("default_outfit", "")) == class_id:
			return str(id)
	return ""


## The card's start node ("" when the class has no build card).
static func start_of(class_id: String) -> String:
	var bc := build_card_of(class_id)
	return str(content().data.cards[bc]["start"]) if bc != "" else ""


## Tree points a card of `level` has (sim_rules.json level.points_by_level: per_level for each level after 1, +1 at
## each bonus level; = points at level 50). Insight is off.
static func points_at(level: int) -> int:
	var lr: Dictionary = content().rules.get("level", {})
	var pb: Dictionary = lr.get("points_by_level", {})
	var lv := clampi(level, 1, 50)
	var pts := (lv - 1) * int(pb.get("per_level", 1))
	for b in pb.get("bonus_levels", []):
		if lv >= int(b):
			pts += 1
	return mini(pts, int(lr.get("points", 57)))


## {sockets, tier_cap, ink_cap (without tree Ink)} at `level`.
static func level_rules(level: int) -> Dictionary:
	return content().level_rules(clampi(level, 1, 50))


## The build saved on `deck`'s card (a copy), the empty build when it has none.
static func of(deck: Dictionary, class_id: String) -> Dictionary:
	var b = deck.get("cards", {}).get(class_id, {}).get("build")
	return (b as Dictionary).duplicate(true) if b is Dictionary else empty()


## The starter build of class card `class_id` (data/build/cards.json starter_skills, no nodes, no runes): what a card
## with an empty saved build fights with (build-system step 2, Boss 2026-12-08).
static func starter(class_id: String) -> Dictionary:
	var card: Dictionary = content().data.cards.get(build_card_of(class_id), {})
	var skills: Array = []
	for id in card.get("starter_skills", []):
		skills.append({"id": str(id), "runes": []})
	return {"nodes": [], "skills": skills}


## The build card `class_id` fights with: its saved build when it has skills, else the starter build; then cut to what
## `weapon` and `level` allow (trimmed), so a fight never runs an invalid build.
static func fight_build(deck: Dictionary, class_id: String, level: int, weapon: String) -> Dictionary:
	var b := of(deck, class_id)
	if (b.get("skills", []) as Array).is_empty():
		var st := starter(class_id)
		st["nodes"] = b.get("nodes", [])
		b = st
	if problems(b, class_id, level, weapon).is_empty():
		return canonical(b)
	return trimmed(b, class_id, level, weapon)


# ------------------------------------------------------------------------------------------------ shape
static func _is_int(x) -> bool:
	return x is int or (x is float and is_finite(x) and x == floor(x))


## "" when `b` has the saved/wire shape (types and sizes only, no game rules), else what is wrong.
static func shape_problem(b) -> String:
	if not b is Dictionary:
		return "build is not an object"
	for k in b:
		if not KEYS.has(str(k)):
			return "unknown build field %s" % k
	if not b.get("nodes") is Array or not b.get("skills") is Array:
		return "build needs nodes and skills lists"
	if b.has("elements"):
		if not b["elements"] is Dictionary or (b["elements"] as Dictionary).size() > MAX_NODES:
			return "elements is {node id: element}"
		for k in b["elements"]:
			if not k is String or not b["elements"][k] is String:
				return "elements is {node id: element}"
	if (b["nodes"] as Array).size() > MAX_NODES or (b["skills"] as Array).size() > MAX_SKILLS:
		return "build too large"
	for n in b["nodes"]:
		if not n is String:
			return "node ids are text"
	for s in b["skills"]:
		if not s is Dictionary or not s.get("id") is String or not s.get("runes") is Array or s.size() != 2:
			return "a skill is {id, runes}"
		if (s["runes"] as Array).size() > MAX_RUNES:
			return "too many runes"
		for r in s["runes"]:
			if not r is Dictionary or r.size() != 2 or not r.get("id") is String or not _is_int(r.get("tier")) or int(r["tier"]) < 1 or int(r["tier"]) > 3:
				return "a rune is {id, tier 1-3}"
	return ""


## The canonical form of a well-shaped build: ints, unique sorted nodes, the same skill/rune order.
static func canonical(b: Dictionary) -> Dictionary:
	var seen := {}
	var nodes: Array = []
	for n in b.get("nodes", []):
		if not seen.has(str(n)):
			seen[str(n)] = true
			nodes.append(str(n))
	nodes.sort()
	var skills: Array = []
	for s in b.get("skills", []):
		var runes: Array = []
		for r in s.get("runes", []):
			runes.append({"id": str(r["id"]), "tier": int(r["tier"])})
		skills.append({"id": str(s["id"]), "runes": runes})
	var out := {"nodes": nodes, "skills": skills}
	var picks := {}
	var e = b.get("elements", {})
	if e is Dictionary:
		for n in nodes:
			if (e as Dictionary).has(n):
				picks[n] = str(e[n])
	if not picks.is_empty():
		out["elements"] = picks
	return out


# ------------------------------------------------------------------------------------------------ repair (load)
## Cleans a loaded build for class card `class_id` at card `level`: anything not a build -> empty; unknown / start nodes
## dropped, then the allocation trimmed back to the part connected to the card's start (breadth-first from the start),
## cut to the level's points in that order (a breadth-first prefix stays connected); unknown or repeated skills dropped,
## at most 4; per skill unknown runes and a second rune of a category dropped, at most 3 (+1 with an extra-rune
## keystone), tiers clamped 1-3 and to the level's tier cap. Weapon-dependent rules are not repaired here (the held
## weapon may change back): the screen shows such a skill as not usable and the next change must fix it.
static func repaired(b, class_id: String, level: int) -> Dictionary:
	var c = content()
	var start := start_of(class_id)
	if start == "" or not b is Dictionary:
		return empty()
	var raw_nodes: Array = b.get("nodes", []) if b.get("nodes") is Array else []
	var chosen := {}
	for n in raw_nodes:
		var id := str(n)
		if c.data.nodes.has(id) and str(c.data.nodes[id]["kind"]) != "start":
			chosen[id] = true
	var picks := {}
	var raw_el = b.get("elements", {})
	if raw_el is Dictionary:
		for k in raw_el:
			if chosen.has(str(k)) and is_element_node(str(k)) and Vocab.PICKABLE.has(str(raw_el[k])):
				picks[str(k)] = str(raw_el[k])
	for id in chosen.keys():
		if is_element_node(id) and not picks.has(id):
			chosen.erase(id)  # an element node without a valid pick is refunded on load (and what hangs off it)
	var kept: Array = []
	var seen := {start: true}
	var queue: Array = [start]
	var budget := points_at(level)
	while not queue.is_empty() and kept.size() < budget:
		var cur = queue.pop_front()
		for nb in c.data.edges[cur]:
			if chosen.has(nb) and not seen.has(nb) and kept.size() < budget:
				seen[nb] = true
				kept.append(nb)
				queue.append(nb)
	kept.sort()
	var tier_cap := int(level_rules(level)["tier_cap"])
	var skills: Array = []
	var used := {}
	for s in (b.get("skills", []) if b.get("skills") is Array else []):
		if skills.size() >= MAX_SKILLS or not s is Dictionary:
			continue
		var sid := str(s.get("id", ""))
		if not c.skills.has(sid) or used.has(sid):
			continue
		used[sid] = true
		var runes: Array = []
		var cats := {}
		for r in (s.get("runes", []) if s.get("runes") is Array else []):
			if not r is Dictionary or runes.size() >= MAX_RUNES:
				continue
			var rid := str(r.get("id", ""))
			if not c.runes.has(rid):
				continue
			var cat := str(c.runes[rid]["category"])
			if cats.has(cat):
				continue
			cats[cat] = true
			var t := int(r.get("tier", 1)) if _is_int(r.get("tier")) else 1
			runes.append({"id": rid, "tier": clampi(t, 1, tier_cap)})
		skills.append({"id": sid, "runes": runes})
	var out := {"nodes": kept, "skills": skills}
	var kept_picks := {}
	for n in kept:
		if picks.has(n):
			kept_picks[n] = picks[n]
	if not kept_picks.is_empty():
		out["elements"] = kept_picks
	# a 4th rune only with an extra-rune keystone still allocated
	var extra := 1 if flags_of(kept).has("extra_rune") else 0
	var max_skills := int(flags_of(kept).get("max_skills", MAX_SKILLS))
	out["skills"] = (out["skills"] as Array).slice(0, max_skills)
	for s in out["skills"]:
		s["runes"] = (s["runes"] as Array).slice(0, mini(3, int(level_rules(level)["sockets"])) + extra)
	return fit_tiers(out, level)


# ------------------------------------------------------------------------------------------------ the rules
## The sim build dict of a card build (compile_hero input).
static func spec(b: Dictionary, class_id: String, level: int, weapon: String) -> Dictionary:
	var skills: Array = []
	for s in b.get("skills", []):
		var runes: Array = []
		for r in s.get("runes", []):
			runes.append({"id": str(r["id"]), "tier": int(r["tier"])})
		skills.append({"id": str(s["id"]), "runes": runes, "allow_misfit": false})
	return {"card": build_card_of(class_id), "weapon": weapon, "tree": b.get("nodes", []), "elements": elements_of(b), "skills": skills,
		"level": clampi(level, 1, 50), "points": points_at(level), "gear": "pierce"}


## The compiled hero sheet (sim_content compile_hero) of the build: attrs, flags, ink, ink_cap, skills, errors, unmet.
static func compile(b: Dictionary, class_id: String, level: int, weapon: String) -> Dictionary:
	return content().compile_hero(spec(b, class_id, level, weapon), 0)


## Every rule the build breaks for class card `class_id` at `level` holding weapon family `weapon` ([] = valid):
## shape, tree (connected, points), skills (known, not twice, max, weapon + attribute requirement), runes (known, fit,
## one per category, sockets by level, tier by level and attribute, Legend attributes) and the Ink cap. The weapon's
## gear-band attribute need (a gear rule, not a build rule) is not counted.
static func problems(b, class_id: String, level: int, weapon: String) -> Array:
	var why := shape_problem(b)
	if why != "":
		return [why]
	if build_card_of(class_id) == "":
		return ["class %s has no build card" % class_id]
	var cb := canonical(b)
	for n in cb["nodes"]:
		if str(content().data.nodes.get(n, {}).get("kind", "")) == "start":
			return ["node %s is a start" % n]
	var el: Dictionary = b.get("elements", {}) if b.get("elements") is Dictionary else {}
	for k in el:
		if not (cb["nodes"] as Array).has(str(k)):
			return ["element pick for node %s that is not allocated" % k]
		if not is_element_node(str(k)):
			return ["node %s has no element to pick" % k]
		if not Vocab.PICKABLE.has(str(el[k])):
			return ["element %s is not one of %s" % [el[k], Vocab.PICKABLE]]
	var missing := missing_elements(cb["nodes"], el)
	if not missing.is_empty():
		return ["element node %s needs an element (fire / frost / storm / blight / neutral)" % missing[0]]
	var sheet := compile(cb, class_id, level, weapon)
	var out: Array = []
	for e in sheet.get("errors", []):
		out.append(str(e))
	for u in sheet.get("unmet", []):
		var t := str(u)
		if t.begins_with("weapon %s band" % weapon):
			continue
		out.append(t)
	return out


## The weapon family the card holds in a profile (worn weapon's catalog weapon_type), else the build card's default weapon.
static func weapon_of(profile, class_id: String) -> String:
	if profile != null and profile.has_method("loadout_of"):
		var worn = profile.loadout_of(class_id)
		var w = worn.item_at("weapon", 0) if worn != null else null
		if w != null and str(w.weapon_type) != "":
			return str(w.weapon_type)
	return str(content().data.cards.get(build_card_of(class_id), {}).get("default_weapon", ""))  # (= the class weapon for all 4 cards)


# ------------------------------------------------------------------------------------------------ questions the screen asks
## Rule flags of an allocation (sim_procs.json flags of the allocated nodes): max_skills, extra_rune, rune_req_less ...
static func flags_of(nodes: Array) -> Dictionary:
	var out := {}
	for id in nodes:
		var p: Dictionary = content().procs.get(str(id), {})
		if str(p.get("sim", "full")) == "pending":
			continue
		for f in p.get("flags", {}):
			out[f] = p["flags"][f]
	return out


## Attributes the allocation gives, Heart counted as Weight under Heart of the Wall (compile_hero eff_attrs).
static func attributes(nodes: Array) -> Dictionary:
	var a := PassiveTree.attributes_of(content().data, nodes)
	if flags_of(nodes).has("weight_as_heart"):
		a["heart"] = maxi(int(a.get("heart", 0)), int(a.get("weight", 0)))
	return a


## Points spent (allocated nodes; the start is free).
static func spent(b: Dictionary) -> int:
	return (b.get("nodes", []) as Array).size()


## The shortest path of new nodes from the allocation (plus start) to `node`, nearest first; [] when unreachable or
## already allocated.
static func path_to(b: Dictionary, class_id: String, node: String) -> Array:
	var data = content().data
	var start := start_of(class_id)
	var have: Array = (b.get("nodes", []) as Array).duplicate()
	if have.has(node) or node == start or not data.nodes.has(node):
		return []
	have.append(start)
	var bfs := PassiveTree.distances(data, have)
	if not bfs["dist"].has(node):
		return []
	var path: Array = []
	var cur := node
	while not have.has(cur):
		path.push_front(cur)
		cur = str(bfs["parent"][cur])
	return path


## {} when `node` (and the path to it) can be allocated, else {key, args}: start / other_start / allocated /
## unreachable / points (needs, has).
static func allocate_problem(b: Dictionary, class_id: String, level: int, node: String) -> Dictionary:
	var data = content().data
	if not data.nodes.has(node):
		return {"key": "unknown", "args": []}
	if node == start_of(class_id):
		return {"key": "start", "args": []}
	if str(data.nodes[node]["kind"]) == "start":
		return {"key": "other_start", "args": []}
	if (b.get("nodes", []) as Array).has(node):
		return {"key": "allocated", "args": []}
	var path := path_to(b, class_id, node)
	if path.is_empty():
		return {"key": "unreachable", "args": []}
	var left := points_at(level) - spent(b)
	if path.size() > left:
		return {"key": "points", "args": [path.size(), left]}
	return {}


## The build with `node` (and the path to it) allocated, rune tiers lowered to what the hero now meets. `picks` =
## {node id: element} for the chosen element nodes on that path (Boss 2026-12-09: the player picks when allocating);
## `element` = the pick for every chosen node of the path that `picks` does not name ("" = none: problems() refuses it).
static func with_node(b: Dictionary, class_id: String, level: int, node: String, element: String = "", picks: Dictionary = {}) -> Dictionary:
	var out := b.duplicate(true)
	var nodes: Array = out["nodes"]
	var path := path_to(b, class_id, node)
	nodes.append_array(path)
	nodes.sort()
	var el := elements_of(out)
	for n in path:
		if is_element_node(str(n)):
			var pick := str(picks.get(n, element))
			if Vocab.PICKABLE.has(pick):
				el[n] = pick
	if not el.is_empty():
		out["elements"] = el
	return fit_tiers(out, level)


## The chosen element nodes a click on `node` would allocate (the path, nearest first): the screen asks one pick each.
static func element_nodes_on_path(b: Dictionary, class_id: String, node: String) -> Array:
	return path_to(b, class_id, node).filter(func(n): return is_element_node(str(n)))


## {} when `node` can be refunded, else {key, args}: not_allocated / disconnects (count) / skill_attr (skill name,
## attribute, need) / rune_attr (rune name ...): a refund never leaves another node loose or a chosen skill unusable.
static func refund_problem(b: Dictionary, class_id: String, level: int, node: String) -> Dictionary:
	var nodes: Array = b.get("nodes", [])
	if not nodes.has(node):
		return {"key": "not_allocated", "args": []}
	var rest: Array = nodes.filter(func(n): return n != node)
	var why := PassiveTree.check_allocation(content().data, start_of(class_id), rest, MAX_NODES)
	if why != "":
		var loose := _loose_count(rest, class_id)
		return {"key": "disconnects", "args": [loose]}
	var after := attributes(rest)
	var flags := flags_of(rest)
	for s in b.get("skills", []):
		var d: Dictionary = content().skills.get(str(s["id"]), {})
		for a in d.get("attr_req", {}):
			if int(after.get(a, 0)) < int(d["attr_req"][a]) and int(attributes(nodes).get(a, 0)) >= int(d["attr_req"][a]):
				return {"key": "skill_attr", "args": [str(d.get("name", s["id"])), str(a), int(d["attr_req"][a])]}
		for r in s.get("runes", []):
			var rd: Dictionary = content().runes.get(str(r["id"]), {})
			if bool(rd.get("legend", false)):
				for pair in [["attr", 30], ["attr2", 15]]:
					var a := str(rd.get(pair[0], ""))
					if int(after.get(a, 0)) < int(pair[1]) and int(attributes(nodes).get(a, 0)) >= int(pair[1]):
						return {"key": "rune_attr", "args": [str(rd.get("name", r["id"])), a, int(pair[1])]}
	if flags_of(nodes).has("extra_rune") and not flags.has("extra_rune"):
		for s in b.get("skills", []):
			if (s.get("runes", []) as Array).size() > mini(3, int(level_rules(level)["sockets"])):
				return {"key": "extra_rune", "args": [str(content().skills.get(str(s["id"]), {}).get("name", s["id"]))]}
	return {}


static func _loose_count(rest: Array, class_id: String) -> int:
	var data = content().data
	var start := start_of(class_id)
	var chosen := {}
	for n in rest:
		chosen[n] = true
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var cur = queue.pop_front()
		for nb in data.edges[cur]:
			if chosen.has(nb) and not seen.has(nb):
				seen[nb] = true
				queue.append(nb)
	return rest.size() - (seen.size() - 1)


## The build with `node` refunded (rune tiers lowered to what the hero still meets).
static func without_node(b: Dictionary, level: int, node: String) -> Dictionary:
	var out := b.duplicate(true)
	out["nodes"] = (out["nodes"] as Array).filter(func(n): return n != node)
	var el := elements_of(out)
	el.erase(node)  # a refund frees the pick (re-pick on the next allocation)
	if el.is_empty():
		out.erase("elements")
	else:
		out["elements"] = el
	return fit_tiers(out, level)


## The highest tier of rune `rune_id` the build's tree and the level allow (Legend runes are tier 1).
static func best_tier(nodes: Array, level: int, rune_id: String) -> int:
	var rd: Dictionary = content().runes.get(rune_id, {})
	if rd.is_empty() or bool(rd.get("legend", false)):
		return 1
	var cap := int(level_rules(level)["tier_cap"])
	return mini(cap, content().rune_tier(rd, attributes(nodes), flags_of(nodes), 3))


## Every rune at the tier it can have: kept when allowed, else lowered to the best allowed (never raised).
static func fit_tiers(b: Dictionary, level: int) -> Dictionary:
	for s in b.get("skills", []):
		for r in s.get("runes", []):
			r["tier"] = mini(int(r["tier"]), best_tier(b["nodes"], level, str(r["id"])))
	return b


## {} when skill `skill_id` can go into the build (as a new skill), else {key, args}: unknown / chosen / full (max) /
## weapon (needed kit tag) / attr (attribute, need, has).
static func skill_problem(b: Dictionary, class_id: String, weapon: String, skill_id: String, replacing: int = -1) -> Dictionary:
	var c = content()
	var d: Dictionary = c.skills.get(skill_id, {})
	if d.is_empty():
		return {"key": "unknown", "args": []}
	var skills: Array = b.get("skills", [])
	for i in skills.size():
		if str(skills[i]["id"]) == skill_id and i != replacing:
			return {"key": "chosen", "args": []}
	var max_s := int(flags_of(b.get("nodes", [])).get("max_skills", MAX_SKILLS))
	if replacing < 0 and skills.size() >= max_s:
		return {"key": "full", "args": [max_s]}
	var why := weapon_problem(weapon, skill_id)
	if not why.is_empty():
		return why
	var attrs := attributes(b.get("nodes", []))
	for a in d.get("attr_req", {}):
		if int(attrs.get(a, 0)) < int(d["attr_req"][a]):
			return {"key": "attr", "args": [str(a), int(d["attr_req"][a]), int(attrs.get(a, 0))]}
	return {}


## {} when weapon family `weapon` can use skill `skill_id`, else {key: "weapon", args: [needed kit tag]}.
static func weapon_problem(weapon: String, skill_id: String) -> Dictionary:
	var d: Dictionary = content().skills.get(skill_id, {})
	var req := str(d.get("requires", "none"))
	if req == "none" or req == "weapon" or content().kit_of(weapon).has(req):
		return {}
	return {"key": "weapon", "args": [req]}


## The skill's tags after its weapon and the runes before `upto` (sim compile, rune order), for rune fit checks.
static func skill_tags(b: Dictionary, class_id: String, level: int, weapon: String, index: int) -> Array:
	var s: Dictionary = b["skills"][index]
	var sheet := compile({"nodes": b.get("nodes", []), "skills": [s]}, class_id, level, weapon)
	for cs in sheet.get("skills", []):
		return cs["tags"]
	return []


## {} when rune `rune_id` can go on skill `index` (a new socket, or replacing socket `replacing`), else {key, args}:
## unknown / chosen / category (category) / sockets (count) / kit (kit tag) / tags (needs text) / legend (attr, need) /
## ink (need, left).
static func rune_problem(b: Dictionary, class_id: String, level: int, weapon: String, index: int, rune_id: String, replacing: int = -1) -> Dictionary:
	var c = content()
	var rd: Dictionary = c.runes.get(rune_id, {})
	if rd.is_empty() or index < 0 or index >= (b.get("skills", []) as Array).size():
		return {"key": "unknown", "args": []}
	var s: Dictionary = b["skills"][index]
	var runes: Array = s.get("runes", [])
	for i in runes.size():
		if i == replacing:
			continue
		var other: Dictionary = c.runes.get(str(runes[i]["id"]), {})
		if str(runes[i]["id"]) == rune_id:
			return {"key": "chosen", "args": []}
		if str(other.get("category", "")) == str(rd["category"]):
			return {"key": "category", "args": [str(rd["category"])]}
	var extra := 1 if flags_of(b.get("nodes", [])).has("extra_rune") else 0
	var sockets := mini(3, int(level_rules(level)["sockets"])) + extra
	if replacing < 0 and runes.size() >= sockets:
		return {"key": "sockets", "args": [sockets]}
	# fit against the skill as the other runes leave it (the sim re-checks needs after each rune in stage order)
	var trial := b.duplicate(true)
	var list: Array = trial["skills"][index]["runes"]
	if replacing >= 0:
		list.remove_at(replacing)
	list.append({"id": rune_id, "tier": 1})
	var sheet := compile({"nodes": trial["nodes"], "skills": [trial["skills"][index]]}, class_id, level, weapon)
	for e in sheet.get("errors", []):
		var t := str(e)
		if t.contains("rune %s" % rune_id):
			if rd.has("needs_kit") and t.contains("needs a "):
				return {"key": "kit", "args": [str(rd["needs_kit"])]}
			return {"key": "tags", "args": [_needs_text(rd)]}
	if bool(rd.get("legend", false)):
		var attrs := attributes(b.get("nodes", []))
		for pair in [["attr", 30], ["attr2", 15]]:
			var a := str(rd.get(pair[0], ""))
			if int(attrs.get(a, 0)) < int(pair[1]):
				return {"key": "legend", "args": [a, int(pair[1])]}
	var left := ink_cap(b, class_id, level, weapon) - ink_used(b) + (int(c.runes.get(str(runes[replacing]["id"]), {}).get("ink", 1)) if replacing >= 0 else 0)
	if int(rd.get("ink", 1)) > left:
		return {"key": "ink", "args": [int(rd.get("ink", 1)), left]}
	return {}


static func _needs_text(rd: Dictionary) -> String:
	var parts: Array = []
	if not (rd.get("needs_any", []) as Array).is_empty():
		parts.append(" / ".join(rd["needs_any"]))
	for t in rd.get("needs_all", []):
		parts.append(str(t))
	for t in rd.get("needs_none", []):
		parts.append("not " + str(t))
	return ", ".join(parts)


## Ink the runes use.
static func ink_used(b: Dictionary) -> int:
	var n := 0
	for s in b.get("skills", []):
		for r in s.get("runes", []):
			n += int(content().runes.get(str(r["id"]), {}).get("ink", 1))
	return n


## Ink cap: the level's cap + tree Ink nodes.
static func ink_cap(b: Dictionary, _class_id: String, level: int, _weapon: String) -> int:
	var cap := int(level_rules(level)["ink_cap"])
	for m in PassiveTree.mods_of(content().data, b.get("nodes", []), elements_of(b)):
		if str(m.get("stat", "")) == "ink":
			cap += int(m.get("value", 0))
	return cap


## The build cut down until problems() is empty for this level and weapon: tiers lowered, skills the weapon or the
## attributes no longer allow dropped, then runes re-added one by one in order while each still fits (sockets, one per
## category, fit, Legend attributes, Ink). Used when a change removes support (tree reset) so the rest is kept.
static func trimmed(b: Dictionary, class_id: String, level: int, weapon: String) -> Dictionary:
	var out := fit_tiers(canonical(b), level)
	var attrs := attributes(out["nodes"])
	var max_s := int(flags_of(out["nodes"]).get("max_skills", MAX_SKILLS))
	var skills: Array = []
	for s in out["skills"]:
		if skills.size() >= max_s or content().skills.get(str(s["id"]), {}).is_empty() or not weapon_problem(weapon, str(s["id"])).is_empty():
			continue
		var ok := true
		var d: Dictionary = content().skills[str(s["id"])]
		for a in d.get("attr_req", {}):
			if int(attrs.get(a, 0)) < int(d["attr_req"][a]):
				ok = false
		if ok:
			skills.append({"id": str(s["id"]), "runes": s["runes"]})
	var result := {"nodes": out["nodes"], "skills": skills.map(func(s): return {"id": s["id"], "runes": []})}
	if out.has("elements"):
		result["elements"] = (out["elements"] as Dictionary).duplicate()
	for i in skills.size():
		for r in skills[i]["runes"]:
			if rune_problem(result, class_id, level, weapon, i, str(r["id"])).is_empty():
				result["skills"][i]["runes"].append({"id": str(r["id"]), "tier": int(r["tier"])})
	return result
