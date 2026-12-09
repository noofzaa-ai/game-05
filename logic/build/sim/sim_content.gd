extends RefCounted
## BUILD LAB content (docs/design/skill_system/phase1_*.md as sim data): loads and checks data/build/sim_rules.json,
## skills_full.json, runes_full.json, sim_procs.json, sim_scenarios.json, sim_builds.json plus the shared build data
## (tree.json via build_data.gd, item_stats.json, monster_defense.json, engines_catalogue.json for weapon kits and
## requirements), and compiles one BUILD (card + weapon + tree nodes + 4 skills with runes + gear profile) into a hero
## sheet for logic/build/sim/sim_fight.gd. Strict: unknown ids/words are errors (reported, never silently faked).
## Pure rules: no nodes, no client, no GameState.

const BuildData := preload("res://logic/build/build_data.gd")
const Vocab := preload("res://logic/build/vocab.gd")
const PassiveTree := preload("res://logic/build/tree.gd")
const Tables := preload("res://logic/build/stat_tables.gd")

const DIR := "res://data/build/"
const SHAPES: Array[String] = ["single", "arc", "nova", "area", "line", "projectile", "hitscan", "zone", "trap", "channel", "self", "ally", "warcry"]
const FOCUS_WEAPONS: Array[String] = ["magic", "tome"]
const RANGED_WEAPONS: Array[String] = ["longbow", "magic", "tome"]
## The closed list of node proc events and actions the fight implements (sim_fight.gd).
const PROC_EVENTS: Array[String] = ["hit", "crit", "kill", "cast", "cast_end", "evade", "block", "hurt", "ally_hurt", "ailment",
	"apply", "consume", "ally_cast", "ally_hit", "mend", "dash_end", "wave_start", "spend", "tick", "trigger", "shield_break",
	"shield_overflow", "redirect", "dot"]
const PROC_DO: Array[String] = ["apply", "gain", "energy", "heal", "shield", "haste", "raise", "next_hit", "cd_refund", "shockwave",
	"burst", "cast_flag", "self_damage", "move_mark", "refresh", "add_moved", "extra_hit", "consume", "per_spent", "to", "radius",
	"stacks", "n", "chance"]
const FLAGS: Array[String] = ["stagger_dur", "grit_cap", "no_evade", "rune_req_less", "pierce_vs_mark", "one_hue", "triggered_consume",
	"extra_rune", "extra_rune_cats", "heal_low_more", "counts_still", "share_ward", "redirect", "no_ally_heal", "fine_line",
	"bleed_vs_stagger", "crit_per_poison", "no_fork_chain", "crit_to_pen", "edge_conduit", "zone_still", "dot_hit", "dot_more",
	"hit_less", "no_block", "execution_eye", "momentum", "counts_hasted", "heal_recv_less", "iron_vigil", "weight_as_heart",
	"trap_arm", "painted_arrow", "prismatic_eye", "shot_practice", "max_skills", "manual_trigger", "lone_lantern", "grit_keep"]

var errors: Array[String] = []
var data  ## build_data.gd (full tree)
var rules: Dictionary = {}
var skills: Dictionary = {}
var runes: Dictionary = {}
var procs: Dictionary = {}
var scenarios: Dictionary = {}
var builds: Dictionary = {}
var partners: Array = []
var items: Dictionary = {}
var monsters: Dictionary = {}
var catalogue: Dictionary = {}

static var _cached = null


static func load_default():
	if _cached == null:
		_cached = load_from(DIR)
	return _cached


static func load_from(dir: String):
	var c = new()
	c.data = BuildData.load_from(dir)
	c.errors.append_array(c.data.errors)
	c.rules = c._json(dir + "sim_rules.json")
	c.skills = c._json(dir + "skills_full.json").get("skills", {})
	c.runes = c._json(dir + "runes_full.json").get("runes", {})
	c.procs = c._json(dir + "sim_procs.json").get("nodes", {})
	var sc: Dictionary = c._json(dir + "sim_scenarios.json")
	c.scenarios = sc.get("scenarios", {})
	var bf: Dictionary = c._json(dir + "sim_builds.json")
	c.builds = bf.get("builds", {})
	c.partners = bf.get("partners", [])
	c.catalogue = c._json(dir + "engines_catalogue.json")
	var li := Tables.load_items(dir + "item_stats.json", c.data.types)
	c.items = li["items"]
	c.errors.append_array(li["errors"])
	var lm := Tables.load_monsters(dir + "monster_defense.json", c.data.types)
	c.monsters = lm["monsters"]
	c.errors.append_array(lm["errors"])
	c._validate()
	return c


