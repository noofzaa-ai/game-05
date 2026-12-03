extends RefCounted
## BUILD PLAN v1: the shareable build format (docs/design/skill_system/build_plan_format.md) and its share code
## "zb1." + base64url(minified canonical JSON), no padding. Byte-identical to the Game Studio codec
## (tools/game_studio/js/plan.js canon/encode/decode): same key order, same normalisation, same strict checks.
##   canon(p)            -> the canonical v1 Dictionary (fixed key order, ints, sorted unique nodes, runes of chosen skills)
##   encode(p)           -> "zb1.<base64url>"
##   decode(text)        -> {plan} or {error}; accepts a bare code, "#plan=<code>" or a full link
##   from_dict(o)        -> {plan} or {error}; the same strict checks on an already parsed JSON object (plan files)
##   validate(plan, c)   -> [{sev: error|warn|info, msg}] against sim content c (logic/build/sim/sim_content.gd):
##                          card / weapon kit / nodes connected from the card start within the point budget (57, Insight
##                          73) / skill weapon + attribute requirements / rune sockets, tiers (level), attributes,
##                          compatibility, one per category / Ink budget (level) / squad entries / scenario
##   to_build(plan, c)   -> the sim build dict compile_hero() takes (gear edge: the plan's `edge` or derived, see edge_of)
## Pure rules: no nodes, no client, no GameState.

const PREFIX := "zb1."
const MAX_CODE := 12000
const VERSION := 1
const LEVEL_DEFAULT := 50
## Tree nodes that make a physical kit a hybrid (stat_as / dual-set keystones): reported as the hybrid attack set.
const HYBRID_NODES: Array[String] = ["tempered_ink", "edge_conduit", "twofold_edge"]
## The beat-defence edge (Boss 2026-12-03, no hybrid): pierce = PEN gear, keen = crit gear. Optional plan field.
const EDGES: Array[String] = ["pierce", "keen"]
## Tree nodes of the crit path: a plan without `edge` that holds one wears keen gear (same list as
## tools/balance/gen_sim_builds.gd).
const CRIT_NODES: Array[String] = ["cold_eye", "fine_line", "still_breath", "swift_haft", "needle_grip", "execution_eye", "slow_venom",
	"stillness", "moonlit_arrow", "lantern_wick", "weak_point", "deep_rime", "prismatic_eye", "static_memory"]
const FOCUS_KITS: Array[String] = ["magic", "tome"]


# ------------------------------------------------------------------------------------------------ codec
## JS `x | 0 || d`: truncate a number toward zero; 0 / non-number -> d.
static func _int_or(x, d: int) -> int:
	if x is int:
		return x if x != 0 else d
	if x is float and is_finite(x):
		var i := int(x)
		return i if i != 0 else d
	if x is bool:
		return 1 if x else d
	return d


static func _str(x) -> String:
	if x is float and x == floor(x) and absf(x) < 1e15:
		return str(int(x))
	return str(x)


