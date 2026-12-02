extends SceneTree
## BUILD LAB runner (headless): every build of data/build/sim_builds.json (40 engines + pure references) x scenarios
## (goblin / pyramid / orc / grove x wave / boss), N seeds each, with the 2 fixed partners, through
## logic/build/sim/. Writes build/build_lab/results.json + build/build_lab/summary.md:
## time-to-kill, damage taken, survival, DPS by skill / rune / tree, hook produced / consumed counts, trigger counts,
## engine loops that closed, outliers (> 1.5x or < 0.6x the median), crit vs PEN vs magic vs hybrid, cross-axis vs pure.
##   godot --headless --path . --script res://tools/balance/build_lab.gd
##   ... -- --build=e01_shatterline --zone=orc --kind=boss --seeds=10 --out=build/build_lab/one
## Defaults: all builds, all 8 scenarios, 3 seeds per scenario + 8 seeds in each engine's intended scenario.
##
## PLAN MODE (Game Studio "sim this build"; format docs/design/skill_system/build_plan_format.md):
##   ... -- --plan=<zb1 code | path to a plan .json> [--partners=<id|code>,<id|code>] [--zone=orc] [--kind=boss]
##          [--seeds=3] [--out=<dir | file.json>]
## runs the plan (slot 0) with its squad in every selected scenario and writes ONE compact result file: <dir>/results.json
## (or the given .json path); prints "plan result: <path>". Invalid codes exit 2 with the reason on stderr; plan issues
## (unconnected tree, missing weapon for a skill, rune misfits ...) are reported in "issues" and the fight still runs.
const Content := preload("res://logic/build/sim/sim_content.gd")
const Lab := preload("res://logic/build/sim/build_lab.gd")
const Plan := preload("res://logic/build/build_plan.gd")

var args := {}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var s := str(a).trim_prefix("--")
		var kv := s.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var t0 := Time.get_ticks_msec()
	var c = Content.load_default()
	if not c.errors.is_empty():
		printerr("content errors: %s" % [c.errors.slice(0, 10)])
		quit(1)
		return
	if args.has("plan"):
		quit(_plan_mode(c, t0))
		return
	var ids: Array = c.builds.keys()
	ids.sort()
	if args.has("build"):
		ids = str(args["build"]).split(",")
	var scen: Array = c.scenarios.keys()
	scen.sort()
	if args.has("zone"):
		scen = scen.filter(func(s): return str(c.scenarios[s]["zone"]) == str(args["zone"]))
	if args.has("kind"):
		scen = scen.filter(func(s): return str(c.scenarios[s]["kind"]) == str(args["kind"]))
	var seeds := int(args.get("seeds", 3))
	var engine_seeds := int(args.get("engine_seeds", 8))
	var out_dir := str(args.get("out", "build/build_lab"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out_dir))
	var partners: Array = []
	for p in c.partners:
		partners.append(p["id"])
	var bands := {}
	for s in scen:
		bands[int(c.scenarios[s]["band"])] = true
	var sheet_by_band := {}
	var unmet := {}
	var compile_errors: Array = []
	for b in bands:
		var r := Lab.sheets(c, b, ids + partners)
		sheet_by_band[b] = r["sheets"]
		compile_errors.append_array(r["errors"])
		for id in ids:
			if r["sheets"].has(id):
				unmet["%s@band%d" % [id, b + 1]] = r["sheets"][id]["unmet"]
	var rows: Array = []
	var fights := 0
	for id in ids:
		var b: Dictionary = c.builds[id]
		for s in scen:
			var n := seeds
			if str(b.get("scenario", "")) == s:
				n = maxi(seeds, engine_seeds)
			var band := int(c.scenarios[s]["band"])
			var agg := Lab.run_build(c, sheet_by_band[band], id, s, n)
			fights += n
			agg["kind"] = b.get("kind", "")
			agg["ref"] = b.get("ref", "")
			agg["engine"] = b.get("engine", "")
			agg["name"] = b.get("name", id)
			agg["card"] = b["card"]
			agg["weapon"] = b["weapon"]
			agg["gear"] = b["gear"]
			agg["axes"] = b.get("axes", [])
			agg["axis_kind"] = b.get("axis_kind", "")
			agg["intended"] = str(b.get("scenario", "")) == s
			agg.erase("time")
			agg.erase("loop_min")
			rows.append(agg)
		print("  %s done (%d ms)" % [id, Time.get_ticks_msec() - t0])
	var report := _report(c, rows, unmet, compile_errors)
	report["runtime_ms"] = Time.get_ticks_msec() - t0
	report["fights"] = fights
	report["seeds"] = seeds
	report["engine_seeds"] = engine_seeds
	report["generated"] = "tools/balance/build_lab.gd"
	report["command"] = "godot --headless --path . --script res://tools/balance/build_lab.gd -- %s" % " ".join(OS.get_cmdline_user_args())
	var f := FileAccess.open("res://%s/results.json" % out_dir, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "", false))
	f.close()
	var md := _markdown(c, report)
	var g := FileAccess.open("res://%s/summary.md" % out_dir, FileAccess.WRITE)
	g.store_string(md)
	g.close()
	print("build lab: %d builds x %d scenarios, %d fights in %.1f s -> %s" % [ids.size(), scen.size(), fights, report["runtime_ms"] / 1000.0, out_dir])
	quit(0)