func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("%s is missing" % path)
		return {}
	var p = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not p is Dictionary:
		errors.append("%s is not valid JSON" % path)
		return {}
	return p


# ------------------------------------------------------------------------------------------------ validation
func _validate() -> void:
	var hooks := Vocab.hooks()
	for id in skills:
		var s: Dictionary = skills[id]
		for h in s.get("consumes", []) + s.get("produces", []):
			if not hooks.has(h):
				errors.append("skills_full.%s: unknown hook %s" % [id, h])
		for t in s.get("tags", []):
			if not data.tags.has(t):
				errors.append("skills_full.%s: unknown tag %s" % [id, t])
		if not SHAPES.has(str(s.get("shape", {}).get("kind", ""))):
			errors.append("skills_full.%s: unknown shape %s" % [id, s.get("shape", {}).get("kind", "")])
		if not ["none", "weapon", "melee", "two_hand", "one_hand", "shield", "light", "reach", "blunt", "bow", "focus"].has(str(s.get("requires", ""))):
			errors.append("skills_full.%s: unknown requires %s" % [id, s.get("requires", "")])
		for p in s.get("parts", []):
			if not ["kit", "phys", "mag"].has(str(p.get("set", ""))):
				errors.append("skills_full.%s: part set %s" % [id, p.get("set", "")])
			for el in p.get("split", {}):
				if not data.types.has(el):
					errors.append("skills_full.%s: unknown element %s" % [id, el])
		if not ["full", "approx", "pending"].has(str(s.get("sim", ""))):
			errors.append("skills_full.%s: sim must be full/approx/pending" % id)
		if str(s.get("sim", "")) == "approx" and str(s.get("note", "")) == "":
			errors.append("skills_full.%s: approx needs a note" % id)
	for id in runes:
		var r: Dictionary = runes[id]
		for h in r.get("consumes", []) + r.get("produces", []):
			if not hooks.has(h):
				errors.append("runes_full.%s: unknown hook %s" % [id, h])
		if not Vocab.RUNE_CATEGORIES.has(str(r.get("category", ""))):
			errors.append("runes_full.%s: unknown category" % id)
		if not Vocab.ATTRIBUTES.values().has(str(r.get("attr", ""))):
			errors.append("runes_full.%s: unknown attribute %s" % [id, r.get("attr", "")])
		for k in ["needs_any", "needs_all", "needs_none"]:
			for t in r.get(k, []):
				if not data.tags.has(t):
					errors.append("runes_full.%s.%s: unknown tag %s" % [id, k, t])
		if not ["full", "approx", "pending"].has(str(r.get("sim", ""))):
			errors.append("runes_full.%s: sim must be full/approx/pending" % id)
		if str(r.get("sim", "")) == "approx" and str(r.get("note", "")) == "":
			errors.append("runes_full.%s: approx needs a note" % id)
	for id in procs:
		if not data.nodes.has(id):
			errors.append("sim_procs: unknown node %s" % id)
			continue
		var p: Dictionary = procs[id]
		for f in p.get("flags", {}):
			if not FLAGS.has(f):
				errors.append("sim_procs.%s: unknown flag %s" % [id, f])
		var node: Dictionary = data.nodes[id]
		for pr in p.get("procs", []):
			if not PROC_EVENTS.has(str(pr.get("on", ""))):
				errors.append("sim_procs.%s: unknown proc event %s" % [id, pr.get("on", "")])
			for d in pr.get("do", []):
				for k in d:
					if not PROC_DO.has(k):
						errors.append("sim_procs.%s: unknown proc action %s" % [id, k])
			for l in _proc_links(pr):
				if str(l[0]) != "" and not (node.get("consumes", []) as Array).has(l[0]):
					errors.append("sim_procs.%s: link in %s is not one of the node's consumes" % [id, l[0]])
				if str(l[1]) != "" and not (node.get("produces", []) as Array).has(l[1]):
					errors.append("sim_procs.%s: link out %s is not one of the node's produces" % [id, l[1]])
	for id in data.nodes:
		var n: Dictionary = data.nodes[id]
		if (not (n.get("consumes", []) as Array).is_empty() or not (n.get("produces", []) as Array).is_empty()) and not procs.has(id):
			errors.append("sim_procs: node %s has hooks but no sim entry" % id)
	# gear profiles: one edge each (Boss 2026-12-03: PEN-type and crit-type lines never share a hero's gear)
	var gp: Dictionary = rules.get("gear", {}).get("profiles", {})
	for pid in gp:
		if not items.has("edges"):
			break
		if Tables.edge_of_lines(items, gp[pid]) == "both":
			errors.append("sim_rules.gear.profiles.%s mixes PEN-type and crit-type lines (one edge per hero)" % pid)
		for st in gp[pid]:
			if not items.get("stats", {}).has(str(st)):
				errors.append("sim_rules.gear.profiles.%s: unknown stat %s" % [pid, st])
	for id in builds:
		var gid := str(builds[id].get("gear", ""))
		if not gp.has(gid):
			errors.append("sim_builds.%s: unknown gear profile '%s' (%s)" % [id, gid, gp.keys()])
	for p in partners:
		if not gp.has(str(p.get("gear", ""))):
			errors.append("sim_builds partner %s: unknown gear profile '%s'" % [p.get("id", ""), p.get("gear", "")])
	for id in scenarios:
		for w in scenarios[id].get("waves", []):
			for m in w:
				if not monsters.get("monsters", {}).has(str(m)):
					errors.append("sim_scenarios.%s: unknown monster %s" % [id, m])


