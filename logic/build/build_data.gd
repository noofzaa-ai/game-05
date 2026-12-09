extends RefCounted
## Loads and strictly validates the build system data folder (default res://data/build/, docs/adr/0002-build-system.md):
##   rules.json  damage model v2 constants + the element list, caps, rune/trigger rules
##   tags.json   the closed tag list (every tag a skill, rune, mod or tree node may name)
##   kits.json   weapon family (catalog weapon_type) -> kit tags
##   cards.json  the 4 hero cards: tree start node, default weapon family, default outfit
##   skills.json skill definitions        runes.json runes        tree.json round tree nodes + edges
## Strict: an unknown key, word, tag, stat, op, id or a wrong value type is a load error in `errors` (the project rule:
## bad data fails at load, never at fight time). Keys starting with "_" are comments and are ignored.
## Same style as logic/class_skills/skill_data.gd: load_from(folder) -> data with `errors`.
## Pure rules: no nodes, no client, no GameState.

const Vocab := preload("res://logic/build/vocab.gd")
const DEFAULT_DIR := "res://data/build/"
const FILES: Array[String] = ["rules", "tags", "kits", "cards", "skills", "runes", "tree"]

const RULE_KEYS := {
	"damage": ["types", "default_set", "base_crit_rate", "base_crit_damage", "crit_rate_max", "pen_knee",
		"pen_slope", "pen_offset", "a_cap", "pair_floor", "min_damage"],
	"skills": ["max_runes_per_skill", "cooldown_floor_s", "cooldown_floor_mul", "chain_falloff", "triggered_more",
		"min_trigger_interval_s", "ticks_per_second", "caps"],
	"caps": ["hits_per_cast", "projectiles_per_cast"],
}
const SKILL_KEYS: Array[String] = ["name", "requires", "tags", "delivery", "payload", "buff", "cooldown"]
const PAYLOAD_KEYS: Array[String] = ["power", "split", "ailments"]
const BUFF_KEYS: Array[String] = ["mods", "shield", "heal"]
const RUNE_KEYS: Array[String] = ["name", "category", "ink", "needs_any", "needs_all", "needs_none", "ops", "mods"]
const NODE_KEYS: Array[String] = ["kind", "axis", "name", "mods", "region", "axes", "cluster", "role", "attributes",
	"choice", "text", "consumes", "produces", "weapons", "grip", "requires", "price", "loop", "pos", "polar", "radius"]
const REGION_KEYS: Array[String] = ["kind", "name", "axes", "card", "links"]
## Weapon families a grip node may name: kits.json families + the later kits (phase1_plan.md Q6; no catalog item yet).
const LATER_WEAPONS: Array[String] = ["dagger", "spear", "hammer", "tome"]
## The Phase 0 20-node test tree, kept for the skill/loadout tests (load_from(folder, TEST_TREE)).
const TEST_TREE := "tree_test"
const CARD_KEYS: Array[String] = ["name", "start", "default_weapon", "default_outfit", "starter_skills"]

static var _default = null

var rules: Dictionary = {}
var types: Array = []  ## the element list (rules.damage.types) in processing/conversion order; [0] is always neutral
var tags: Array = []
var kits: Dictionary = {}  ## weapon family -> [kit tags]
var cards: Dictionary = {}
var skills: Dictionary = {}
var runes: Dictionary = {}
var nodes: Dictionary = {}  ## tree node id -> node
var edges: Dictionary = {}  ## tree node id -> [neighbour ids] (sorted)
var regions: Dictionary = {}  ## tree region id -> {kind, name, axes, card?, links?} (full tree only)
var tree_meta: Dictionary = {}
var errors: Array[String] = []


static func load_default():
	if _default == null:
		_default = load_from(DEFAULT_DIR)
	return _default


## tree_file: the tree json name without extension ("tree" = the 543-node tree, TEST_TREE = the Phase 0 test tree).
static func load_from(folder: String, tree_file: String = "tree"):
	var raw := {}
	var data = new()
	for name in FILES:
		var path := folder.path_join((tree_file if name == "tree" else name) + ".json")
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if not parsed is Dictionary:
			data.errors.append("%s is missing or not valid JSON" % path)
			parsed = {}
		raw[name] = parsed
	data.parse(raw)
	return data


