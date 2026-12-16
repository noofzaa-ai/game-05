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
	host.free()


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
	var cloth := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		if not node.visible or not node.is_visible_in_tree():
			continue
		if str(node.name).ends_with("StudioInk") or node.has_meta("studio05_ink"):
			hulls += 1
			continue
		if str(node.name) == "HubCloth":
			cloth += 1
		var mat = node.get_active_material(0)
		if mat is ShaderMaterial:
			var part := int(mat.get_shader_parameter("part"))
			if part == 1:
				face += 1
			elif part == 2:
				hair += 1
	ctx.check("a near summoner keeps the face and the hair", face >= 1 and hair >= 1)
	ctx.check("a near summoner's cloth is folded and its ink hulls are gone", cloth >= 1 and hulls == 0)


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