## --plan: decode (code or json file), run, write the compact result. Returns the exit code.
func _plan_mode(c, t0: int) -> int:
	var src := str(args["plan"])
	var dec: Dictionary
	if src.begins_with(Plan.PREFIX) or src.contains("plan="):
		dec = Plan.decode(src)
	else:
		var path := src if src.begins_with("res://") or src.is_absolute_path() else "res://" + src
		if not FileAccess.file_exists(path):
			printerr("plan: no such file %s" % src)
			return 2
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(path)) != OK:
			printerr("plan: %s is not JSON (%s)" % [src, j.get_error_message()])
			return 2
		dec = Plan.from_dict(j.data)
	if dec.has("error"):
		printerr("plan: %s" % dec["error"])
		return 2
	var plan: Dictionary = dec["plan"]
	var scen: Array = c.scenarios.keys()
	scen.sort()
	if args.has("zone"):
		scen = scen.filter(func(s): return str(c.scenarios[s]["zone"]) == str(args["zone"]))
	if args.has("kind"):
		scen = scen.filter(func(s): return str(c.scenarios[s]["kind"]) == str(args["kind"]))
	if scen.is_empty():
		printerr("plan: no scenario matches --zone/--kind")
		return 2
	var seeds := clampi(int(args.get("seeds", 3)), 1, 50)
	var partners: Array = []
	if args.has("partners"):
		for p in str(args["partners"]).split(",", false):
			partners.append(p.strip_edges())
	var r: Dictionary = Lab.run_plan(c, plan, scen, seeds, partners)
	var out := str(args.get("out", "build/build_lab/plan"))
	var file := out if out.ends_with(".json") else out.path_join("results.json")
	var abs := file if file.is_absolute_path() and not file.begins_with("res://") else ProjectSettings.globalize_path(file if file.begins_with("res://") else "res://" + file)
	DirAccess.make_dir_recursive_absolute(abs.get_base_dir())
	var rep := {"v": 1, "kind": "plan", "generated": "tools/balance/build_lab.gd --plan", "code": r["code"], "plan": r["plan"],
		"issues": r["issues"], "squad": r["squad"], "engine": r["engine"], "rows": r["rows"], "seeds": seeds,
		"scenarios": scen, "fights": seeds * scen.size(), "runtime_ms": Time.get_ticks_msec() - t0,
		"command": "godot --headless --path . --script res://tools/balance/build_lab.gd -- %s" % " ".join(OS.get_cmdline_user_args())}
	var f := FileAccess.open(abs, FileAccess.WRITE)
	if f == null:
		printerr("plan: cannot write %s" % abs)
		return 3
	f.store_string(JSON.stringify(rep, "", false))
	f.close()
	print("plan result: %s (%d scenarios x %d seeds, %d ms, %d issues)" % [abs, scen.size(), seeds, rep["runtime_ms"], (r["issues"] as Array).size()])
	return 0


func _median(list: Array) -> float:
	if list.is_empty():
		return 0.0
	var l := list.duplicate()
	l.sort()
	return float(l[l.size() / 2])