## raw: {rules, tags, kits, cards, skills, runes, tree} as parsed JSON dictionaries.
func parse(raw: Dictionary) -> void:
	_parse_rules(raw.get("rules", {}))
	_parse_tags(raw.get("tags", {}))
	_parse_kits(raw.get("kits", {}))
	_parse_skills(raw.get("skills", {}))
	_parse_runes(raw.get("runes", {}))
	_parse_tree(raw.get("tree", {}))
	_parse_cards(raw.get("cards", {}))


func damage_rules() -> Dictionary:
	return rules.get("damage", {})


## The skills block plus `types`, so skill_build.gd resolves element tags from the data list too.
func skill_rules() -> Dictionary:
	var r: Dictionary = (rules.get("skills", {}) as Dictionary).duplicate()
	r["types"] = types
	r["default_set"] = str(rules.get("damage", {}).get("default_set", "physical"))
	return r


## The kit tags of a weapon family ([] for none/unknown).
func kit_of(weapon_family: String) -> Array:
	return kits.get(weapon_family, [])


# --- rules / tags / kits ---------------------------------------------------------------------------------------------

func _parse_rules(raw: Dictionary) -> void:
	_keys(raw, ["damage", "skills"], "rules", true)
	for block in ["damage", "skills"]:
		var b = raw.get(block)
		if not b is Dictionary:
			errors.append("rules.%s is missing" % block)
			continue
		_keys(b, RULE_KEYS[block], "rules." + block, true)
		for key in RULE_KEYS[block]:
			if key in ["caps", "types", "default_set"]:
				continue
			if not _is_num(b.get(key)):
				errors.append("rules.%s.%s must be a number" % [block, key])
	var caps = raw.get("skills", {}).get("caps")
	if caps is Dictionary:
		_keys(caps, RULE_KEYS["caps"], "rules.skills.caps", true)
		for key in RULE_KEYS["caps"]:
			if not _is_num(caps.get(key)) or float(caps.get(key, 0)) < 1:
				errors.append("rules.skills.caps.%s must be a number >= 1" % key)
	else:
		errors.append("rules.skills.caps is missing")
	rules = raw.duplicate(true)
	_check_damage_rules(raw.get("damage", {}))


## Damage model v2 rules: the element list, the set choice words, a continuous pair-A knee, a sane floor and cap.
func _check_damage_rules(d) -> void:
	if not d is Dictionary:
		return
	var list = d.get("types")
	if not list is Array or list.is_empty() or str(list[0]) != Vocab.NEUTRAL:
		errors.append("rules.damage.types must be a list starting with %s" % Vocab.NEUTRAL)
	else:
		for t in list:
			if not t is String or t == "" or types.has(t) or Vocab.SETS.has(t):
				errors.append("rules.damage.types has a bad or repeated element %s" % [t])
				continue
			types.append(t)
	if not Vocab.SETS.has(str(d.get("default_set", ""))):
		errors.append("rules.damage.default_set must be one of %s" % [Vocab.SET_ORDER])
	if _is_num(d.get("pen_knee")) and _is_num(d.get("pen_slope")) and _is_num(d.get("pen_offset")):
		var knee := float(d["pen_knee"])
		if absf((knee + 1.0) - (knee * float(d["pen_slope"]) + float(d["pen_offset"]))) > 0.0001:
			errors.append("rules.damage: pair A must be continuous at the knee (knee + 1 = knee x slope + offset)")
	if _is_num(d.get("pair_floor")) and (float(d["pair_floor"]) <= 0.0 or float(d["pair_floor"]) > 1.0):
		errors.append("rules.damage.pair_floor must be in (0, 1]")
	if _is_num(d.get("a_cap")) and _is_num(d.get("pair_floor")) and float(d["a_cap"]) > 0.0 and float(d["a_cap"]) < float(d["pair_floor"]):
		errors.append("rules.damage.a_cap must be above pair_floor (or <= 0 for no cap)")


