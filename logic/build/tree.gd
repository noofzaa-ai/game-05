extends RefCounted
## Round passive tree rules (docs/adr/0002-build-system.md): allocation validity, shortest path cost and the mods an
## allocation grants. Works on logic/build/build_data.gd (nodes + edges). Points are spent per node; a start is free.
## Nothing here (or anywhere) may add an edge or allocate an unconnected node: the only way in is along edges.
## Pure rules: no nodes, no client, no GameState.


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


## The mods of an allocation, in sorted node-id order (deterministic).
static func mods_of(data, allocated: Array) -> Array:
	var ids: Array = allocated.map(func(i): return str(i))
	ids.sort()
	var out: Array = []
	for id in ids:
		for mod in data.nodes.get(id, {}).get("mods", []):
			out.append((mod as Dictionary).duplicate(true))
	return out
