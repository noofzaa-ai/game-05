extends RefCounted
## BUILD PLAN v1 (logic/build/build_plan.gd, docs/design/skill_system/build_plan_format.md): share codes are
## byte-identical to the Game Studio JS codec (fixtures from the format doc), round trip, strict decode, validation
## messages (tree connection / budget / Insight, skill weapon, attributes, rune fit / category / sockets / tiers by
## level, Ink), plan runs are deterministic and fast, the CLI writes the documented result file.
const Plan := preload("res://logic/build/build_plan.gd")
const Content := preload("res://logic/build/sim/sim_content.gd")
const Lab := preload("res://logic/build/sim/build_lab.gd")

const DOC := "res://docs/design/skill_system/build_plan_format.md"

var c


func run(ctx) -> void:
	c = Content.load_from("res://data/build/")
	ctx.check("sim content loads %s" % [c.errors.slice(0, 3)], c.errors.is_empty())
	_fixtures(ctx)
	_codec(ctx)
	_edge(ctx)
	_validation(ctx)
	_runs(ctx)
	_cli(ctx)


## The doc's fixtures: each ```json block followed by its ``` code block. GDScript must give the same code (JS made them).
func _fixtures(ctx) -> void:
	var text := FileAccess.get_file_as_string(DOC)
	var re := RegEx.new()
	re.compile("```json\\n(\\{.*?\\})\\n```\\s*\\n```\\n(zb1\\.[A-Za-z0-9_-]+)\\n```")
	var found := re.search_all(text)
	ctx.check("format doc holds 3 codec fixtures (%d)" % found.size(), found.size() == 3)
	for m in found:
		var src = JSON.parse_string(m.get_string(1))
		var want := m.get_string(2)
		var got := Plan.encode(src)
		ctx.check("fixture encodes byte-identical to the JS codec (%s...)" % want.substr(0, 40), got == want)
		var back := Plan.decode(want)
		ctx.check("fixture decodes to the canonical plan and re-encodes the same", back.has("plan") and Plan.encode(back["plan"]) == want)
	ctx.check("a code with '-' or '_' is among the fixtures (url alphabet)", found.any(func(m): return m.get_string(2).contains("-") or m.get_string(2).contains("_")))


func _codec(ctx) -> void:
	var p := {"v": 1, "card": "inkwright", "weapon_kit": "magic", "gear_band": 2.0, "insight": false, "level": 50,
		"nodes": ["b", "a", "b"], "skills": ["ember_bolt", "frost_lance"], "runes": {"frost_lance": [{"id": "frostbite", "tier": 3.0}]}}
	var code := Plan.encode(p)
	var d := Plan.decode(code)
	ctx.check("round trip: canonical (ints, sorted unique nodes, level 50 omitted)", d.has("plan") and d["plan"]["nodes"] == ["a", "b"]
		and not d["plan"].has("level") and d["plan"]["gear_band"] is int and code == Plan.encode(d["plan"]))
	ctx.check("no padding in codes", not code.contains("="))
	ctx.check("decode accepts padding, #plan= and a full link", Plan.decode(code + "==").has("plan") and Plan.decode("#plan=" + code).has("plan")
		and Plan.decode("http://127.0.0.1:8793/#plan=" + code).has("plan") and Plan.decode("x?plan=%s&y=1" % code).has("plan"))
	var bad := {
		"no prefix": "zb2.abc",
		"bad charset": "zb1.ab+c",
		"not json": "zb1." + Marshalls.utf8_to_base64("nope").rstrip("="),
		"too long": "zb1." + "A".repeat(12001),
	}
	for k in bad:
		ctx.check("strict decode rejects %s" % k, Plan.decode(bad[k]).has("error"))
	var cases := {
		"v 2": {"v": 2}, "band 5": _with({"gear_band": 5}), "level 51": _with({"level": 51}), "insight string": _with({"insight": "yes"}),
		"5 skills": _with({"skills": ["a", "b", "c", "d", "e"]}), "tier 4": _with({"runes": {"a": [{"id": "x", "tier": 4}]}}),
		"squad number": _with({"squad": [3]}), "array": [],
	}
	for k in cases:
		var r := Plan.from_dict(cases[k])
		ctx.check("strict checks reject %s (%s)" % [k, r.get("error", "accepted")], r.has("error"))