func _parse_tags(raw: Dictionary) -> void:
	_keys(raw, ["tags"], "tags", true)
	var list = raw.get("tags")
	if not list is Array or list.is_empty():
		errors.append("tags.tags must be a non-empty list")
		return
	for t in list:
		if not t is String or t == "" or tags.has(t):
			errors.append("tags.tags has a bad or repeated tag %s" % [t])
			continue
		tags.append(t)
	for t in types + Vocab.DERIVED_TAGS:
		if not tags.has(t):
			errors.append("tags.tags must list the built-in tag %s" % t)


func _parse_kits(raw: Dictionary) -> void:
	_keys(raw, ["families"], "kits", true)
	var fam = raw.get("families")
	if not fam is Dictionary or fam.is_empty():
		errors.append("kits.families must be a non-empty object")
		return
	for family in fam:
		var list = fam[family]
		if not list is Array or list.is_empty():
			errors.append("kits.families.%s must be a non-empty list" % family)
			continue
		for t in list:
			if not Vocab.KIT_TAGS.has(str(t)):
				errors.append("kits.families.%s: unknown kit tag %s" % [family, t])
		kits[str(family)] = (list as Array).duplicate()


# --- skills ----------------------------------------------------------------------------------------------------------

func _parse_skills(raw: Dictionary) -> void:
	_keys(raw, ["skills"], "skills", true)
	var all = raw.get("skills")
	if not all is Dictionary or all.is_empty():
		errors.append("skills.skills must be a non-empty object")
		return
	for id in all:
		var label := "skills.%s" % id
		var s = all[id]
		if not s is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(s, SKILL_KEYS, label)
		if not s.get("name") is String:
			errors.append("%s.name must be text" % label)
		if not Vocab.REQUIRES.has(str(s.get("requires", ""))):
			errors.append("%s.requires '%s' is unknown" % [label, s.get("requires", "")])
		_check_tags(s.get("tags"), label + ".tags", false)
		for t in s.get("tags", []):
			if types.has(str(t)) or Vocab.DERIVED_TAGS.has(str(t)):
				errors.append("%s.tags: %s is derived from the payload, do not author it" % [label, t])
		if not _is_num(s.get("cooldown")) or float(s.get("cooldown", 0)) < 0:
			errors.append("%s.cooldown must be a number >= 0" % label)
		var dtype := _check_delivery(s.get("delivery"), label + ".delivery")
		var has_payload: bool = s.has("payload")
		if has_payload:
			_check_payload(s["payload"], label + ".payload")
		if s.has("buff"):
			_check_buff(s["buff"], label + ".buff")
		if Vocab.BUFF_DELIVERIES.has(dtype):
			if has_payload:
				errors.append("%s: a %s skill cannot have a damage payload" % [label, dtype])
			if not s.has("buff"):
				errors.append("%s: a %s skill needs a buff" % [label, dtype])
		elif dtype != "" and not has_payload:
			errors.append("%s: a %s skill needs a payload" % [label, dtype])
		skills[str(id)] = (s as Dictionary).duplicate(true)


## Returns the delivery type ("" when invalid).
func _check_delivery(d, label: String) -> String:
	if not d is Dictionary:
		errors.append("%s must be an object" % label)
		return ""
	var type := str(d.get("type", ""))
	if not Vocab.DELIVERIES.has(type):
		errors.append("%s.type '%s' is unknown" % [label, type])
		return ""
	var spec: Dictionary = Vocab.DELIVERIES[type]
	_keys(d, ["type"] + spec["required"] + spec["optional"], label)
	for key in spec["required"]:
		if not _is_num(d.get(key)) or float(d.get(key, 0)) <= 0:
			errors.append("%s.%s must be a number > 0" % [label, key])
	for key in spec["optional"]:
		if d.has(key) and (not _is_num(d[key]) or float(d[key]) < 0):
			errors.append("%s.%s must be a number >= 0" % [label, key])
	return type