static func _proc_links(pr: Dictionary) -> Array:
	if pr.has("links"):
		return pr["links"]
	return [pr["link"]] if pr.has("link") else []


# ------------------------------------------------------------------------------------------------ hero compile
## The weapon kit tags of a family (engines_catalogue weapon_kits covers the 4 later weapons too).
func kit_of(weapon: String) -> Array:
	var k: Array = catalogue.get("weapon_kits", {}).get(weapon, [])
	return k if not k.is_empty() else data.kit_of(weapon)


## build: {card, weapon, tree: [ids], elements?: {node id: element} (chosen element nodes, Boss 2026-12-09), skills: [{id, runes:
## [{id, tier?}]}], gear: profile id (pierce / keen / support)}; band: 0..3.
## Returns a hero sheet {ok, errors, unmet, ...} (see sim_fight.gd Hero.setup).
func compile_hero(build: Dictionary, band: int) -> Dictionary:
	var errs: Array[String] = []
	var unmet: Array = []
	var card := str(build.get("card", ""))
	if not data.cards.has(card):
		errs.append("unknown card %s" % card)
		return {"ok": false, "errors": errs}
	var weapon := str(build.get("weapon", data.cards[card]["default_weapon"]))
	var kit := kit_of(weapon)
	var tree: Array = build.get("tree", [])
	var level := clampi(int(build.get("level", 50)), 1, 50)
	var points := int(build.get("points", data.tree_meta.get("points_at_cap", 57)))
	var why := PassiveTree.check_allocation(data, str(data.cards[card]["start"]), tree, points)
	if why != "":
		errs.append("tree: " + why)
	var attrs := PassiveTree.attributes_of(data, tree)
	var flags := {}
	var hero_procs: Array = []
	var pending_nodes: Array = []
	var ids: Array = tree.duplicate()
	ids.sort()
	for id in ids:
		var p: Dictionary = procs.get(id, {})
		if p.is_empty():
			continue
		if str(p.get("sim", "full")) == "pending":
			pending_nodes.append(id)
			continue
		for f in p.get("flags", {}):
			flags[f] = p["flags"][f]
			flags["_node_" + f] = id
		var pi := 0
		for pr in p.get("procs", []):
			var q: Dictionary = (pr as Dictionary).duplicate(true)
			q["node"] = id
			q["pi"] = pi
			pi += 1
			hero_procs.append(q)
	# requirements (practice yard rule: shown but ignored -> reported as unmet, the fight still runs)
	var eff_attrs := attrs.duplicate()
	if flags.has("weight_as_heart"):
		eff_attrs["heart"] = maxi(int(eff_attrs.get("heart", 0)), int(eff_attrs.get("weight", 0)))
	var band_id := "band%d" % (band + 1)
	var wreq: Dictionary = catalogue.get("weapon_req", {}).get(weapon, {}).get(band_id, {})
	for a in wreq:
		if int(eff_attrs.get(a, 0)) < int(wreq[a]):
			unmet.append("weapon %s %s needs %s %d (has %d)" % [weapon, band_id, a, wreq[a], eff_attrs.get(a, 0)])
	var mods: Array = PassiveTree.mods_of(data, tree, build.get("elements", {}))
	mods.append_array(attribute_mods(attrs))
	var compiled: Array = []
	var max_skills := int(flags.get("max_skills", 4))
	var picked: Array = build.get("skills", [])
	if picked.size() > max_skills:
		errs.append("%d skills (max %d)" % [picked.size(), max_skills])
	var ink := 0
	var lv_rules := level_rules(level)
	flags["_sockets"] = int(lv_rules["sockets"])
	flags["_tier_cap"] = int(lv_rules["tier_cap"])
	var seen_skill := {}
	for entry in picked:
		var sid := str(entry.get("id", ""))
		if seen_skill.has(sid):
			errs.append("skill %s is chosen twice" % sid)
			continue
		seen_skill[sid] = true
		var r := compile_skill(entry, kit, eff_attrs, flags)
		errs.append_array(r["errors"])
		unmet.append_array(r["unmet"])
		if r.has("skill"):
			compiled.append(r["skill"])
			ink += int(r["skill"]["ink"])
	flags.erase("_sockets")
	flags.erase("_tier_cap")
	var ink_cap := int(lv_rules["ink_cap"])
	for m in mods:
		if str(m.get("stat", "")) == "ink":
			ink_cap += int(m.get("value", 0))
	if ink > ink_cap:
		unmet.append("ink %d > cap %d" % [ink, ink_cap])
	var sheet := gear_sheet(str(build.get("gear", "pierce")), weapon, band)
	return {"ok": errs.is_empty(), "errors": errs, "unmet": unmet, "card": card, "weapon": weapon, "kit": kit,
		"focus": FOCUS_WEAPONS.has(weapon), "ranged": RANGED_WEAPONS.has(weapon), "attrs": attrs, "mods": mods,
		"flags": flags, "procs": hero_procs, "skills": compiled, "sheet": sheet, "pending": pending_nodes, "ink": ink,
		"ink_cap": ink_cap, "band": band, "level": level, "points": points}


