extends RefCounted
## Sky Island online presence (Boss 2026-12-16): a fake bus stands in for the Nakama match.
## Join, move, leave, the look read from the profile, speed and teleport refusals, and the instance cap.

const Presence := preload("res://logic/hub_presence.gd")
const F := preload("res://tests/online_fixture.gd")
const Town := preload("res://client/online/hub_town.gd")
const Account := preload("res://client/online/account_status.gd")


class _Link:
	var status: int
	var session
	var client


func run(ctx) -> void:
	var rules := FileAccess.get_file_as_string("res://server/names/runtime/src/hub.ts")
	ctx.check("the hub match is registered", "zorx_hub_v1" in FileAccess.get_file_as_string("res://server/names/runtime/src/main.ts"))
	ctx.check("the hub match uses the same cap, tick, teleport and island", "HUB_CAP = 40" in rules and "HUB_TICK = 10" in rules and "HUB_TELEPORT = 8" in rules and "HUB_RADIUS = 26" in rules and "HUB_RUN = 3.8 * 1.75" in rules)
	ctx.check("a hub step cannot outrun the island run", is_equal_approx(Presence.run_speed(), 3.8 * 1.75) and Presence.step_limit(0.1) < 1.0 and Presence.step_limit(0.1) > 0.5)
	var offline := _Link.new()
	offline.status = Account.Status.OFFLINE
	ctx.check("offline shows nobody else", not Town.should_link(null) and not Town.should_link(offline))
	offline.status = Account.Status.AUTHENTICATED
	offline.session = {}
	offline.client = {}
	ctx.check("a signed-in player links", Town.should_link(offline))
	var node := Town.new()
	ctx.check("a building panel keeps the player in the hub", node.process_mode == Node.PROCESS_MODE_ALWAYS)
	node.free()
	var profile = F.make().profile
	profile.appearance["summoner_hair"] = "a"
	profile.appearance["summoner_iris"] = "13"
	profile.appearance["summoner_skin"] = "tan"
	profile.appearance["summoner_outfit"] = "royal"
	profile.gacha["owned"] = {"summoner": ["royal"]}
	var link := Presence.bus()
	var joined: Dictionary = Presence.connect_player(link, "ada", profile, "Ada")
	var other: Dictionary = Presence.connect_player(link, "bram", profile, "  Bram  ")
	ctx.check("two players share one hub instance", joined.ok and other.ok and int(joined.instance) == int(other.instance))
	ctx.check("a join with no profile is refused", not Presence.join(link.town, "x", null, "X").ok)
	var spawn := {"x": 0.0, "z": 1.0, "fx": 0.0, "fz": 1.0, "moving": 0, "running": 0, "look": {"hair": "e", "outfit": "academy"}, "name": "Bob"}
	ctx.check("the first place is the spawn", Presence.send(link, "ada", spawn, 0.0).ok)
	var bram := {"x": 1.0, "z": 1.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 0, "hair": "e", "outfit": "ranger"}
	ctx.check("the other player spawns", Presence.send(link, "bram", bram, 0.0).ok)
	var seen: Dictionary = _row(Presence.inbox(link, "ada"), "bram")
	ctx.check("Ada sees Bram, and the packet's look and name are ignored", seen.get("name", "") == "Bram" and seen.get("hair", "") == "a" and seen.get("outfit", "") == "royal" and int(seen.get("iris", 0)) == 13 and seen.get("skin", "") == "tan" and is_equal_approx(float(seen.get("x", -1)), 1.0))
	var walked: Dictionary = Presence.send(link, "bram", {"x": 1.5, "z": 1.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 0}, 0.2)
	var moved: Dictionary = _row(Presence.snapshot(link.town, int(joined.instance)), "bram")
	ctx.check("a walk within the run cap is kept", walked.ok and is_equal_approx(float(moved.get("x", 0.0)), 1.5))
	var fast: Dictionary = Presence.send(link, "bram", {"x": 4.0, "z": 1.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, 0.3)
	moved = _row(Presence.snapshot(link.town, int(joined.instance)), "bram")
	ctx.check("a step faster than running is refused", not fast.ok and fast.error == "speed" and is_equal_approx(float(moved.get("x", 0.0)), 1.5))
	var jumped: Dictionary = Presence.send(link, "bram", {"x": 14.0, "z": 1.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, 0.4)
	moved = _row(Presence.snapshot(link.town, int(joined.instance)), "bram")
	ctx.check("a teleport is refused", not jumped.ok and jumped.error == "teleport" and is_equal_approx(float(moved.get("x", 0.0)), 1.5))
	var paused: Dictionary = Presence.send(link, "bram", {"x": 8.0, "z": 1.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, 100.0)
	moved = _row(Presence.snapshot(link.town, int(joined.instance)), "bram")
	ctx.check("a long pause does not buy a longer step", not paused.ok and paused.error == "speed" and is_equal_approx(float(moved.get("x", 0.0)), 1.5))
	var along := 0.0
	var clock := 10.0
	var reached := true
	while along < 24.0:
		var next := minf(along + 3.0, 24.0)
		var step: Dictionary = Presence.send(link, "ada", {"x": next, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, clock)
		if not step.ok:
			reached = false
			break
		along = next
		clock += 0.5
	var off: Dictionary = Presence.send(link, "ada", {"x": 27.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 0}, clock + 0.5)
	var ada: Dictionary = _row(Presence.snapshot(link.town, int(joined.instance)), "ada")
	ctx.check("a walk to the rim stays, and a step off the island is refused", reached and not off.ok and off.error == "bounds" and is_equal_approx(float(ada.get("x", 0.0)), 24.0))
	profile.appearance["summoner_hair"] = "c"
	var refreshed: Dictionary = Presence.refresh(link, "bram", profile)
	moved = _row(Presence.snapshot(link.town, int(joined.instance)), "bram")
	ctx.check("a look refresh reads the profile again", refreshed.ok and moved.get("hair", "") == "c" and moved.get("outfit", "") == "royal")
	Presence.drop_player(link, "bram")
	ctx.check("leaving drops Bram from Ada's hub", _row(Presence.inbox(link, "ada"), "bram").is_empty() and Presence.instance_of(link.town, "bram") == 0)
	var town := Presence.make()
	for i in Presence.CAPACITY:
		var seat: Dictionary = Presence.join(town, "p%d" % i, profile, "P")
		if not seat.ok or int(seat.instance) != 1:
			ctx.check("the first %d seats fill one instance" % Presence.CAPACITY, false)
			return
	var extra: Dictionary = Presence.join(town, "overflow", profile, "Over")
	ctx.check("player %d opens the next instance" % [Presence.CAPACITY + 1], extra.ok and int(extra.instance) == 2 and Presence.count(town, 1) == Presence.CAPACITY and Presence.count(town, 2) == 1)
	Presence.leave(town, "p0")
	var back: Dictionary = Presence.join(town, "returning", profile, "Back")
	ctx.check("a free seat is reused before a third instance", back.ok and int(back.instance) == 1 and Presence.count(town, 1) == Presence.CAPACITY)
	Presence.intent(town, "overflow", {"x": 2.0, "z": 2.0, "fx": 0.0, "fz": 1.0, "moving": 0, "running": 0}, 0.0)
	ctx.check("the two instances do not see each other", _row(Presence.snapshot(town, 1), "overflow").is_empty() and not _row(Presence.snapshot(town, 2), "overflow").is_empty())


func _row(rows: Array, id: String) -> Dictionary:
	if rows.is_empty():
		return {}
	var last = rows[-1]
	var list: Array = last if last is Array else rows
	# An inbox entry is a snapshot array. A snapshot array's first item is a player dict.
	if not last is Array and last is Dictionary and rows.size() > 0 and not (rows[0] is Array):
		list = rows
	for row in list:
		if row is Dictionary and str(row.get("id", "")) == id:
			return row
	return {}