func _check_payload(p, label: String) -> void:
	if not p is Dictionary:
		errors.append("%s must be an object" % label)
		return
	_keys(p, PAYLOAD_KEYS, label)
	if not _is_num(p.get("power")) or float(p.get("power", 0)) <= 0:
		errors.append("%s.power must be a number > 0" % label)
	var split = p.get("split", {Vocab.NEUTRAL: 1.0})
	if not split is Dictionary or split.is_empty():
		errors.append("%s.split must be an object" % label)
	else:
		var total := 0.0
		for t in split:
			if not types.has(str(t)):
				errors.append("%s.split: unknown element %s" % [label, t])
			elif not _is_num(split[t]) or float(split[t]) < 0:
				errors.append("%s.split.%s must be a number >= 0" % [label, t])
			else:
				total += float(split[t])
		if absf(total - 1.0) > 0.001:
			errors.append("%s.split must add up to 1 (%s)" % [label, total])
	for a in p.get("ailments", []):
		_check_ailment(a, label + ".ailments")


func _check_ailment(a, label: String) -> void:
	if not a is Dictionary:
		errors.append("%s entry must be an object" % label)
		return
	_keys(a, ["type", "chance", "value"], label)
	if not Vocab.AILMENTS.has(str(a.get("type", ""))):
		errors.append("%s: unknown ailment %s" % [label, a.get("type", "")])
	for key in ["chance", "value"]:
		if not _is_num(a.get(key)) or float(a.get(key, 0)) < 0:
			errors.append("%s.%s must be a number >= 0" % [label, key])


func _check_buff(b, label: String) -> void:
	if not b is Dictionary:
		errors.append("%s must be an object" % label)
		return
	_keys(b, BUFF_KEYS, label)
	_check_mods(b.get("mods", []), label + ".mods")
	for key in ["shield", "heal"]:
		if b.has(key) and (not _is_num(b[key]) or float(b[key]) < 0):
			errors.append("%s.%s must be a number >= 0" % [label, key])


# --- runes -----------------------------------------------------------------------------------------------------------

func _parse_runes(raw: Dictionary) -> void:
	_keys(raw, ["runes"], "runes", true)
	var all = raw.get("runes")
	if not all is Dictionary or all.is_empty():
		errors.append("runes.runes must be a non-empty object")
		return
	for id in all:
		var label := "runes.%s" % id
		var r = all[id]
		if not r is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(r, RUNE_KEYS, label)
		var category := str(r.get("category", ""))
		if not Vocab.RUNE_CATEGORIES.has(category):
			errors.append("%s.category '%s' is unknown" % [label, category])
		if not _is_num(r.get("ink")) or int(r.get("ink", 0)) < 1 or int(r.get("ink", 0)) > 3:
			errors.append("%s.ink must be 1-3" % label)
		for key in ["needs_any", "needs_all", "needs_none"]:
			if r.has(key):
				_check_tags(r[key], "%s.%s" % [label, key], true)
		var ops = r.get("ops", [])
		if not ops is Array:
			errors.append("%s.ops must be a list" % label)
			ops = []
		for op in ops:
			_check_op(op, category, label + ".ops")
		_check_mods(r.get("mods", []), label + ".mods")
		if ops.is_empty() and r.get("mods", []).is_empty():
			errors.append("%s does nothing (no ops, no mods)" % label)
		runes[str(id)] = (r as Dictionary).duplicate(true)


