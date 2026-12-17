extends RefCounted
## Pins the hub crowd split (Boss 2026-12-16): the nearest FULL Summoners stay the real rig,
## everyone past them is the cheap stand-in, and names plus golden cards stop at SHOW_M.
## A far Summoner has no orbit. A near orbit is the one MultiMesh the card script already uses.

const Remotes := preload("res://client/hub_sky/hub_remotes.gd")


class Host extends Node3D:
	var player: Node3D


func run(ctx) -> void:
	ctx.check("the near set is eight and names stop at 12 m", Remotes.FULL == 8 and is_equal_approx(Remotes.SHOW_M, 12.0))
	var host := Host.new()
	var player := Node3D.new()
	player.name = "Summoner"
	host.player = player
	host.add_child(player)
	var remotes = Remotes.new()
	remotes.name = "Remotes"
	host.add_child(remotes)
	ctx.root.add_child(host)
	var rows := _rows()
	remotes.apply_rows(rows, "me")
	ctx.check("the player's own row is not a remote", remotes.remote_count() == 11)
	remotes._process(0.1)
	ctx.check("only one full rig is built per frame", _full_count(remotes, 11) == 1 and remotes.visual_kind("p0") == "full")
	for i in 8:
		remotes._process(0.1)
	_check_split(ctx, remotes, {
		"p0": "full", "p1": "full", "p2": "full", "p3": "full",
		"p4": "full", "p5": "full", "p6": "full", "p7": "full",
		"p8": "cheap", "p9": "cheap", "p10": "cheap",
	})
	ctx.check("three stand-ins are drawn for the three far summoners", remotes.cheap_shown() == 3)
	_check_near(ctx, remotes)
	_check_cards(ctx, remotes, ["p0", "p1", "p2", "p3", "p4", "p5", "p6", "p7"], ["p8", "p9"])
	ctx.check("a cheap summoner past 12 m has no name and no cards", not remotes.name_visible("p10") and not remotes.orbit_visible("p10"))
	ctx.check("a cheap summoner inside 12 m keeps the name and not the cards", remotes.name_visible("p8") and remotes.name_visible("p9") and not remotes.orbit_visible("p8"))
	rows[0]["x"] = 30.0
	remotes.apply_rows(rows, "me")
	remotes._process(0.1)
	ctx.check("the stand-in count follows the swap", remotes.cheap_shown() == 3)
	ctx.check("walking out of the near eight drops the full rig", remotes.visual_kind("p0") == "cheap" and remotes.get_node_or_null("Remote_p0/Model") == null)
	ctx.check("walking into the near eight builds the full rig", remotes.visual_kind("p8") == "full" and remotes.get_node_or_null("Remote_p8/Model") != null)
	ctx.check("the swapped far summoner drops the name past 12 m", not remotes.name_visible("p0") and not remotes.orbit_visible("p0"))
	ctx.check("the new eighth keeps cards inside 12 m", remotes.orbit_visible("p8") and remotes.name_visible("p8"))
	ctx.check("a cheap summoner still has no full-rig pieces", _visible_meshes(remotes.get_node("Remote_p0")) == 0)
	_check_hysteresis(ctx, remotes, rows)
	_check_glide(ctx, remotes, rows)
	host.free()


func _full_count(remotes, n: int) -> int:
	var count := 0
	for i in n:
		if remotes.visual_kind("p%d" % i) == "full":
			count += 1
	return count


## p7 (full, 7 m) and p9 (cheap, 9 m... moved to the edge) hover around rank 8: no flip-flop.
func _check_hysteresis(ctx, remotes, rows: Array) -> void:
	# Now the full set is p1..p8; p8 sits at 9 m (the 8th) and p9 at 10 m.
	# p9 steps 0.4 m closer than p8 and back, every snapshot: inside the margin, nobody swaps.
	var flips := 0
	var kind_before: String = remotes.visual_kind("p8")
	for i in 30:
		rows[9]["x"] = 8.6 if i % 2 == 0 else 9.4
		remotes.apply_rows(rows, "me")
		remotes._process(0.1)
		var kind: String = remotes.visual_kind("p8")
		if kind != kind_before:
			flips += 1
		kind_before = kind
	ctx.check("a remote hovering at rank 8 does not flip full/cheap", flips == 0 and remotes.visual_kind("p8") == "full" and remotes.visual_kind("p9") == "cheap")
	# A clear swap (p9 walks well inside) still happens.
	rows[9]["x"] = 7.5
	rows[8]["x"] = 11.5
	for i in 20:
		remotes.apply_rows(rows, "me")
		remotes._process(0.1)
	ctx.check("a stand-in that is clearly closer gets the full rig", remotes.visual_kind("p9") == "full" and remotes.visual_kind("p8") == "cheap")


