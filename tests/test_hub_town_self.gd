extends RefCounted
## Sky Island rubber-band regression (Boss 2026-12-17 "ดึงขา"): the server's echo of the player's own row is a
## round trip old, so it always trails a walking Summoner. A snapshot must never move the local body or clear its
## walk path; it only feeds the other players' rows to the remotes.

const Town := preload("res://client/online/hub_town.gd")


class Host extends Node3D:
	var player: Node3D
	var path := PackedVector3Array()
	var facing := Vector2.DOWN
	var ready_to_walk := true


class FakeRemotes extends Node:
	var rows: Array = []
	var self_id := ""

	func apply_rows(actors: Array, own: String) -> void:
		rows = actors
		self_id = own


class FakeSession:
	var user_id := "me"


class FakeMessage:
	var match_id := "m1"
	var op_code := 2
	var data := ""


func run(ctx) -> void:
	var host := Host.new()
	var player := Node3D.new()
	host.player = player
	host.add_child(player)
	var remotes := FakeRemotes.new()
	remotes.name = "Remotes"
	host.add_child(remotes)
	var town = Town.new()
	town.world = host
	host.add_child(town)
	ctx.root.add_child(host)
	var online = ctx.root.get_node_or_null("Online")
	var old_session = online.session if online != null else null
	if online != null:
		online.session = FakeSession.new()
	town.match_id = "m1"
	player.position = Vector3(6.0, 0.0, 2.0)
	town._sent = Vector3(6.0, 0.0, 2.0)
	host.path = PackedVector3Array([Vector3(8.0, 0.0, 2.0), Vector3(10.0, 0.0, 2.0)])
	var message := FakeMessage.new()
	message.data = JSON.stringify({"actors": [
		{"id": "me", "x": 1.0, "z": 2.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1},
		{"id": "bram", "x": 3.0, "z": 4.0, "fx": 0.0, "fz": 1.0, "moving": 0, "running": 0},
	]})
	town._snapshot(message)
	ctx.check("hub snapshot: a stale own echo 5 m behind does not move the player", player.position.is_equal_approx(Vector3(6.0, 0.0, 2.0)))
	ctx.check("hub snapshot: the walk path is kept", host.path.size() == 2 and host.path[1].is_equal_approx(Vector3(10.0, 0.0, 2.0)))
	ctx.check("hub snapshot: the remotes still get the rows and the own id", remotes.rows.size() == 2 and remotes.self_id == ("me" if online != null else ""))
	message.match_id = "other"
	remotes.rows = []
	town._snapshot(message)
	ctx.check("hub snapshot: another match's state is ignored", remotes.rows.is_empty() and player.position.is_equal_approx(Vector3(6.0, 0.0, 2.0)))
	ctx.check("hub town has no self-snap distance left", not "SNAP_METRES" in FileAccess.get_file_as_string("res://client/online/hub_town.gd"))
	if online != null:
		online.session = old_session
	town.match_id = ""
	host.free()