func _report(c, rows: Array, unmet: Dictionary, compile_errors: Array) -> Dictionary:
	# per scenario medians and outliers (by build DPS)
	var by_s := {}
	for r in rows:
		if not by_s.has(r["scenario"]):
			by_s[r["scenario"]] = []
		by_s[r["scenario"]].append(r)
	var scen_stats := {}
	var outliers: Array = []
	for s in by_s:
		var dps: Array = []
		var ttk: Array = []
		for r in by_s[s]:
			dps.append(float(r["dps"]))
			if float(r["ttk"]) > 0.0:
				ttk.append(float(r["ttk"]))
		var md := _median(dps)
		scen_stats[s] = {"median_dps": md, "median_ttk": _median(ttk), "builds": (by_s[s] as Array).size()}
		for r in by_s[s]:
			var ratio := float(r["dps"]) / maxf(0.001, md)
			r["dps_ratio"] = ratio
			if ratio > 1.5 or ratio < 0.6:
				outliers.append({"id": r["id"], "scenario": s, "ratio": ratio, "dps": r["dps"]})
	outliers.sort_custom(func(a, b): return float(a["ratio"]) > float(b["ratio"]))
	# engines: loop closure in the intended scenario (and anywhere)
	var engines: Array = []
	for r in rows:
		if str(r["kind"]) != "engine":
			continue
		var e: Dictionary = {}
		for x in engines:
			if x["id"] == r["id"]:
				e = x
		if e.is_empty():
			e = {"id": r["id"], "engine": r["engine"], "name": r["name"], "card": r["card"], "weapon": r["weapon"],
				"axes": r["axes"], "axis_kind": r["axis_kind"], "intended": "", "closed_intended": 0.0, "closed_any": [],
				"steps": {}, "never": []}
			engines.append(e)
		if float(r["loop_rate"]) > 0.0:
			e["closed_any"].append(r["scenario"])
		if r["intended"]:
			e["intended"] = r["scenario"]
			e["closed_intended"] = r["loop_rate"]
			e["steps"] = r["loop_steps"]
			e["never"] = (r["loop_steps"] as Dictionary).keys().filter(func(k): return float(r["loop_steps"][k]) <= 0.0)
			e["dps_ratio"] = r["dps_ratio"]
			e["win_rate"] = r["win_rate"]
	# axis comparison: references per card in each boss scenario
	var refs := {}
	for r in rows:
		if str(r["kind"]) != "reference":
			continue
		var key := "%s|%s" % [r["scenario"], r["ref"]]
		if not refs.has(key):
			refs[key] = []
		refs[key].append(float(r["dps"]))
	var axis_cmp := {}
	for key in refs:
		var p: PackedStringArray = str(key).split("|")
		if not axis_cmp.has(p[0]):
			axis_cmp[p[0]] = {}
		var sum := 0.0
		for v in refs[key]:
			sum += float(v)
		axis_cmp[p[0]][p[1]] = sum / float((refs[key] as Array).size())
	for s in axis_cmp:
		var base := float(axis_cmp[s].get("pen", 1.0))
		for k in axis_cmp[s].keys():
			axis_cmp[s][k + "_ratio"] = float(axis_cmp[s][k]) / maxf(0.001, base)
	# cross-axis vs pure: engines by axis kind, DPS ratio and closure in all scenarios
	var cross := {}
	for r in rows:
		if str(r["kind"]) != "engine":
			continue
		var k := str(r["axis_kind"])
		if not cross.has(k):
			cross[k] = {"dps_ratio": [], "win": [], "taken": [], "loop": []}
		cross[k]["dps_ratio"].append(float(r["dps_ratio"]))
		cross[k]["win"].append(float(r["win_rate"]))
		cross[k]["taken"].append(float(r["taken"]))
		cross[k]["loop"].append(float(r["loop_rate"]))
	var cross_out := {}
	for k in cross:
		cross_out[k] = {"builds_x_scenarios": (cross[k]["dps_ratio"] as Array).size(), "median_dps_ratio": _median(cross[k]["dps_ratio"]),
			"mean_win": _mean(cross[k]["win"]), "median_taken": _median(cross[k]["taken"]), "mean_loop_rate": _mean(cross[k]["loop"])}
	# hook totals over every fight row
	var hooks := {}
	for r in rows:
		for h in r["produced"]:
			if not hooks.has(h):
				hooks[h] = {"produced": 0.0, "consumed": 0.0}
			hooks[h]["produced"] += float(r["produced"][h])
		for h in r["consumed"]:
			if not hooks.has(h):
				hooks[h] = {"produced": 0.0, "consumed": 0.0}
			hooks[h]["consumed"] += float(r["consumed"][h])
	var approx := {"skills": {}, "runes": {}, "nodes": {}}
	for id in c.skills:
		if str(c.skills[id].get("sim", "")) != "full":
			approx["skills"][id] = {"sim": c.skills[id]["sim"], "note": c.skills[id].get("note", "")}
	for id in c.runes:
		if str(c.runes[id].get("sim", "")) != "full":
			approx["runes"][id] = {"sim": c.runes[id]["sim"], "note": c.runes[id].get("note", "")}
	for id in c.procs:
		if str(c.procs[id].get("sim", "")) != "full":
			approx["nodes"][id] = {"sim": c.procs[id]["sim"], "note": c.procs[id].get("note", "")}
	return {"rows": rows, "scenarios": scen_stats, "outliers": outliers, "engines": engines, "axis": axis_cmp,
		"cross": cross_out, "hooks": hooks, "unmet": unmet, "compile_errors": compile_errors, "approx": approx}


func _mean(list: Array) -> float:
	if list.is_empty():
		return 0.0
	var s := 0.0
	for v in list:
		s += float(v)
	return s / float(list.size())