## The canonical v1 plan: key order v, card, weapon_kit, gear_band, [edge], insight, [level], nodes, skills, runes,
## [squad], [scenario]; edge only when "pierce" or "keen" (omitted = derived); level only when not 50; nodes unique + sorted; at most 4 skills; runes only for chosen skills, each
## {id, tier 1-3}; empty squad / scenario dropped.
static func canon(p: Dictionary) -> Dictionary:
	var o := {}
	o["v"] = VERSION
	o["card"] = _str(p.get("card", "")) if p.get("card") != null else ""
	o["weapon_kit"] = _str(p.get("weapon_kit", "")) if p.get("weapon_kit") != null else ""
	o["gear_band"] = clampi(_int_or(p.get("gear_band"), 1), 1, 4)
	if p.get("edge") is String and EDGES.has(p["edge"]):
		o["edge"] = p["edge"]
	o["insight"] = _truthy(p.get("insight", false))
	var lv := clampi(_int_or(p.get("level"), LEVEL_DEFAULT), 1, 50)
	if lv != LEVEL_DEFAULT:
		o["level"] = lv
	var seen := {}
	var nodes: Array = []
	for n in (p.get("nodes", []) if p.get("nodes") is Array else []):
		var s := _str(n)
		if not seen.has(s):
			seen[s] = true
			nodes.append(s)
	nodes.sort()
	o["nodes"] = nodes
	var skills: Array = []
	for s in (p.get("skills", []) if p.get("skills") is Array else []):
		if skills.size() < 4:
			skills.append(_str(s))
	o["skills"] = skills
	var runes := {}
	var src: Dictionary = p.get("runes", {}) if p.get("runes") is Dictionary else {}
	for sid in skills:
		var l = src.get(sid)
		if l is Array and not (l as Array).is_empty():
			var out: Array = []
			for r in l:
				var rd: Dictionary = r if r is Dictionary else {}
				out.append({"id": _str(rd.get("id", "")) if rd.get("id") != null else "", "tier": clampi(_int_or(rd.get("tier"), 1), 1, 3)})
			runes[sid] = out
	o["runes"] = runes
	if p.get("squad") is Array:
		var sq: Array = []
		for x in p["squad"]:
			if _truthy(x) and sq.size() < 2:
				sq.append(_str(x))
		if not sq.is_empty():
			o["squad"] = sq
	if _truthy(p.get("scenario")):
		o["scenario"] = _str(p["scenario"])
	return o


static func _truthy(x) -> bool:
	if x == null:
		return false
	if x is bool:
		return x
	if x is String:
		return x != ""
	if x is int or x is float:
		return x != 0
	return true


static func encode(p: Dictionary) -> String:
	var json := JSON.stringify(canon(p), "", false)
	return PREFIX + _b64url(json.to_utf8_buffer())


static func _b64url(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").rstrip("=")


## Accepts "zb1.<base64url>" (padding allowed), "...#plan=<code>" or "...?plan=<code>&...". {plan} or {error}.
static func decode(text: String) -> Dictionary:
	var s := text.strip_edges()
	var at := s.find("plan=")
	if at >= 0:
		s = s.substr(at + 5)
		var cut := s.length()
		for sep in ["&", " ", "\t", "\n"]:
			var k := s.find(sep)
			if k >= 0:
				cut = mini(cut, k)
		s = s.substr(0, cut).uri_decode()
	if not s.begins_with(PREFIX):
		return {"error": "a plan code starts with zb1."}
	if s.length() > MAX_CODE:
		return {"error": "plan code longer than %d characters" % MAX_CODE}
	var body := s.substr(PREFIX.length())
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9_-]+={0,2}$")
	if re.search(body) == null:
		return {"error": "plan code has characters outside base64url"}
	body = body.rstrip("=").replace("-", "+").replace("_", "/")
	while body.length() % 4 != 0:
		body += "="
	var raw := Marshalls.base64_to_raw(body)
	var txt := raw.get_string_from_utf8()
	if raw.is_empty() or txt.to_utf8_buffer() != raw:
		return {"error": "plan code is not valid base64url UTF-8"}
	var j := JSON.new()
	if j.parse(txt) != OK:
		return {"error": "plan code is not JSON (%s)" % j.get_error_message()}
	return from_dict(j.data)


static func _is_int(x) -> bool:
	return x is int or (x is float and is_finite(x) and x == floor(x))


static func _str_list(a) -> bool:
	if not a is Array:
		return false
	for x in a:
		if not x is String:
			return false
	return true


