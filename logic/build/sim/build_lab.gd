extends RefCounted
## BUILD LAB runner core (pure): runs a build (slot 0) with the 2 fixed partners through logic/build/sim/sim_fight.gd
## for N seeds in a scenario, aggregates time-to-kill, damage taken, survival, damage by skill / rune / tree / basic,
## hook produced / consumed counts, trigger counts and the ENGINE LOOP check: an engine's loop CLOSED in a fight when
## every step of its catalogue loop (layer, id, in -> out) fired at least once for the build's hero (piece links are
## counted by the sim each time a piece consumed `in` and produced `out`). tools/balance/build_lab.gd writes the files.
## Pure rules: no nodes, no client, no GameState.

const Fight := preload("res://logic/build/sim/sim_fight.gd")


## Compiles every build/partner once per band. Returns {id: sheet} and errors.
static func sheets(content, band: int, ids: Array) -> Dictionary:
	var out := {}
	var errors: Array = []
	for id in ids:
		var b: Dictionary = content.builds.get(id, {})
		if b.is_empty():
			for p in content.partners:
				if str(p["id"]) == str(id):
					b = p
		if b.is_empty():
			errors.append("unknown build %s" % id)
			continue
		var sh: Dictionary = content.compile_hero(b, band)
		if not sh["ok"]:
			errors.append("%s: %s" % [id, sh["errors"]])
		out[id] = sh
	return {"sheets": out, "errors": errors}


## One fight: build `id` + partners. Returns the fight result + "loop" (closed, steps fired).
static func fight(content, sheet_map: Dictionary, id: String, scenario: String, seed_value: int, opts: Dictionary = {}) -> Dictionary:
	var squad: Array = [sheet_map[id]]
	for p in content.partners:
		squad.append(sheet_map[str(p["id"])])
	var r: Dictionary = Fight.run(content, squad, scenario, seed_value, opts)
	r["loop"] = loop_check(content.builds.get(id, {}).get("loop", []), r["heroes"][0]["links"])
	return r


## loop steps [{layer, id, in, out}] vs the hero's piece links {"layer:id:in>out": n}. A step fires when its exact link
## fired; a skill step "cast -> X" also accepts any "<hook> -> X" of that skill (the cast is implicit), and a rune
## step accepts its trigger form ("event -> energy" then "energy -> cast").
static func loop_check(loop: Array, links: Dictionary) -> Dictionary:
	if loop.is_empty():
		return {"closed": false, "steps": [], "min": 0, "has_loop": false}
	var steps: Array = []
	var mn := 1 << 30
	for st in loop:
		var layer := str(st["layer"])
		var key := "%s:%s:%s>%s" % [layer, st["id"], st["in"], st["out"]]
		var n := int(links.get(key, 0))
		if n == 0 and layer == "skill" and str(st["in"]) == "cast":
			for k in links:
				if str(k).begins_with("skill:%s:" % st["id"]) and str(k).ends_with(">" + str(st["out"])):
					n += int(links[k])
		if n == 0 and layer == "skill" and str(st["out"]) == "cast":
			for k in links:
				if str(k).begins_with("skill:%s:%s>" % [st["id"], st["in"]]):
					n += int(links[k])
		steps.append({"step": key, "n": n})
		mn = mini(mn, n)
	return {"closed": mn > 0, "steps": steps, "min": mn, "has_loop": true}


## N seeds of one build in one scenario: aggregate.
static func run_build(content, sheet_map: Dictionary, id: String, scenario: String, seeds: int, seed0: int = 1000) -> Dictionary:
	var agg := {"id": id, "scenario": scenario, "seeds": seeds, "wins": 0, "time": [], "taken": 0.0, "deaths": 0,
		"damage": 0.0, "squad_damage": 0.0, "by_source": {}, "produced": {}, "consumed": {}, "triggers": {}, "casts": {},
		"loop_closed": 0, "loop_min": [], "loop_steps": {}, "links": {}, "trigger_rejected": 0}
	for s in seeds:
		var r := fight(content, sheet_map, id, scenario, seed0 + s * 7919)
		var h: Dictionary = r["heroes"][0]
		if r["won"]:
			agg["wins"] += 1
		agg["time"].append(float(r["time"]) if r["won"] else -1.0)
		agg["taken"] += float(h["taken"])
		agg["deaths"] += 0 if h["alive"] else 1
		agg["damage"] += float(h["damage"])
		for x in r["heroes"]:
			agg["squad_damage"] += float(x["damage"])
		for k in h["by_source"]:
			agg["by_source"][k] = float(agg["by_source"].get(k, 0.0)) + float(h["by_source"][k])
		for k in r["produced"]:
			agg["produced"][k] = int(agg["produced"].get(k, 0)) + int(r["produced"][k])
		for k in r["consumed"]:
			agg["consumed"][k] = int(agg["consumed"].get(k, 0)) + int(r["consumed"][k])
		for k in h["triggers"]:
			agg["triggers"][k] = int(agg["triggers"].get(k, 0)) + int(h["triggers"][k])
		for k in h["casts"]:
			agg["casts"][k] = int(agg["casts"].get(k, 0)) + int(h["casts"][k])
		for k in h["links"]:
			agg["links"][k] = int(agg["links"].get(k, 0)) + int(h["links"][k])
		agg["trigger_rejected"] += int(r["energy_gain"]["from_triggered_rejected"])
		if r["loop"]["closed"]:
			agg["loop_closed"] += 1
		agg["loop_min"].append(int(r["loop"]["min"]))
		for st in r["loop"]["steps"]:
			agg["loop_steps"][st["step"]] = int(agg["loop_steps"].get(st["step"], 0)) + int(st["n"])
	# averages per fight
	var n := float(maxi(1, seeds))
	var times: Array = (agg["time"] as Array).filter(func(x): return x >= 0.0)
	times.sort()
	agg["ttk"] = times[times.size() / 2] if not times.is_empty() else -1.0
	agg["win_rate"] = float(agg["wins"]) / n
	agg["taken"] = float(agg["taken"]) / n
	agg["damage"] = float(agg["damage"]) / n
	agg["squad_damage"] = float(agg["squad_damage"]) / n
	agg["share"] = float(agg["damage"]) / maxf(1.0, float(agg["squad_damage"]))
	var dur := 0.0
	for x in agg["time"]:
		dur += absf(float(x)) if float(x) >= 0.0 else float(content.rules.get("max_fight_s", 150))
	dur /= n
	agg["dps"] = float(agg["damage"]) / maxf(1.0, dur)
	for k in agg["by_source"]:
		agg["by_source"][k] = float(agg["by_source"][k]) / n
	for key in ["produced", "consumed", "triggers", "casts", "links", "loop_steps"]:
		for k in agg[key]:
			agg[key][k] = float(agg[key][k]) / n
	agg["loop_rate"] = float(agg["loop_closed"]) / n
	return agg