## Level-gated rune rules (sim_rules.json level): sockets per skill, highest rune tier, base Ink cap (no tree Ink).
func level_rules(level: int) -> Dictionary:
	var lr: Dictionary = rules.get("level", {})
	var sockets := 3
	if lr.has("sockets_by_level"):
		sockets = 0
		for pair in lr["sockets_by_level"]:
			if level >= int(pair[0]):
				sockets = int(pair[1])
	var tl: Dictionary = lr.get("tier_level", {})
	var cap := 1
	if level >= int(tl.get("2", 0)):
		cap = 2
	if level >= int(tl.get("3", 0)):
		cap = 3
	var ink_cap := int(lr.get("ink_base", 4)) + int(floor(float(level) * float(lr.get("ink_per_level", 0.4))))
	return {"sockets": sockets, "tier_cap": cap, "ink_cap": ink_cap}


## Attribute conversions (grammar 6.1) as build mods.
func attribute_mods(attrs: Dictionary) -> Array:
	var a: Dictionary = rules["attributes"]
	var w := float(attrs.get("weight", 0))
	var wi := float(attrs.get("wit", 0))
	var f := float(attrs.get("flick", 0))
	var h := float(attrs.get("heart", 0))
	var out: Array = []
	if w > 0:
		out.append({"stat": "atk", "kind": "increased", "value": w * float(a["weight"]["atk_inc"])})
		out.append({"stat": "max_hp", "kind": "add", "value": w * float(a["weight"]["max_hp"])})
	if wi > 0:
		out.append({"stat": "matk", "kind": "increased", "value": wi * float(a["wit"]["matk_inc"])})
		out.append({"stat": "mdef", "kind": "add", "value": wi * float(a["wit"]["mdef"])})
	if f > 0:
		out.append({"stat": "crit_rate", "kind": "add", "value": f * float(a["flick"]["crit_rate"])})
		out.append({"stat": "attack_speed", "kind": "increased", "value": f * float(a["flick"]["speed_inc"])})
		out.append({"stat": "cast_speed", "kind": "increased", "value": f * float(a["flick"]["speed_inc"])})
	if h > 0:
		out.append({"stat": "heal_power", "kind": "increased", "value": h * float(a["heart"]["heal_inc"])})
		out.append({"stat": "shield_power", "kind": "increased", "value": h * float(a["heart"]["heal_inc"])})
		out.append({"stat": "def", "kind": "add", "value": h * float(a["heart"]["def"])})
		out.append({"stat": "status_resist", "kind": "add", "value": h * float(a["heart"]["status_resist"])})
	return out