## Strict v1 checks (the JS decoder's), then canon. {plan} or {error}.
static func from_dict(o) -> Dictionary:
	if not o is Dictionary:
		return {"error": "a plan is a JSON object"}
	var d: Dictionary = o
	if not _is_int(d.get("v")) or int(d["v"]) != VERSION:
		return {"error": "plan version %s (this build knows v1 only)" % [d.get("v")]}
	if not d.get("card") is String or not d.get("weapon_kit") is String:
		return {"error": "plan needs card and weapon_kit strings"}
	if not _is_int(d.get("gear_band")) or int(d["gear_band"]) < 1 or int(d["gear_band"]) > 4:
		return {"error": "gear_band must be 1-4"}
	if d.get("edge") != null and (not d["edge"] is String or not EDGES.has(d["edge"])):
		return {"error": "edge must be pierce or keen (or absent = derived)"}
	if not d.get("insight") is bool:
		return {"error": "insight must be true or false"}
	if d.get("level") != null and (not _is_int(d["level"]) or int(d["level"]) < 1 or int(d["level"]) > 50):
		return {"error": "level must be 1-50"}
	if not _str_list(d.get("nodes")) or not _str_list(d.get("skills")) or (d["skills"] as Array).size() > 4:
		return {"error": "nodes / skills must be string lists (at most 4 skills)"}
	if not d.get("runes") is Dictionary:
		return {"error": "runes must be an object {skill_id: [{id, tier}]}"}
	for k in d["runes"]:
		var l = d["runes"][k]
		if not l is Array:
			return {"error": "runes.%s must be a list" % k}
		for r in l:
			if not r is Dictionary or not r.get("id") is String or not _is_int(r.get("tier")) or int(r["tier"]) < 1 or int(r["tier"]) > 3:
				return {"error": "runes.%s: each rune is {id, tier 1-3}" % k}
	if d.get("squad") != null and not _str_list(d["squad"]):
		return {"error": "squad must be a string list"}
	if d.get("scenario") != null and not d["scenario"] is String:
		return {"error": "scenario must be a string"}
	return {"plan": canon(d)}


# ------------------------------------------------------------------------------------------------ level rules
static func level_of(plan: Dictionary) -> int:
	return int(plan.get("level", LEVEL_DEFAULT))


static func points_of(plan: Dictionary, c) -> int:
	var lr: Dictionary = c.rules.get("level", {})
	return int(lr.get("points_insight", 73)) if bool(plan.get("insight", false)) else int(lr.get("points", 57))


# ------------------------------------------------------------------------------------------------ sim build
## The hero's gear EDGE (Boss 2026-12-03: every item is pierce XOR keen, so a hero is one edge): the plan's `edge`
## when given; else derived: a crit-path node (CRIT_NODES) -> keen, else pierce. The attack set is not gear: it follows
## the weapon kit (focus -> MATK/MPEN) and the tree (Tempered Ink converts ATK/PEN for spell parts).
static func edge_of(plan: Dictionary) -> String:
	var e = plan.get("edge")
	if e is String and EDGES.has(e):
		return e
	var nodes: Array = plan.get("nodes", [])
	if nodes.any(func(n): return CRIT_NODES.has(n)):
		return "keen"
	return "pierce"


## The attack axis of a plan, for reports: magic (focus kit) / hybrid (a hybrid node on a physical kit) / physical.
static func attack_of(plan: Dictionary) -> String:
	if FOCUS_KITS.has(str(plan.get("weapon_kit", ""))):
		return "magic"
	if (plan.get("nodes", []) as Array).any(func(n): return HYBRID_NODES.has(n)):
		return "hybrid"
	return "physical"


## The sim gear profile of a plan = its edge (sim_rules.json gear.profiles pierce / keen).
static func gear_of(plan: Dictionary) -> String:
	return edge_of(plan)


