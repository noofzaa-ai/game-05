extends RefCounted
## Round passive tree rules (docs/adr/0002-build-system.md): allocation validity, shortest path cost and the mods an
## allocation grants. Works on logic/build/build_data.gd (nodes + edges). Points are spent per node; a start is free.
## Nothing here (or anywhere) may add an edge or allocate an unconnected node: the only way in is along edges.
## Pure rules: no nodes, no client, no GameState.

const Vocab := preload("res://logic/build/vocab.gd")


## "" when `allocated` (node ids, the start included or not) is a valid allocation for `start` within `points`,
## else the reason. Valid = every node is connected to the start through allocated nodes, cost <= points.
static func check_allocation(data, start: String, allocated: Array, points: int) -> String:
	if str(data.nodes.get(start, {}).get("kind", "")) != "start":
		return "%s is not a start" % start
	var chosen := {start: true}
	for id in allocated:
		if not data.nodes.has(str(id)):
			return "unknown node %s" % id
		if str(data.nodes[str(id)]["kind"]) == "start" and str(id) != start:
			return "%s is another card's start" % id
		chosen[str(id)] = true
	var cost := chosen.size() - 1
	if cost > points:
		return "needs %d points, has %d" % [cost, points]
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var cur = queue.pop_front()
		for nb in data.edges[cur]:
			if chosen.has(nb) and not seen.has(nb):
				seen[nb] = true
				queue.append(nb)
	if seen.size() != chosen.size():
		var loose: Array = chosen.keys().filter(func(k): return not seen.has(k))
		loose.sort()
		return "not connected to the start: %s" % [loose]
	return ""


## Points needed to reach `goal` from `start` (nodes on the path excluding the start; other starts are walls).
## -1 when unreachable. Breadth-first over sorted neighbour lists, so ties resolve the same way everywhere.
static func path_cost(data, start: String, goal: String) -> int:
	if start == goal:
		return 0
	var dist := {start: 0}
	var queue: Array = [start]
	while not queue.is_empty():
		var cur = queue.pop_front()
		for nb in data.edges[cur]:
			if dist.has(nb):
				continue
			if str(data.nodes[nb]["kind"]) == "start" and nb != goal:
				continue
			dist[nb] = int(dist[cur]) + 1
			if nb == goal:
				return dist[nb]
			queue.append(nb)
	return -1


## The mods of an allocation, in sorted node-id order (deterministic). `elements` = the player's element picks
## {node id: fire | frost | storm | blight | neutral} (Boss 2026-12-09): a `type: "chosen"` element-damage mod takes its node's
## pick; a chosen node without a pick gives nothing (never a default element).
static func mods_of(data, allocated: Array, elements: Dictionary = {}) -> Array:
	var ids: Array = allocated.map(func(i): return str(i))
	ids.sort()
	var out: Array = []
	for id in ids:
		for mod in data.nodes.get(id, {}).get("mods", []):
			var m: Dictionary = (mod as Dictionary).duplicate(true)
			if str(m.get("type", "")) == Vocab.CHOSEN:
				var el := str(elements.get(id, ""))
				if not Vocab.PICKABLE.has(el):
					continue
				m["type"] = el
			out.append(m)
	return out


## True when node `id` carries an element-damage mod whose element the player picks (Boss 2026-12-09).
static func is_chosen_node(data, id: String) -> bool:
	for mod in data.nodes.get(id, {}).get("mods", []):
		if str(mod.get("type", "")) == Vocab.CHOSEN:
			return true
	return false


## Breadth-first distances (points) from a set of already-allocated node ids; other cards' starts are walls.
## Returns {dist: {id: points}, parent: {id: previous id}}. Sorted neighbour lists keep ties deterministic.
static func distances(data, sources: Array) -> Dictionary:
	var dist := {}
	var parent := {}
	var queue: Array = []
	var src: Array = sources.duplicate()
	src.sort()
	for s in src:
		dist[s] = 0
		parent[s] = ""
		queue.append(s)
	while not queue.is_empty():
		var cur = queue.pop_front()
		for nb in data.edges[cur]:
			if dist.has(nb) or str(data.nodes[nb]["kind"]) == "start":
				continue
			dist[nb] = int(dist[cur]) + 1
			parent[nb] = cur
			queue.append(nb)
	return {"dist": dist, "parent": parent}