func _check_op(op, category: String, label: String) -> void:
	if not op is Dictionary:
		errors.append("%s entry must be an object" % label)
		return
	var name := str(op.get("op", ""))
	if not Vocab.OPS.has(name):
		errors.append("%s: unknown op %s" % [label, name])
		return
	var spec: Dictionary = Vocab.OPS[name]
	if category != "" and not spec["categories"].has(category):
		errors.append("%s: op %s is not allowed on a %s rune" % [label, name, category])
	var fields: Dictionary = spec["fields"]
	_keys(op, ["op"] + fields.keys(), "%s.%s" % [label, name])
	if name == "weapon_part" and (not _is_num(op.get("power")) or float(op.get("power", 0)) <= 0):
		errors.append("%s.weapon_part.power must be > 0" % label)
	for field in fields:
		var v = op.get(field)
		var where := "%s.%s.%s" % [label, name, field]
		match str(fields[field]):
			"int":
				if not _is_num(v) or float(v) != floorf(float(v)) or int(v) < 1:
					errors.append("%s must be a whole number >= 1" % where)
			"num":
				if not _is_num(v):
					errors.append("%s must be a number" % where)
			"tags":
				_check_tags(v, where, false)
			"delivery":
				if not Vocab.DELIVERIES.has(str(v)):
					errors.append("%s: unknown delivery %s" % [where, v])
			"params":
				var d = (v as Dictionary).duplicate() if v is Dictionary else {}
				d["type"] = str(op.get("delivery", ""))
				if Vocab.DELIVERIES.has(d["type"]):
					_check_delivery(d, where)
			"ailment":
				if not Vocab.AILMENTS.has(str(v)):
					errors.append("%s: unknown ailment %s" % [where, v])
			"event":
				if not Vocab.TRIGGER_EVENTS.has(str(v)):
					errors.append("%s: unknown trigger event %s" % [where, v])
			"kit":
				if not Vocab.KIT_TAGS.has(str(v)):
					errors.append("%s: unknown kit tag %s" % [where, v])


# --- mods ------------------------------------------------------------------------------------------------------------

func _check_mods(list, label: String) -> void:
	if not list is Array:
		errors.append("%s must be a list" % label)
		return
	for mod in list:
		check_mod(mod, label)


func check_mod(mod, label: String) -> void:
	if not mod is Dictionary:
		errors.append("%s entry must be an object" % label)
		return
	var stat := str(mod.get("stat", ""))
	var where := "%s(%s)" % [label, stat]
	if not Vocab.STATS.has(stat):
		errors.append("%s: unknown stat %s" % [label, stat])
		return
	_keys(mod, Vocab.MOD_FIELDS + ["against"], where)
	if mod.has("ailment") and (stat != "status_resist" or not Vocab.AILMENTS.has(str(mod["ailment"]))):
		errors.append("%s.ailment: only status_resist may name one, and it must be a known ailment" % where)
	if not _is_num(mod.get("value")):
		errors.append("%s.value must be a number" % where)
	for key in ["tags", "not_tags"]:
		if mod.has(key):
			_check_tags(mod[key], "%s.%s" % [where, key], true)
	if mod.has("against"):
		if not mod["against"] is Array:
			errors.append("%s.against must be a list" % where)
		else:
			for t in mod["against"]:
				if not tags.has(str(t)) and not Vocab.HOOK_ENEMY_STATES.has(str(t)):
					errors.append("%s.against: unknown tag or enemy state %s" % [where, t])
	for key in ["while", "kit"]:
		if not mod.has(key):
			continue
		var allowed: Array = Vocab.HOOK_HERO_STATES if key == "while" else Vocab.KIT_TAGS
		if not mod[key] is Array or mod[key].is_empty():
			errors.append("%s.%s must be a non-empty list" % [where, key])
			continue
		for t in mod[key]:
			if not allowed.has(str(t)):
				errors.append("%s.%s: unknown word %s" % [where, key, t])
	if stat == "stat_as":
		if mod.has("kind") or mod.has("type"):
			errors.append("%s: stat_as takes from/to/value only" % where)
		var sf := str(mod.get("from", ""))
		var st := str(mod.get("to", ""))
		if not Vocab.SHARE_STATS.has(sf) or not Vocab.SHARE_STATS.has(st) or sf == st:
			errors.append("%s: stat_as from/to must be two different stats of %s" % [where, Vocab.SHARE_STATS])
		if _is_num(mod.get("value")) and (float(mod["value"]) <= 0 or float(mod["value"]) > 1):
			errors.append("%s.value must be in (0, 1]" % where)
		return
	if stat == "convert" or stat == "gain_as":
		if mod.has("kind"):
			errors.append("%s: %s takes no kind" % [where, stat])
		var from := str(mod.get("from", ""))
		var to := str(mod.get("to", ""))
		if not types.has(to):
			errors.append("%s.to: unknown element %s" % [where, to])
		if stat == "gain_as" or mod.has("from"):
			if not types.has(from):
				errors.append("%s.from: unknown element %s" % [where, from])
			elif stat == "convert" and types.find(to) <= types.find(from):
				errors.append("%s: conversion must go forward (%s -> %s); order is %s" % [where, from, to, types])
		if _is_num(mod.get("value")) and (float(mod["value"]) < 0 or (stat == "convert" and float(mod["value"]) > 1)):
			errors.append("%s.value out of range" % where)
		return
	if mod.has("from") or mod.has("to"):
		errors.append("%s: from/to only belong to convert/gain_as" % where)
	var kind := str(mod.get("kind", ""))
	if not (Vocab.STATS[stat] as Array).has(kind):
		errors.append("%s: kind '%s' not allowed (allowed %s)" % [where, kind, Vocab.STATS[stat]])
	if Vocab.TYPED_STATS.has(stat):
		var t := str(mod.get("type", ""))
		# Boss 2026-12-09: a TREE node's element damage may be `chosen` (the player picks the element when allocating)
		var chosen_ok := t == Vocab.CHOSEN and stat == "element_bonus" and label.begins_with("tree.nodes.")
		# element_bonus may name neutral (a C element, Boss 2026-12-09); element_resist may too
		if not chosen_ok and not types.has(t):
			errors.append("%s.type: must be an element (not %s)%s: %s" % [where, Vocab.NEUTRAL, " or chosen (tree element damage only)" if stat == "element_bonus" else "", mod.get("type", "")])
	elif mod.has("type"):
		errors.append("%s: type only belongs to %s" % [where, Vocab.TYPED_STATS])