## The hero's gear block at band index `band` (slot layout v1, Boss 2026-12-08; data/build/item_stats.json): weapon
## main (ATK, MATK on a focus) + the profile's lines + the light defence lines.
## Beat lines are jewellery mains (fixed by level); one edge per hero: pierce / keen / support (a pierce kit). PEN
## lines are PEN for every weapon (one pierce stat, Boss 2026-12-08). Tree share: pierce builds get it from their real tree nodes (the
## might / arcana PEN nodes); keen builds get the curve's 10% crit share here (item_stats.budget.tree_share), a stand-in
## until the Phase 1 tree carries enough crit_rate / crit_damage nodes to reach it on its own.
func gear_sheet(profile: String, weapon: String, band: int) -> Dictionary:
	var g: Dictionary = rules["gear"]
	if not g["profiles"].has(profile):
		profile = "pierce"
	var lines: Dictionary = (g["profiles"][profile] as Dictionary).duplicate(true)
	var focus := FOCUS_WEAPONS.has(weapon)
	var edge := profile_edge(profile)
	var out := {}
	var add := func(stat: String, v: float): out[stat] = float(out.get(stat, 0.0)) + v
	add.call("matk" if focus else "atk", Tables.value(items, "matk" if focus else "atk", "main", band))
	if edge == "keen":
		var level := float(Tables.band_level(items, band))
		for st in ["crit_rate", "crit_damage"]:
			add.call(st, Tables.tree_share_at(items, st, level))
	for stat in lines:
		var st := str(stat)
		for kind in lines[stat]:
			add.call(st, float(lines[stat][kind]) * Tables.value(items, st, kind, band))
	for stat in g["defence"]:
		for kind in g["defence"][stat]:
			add.call(stat, float(g["defence"][stat][kind]) * Tables.value(items, stat, kind, band))
	if profile == "support":
		for stat in g["tank"]:
			for kind in g["tank"][stat]:
				add.call(stat, float(g["tank"][stat][kind]) * Tables.value(items, stat, kind, band) * 0.5)
	return out


## The edge of a gear profile (its PEN-type or crit-type lines; a profile with neither is pierce: PEN implicit).
func profile_edge(profile: String) -> String:
	var e := Tables.edge_of_lines(items, rules["gear"]["profiles"].get(profile, {}))
	return e if Tables.EDGES.has(e) else "pierce"


## Rune tier the hero meets: III at 35, II at 15 of the rune attribute (Legend: attr 30 + attr2 15), Deep Well -5.
func rune_tier(r: Dictionary, attrs: Dictionary, flags: Dictionary, want: int) -> int:
	var less := int(flags.get("rune_req_less", 0))
	if bool(r.get("legend", false)):
		return 1
	var have := int(attrs.get(str(r["attr"]), 0)) + less
	var t := 1
	if have >= 15:
		t = 2
	if have >= 35:
		t = 3
	return mini(t, maxi(1, want))


static func tier_value(v, tier: int):
	if v is Array:
		return (v as Array)[clampi(tier - 1, 0, (v as Array).size() - 1)]
	return v


