extends RefCounted
## Sky Island town presence (Boss 2026-12-16).
##
## One Nakama match per hub instance (server/names/runtime/src/hub.ts, label zorx-hub-v1, 10 Hz, cap 40).
## This script is the same rules, so headless tests can run them on a fake bus with no Nakama.
## Keep the numbers in lockstep with hub.ts.
##
## A client packet may carry only a place, a facing and a move/run flag. The look and the name come from
## the profile the server already stored. The island is about 50 m across, so the instance is the interest
## set: everyone in it is streamed, and a full instance opens the next one. The client still draws the
## nearest few in full and the rest cheaper.

const Movement := preload("res://logic/movement.gd")
const Look := preload("res://logic/summoner_look.gd")

const TICK_HZ := 10
const CAPACITY := 40
const ISLAND_RADIUS := 26.0
const SPEED_SLACK := 1.25
const MAX_SAMPLE_SEC := 0.45
## A refusal this recent proves the sender kept talking (hub.ts HUB_LIVE = 3 ticks).
const LIVE_TICKS := 3
## The hub is cosmetic: after this many ticks of unbroken refusals the newest on-island sample is
## accepted once as a resync (hub.ts HUB_RESYNC). Teleports inside that window stay refused.
const RESYNC_TICKS := 15
const TELEPORT_METRES := 8.0
const NAME_CAP := 24


static func run_speed() -> float:
	return Movement.SPEED * Movement.RUN_MULTIPLIER


## Furthest a legal sample may travel. Elapsed time is capped so a long pause cannot buy a teleport.
static func step_limit(dt: float) -> float:
	return reach_metres(clampf(dt, 0.0, MAX_SAMPLE_SEC))


static func reach_metres(seconds: float) -> float:
	return run_speed() * maxf(seconds, 0.0) * SPEED_SLACK + 0.05


## Seconds of running the next sample may spend (same rule as hub.ts hubReach).
## actor.t is the last ACCEPTED time, so a refusal never shrinks the next window. Unspent time is
## banked in actor.spare (capped at MAX_SAMPLE_SEC), so a 30 fps sender or two packets in one tick pass.
## A silent gap is capped at MAX_SAMPLE_SEC. A refusal within LIVE_TICKS proves the sender kept talking,
## so the next sample may cover all the time since the last accepted place (TELEPORT_METRES still holds).
static func reach_seconds(actor: Dictionary, now_sec: float) -> float:
	var reach := maxf(float(actor.get("spare", MAX_SAMPLE_SEC)), 0.0) + maxf(now_sec - float(actor.t), 0.0)
	var refused := float(actor.get("refused", -1000.0))
	var live := refused >= float(actor.t) and now_sec - refused <= float(LIVE_TICKS) / float(TICK_HZ) + 0.001
	return reach if live else minf(reach, MAX_SAMPLE_SEC)


static func make() -> Dictionary:
	return {"next": 1, "instances": [], "who": {}}


static func bus() -> Dictionary:
	return {"town": make(), "inbox": {}}


## Joins the first instance with a free seat, or opens one. No place yet: the first sample is the spawn
## (a saved hub spot, anywhere on the island). A second join of the same id keeps the seat.
static func join(town: Dictionary, user_id: String, profile, display_name: String) -> Dictionary:
	if user_id.is_empty() or profile == null:
		return {"ok": false, "error": "who"}
	if town.who.has(user_id):
		return {"ok": true, "instance": int(town.who[user_id]), "error": ""}
	var home: Dictionary = {}
	for inst in town.instances:
		if inst.players.size() < CAPACITY:
			home = inst
			break
	if home.is_empty():
		home = {"id": int(town.next), "players": {}}
		town.next = int(town.next) + 1
		town.instances.append(home)
	home.players[user_id] = {
		"id": user_id,
		"name": _name(display_name),
		"x": 0.0, "z": 0.0, "fx": 0.0, "fz": 1.0,
		"moving": false, "running": false, "spawned": false, "t": 0.0,
		"spare": MAX_SAMPLE_SEC, "refused": -1000.0, "streak": -1000.0,
		"look": _look(profile),
	}
	town.who[user_id] = int(home.id)
	return {"ok": true, "instance": int(home.id), "error": ""}