# --- tree ------------------------------------------------------------------------------------------------------------

func _parse_tree(raw: Dictionary) -> void:
	_keys(raw, ["nodes", "edges", "meta", "regions"], "tree")
	for key in ["nodes", "edges"]:
		if not raw.has(key):
			errors.append("tree: missing key '%s'" % key)
	var regs = raw.get("regions", {})
	if regs is Dictionary:
		for rid in regs:
			var r = regs[rid]
			var where := "tree.regions.%s" % rid
			if not r is Dictionary:
				errors.append("%s must be an object" % where)
				continue
			_keys(r, REGION_KEYS, where)
			if not Vocab.REGION_KINDS.has(str(r.get("kind", ""))):
				errors.append("%s.kind '%s' is unknown" % [where, r.get("kind", "")])
			for a in r.get("axes", []):
				if not Vocab.AXES.has(str(a)):
					errors.append("%s.axes: unknown axis %s" % [where, a])
			regions[str(rid)] = (r as Dictionary).duplicate(true)
	else:
		errors.append("tree.regions must be an object")
	tree_meta = (raw.get("meta", {}) as Dictionary).duplicate(true) if raw.get("meta", {}) is Dictionary else {}
	var all = raw.get("nodes")
	if not all is Dictionary or all.is_empty():
		errors.append("tree.nodes must be a non-empty object")
		return
	for id in all:
		var label := "tree.nodes.%s" % id
		var n = all[id]
		if not n is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(n, NODE_KEYS, label)
		var kind := str(n.get("kind", ""))
		if not Vocab.NODE_KINDS.has(kind):
			errors.append("%s.kind '%s' is unknown" % [label, kind])
		if n.has("axis") and not Vocab.AXES.has(str(n["axis"])):
			errors.append("%s.axis '%s' is unknown" % [label, n["axis"]])
		if kind == "start" and not n.has("axis"):
			errors.append("%s: a start needs an axis" % label)
		_check_mods(n.get("mods", []), label + ".mods")
		if kind == "start" and not n.get("mods", []).is_empty():
			errors.append("%s: a start gives no stats" % label)
		_check_node(n, kind, label)
		nodes[str(id)] = (n as Dictionary).duplicate(true)
		edges[str(id)] = []
	var list = raw.get("edges")
	if not list is Array:
		errors.append("tree.edges must be a list")
		return
	for e in list:
		if not e is Array or e.size() != 2 or not nodes.has(str(e[0])) or not nodes.has(str(e[1])) or str(e[0]) == str(e[1]):
			errors.append("tree.edges: bad edge %s" % [e])
			continue
		var a := str(e[0])
		var b := str(e[1])
		if edges[a].has(b):
			errors.append("tree.edges: repeated edge %s" % [e])
			continue
		edges[a].append(b)
		edges[b].append(a)
	for id in edges:
		edges[id].sort()
	# one connected graph
	if not nodes.is_empty():
		var ids: Array = nodes.keys()
		ids.sort()
		var seen := {ids[0]: true}
		var queue: Array = [ids[0]]
		while not queue.is_empty():
			var cur = queue.pop_front()
			for nb in edges[cur]:
				if not seen.has(nb):
					seen[nb] = true
					queue.append(nb)
		if seen.size() != nodes.size():
			errors.append("tree is not connected (%d of %d nodes reachable)" % [seen.size(), nodes.size()])
	_check_tree_graph()