## Optional `edge` (Boss 2026-12-03, pierce XOR keen): canonical position right after gear_band, omitted when absent
## (derived), strict decode rejects other values; the sim uses it as the gear profile; derived = keen when the tree
## holds a crit-path node, else pierce.
func _edge(ctx) -> void:
	var p := _with({"edge": "keen", "nodes": ["might_t1"]})
	var code := Plan.encode(p)
	var d := Plan.decode(code)
	var json := JSON.stringify(Plan.canon(p), "", false)
	ctx.check("edge: canonical key right after gear_band (%s)" % json.substr(0, 90), json.contains('"gear_band":1,"edge":"keen","insight":false'))
	ctx.check("edge: round trip keeps it", d.has("plan") and d["plan"]["edge"] == "keen" and Plan.encode(d["plan"]) == code)
	ctx.check("edge: absent stays absent (old codes unchanged)", not Plan.canon(_with({})).has("edge"))
	ctx.check("edge: an unknown value is dropped by canon", not Plan.canon(_with({"edge": "both"})).has("edge"))
	for bad in ["both", "crit", 1, ""]:
		var r := Plan.from_dict(_with({"edge": bad}))
		ctx.check("edge: strict decode rejects %s" % [bad], r.has("error"))
	ctx.check("edge: the chosen edge is the sim gear (keen)", Plan.to_build(Plan.canon(_with({"edge": "keen"})), c)["gear"] == "keen")
	ctx.check("edge: derived pierce without crit-path nodes", Plan.edge_of(Plan.canon(_with({"nodes": ["might_t1"]}))) == "pierce")
	ctx.check("edge: derived keen with a crit-path node (Fine Line)", Plan.edge_of(Plan.canon(_with({"nodes": ["fine_line"]}))) == "keen")
	ctx.check("edge: an explicit pierce overrides crit-path nodes", Plan.edge_of(Plan.canon(_with({"nodes": ["fine_line"], "edge": "pierce"}))) == "pierce")
	ctx.check("attack axis: focus -> magic, Tempered Ink on a physical kit -> hybrid", Plan.attack_of(_with({"weapon_kit": "magic"})) == "magic"
		and Plan.attack_of(_with({"nodes": ["tempered_ink"]})) == "hybrid" and Plan.attack_of(_with({})) == "physical")
	var a := Plan.canon(_ref_plan("ref_gravestroke_physical_keen"))
	a["edge"] = "keen"
	var b := a.duplicate(true)
	b["edge"] = "pierce"
	var ra := Lab.run_plan(c, a, ["orc_boss"], 1)
	var rb := Lab.run_plan(c, b, ["orc_boss"], 1)
	ctx.check("edge: the same plan as keen beats pierce on the crit-favouring Orc Warlock (%.0f vs %.0f)" % [ra["rows"][0]["dps"], rb["rows"][0]["dps"]],
		ra["rows"][0]["gear"] == "keen" and rb["rows"][0]["gear"] == "pierce" and float(ra["rows"][0]["dps"]) > float(rb["rows"][0]["dps"]))


func _with(extra: Dictionary) -> Dictionary:
	var o := {"v": 1, "card": "gravestroke", "weapon_kit": "greatsword", "gear_band": 1, "insight": false, "nodes": [], "skills": [], "runes": {}}
	o.merge(extra, true)
	return o


func _ref_plan(id: String) -> Dictionary:
	var b: Dictionary = c.builds[id]
	var runes := {}
	var skills: Array = []
	for s in b["skills"]:
		skills.append(s["id"])
		if not (s["runes"] as Array).is_empty():
			runes[s["id"]] = s["runes"]
	return Plan.canon({"v": 1, "card": b["card"], "weapon_kit": b["weapon"], "gear_band": 3, "insight": false, "nodes": b["tree"], "skills": skills, "runes": runes})


func _has(issues: Array, sev: String, part: String) -> bool:
	return issues.any(func(i): return i["sev"] == sev and str(i["msg"]).contains(part))