## Compiles one skill entry {id, runes: [{id, tier}] or [id]} into the sim's skill dict.
func compile_skill(entry: Dictionary, kit: Array, attrs: Dictionary, flags: Dictionary) -> Dictionary:
	var errs: Array[String] = []
	var unmet: Array = []
	var id := str(entry.get("id", ""))
	if not skills.has(id):
		return {"errors": ["unknown skill %s" % id] as Array[String], "unmet": []}
	var d: Dictionary = skills[id]
	var req := str(d["requires"])
	if not (req == "none" or req == "weapon" or kit.has(req)):
		errs.append("skill %s needs a %s weapon (kit %s)" % [id, req, kit])
	for a in d.get("attr_req", {}):
		if int(attrs.get(a, 0)) < int(d["attr_req"][a]):
			unmet.append("skill %s needs %s %d (has %d)" % [id, a, d["attr_req"][a], attrs.get(a, 0)])
	var focus := kit.has("focus")
	var parts: Array = []
	for p in d.get("parts", []):
		var q: Dictionary = (p as Dictionary).duplicate(true)
		var set := str(q["set"])
		if set == "kit":
			set = "mag" if focus else "phys"
		q["set"] = set
		if not q.has("split"):
			q["split"] = {"neutral": 1.0}
		q["hits"] = int(q.get("hits", 1))
		parts.append(q)
	var tags: Array = (d["tags"] as Array).duplicate()
	if str(d["requires"]) == "weapon":
		# adaptive: a focus kit casts it as a spell projectile, physical kits as the kit delivery
		if focus:
			tags.erase("attack")
			for t in ["spell", "projectile"]:
				if not tags.has(t):
					tags.append(t)
		elif kit.has("bow") and not tags.has("projectile"):
			tags.append("projectile")
		elif kit.has("melee") and not tags.has("melee"):
			tags.append("melee")
	if not parts.is_empty():
		tags.append("damaging")
	var s := {"id": id, "def": d, "tags": tags, "parts": parts, "shape": (d["shape"] as Dictionary).duplicate(true),
		"cd": float(d["cd"]), "manual": true, "trigger": {}, "runes": [], "mores": [], "ailments": [], "applies": [],
		"convert": {}, "fx": {}, "ink": 0, "cd_mul": 1.0, "cd_add": 0.0, "cannot_crit": false, "weapon_part": 0.0,
		"reactive": bool(d.get("reactive", false)), "pending_runes": []}
	if (focus or kit.has("bow")) and str(d["requires"]) == "weapon":
		# adaptive on a ranged kit: bolt / arrow / beam at ranged reach (phase1_skills.md 1.1)
		if str(s["shape"]["kind"]) == "single":
			s["shape"]["range"] = 10.0
		elif str(s["shape"]["kind"]) == "line":
			s["shape"]["length"] = 12.0
		elif str(s["shape"]["kind"]) == "area":
			s["shape"]["range"] = 10.0
	_resolve_element_tags(s)
	# runes: fixed stage order, needs re-checked after each rune, one per category, max 3 (+1 extra-rune keystones)
	var list: Array = []
	for r in entry.get("runes", []):
		list.append(r if r is Dictionary else {"id": str(r)})
	var seen := {}
	var ok_list: Array = []
	for r in list:
		var rid := str(r.get("id", ""))
		if not runes.has(rid):
			errs.append("skill %s: unknown rune %s" % [id, rid])
			continue
		var cat := str(runes[rid]["category"])
		if seen.has(cat):
			errs.append("skill %s: two %s runes" % [id, cat])
			continue
		seen[cat] = true
		ok_list.append(r)
	ok_list.sort_custom(func(a, b):
		var ra: Dictionary = runes[a["id"]]
		var rb: Dictionary = runes[b["id"]]
		var sa := int(Vocab.RUNE_STAGE[ra["category"]]) * 10 + Vocab.RUNE_CATEGORIES.find(ra["category"])
		var sb := int(Vocab.RUNE_STAGE[rb["category"]]) * 10 + Vocab.RUNE_CATEGORIES.find(rb["category"])
		return sa < sb if sa != sb else str(a["id"]) < str(b["id"]))
	var max_r := 3 + (1 if flags.has("extra_rune") else 0)
	if ok_list.size() > max_r:
		errs.append("skill %s: %d runes (max %d)" % [id, ok_list.size(), max_r])
	# card level: sockets per skill (the runes past them, in the player's order, stay unsocketed) and the tier cap
	var sockets := int(flags.get("_sockets", 3)) + (1 if flags.has("extra_rune") else 0)
	if list.size() > sockets:
		var dropped: Array = []
		for r in list.slice(sockets):
			dropped.append(str(r.get("id", "")))
		ok_list = ok_list.filter(func(r): return not dropped.has(str(r["id"])))
		unmet.append("skill %s: %d runes but the card level gives %d sockets (%s not socketed)" % [id, list.size(), sockets, ", ".join(dropped)])
	var tier_cap := int(flags.get("_tier_cap", 3))
	for r in ok_list:
		var rid := str(r["id"])
		var rd: Dictionary = runes[rid]
		if str(rd.get("sim", "full")) == "pending":
			s["pending_runes"].append(rid)
			continue
		var fit := _rune_fits(rd, s["tags"], kit)
		if fit != "":
			if str(fit).begins_with("needs a ") or not bool(entry.get("allow_misfit", true)):
				errs.append("skill %s: rune %s %s" % [id, rid, fit])
				continue
			# a catalogue rune whose tag needs the skill does not meet: reported, applied anyway (content issue)
			unmet.append("rune %s does not fit %s (%s): applied anyway, content issue" % [rid, id, fit])
		var want := int(r.get("tier", 3))
		if want > tier_cap and not bool(rd.get("legend", false)):
			unmet.append("rune %s on %s: Tier %d unlocks at a higher card level (capped at %d)" % [rid, id, want, tier_cap])
			want = tier_cap
		var tier := rune_tier(rd, attrs, flags, want)
		if tier < want and not bool(rd.get("legend", false)):
			unmet.append("rune %s on %s works at tier %d (wants %d: %s %d)" % [rid, id, tier, want, rd["attr"], attrs.get(rd["attr"], 0)])
		if bool(rd.get("legend", false)):
			for a in [["attr", 30], ["attr2", 15]]:
				if int(attrs.get(str(rd.get(a[0], "")), 0)) < int(a[1]):
					unmet.append("legend rune %s needs %s %d" % [rid, rd.get(a[0], ""), a[1]])
		_apply_rune(s, rid, rd, tier, flags)
		_resolve_element_tags(s)
	s["cd"] = maxf(float(rules.get("cooldown_floor_s", 1.0)), float(s["cd"]) * float(s["cd_mul"]) + float(s["cd_add"]))
	if not s["trigger"].is_empty():
		var need := 100.0 * clampf(float(d["cd"]) / 10.0, float(rules["trigger"]["need_min"]), float(rules["trigger"]["need_max"]))
		s["trigger"]["need"] = need * float(s["trigger"].get("need_mul", 1.0))
		if flags.has("manual_trigger"):
			s["manual"] = true
	return {"errors": errs, "unmet": unmet, "skill": s}