## Per-node fields of the full tree (all optional for the Phase 0 test tree): region, attributes, hooks, grips, ...
func _check_node(n: Dictionary, kind: String, label: String) -> void:
	if not regions.is_empty() and not regions.has(str(n.get("region", ""))):
		errors.append("%s.region '%s' is unknown" % [label, n.get("region", "")])
	for a in n.get("axes", []):
		if not Vocab.AXES.has(str(a)):
			errors.append("%s.axes: unknown axis %s" % [label, a])
	for key in ["name", "text", "price", "loop", "role", "cluster"]:
		if n.has(key) and not n[key] is String:
			errors.append("%s.%s must be text" % [label, key])
	var attrs = n.get("attributes", {})
	if not attrs is Dictionary:
		errors.append("%s.attributes must be an object" % label)
	else:
		for a in attrs:
			if not Vocab.ATTRIBUTES.values().has(str(a)):
				errors.append("%s.attributes: unknown attribute %s" % [label, a])
			elif not _is_num(attrs[a]) or float(attrs[a]) < 1 or float(attrs[a]) != floorf(float(attrs[a])):
				errors.append("%s.attributes.%s must be a whole number >= 1" % [label, a])
	if n.has("choice"):
		var c = n["choice"]
		if kind != "travel" or not c is Dictionary or not c.get("from") is Array or not _is_num(c.get("value")):
			errors.append("%s.choice: only travel nodes, {from: [attributes], value}" % label)
		else:
			for a in c["from"]:
				if not Vocab.ATTRIBUTES.values().has(str(a)):
					errors.append("%s.choice: unknown attribute %s" % [label, a])
	for key in ["consumes", "produces"]:
		var list = n.get(key, [])
		if not list is Array:
			errors.append("%s.%s must be a list" % [label, key])
			continue
		for h in list:
			if not Vocab.hooks().has(str(h)):
				errors.append("%s.%s: unknown hook %s" % [label, key, h])
	for w in n.get("weapons", []):
		if not kits.has(str(w)) and not LATER_WEAPONS.has(str(w)):
			errors.append("%s.weapons: unknown weapon family %s" % [label, w])
	if n.has("grip") and not Vocab.GRIPS.has(str(n["grip"])):
		errors.append("%s.grip '%s' is unknown" % [label, n["grip"]])
	if n.has("requires"):
		if kind != "confluence" or not n["requires"] is Dictionary:
			errors.append("%s.requires: only a confluence has axis-point requirements" % label)
		else:
			for a in n["requires"]:
				if not Vocab.AXES.has(str(a)) or not _is_num(n["requires"][a]):
					errors.append("%s.requires: bad axis requirement %s" % [label, a])
	if kind == "confluence" and (not n.get("requires") is Dictionary or (n.get("requires", {}) as Dictionary).size() != 2):
		errors.append("%s: a confluence needs points in exactly 2 axes (requires)" % label)
	if kind in ["socket", "keystone", "start"] and attrs is Dictionary and not attrs.is_empty():
		errors.append("%s: a %s gives no attributes" % [label, kind])
	if kind == "socket" and not n.get("mods", []).is_empty():
		errors.append("%s: a socket gives no stats (the Inkstone does)" % label)
	for key in ["pos", "polar"]:
		if n.has(key) and (not n[key] is Array or n[key].size() != 2 or not _is_num(n[key][0]) or not _is_num(n[key][1])):
			errors.append("%s.%s must be [x, y]" % [label, key])