func _markdown(c, rep: Dictionary) -> String:
	var L: PackedStringArray = []
	L.append("# Build Lab summary")
	L.append("")
	L.append("Generated by `tools/balance/build_lab.gd` (%d fights, %.1f s). Every number is a placeholder until the Boss plays; the sim is an abstract tick model (see `logic/build/sim/sim_fight.gd`). Slot 0 = the build; partners = shield wall (Vowkeeper) + plain greatsword (Gravestroke)." % [rep["fights"], float(rep["runtime_ms"]) / 1000.0])
	L.append("")
	L.append("## Engines: did the loop close?")
	var closed := 0
	var anyc := 0
	for e in rep["engines"]:
		if float(e["closed_intended"]) > 0.0:
			closed += 1
		if not (e["closed_any"] as Array).is_empty():
			anyc += 1
	L.append("Closed in the intended scenario: **%d / %d**; closed somewhere: **%d / %d**." % [closed, (rep["engines"] as Array).size(), anyc, (rep["engines"] as Array).size()])
	L.append("")
	L.append("| Engine | Card | Weapon | Axes | Intended | Loop closed (share of fights) | DPS / median | Win | Steps never fired |")
	L.append("|---|---|---|---|---|---|---|---|---|")
	for e in rep["engines"]:
		L.append("| %s %s | %s | %s | %s | %s | %.0f%% | %.2f | %.0f%% | %s |" % [e["engine"], e["name"], e["card"], e["weapon"], e["axis_kind"], e["intended"],
			100.0 * float(e["closed_intended"]), float(e.get("dps_ratio", 0.0)), 100.0 * float(e.get("win_rate", 0.0)), ", ".join(e["never"]) if not (e["never"] as Array).is_empty() else "-"])
	L.append("")
	L.append("## Crit vs PEN vs magic vs hybrid (pure reference builds, mean of 4 cards, DPS relative to pure PEN)")
	L.append("| Scenario | PEN | crit | magic | hybrid |")
	L.append("|---|---|---|---|---|")
	var ks: Array = rep["axis"].keys()
	ks.sort()
	for s in ks:
		var a: Dictionary = rep["axis"][s]
		L.append("| %s | 1.00 (%.0f) | %.2f | %.2f | %.2f |" % [s, float(a.get("pen", 0)), float(a.get("crit_ratio", 0)), float(a.get("magic_ratio", 0)), float(a.get("hybrid_ratio", 0))])
	L.append("")
	L.append("## Cross-axis vs pure (engines, all scenarios)")
	L.append("| Axis kind | rows | median DPS / scenario median | mean win | median damage taken | mean loop-closed rate |")
	L.append("|---|---|---|---|---|---|")
	for k in rep["cross"]:
		var x: Dictionary = rep["cross"][k]
		L.append("| %s | %d | %.2f | %.0f%% | %.0f | %.0f%% |" % [k, x["builds_x_scenarios"], x["median_dps_ratio"], 100.0 * float(x["mean_win"]), x["median_taken"], 100.0 * float(x["mean_loop_rate"])])
	L.append("")
	L.append("## Outliers (DPS > 1.5x or < 0.6x the scenario median)")
	if (rep["outliers"] as Array).is_empty():
		L.append("none")
	else:
		L.append("| Build | Scenario | x median |")
		L.append("|---|---|---|")
		for o in rep["outliers"]:
			L.append("| %s | %s | %.2f |" % [o["id"], o["scenario"], o["ratio"]])
	L.append("")
	L.append("## Scenarios")
	L.append("| Scenario | builds | median DPS (build hero) | median squad clear time s |")
	L.append("|---|---|---|---|")
	var sk: Array = rep["scenarios"].keys()
	sk.sort()
	for s in sk:
		L.append("| %s | %d | %.0f | %.1f |" % [s, rep["scenarios"][s]["builds"], rep["scenarios"][s]["median_dps"], rep["scenarios"][s]["median_ttk"]])
	L.append("")
	L.append("## Hooks produced / consumed (sum of per-fight means over every row)")
	L.append("| Hook | produced | consumed |")
	L.append("|---|---|---|")
	var hk: Array = rep["hooks"].keys()
	hk.sort()
	for h in hk:
		L.append("| %s | %.0f | %.0f |" % [h, rep["hooks"][h]["produced"], rep["hooks"][h]["consumed"]])
	L.append("")
	L.append("## Approximations in the sim (not full)")
	for layer in ["skills", "runes", "nodes"]:
		for id in rep["approx"][layer]:
			L.append("- %s `%s` (%s): %s" % [layer, id, rep["approx"][layer][id]["sim"], rep["approx"][layer][id]["note"]])
	L.append("")
	L.append("## Requirements not met (practice-yard rule: fights still run)")
	var shown := 0
	for k in rep["unmet"]:
		if not (rep["unmet"][k] as Array).is_empty() and shown < 80:
			L.append("- %s: %s" % [k, "; ".join(rep["unmet"][k])])
			shown += 1
	return "\n".join(L) + "\n"