## One movement sample. Extra keys (look, outfit, hair, name) are ignored.
## "spawn" accepts any point on the island. After that, a step past the run cap is "speed",
## a jump past TELEPORT_METRES is "teleport", and a point off the island is "bounds".
## A refusal leaves the last accepted place (and its time) where it was.
static func intent(town: Dictionary, user_id: String, sample: Dictionary, now_sec: float) -> Dictionary:
	var actor: Dictionary = _actor(town, user_id)
	if actor.is_empty():
		return {"ok": false, "error": "absent", "instance": 0}
	var x := float(sample.get("x", 0.0))
	var z := float(sample.get("z", 0.0))
	var instance := int(town.who[user_id])
	if not _on_island(x, z):
		actor.refused = now_sec
		return {"ok": false, "error": "bounds", "instance": instance}
	if not bool(actor.spawned):
		actor.spare = MAX_SAMPLE_SEC
		_place(actor, sample, x, z, now_sec)
		actor.spawned = true
		return {"ok": true, "error": "", "instance": instance}
	var dist := Vector2(x - float(actor.x), z - float(actor.z)).length()
	var reach := reach_seconds(actor, now_sec)
	var error := ""
	if dist > TELEPORT_METRES:
		error = "teleport"
	elif dist > reach_metres(reach):
		error = "speed"
	if not error.is_empty():
		if _resync(actor, now_sec):
			actor.spare = MAX_SAMPLE_SEC
			_place(actor, sample, x, z, now_sec)
			return {"ok": true, "error": "", "instance": instance, "resync": true}
		actor.refused = now_sec
		return {"ok": false, "error": error, "instance": instance}
	actor.spare = minf(MAX_SAMPLE_SEC, maxf(0.0, reach - dist / (run_speed() * SPEED_SLACK)))
	_place(actor, sample, x, z, now_sec)
	return {"ok": true, "error": "", "instance": instance}


## Re-reads the look from the profile. A packet cannot do this.
static func refresh_look(town: Dictionary, user_id: String, profile) -> Dictionary:
	var actor: Dictionary = _actor(town, user_id)
	if actor.is_empty() or profile == null:
		return {"ok": false, "error": "absent", "instance": 0}
	actor.look = _look(profile)
	return {"ok": true, "error": "", "instance": int(town.who[user_id])}


static func leave(town: Dictionary, user_id: String) -> void:
	if not town.who.has(user_id):
		return
	var instance := int(town.who[user_id])
	town.who.erase(user_id)
	for inst in town.instances:
		if int(inst.id) == instance:
			inst.players.erase(user_id)
			return


static func instance_of(town: Dictionary, user_id: String) -> int:
	return int(town.who.get(user_id, 0))


static func count(town: Dictionary, instance: int) -> int:
	for inst in town.instances:
		if int(inst.id) == instance:
			return inst.players.size()
	return 0


## Spawned players in this instance. That list is the interest set.
static func snapshot(town: Dictionary, instance: int) -> Array:
	var out: Array = []
	for inst in town.instances:
		if int(inst.id) != instance:
			continue
		for user_id in inst.players:
			var actor: Dictionary = inst.players[user_id]
			if not bool(actor.spawned):
				continue
			var look: Dictionary = actor.look
			out.append({
				"id": str(actor.id), "name": str(actor.name),
				"x": float(actor.x), "z": float(actor.z),
				"fx": float(actor.fx), "fz": float(actor.fz),
				"moving": bool(actor.moving), "running": bool(actor.running),
				"hair": str(look.get("hair", "")), "hair_color": str(look.get("hair_color", "")),
				"iris": int(look.get("iris", 0)), "skin": str(look.get("skin", "")),
				"outfit": str(look.get("outfit", "")),
			})
		return out
	return out