## Attribute totals of an allocation (Weight/Wit/Heart/Flick come only from tree nodes). Travel nodes give their
## default split (+1/+1); `choice` (+2 of one) is a player pick and never counted here.
static func attributes_of(data, allocated: Array) -> Dictionary:
	var out := {}
	for id in allocated:
		var attrs: Dictionary = data.nodes.get(str(id), {}).get("attributes", {})
		for a in attrs:
			out[a] = int(out.get(a, 0)) + int(attrs[a])
	return out


## Points per axis of an allocation (Confluence requirement): axis nodes count 1 to their axis, two-axis nodes
## (rims, connectors, bridges) count half to each; the centre and starts count nothing.
static func axis_points_of(data, allocated: Array) -> Dictionary:
	var out := {}
	for id in allocated:
		var n: Dictionary = data.nodes.get(str(id), {})
		if str(n.get("kind", "")) == "start":
			continue
		if n.has("axis"):
			out[n["axis"]] = float(out.get(n["axis"], 0.0)) + 1.0
		elif (n.get("axes", []) as Array).size() == 2:
			for a in n["axes"]:
				out[a] = float(out.get(a, 0.0)) + 0.5
	return out


## Grows `allocated` (a Dictionary used as a set, start included) along the shortest path to the nearest node for
## which `want.call(id)` is true. Returns false when no such node is reachable. Deterministic (distance, then id).
static func grow_to(data, allocated: Dictionary, want: Callable) -> bool:
	var bfs := distances(data, allocated.keys())
	var best := ""
	var best_d := 1 << 30
	for id in bfs["dist"]:
		if allocated.has(id) or not want.call(id):
			continue
		var d := int(bfs["dist"][id])
		if d < best_d or (d == best_d and str(id) < best):
			best = id
			best_d = d
	if best == "":
		return false
	var cur := best
	while not allocated.has(cur):
		allocated[cur] = true
		cur = str(bfs["parent"][cur])
	return true


## Greedy Steiner estimate (phase1_engines.md 5.4): points to allocate every `targets` node from `start`, then meet
## the attribute minimums `req` ({attribute: n}) and Confluence axis-point needs (from the allocated confluences) by
## walking to the nearest node that gives the missing attribute / axis point. Returns {points, allocated, ok}.
static func assemble_cost(data, start: String, targets: Array, req: Dictionary = {}) -> Dictionary:
	var alloc := {start: true}
	for _i in targets.size():
		var rest := targets.filter(func(t): return not alloc.has(t))
		if rest.is_empty():
			break
		if not grow_to(data, alloc, func(id): return rest.has(id)):
			return {"points": -1, "allocated": alloc.keys(), "ok": false}
	for _i in 120:
		var attrs := attributes_of(data, alloc.keys())
		var missing := ""
		for a in req:
			if int(attrs.get(a, 0)) < int(req[a]):
				missing = a
				break
		var short_axis := ""
		if missing == "":
			var pts := axis_points_of(data, alloc.keys())
			for id in alloc:
				var need: Dictionary = data.nodes[id].get("requires", {})
				for ax in need:
					if float(pts.get(ax, 0.0)) < float(need[ax]):
						short_axis = ax
						break
				if short_axis != "":
					break
		if missing == "" and short_axis == "":
			return {"points": alloc.size() - 1, "allocated": alloc.keys(), "ok": true}
		var grew := false
		if missing != "":
			grew = grow_to(data, alloc, func(id): return int(data.nodes[id].get("attributes", {}).get(missing, 0)) > 0)
		else:
			grew = grow_to(data, alloc, func(id): return str(data.nodes[id].get("axis", "")) == short_axis or ((data.nodes[id].get("axes", []) as Array).size() == 2 and (data.nodes[id]["axes"] as Array).has(short_axis)))
		if not grew:
			break
	return {"points": -1, "allocated": alloc.keys(), "ok": false}