## A walker snapshotted at 10 Hz glides: drawn speed stays steady between snapshots, no move-then-wait.
func _check_glide(ctx, remotes, rows: Array) -> void:
	var walker: Dictionary = rows[1]
	var x := float(walker.x)
	var frame := 1.0 / 60.0
	var since := 0.0
	var steps: Array = []
	var last := (remotes.get_node("Remote_p1") as Node3D).position.x
	for f in 120:
		since += frame
		if since >= 0.1:
			since -= 0.1
			x += 0.665
			walker["x"] = x
			remotes.apply_rows(rows, "me")
		remotes._process(frame)
		var now := (remotes.get_node("Remote_p1") as Node3D).position.x
		if f >= 40:
			steps.append(now - last)
		last = now
	var low := INF
	var high := -INF
	for step in steps:
		low = minf(low, step)
		high = maxf(high, step)
	var even: float = 0.665 / 6.0
	ctx.check("a 10 Hz runner glides with no pause between snapshots (%.3f..%.3f m/frame)" % [low, high], low > even * 0.5 and high < even * 1.6)


func _check_split(ctx, remotes, kinds: Dictionary) -> void:
	for id in kinds:
		ctx.check("%s is %s" % [id, kinds[id]], remotes.visual_kind(id) == kinds[id])
		var model: Node = remotes.get_node_or_null("Remote_%s/Model" % id)
		if kinds[id] == "cheap":
			ctx.check("%s has no summoner rig" % id, model == null and _visible_meshes(remotes.get_node("Remote_%s" % id)) == 0)
		else:
			ctx.check("%s is in the tree" % id, model != null)


func _check_near(ctx, remotes) -> void:
	var model: Node = remotes.get_node("Remote_p1/Model")
	ctx.check("a near summoner loaded the real rig", model.has_method("is_summoner") and model.is_summoner())
	var hulls := 0
	var face := 0
	var hair := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		if not node.visible or not node.is_visible_in_tree():
			continue
		if str(node.name).ends_with("StudioInk") or node.has_meta("studio05_ink"):
			hulls += 1
			continue
		var mat = node.get_active_material(0)
		if mat is ShaderMaterial:
			var part := int(mat.get_shader_parameter("part"))
			if part == 1:
				face += 1
			elif part == 2:
				hair += 1
	ctx.check("a near summoner keeps the face, the hair, and the ink outline", face >= 1 and hair >= 1 and hulls >= 1)


func _check_cards(ctx, remotes, with_cards: Array, without_cards: Array) -> void:
	for id in with_cards:
		var orbit: Node = remotes.get_node_or_null("Remote_%s/CardOrbit" % id)
		var multi: Array = orbit.find_children("*", "MultiMeshInstance3D", true, false) if orbit != null else []
		var plain: Array = orbit.find_children("*", "MeshInstance3D", true, false) if orbit != null else []
		ctx.check("%s has one card draw" % id, remotes.orbit_visible(id) and remotes.name_visible(id) and multi.size() == 1 and plain.size() == 0)
	for id in without_cards:
		ctx.check("%s has no card orbit" % id, remotes.get_node_or_null("Remote_%s/CardOrbit" % id) == null and not remotes.orbit_visible(id))


func _visible_meshes(root: Node) -> int:
	var count := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if node.visible and node.is_visible_in_tree():
			count += 1
	return count


func _rows() -> Array:
	var rows: Array = []
	# x is the distance from the player at the origin. 1..8 are the near eight (8 m is inside 12 m).
	# 9 and 10 are cheap but still inside 12 m. 20 is cheap and past the name.
	var places := [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 20.0]
	for i in places.size():
		rows.append({
			"id": "p%d" % i, "name": "S%d" % i,
			"x": places[i], "z": 0.0, "fx": 0.0, "fz": 1.0,
			"moving": 0, "running": 0,
			"hair": "a", "hair_color": "#2a1c12", "iris": 11, "skin": "tan", "outfit": "academy",
		})
	rows.append({"id": "me", "name": "Me", "x": 0.0, "z": 0.0, "hair": "a", "outfit": "academy"})
	return rows