## The build dict for sim_content.compile_hero(): misfitting runes are refused (not applied, unlike catalogue builds).
static func to_build(plan: Dictionary, c) -> Dictionary:
	var skills: Array = []
	for sid in plan.get("skills", []):
		var rl: Array = []
		for r in plan.get("runes", {}).get(sid, []):
			rl.append({"id": r["id"], "tier": int(r["tier"])})
		skills.append({"id": sid, "runes": rl, "allow_misfit": false})
	return {"id": "plan", "name": "Plan", "kind": "plan", "card": plan["card"], "weapon": plan["weapon_kit"],
		"gear": gear_of(plan), "tree": plan.get("nodes", []), "skills": skills, "level": level_of(plan),
		"points": points_of(plan, c), "scenario": plan.get("scenario", "")}


# ------------------------------------------------------------------------------------------------ validation
## Human-readable issues [{sev, msg}]: "error" = the sim refuses or drops that part; "warn" = the practice-yard rule
## (shown, the fight still runs as compiled, e.g. a rune works at a lower tier); "info" = a note.
static func validate(plan: Dictionary, c) -> Array:
	var out: Array = []
	var add := func(sev: String, msg: String): out.append({"sev": sev, "msg": msg})
	var card := str(plan.get("card", ""))
	if not c.data.cards.has(card):
		add.call("error", "unknown card '%s' (one of %s)" % [card, ", ".join(c.data.cards.keys())])
		return out
	var kit := str(plan.get("weapon_kit", ""))
	if (c.catalogue.get("weapon_kits", {}) as Dictionary).get(kit, []).is_empty():
		add.call("error", "unknown weapon kit '%s'" % kit)
		return out
	if not c.data.kits.has(kit):
		add.call("info", "weapon kit %s is Phase 2 (design only): the sim uses its kit tags %s" % [kit, c.kit_of(kit)])
	for n in plan.get("nodes", []):
		if not c.data.nodes.has(str(n)):
			add.call("error", "unknown tree node '%s'" % n)
	var seen := {}
	for sid in plan.get("skills", []):
		if seen.has(sid):
			add.call("error", "skill %s is chosen twice" % sid)
		seen[sid] = true
	for sid in plan.get("runes", {}):
		if not seen.has(sid):
			add.call("info", "runes for %s ignored: the skill is not chosen" % sid)
	var b := to_build(plan, c)
	var sh: Dictionary = c.compile_hero(b, int(plan.get("gear_band", 1)) - 1)
	for e in sh.get("errors", []):
		add.call("error", str(e))
	for u in sh.get("unmet", []):
		add.call("warn", str(u))
	if (plan.get("skills", []) as Array).is_empty():
		add.call("warn", "no skills chosen: the hero only uses basic attacks")
	add.call("info", "gear edge %s (%s) at band %d, attack set %s" % [b["gear"], "chosen" if plan.has("edge") else "derived from the tree: crit-path node -> keen, else pierce", int(plan.get("gear_band", 1)), attack_of(plan)])
	for sq in plan.get("squad", []):
		var why := squad_problem(str(sq), c)
		if why != "":
			add.call("warn", why)
	var scen := str(plan.get("scenario", ""))
	if scen != "" and not c.scenarios.has(scen):
		add.call("warn", "unknown scenario '%s'" % scen)
	return out


## "" when a squad entry is a partner preset id, a Build Lab build id or a valid zb1 code; else why not.
static func squad_problem(entry: String, c) -> String:
	if entry.begins_with(PREFIX):
		var r := decode(entry)
		if r.has("error"):
			return "squad code: %s" % r["error"]
		if not c.data.cards.has(str(r["plan"]["card"])):
			return "squad code: unknown card %s" % r["plan"]["card"]
		return ""
	for p in c.partners:
		if str(p["id"]) == entry:
			return ""
	if c.builds.has(entry):
		return ""
	return "unknown squad entry '%s' (a partner preset id, a Build Lab build id or a zb1 code); the default partner is used" % entry


## Issues as plain strings "error: ..." for result files.
static func messages(issues: Array) -> Array:
	var out: Array = []
	for i in issues:
		out.append("%s: %s" % [i["sev"], i["msg"]])
	return out