func _validation(ctx) -> void:
	var good := _ref_plan("ref_gravestroke_physical_pierce")
	var iss: Array = Plan.validate(good, c)
	ctx.check("a Build Lab reference build validates with no errors %s" % [Plan.messages(iss).slice(0, 3)], not iss.any(func(i): return i["sev"] == "error"))
	var p := good.duplicate(true)
	p["nodes"] = ["might_t1", "arcana_t1"]
	ctx.check("unconnected node -> error", _has(Plan.validate(p, c), "error", "not connected"))
	var big := good.duplicate(true)
	var more: Array = []
	for id in c.data.nodes:
		if more.size() >= 6:
			break
		if not (big["nodes"] as Array).has(id) and str(c.data.nodes[id]["kind"]) != "start":
			for nb in c.data.edges[id]:
				if (big["nodes"] as Array).has(nb) or nb == "start_might":
					more.append(id)
					break
	big["nodes"] = Plan.canon({"nodes": big["nodes"] + more})["nodes"]
	ctx.check("over 57 points -> error (%d nodes)" % (big["nodes"] as Array).size(), _has(Plan.validate(big, c), "error", "needs %d points" % (big["nodes"] as Array).size()))
	big["insight"] = true
	ctx.check("the same tree with Insight (73) -> no tree error", not _has(Plan.validate(big, c), "error", "tree:"))
	var w := good.duplicate(true)
	w["weapon_kit"] = "longbow"
	ctx.check("skill needing a melee/two-hand kit on a bow -> error", _has(Plan.validate(w, c), "error", "needs a two_hand weapon"))
	var a := good.duplicate(true)
	a["skills"] = ["mountain_fall"]
	a["nodes"] = ["might_t1"]
	a["runes"] = {}
	ctx.check("skill attribute requirement -> warn", _has(Plan.validate(a, c), "warn", "mountain_fall needs weight 25"))
	var f := good.duplicate(true)
	f["runes"] = {"clean_stroke": [{"id": "crowd_breaker", "tier": 1}]}
	ctx.check("rune tag misfit -> error (not socketed in plans)", _has(Plan.validate(f, c), "error", "crowd_breaker needs any of"))
	var k := good.duplicate(true)
	k["runes"] = {"clean_stroke": [{"id": "edge_cast", "tier": 1}]}
	ctx.check("rune needing another kit -> error", _has(Plan.validate(k, c), "error", "edge_cast"))
	var two := good.duplicate(true)
	two["runes"] = {"clean_stroke": [{"id": "heavy_hand", "tier": 1}, {"id": "keen_eye", "tier": 1}]}
	ctx.check("two runes of one category -> error", _has(Plan.validate(two, c), "error", "two power runes"))
	var lv := good.duplicate(true)
	lv["level"] = 5
	lv["runes"] = {"clean_stroke": [{"id": "heavy_hand", "tier": 3}, {"id": "open_wound", "tier": 1}]}
	var li: Array = Plan.validate(lv, c)
	ctx.check("level 5: one socket (second rune not socketed) and Tier III capped", _has(li, "warn", "gives 1 sockets") and _has(li, "warn", "unlocks at a higher card level"))
	var ink := good.duplicate(true)
	ink["level"] = 1
	ink["runes"] = {"clean_stroke": [{"id": "heavy_hand", "tier": 1}], "wide_reap": [{"id": "aftershock", "tier": 1}], "crater_drop": [{"id": "aftershock", "tier": 1}], "rending_cut": [{"id": "open_wound", "tier": 1}]}
	ctx.check("level 1 Ink cap 4 + floor(0.4) + tree Ink 1 -> warn", _has(Plan.validate(ink, c), "warn", "ink 7 > cap 5"))
	var sq := good.duplicate(true)
	sq["squad"] = ["nobody", Plan.encode(_ref_plan("ref_inkwright_magic_pierce"))]
	var si: Array = Plan.validate(sq, c)
	ctx.check("squad: unknown entry warns, a zb1 code is accepted", _has(si, "warn", "unknown squad entry 'nobody'") and not _has(si, "warn", "squad code"))
	ctx.check("unknown card -> error", _has(Plan.validate(_with({"card": "nobody"}), c), "error", "unknown card"))