func _rune_fits(r: Dictionary, tags: Array, kit: Array) -> String:
	if r.has("needs_kit") and not kit.has(str(r["needs_kit"])):
		return "needs a %s weapon" % r["needs_kit"]
	var any: Array = r.get("needs_any", [])
	if not any.is_empty() and not any.any(func(t): return tags.has(t)):
		return "needs any of %s" % [any]
	for t in r.get("needs_all", []):
		if not tags.has(t):
			return "needs %s" % t
	for t in r.get("needs_none", []):
		if tags.has(t):
			return "cannot go on %s" % t
	return ""


func _resolve_element_tags(s: Dictionary) -> void:
	var els := {}
	for p in s["parts"]:
		for el in p["split"]:
			if float(p["split"][el]) > 0:
				els[el] = true
	for to in s["convert"]:
		if float(s["convert"][to]) > 0:
			els[to] = true
			if float(s["convert"][to]) >= 1.0:
				els.erase("neutral")
	for t in data.types:
		s["tags"].erase(t)
	for t in data.types:
		if els.has(t):
			s["tags"].append(t)


func _apply_rune(s: Dictionary, rid: String, rd: Dictionary, tier: int, flags: Dictionary) -> void:
	var fx := {}
	for k in rd.get("fx", {}):
		fx[k] = tier_value(rd["fx"][k], tier)
	s["runes"].append({"id": rid, "tier": tier, "category": rd["category"], "fx": fx})
	s["ink"] = int(s["ink"]) + int(rd.get("ink", 1))
	for t in fx.get("add_tags", []):
		if not s["tags"].has(t):
			s["tags"].append(t)
	if fx.has("more"):
		s["mores"].append({"value": float(fx["more"]), "rune": rid})
	if fx.has("cd_mul"):
		s["cd_mul"] = float(s["cd_mul"]) * float(fx["cd_mul"])
	if fx.has("cd_add"):
		s["cd_add"] = float(s["cd_add"]) + float(fx["cd_add"])
	if fx.has("cannot_crit"):
		s["cannot_crit"] = true
	if fx.has("weapon_part"):
		s["weapon_part"] = float(fx["weapon_part"])
		if fx.has("range"):
			s["shape"]["range"] = float(fx["range"])
	if fx.has("convert") and not s["fx"].has("no_convert"):
		s["convert"][str(fx["convert"])] = float(s["convert"].get(str(fx["convert"]), 0.0)) + float(fx["convert_value"])
	if fx.has("prism"):
		s["convert"] = {"fire": 1.0 / 3.0, "frost": 1.0 / 3.0, "storm": 1.0 / 3.0}
		s["fx"]["no_convert"] = 1
		for a in ["burn", "chill", "shock"]:
			s["ailments"].append({"type": a, "chance": float(fx.get("ailment_chance", 50)), "value": 0.0, "rune": rid})
	if fx.has("ailment"):
		var a := str(fx["ailment"])
		var val := 0.0
		if a == "burn":
			val = float(fx.get("ailment_value", rules["states"]["burn"]["dot"]))
		elif a == "bleed":
			val = float(fx.get("ailment_value", rules["states"]["bleed"]["dot"]))
		elif a == "poison":
			val = float(rules["states"]["poison"]["dot"])
		s["ailments"].append({"type": a, "chance": float(fx.get("ailment_chance", 100)), "value": val, "rune": rid})
	if fx.has("apply"):
		s["applies"].append({"state": str(fx["apply"]), "chance": float(fx.get("apply_chance", 100)), "rune": rid,
			"first_hit": bool(fx.get("first_hit", 0))})
	if fx.has("projectiles") and s["shape"].get("kind") in ["projectile", "hitscan"]:
		s["shape"]["count"] = int(s["shape"].get("count", 1)) + int(fx["projectiles"])
		s["mores"].append({"value": -float(fx["projectile_less"]), "rune": rid})
	if fx.has("pierce"):
		s["shape"]["pierce"] = int(s["shape"].get("pierce", 0)) + int(fx["pierce"])
	if fx.has("chain") and not flags.has("no_fork_chain"):
		s["shape"]["chain"] = int(s["shape"].get("chain", 0)) + int(fx["chain"])
	if fx.has("fork") and flags.has("no_fork_chain"):
		fx.erase("fork")
	if fx.has("radius_mul"):
		s["shape"]["radius_mul"] = float(s["shape"].get("radius_mul", 1.0)) * float(fx["radius_mul"])
	if fx.has("trigger"):
		s["manual"] = false
		s["trigger"] = {"event": str(fx["trigger"]), "gain": float(fx.get("gain", 0)), "rune": rid, "tier": tier,
			"tier_mul": float(rules["trigger"]["tier_mul"][clampi(tier - 1, 0, 2)]), "refund": tier >= 3}
		if fx.has("per_weight"):
			s["trigger"]["per_weight"] = true
		if fx.has("per_hp_frac"):
			s["trigger"]["per_hp_frac"] = true
		if fx.has("squad_range"):
			s["trigger"]["squad_range"] = float(fx["squad_range"])
	if fx.has("chorus"):
		s["manual"] = false
		s["trigger"] = {"event": "chorus", "gain": 0.0, "rune": rid, "tier": 1, "tier_mul": 1.0, "refund": false,
			"need_mul": float(fx.get("need_mul", 1.5)), "chorus": true}
	for k in fx:
		if not s["fx"].has(k):
			s["fx"][k] = fx[k]
	s["fx"]["rune_" + rid] = tier
