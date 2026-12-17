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
	ctx.check("the hub match uses the same slack, sample cap and live window", ("HUB_SLACK = %s" % Presence.SPEED_SLACK) in rules and ("HUB_MAX_DT = %s" % Presence.MAX_SAMPLE_SEC) in rules and ("HUB_LIVE = %d" % Presence.LIVE_TICKS) in rules and ("HUB_RESYNC = %d" % Presence.RESYNC_TICKS) in rules)
	ctx.check("the hub match judges from the last accepted tick and keeps the newest packet", "if (reason) { actor.refused = tick; return false; }" in rules and "newest[actor.id] = body;" in rules)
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
	var fast: Dictionary = Presence.send(link, "bram", {"x": 6.0, "z": 1.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, 0.3)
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
	_check_timing(ctx, profile)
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


## The 10 Hz judge against real senders: a 30 fps runner, hitches, jitter, stalls and cheats.
func _check_timing(ctx, profile) -> void:
	var link := Presence.bus()
	Presence.connect_player(link, "run", profile, "Runner")
	var speed := Presence.run_speed()
	# A runner on a 30 fps client: one send every 4 frames (0.1333 s). Each packet lands in the first
	# server tick after it was sent, plus 0..1 tick of jitter. Some ticks get none, some get two.
	var arrivals := {}
	var t := 0.0
	var pos := Vector2(-10.0, 0.0)
	var heading := Vector2.RIGHT
	var sent := 0
	var frame := 1.0 / 30.0
	var next_send := 0.0
	var hitch_at := 3.0
	while t < 12.0:
		var dt := frame
		if t >= hitch_at and t < hitch_at + frame:
			dt = 0.6 # a 600 ms frame hitch: physics catches up at most 8 steps of 1/60 s
		var moved := minf(dt, 8.0 / 60.0) * speed
		pos += heading * moved
		if absf(pos.x) > 12.0:
			heading = -heading
		t += dt
		if t >= next_send:
			next_send = t + 0.1
			var tick := int(ceil(t * 10.0)) + (1 if sent % 3 == 1 else 0)
			if not arrivals.has(tick):
				arrivals[tick] = []
			arrivals[tick].append({"id": "run", "sample": {"x": pos.x, "z": pos.y, "fx": heading.x, "fz": heading.y, "moving": 1, "running": 1}})
			sent += 1
	var refused := 0
	var two := 0
	var ticks: Array = arrivals.keys()
	ticks.sort()
	for tick in ticks:
		if (arrivals[tick] as Array).size() > 1:
			two += 1
		var out: Dictionary = Presence.send_tick(link, arrivals[tick], float(tick) / 10.0)
		if not out.run.ok:
			refused += 1
	ctx.check("a 30 fps runner with jitter and a 600 ms hitch is never refused (%d refused, %d double ticks)" % [refused, two], refused == 0 and two > 0)
	var last: Dictionary = _row(Presence.snapshot(link.town, 1), "run")
	ctx.check("the runner ends where the client is", Vector2(float(last.x), float(last.z)).distance_to(pos) < 0.01)
	# Two packets in one tick: the newest place is the one kept.
	var now := 20.0
	Presence.send(link, "run", {"x": 0.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 0, "running": 0}, now)
	now += 0.1
	var both: Dictionary = Presence.send_tick(link, [
		{"id": "run", "sample": {"x": 0.6, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}},
		{"id": "run", "sample": {"x": 1.3, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}},
	], now)
	last = _row(Presence.snapshot(link.town, 1), "run")
	ctx.check("two packets in one tick keep the newest", both.run.ok and is_equal_approx(float(last.x), 1.3))
	# A 0.8 s network stall mid-run: the first late sample is refused, the next tick recovers.
	now += 2.0
	Presence.send(link, "run", {"x": 0.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 0, "running": 0}, now)
	var stalled: Dictionary = Presence.send(link, "run", {"x": 0.9 * speed, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, now + 0.9)
	var after: Dictionary = Presence.send(link, "run", {"x": 1.0 * speed, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, now + 1.0)
	last = _row(Presence.snapshot(link.town, 1), "run")
	ctx.check("after a stall refusal the runner recovers on the next tick", not stalled.ok and stalled.error == "speed" and after.ok and is_equal_approx(float(last.x), speed))
	# Cheats: a real teleport, and a steady 2x speed hack.
	now += 3.0
	var tp: Dictionary = Presence.send(link, "run", {"x": speed + 9.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, now + 0.1)
	var tp2: Dictionary = Presence.send(link, "run", {"x": speed + 9.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, now + 0.2)
	last = _row(Presence.snapshot(link.town, 1), "run")
	ctx.check("a real teleport is still refused, even after a refusal", not tp.ok and tp.error == "teleport" and not tp2.ok and is_equal_approx(float(last.x), speed))
	var start := float(last.x)
	var claim := start
	var clock := now + 0.2
	var hack_refused := 0
	for i in 50:
		clock += 0.1
		claim = minf(claim + speed * 2.0 * 0.1, 24.0)
		if not Presence.send(link, "run", {"x": claim, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, clock).ok:
			hack_refused += 1
		if claim >= 24.0:
			break
	last = _row(Presence.snapshot(link.town, 1), "run")
	var gained := float(last.x) - start
	var elapsed := clock - (now + 0.2)
	ctx.check("a 2x speed hack is held to the run cap (%.1f m in %.1f s, %d refused)" % [gained, elapsed, hack_refused], hack_refused > 0 and gained <= Presence.reach_metres(elapsed + Presence.MAX_SAMPLE_SEC))
	_check_resync(ctx, profile)


## The hub is cosmetic: nobody stays frozen. An unbroken 1.5 s refused streak ends in one resync.
func _check_resync(ctx, profile) -> void:
	var link := Presence.bus()
	Presence.connect_player(link, "r", profile, "R")
	var speed := Presence.run_speed()
	var at := 0.0
	Presence.send(link, "r", {"x": -12.0, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, 0.0)
	# A 1.3 s stall mid-run (8.6 m, past the teleport cap), then the runner keeps sending at 10 Hz.
	var x := -12.0 + speed * 1.3
	var clock := 1.3
	var recovered_at := -1.0
	var refusals := 0
	while clock < 4.0:
		var out: Dictionary = Presence.send(link, "r", {"x": x, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, clock)
		if out.ok:
			recovered_at = clock
			break
		refusals += 1
		clock += 0.1
		x += speed * 0.1
	var row: Dictionary = _row(Presence.snapshot(link.town, 1), "r")
	ctx.check("a 1.3 s stall recovers via resync within ~1.5 s (%d refused, back at %.1f s)" % [refusals, recovered_at], recovered_at > 1.3 and recovered_at - 1.3 <= 1.6 and is_equal_approx(float(row.x), x))
	# Teleport spam: every 9 m jump refused until a 1.5 s refused streak, then one resync, then refused again.
	clock += 1.0
	at = float(row.x)
	Presence.send(link, "r", {"x": at, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 0, "running": 0}, clock)
	var results: Array = []
	for i in 20:
		clock += 0.1
		var here := float(_row(Presence.snapshot(link.town, 1), "r").x)
		var target := here + (9.0 if here < 0.0 else -9.0)
		results.append(Presence.send(link, "r", {"x": target, "z": 0.0, "fx": 1.0, "fz": 0.0, "moving": 1, "running": 1}, clock).ok)
	var first_ok := results.find(true)
	var oks := results.count(true)
	ctx.check("teleport spam is refused for 1.5 s, then one resync (first accept at #%d, %d accepts)" % [first_ok, oks], first_ok == Presence.RESYNC_TICKS and oks == 1)