static func connect_player(link: Dictionary, user_id: String, profile, display_name: String) -> Dictionary:
	var result: Dictionary = join(link.town, user_id, profile, display_name)
	if result.get("ok", false):
		if not link.inbox.has(user_id):
			link.inbox[user_id] = []
		_publish(link, int(result.instance))
	return result


static func send(link: Dictionary, user_id: String, sample: Dictionary, now_sec: float) -> Dictionary:
	var result: Dictionary = intent(link.town, user_id, sample, now_sec)
	if result.get("ok", false):
		_publish(link, int(result.instance))
	return result


## One server tick (hub.ts hubLoop): packets arrive in order as {"id", "sample"}. When one sender has
## several in the tick, only the NEWEST place is judged. Returns {id: result}.
static func send_tick(link: Dictionary, packets: Array, now_sec: float) -> Dictionary:
	var newest := {}
	for packet in packets:
		if packet is Dictionary and packet.get("sample") is Dictionary:
			newest[str(packet.get("id", ""))] = packet.sample
	var out := {}
	for user_id in newest:
		out[user_id] = send(link, user_id, newest[user_id], now_sec)
	return out


static func refresh(link: Dictionary, user_id: String, profile) -> Dictionary:
	var result: Dictionary = refresh_look(link.town, user_id, profile)
	if result.get("ok", false):
		_publish(link, int(result.instance))
	return result


static func drop_player(link: Dictionary, user_id: String) -> void:
	var instance := instance_of(link.town, user_id)
	leave(link.town, user_id)
	link.inbox.erase(user_id)
	if instance > 0:
		_publish(link, instance)


static func inbox(link: Dictionary, user_id: String) -> Array:
	var rows = link.inbox.get(user_id, [])
	return rows if rows is Array else []


static func _publish(link: Dictionary, instance: int) -> void:
	var rows := snapshot(link.town, instance)
	for inst in link.town.instances:
		if int(inst.id) != instance:
			continue
		for user_id in inst.players:
			if link.inbox.has(user_id):
				(link.inbox[user_id] as Array).append(rows)
		return


static func _actor(town: Dictionary, user_id: String) -> Dictionary:
	if not town.who.has(user_id):
		return {}
	var instance := int(town.who[user_id])
	for inst in town.instances:
		if int(inst.id) == instance:
			var found = inst.players.get(user_id, {})
			return found if found is Dictionary else {}
	return {}


static func _place(actor: Dictionary, sample: Dictionary, x: float, z: float, now_sec: float) -> void:
	actor.x = x
	actor.z = z
	actor.fx = clampf(float(sample.get("fx", 0.0)), -1.0, 1.0)
	actor.fz = clampf(float(sample.get("fz", 1.0)), -1.0, 1.0)
	actor.moving = int(sample.get("moving", 0)) != 0
	actor.running = int(sample.get("running", 0)) != 0
	actor.t = now_sec


## True when this refusal ends an unbroken refused streak of RESYNC_TICKS (same rule as hub.ts hubResync).
static func _resync(actor: Dictionary, now_sec: float) -> bool:
	var live := float(LIVE_TICKS) / float(TICK_HZ) + 0.001
	var refused := float(actor.get("refused", -1000.0))
	if not (refused >= float(actor.t) and now_sec - refused <= live):
		actor.streak = now_sec
	return now_sec - float(actor.get("streak", now_sec)) >= float(RESYNC_TICKS) / float(TICK_HZ) - 0.001


static func _on_island(x: float, z: float) -> bool:
	return x * x + z * z <= ISLAND_RADIUS * ISLAND_RADIUS


static func _look(profile) -> Dictionary:
	var look: Dictionary = Look.look_of(profile)
	return {
		"hair": str(look.get("hair", "")),
		"hair_color": str(look.get("hair_color", "")),
		"iris": int(look.get("iris", 0)),
		"skin": str(look.get("skin_id", "")),
		"outfit": str(look.get("outfit", "")),
	}


static func _name(display_name: String) -> String:
	var clean := display_name.strip_edges()
	if clean.is_empty():
		return "Summoner"
	return clean.substr(0, NAME_CAP)