## Graph rules: sockets are leaves (an Inkstone never adds a path), starts never touch, socket radius lists name real
## nodes, and (full tree) each card start reaches every node with the other starts as walls.
func _check_tree_graph() -> void:
	var starts: Array = []
	for id in nodes:
		var kind := str(nodes[id].get("kind", ""))
		if kind == "start":
			starts.append(id)
		elif kind == "socket":
			if edges[id].size() != 1:
				errors.append("tree: socket %s must be a leaf (1 edge, has %d): Inkstones never add a path" % [id, edges[id].size()])
			for r in nodes[id].get("radius", []):
				if not nodes.has(str(r)):
					errors.append("tree: socket %s radius names unknown node %s" % [id, r])
	for s in starts:
		for e in edges[s]:
			if str(nodes[e].get("kind", "")) == "start":
				errors.append("tree: starts %s and %s touch" % [s, e])
	if regions.is_empty():
		return
	for s in starts:
		var seen := {s: true}
		var queue: Array = [s]
		while not queue.is_empty():
			var cur = queue.pop_front()
			for nb in edges[cur]:
				if seen.has(nb) or str(nodes[nb].get("kind", "")) == "start":
					continue
				seen[nb] = true
				queue.append(nb)
		var missing := nodes.size() - starts.size() + 1 - seen.size()
		if missing != 0:
			errors.append("tree: %d nodes unreachable from %s without passing another start" % [missing, s])


func _parse_cards(raw: Dictionary) -> void:
	_keys(raw, ["cards"], "cards", true)
	var all = raw.get("cards")
	if not all is Dictionary or all.is_empty():
		errors.append("cards.cards must be a non-empty object")
		return
	var starts := {}
	for id in all:
		var label := "cards.%s" % id
		var c = all[id]
		if not c is Dictionary:
			errors.append("%s must be an object" % label)
			continue
		_keys(c, CARD_KEYS, label)
		var start := str(c.get("start", ""))
		if str(nodes.get(start, {}).get("kind", "")) != "start":
			errors.append("%s.start '%s' is not a tree start node" % [label, start])
		elif starts.has(start):
			errors.append("%s.start '%s' is already %s's start" % [label, start, starts[start]])
		starts[start] = id
		if not kits.has(str(c.get("default_weapon", ""))):
			errors.append("%s.default_weapon '%s' is not in kits.families" % [label, c.get("default_weapon", "")])
		if not c.get("name") is String or not c.get("default_outfit") is String:
			errors.append("%s.name and .default_outfit must be text" % label)
		if c.has("starter_skills") and not c["starter_skills"] is Array:
			errors.append("%s.starter_skills must be a list (skill ids of skills_full.json, checked by tests/test_build_fight.gd)" % label)
		cards[str(id)] = (c as Dictionary).duplicate(true)
	for id in nodes:
		if str(nodes[id].get("kind")) == "start" and not starts.has(id):
			errors.append("tree start %s has no card" % id)


# --- helpers ---------------------------------------------------------------------------------------------------------

## Unknown keys are errors (keys starting with "_" are comments). `required` = every listed key must be present.
func _keys(d: Dictionary, allowed: Array, label: String, required: bool = false) -> void:
	for key in d:
		if str(key).begins_with("_"):
			continue
		if not allowed.has(str(key)):
			errors.append("%s: unknown key '%s'" % [label, key])
	if required:
		for key in allowed:
			if not d.has(key):
				errors.append("%s: missing key '%s'" % [label, key])


## Every tag must be in tags.json. allow_derived: runes/mods may name `damaging`/`triggered` and damage types.
func _check_tags(list, label: String, allow_derived: bool) -> void:
	if not list is Array:
		errors.append("%s must be a list" % label)
		return
	for t in list:
		if not tags.has(str(t)):
			errors.append("%s: unknown tag %s" % [label, t])
		elif not allow_derived and Vocab.DERIVED_TAGS.has(str(t)):
			errors.append("%s: %s is derived, do not author it" % [label, t])


static func _is_num(v) -> bool:
	return v is float or v is int