func _runs(ctx) -> void:
	var plan := _ref_plan("e04_restless_storm")
	plan["scenario"] = "orc_boss"
	var scen: Array = c.scenarios.keys()
	scen.sort()
	var t0 := Time.get_ticks_msec()
	var a := Lab.run_plan(c, plan, scen, 3)
	var ms := Time.get_ticks_msec() - t0
	print("    plan run: 8 scenarios x 3 seeds in %d ms; engine %s" % [ms, a["engine"]["id"]])
	var shape_ok := (a["rows"] as Array).size() == 8
	for r in a["rows"]:
		for key in ["dps", "win_rate", "ttk", "taken", "by_source", "loop_steps", "produced", "triggers"]:
			shape_ok = shape_ok and r.has(key)
		shape_ok = shape_ok and r["id"] == "plan"
	ctx.check("plan run: 8 rows with the build-row shape (id plan)", shape_ok)
	ctx.check("plan run finds its engine (E04) and checks its loop", str(a["engine"]["id"]) == "E04" and not (a["rows"][0]["loop_steps"] as Dictionary).is_empty())
	ctx.check("one plan x 8 scenarios x 3 seeds in < 15 s (%d ms)" % ms, ms < 15000)
	var b := Lab.run_plan(c, plan, ["orc_boss"], 2)
	var b2 := Lab.run_plan(c, plan, ["orc_boss"], 2)
	ctx.check("plan runs are deterministic", JSON.stringify(b["rows"]) == JSON.stringify(b2["rows"]))
	var same := Lab.run_build(c, Lab.sheets(c, 2, [ "e04_restless_storm", "partner_wall", "partner_blade"])["sheets"], "e04_restless_storm", "orc_boss", 2)
	ctx.check("a plan made from a Build Lab build matches that build's fight (dps %.0f vs %.0f)" % [b["rows"][0]["dps"], same["dps"]],
		absf(float(b["rows"][0]["dps"]) - float(same["dps"])) < 0.01)
	var sq := plan.duplicate(true)
	sq["squad"] = ["e16_frost_lantern", Plan.encode(_ref_plan("ref_inkwright_magic_pierce"))]
	var s := Lab.run_plan(c, sq, ["orc_boss"], 1)
	ctx.check("squad from a build id and a zb1 code (%s)" % [s["squad"]], s["squad"] == ["e16_frost_lantern", "squad1"])
	var ins := plan.duplicate(true)
	ins["insight"] = true
	ctx.check("Insight plans compile with the 73-point budget", Lab.run_plan(c, ins, ["orc_boss"], 1)["issues"].all(func(x): return not str(x).begins_with("error")))


## The CLI itself (tools/balance/build_lab.gd --plan): two runs of one code write identical rows; a bad code exits 2.
func _cli(ctx) -> void:
	var exe := OS.get_executable_path()
	var code := Plan.encode(_ref_plan("e04_restless_storm"))
	var rows: Array = []
	for i in 2:
		var out := "build/tmp/test_plan_cli_%d.json" % i
		var o: Array = []
		var rc := OS.execute(exe, ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/balance/build_lab.gd", "--",
			"--plan=" + code, "--zone=orc", "--kind=boss", "--seeds=2", "--out=" + out], o, true)
		var path := ProjectSettings.globalize_path("res://" + out)
		var j = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		ctx.check("CLI plan run %d exits 0 and writes the result (rc %d)" % [i, rc], rc == 0 and j is Dictionary and j.has("issues") and (j["rows"] as Array).size() == 1)
		rows.append(JSON.stringify(j["rows"]) if j is Dictionary else "")
		DirAccess.remove_absolute(path)
	ctx.check("CLI plan runs are deterministic (identical rows)", rows[0] != "" and rows[0] == rows[1])
	var o2: Array = []
	var bad := OS.execute(exe, ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/balance/build_lab.gd", "--", "--plan=zb1.@@", "--out=build/tmp/x.json"], o2, true)
	ctx.check("CLI rejects a bad code with exit 2 (%d)" % bad, bad == 2)
