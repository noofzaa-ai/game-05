extends Node
## Links an authenticated Sky Island session to the zorx_hub match (Boss 2026-12-16).
##
## Building panels and My Cards keep the player in the hub: this node is PROCESS_MODE_ALWAYS, so a
## paused island still sends the spot they are standing on (idle). Entering a fight frees the home
## scene, which closes the socket and leaves the match. Coming back, the first sample is the spot
## GameState.hub_spot already restored, and the server accepts that once as the spawn.
## Offline (no authenticated session) never opens a socket and never spawns a remote.

const Movement := preload("res://logic/movement.gd")
const Account := preload("res://client/online/account_status.gd")

const SEND_SEC := 0.1
const REFRESH_SEC := 5.0
const HITCH_SEC := 0.3

var world: Node3D
var remotes: Node
var socket
var match_id := ""
var _joining := false
var _sending := false
var _generation := 0
var _send_in := 0.0
var _refresh_in := REFRESH_SEC
var _retry := 0.0
var _last := Vector3.INF
var _sent := Vector3.INF
var _sent_usec := 0
var _was_running := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


static func should_link(online) -> bool:
	if online == null:
		return false
	return online.status == Account.Status.AUTHENTICATED and online.session != null and online.client != null


func _ready() -> void:
	if world != null:
		remotes = world.get_node_or_null("Remotes")


func _process(delta: float) -> void:
	if world == null or not is_instance_valid(world):
		return
	var online = get_node_or_null("/root/Online")
	if not should_link(online):
		if socket != null or not match_id.is_empty():
			_drop()
		if remotes != null and remotes.has_method("clear_all") and remotes.remote_count() > 0:
			remotes.clear_all()
		return
	if not bool(world.get("ready_to_walk")):
		return
	_retry -= delta
	if socket == null or match_id.is_empty() or not socket.is_connected_to_host():
		if not _joining and _retry <= 0.0:
			_join(online)
		return
	_send_in -= delta
	if _send_in <= 0.0 and not _sending:
		_send_in = SEND_SEC
		_send_place()
	_refresh_in -= delta
	if _refresh_in <= 0.0 and not _sending:
		_refresh_in = REFRESH_SEC
		_send_refresh()


func _exit_tree() -> void:
	_drop()


func _join(online) -> void:
	_joining = true
	_generation += 1
	var token := _generation
	_retry = 5.0
	var next_socket = get_node("/root/Nakama").create_socket_from(online.client)
	next_socket.logger._level = NakamaLogger.LOG_LEVEL.NONE
	socket = next_socket
	if not next_socket.received_match_state.is_connected(_snapshot):
		next_socket.received_match_state.connect(_snapshot)
	var connected = await next_socket.connect_async(online.session, true, 5)
	if token != _generation:
		return
	if connected.is_exception():
		_drop()
		return
	var response = await online.client.rpc_async(online.session, "zorx_hub_v1", '{"v":1}')
	if token != _generation:
		return
	if response.is_exception():
		_drop()
		return
	var payload = JSON.parse_string(response.payload)
	if not payload is Dictionary or not payload.get("ok", false):
		_drop()
		return
	var joined = await next_socket.join_match_async(str(payload.get("match", "")))
	if token != _generation:
		return
	if joined.is_exception():
		_drop()
		return
	match_id = str(payload.get("match", ""))
	_joining = false
	_send_in = 0.0


func _send_place() -> void:
	var body: Node3D = world.get("player") as Node3D
	if body == null or socket == null or match_id.is_empty():
		return
	var at := body.position
	var step := Vector2.ZERO
	if _last.is_finite():
		step = Vector2(at.x - _last.x, at.z - _last.z)
	_last = at
	var now_usec := Time.get_ticks_usec()
	# Real time since the last send: at 30 fps a send lands every ~0.133 s, so dividing by SEND_SEC
	# called a walk a run.
	var elapsed := float(now_usec - _sent_usec) / 1000000.0 if _sent_usec > 0 else SEND_SEC
	_sent_usec = now_usec
	var facing: Vector2 = world.facing if world.get("facing") is Vector2 else Vector2.DOWN
	var moving := step.length() > 0.02
	var running := run_flag(step.length(), elapsed, _was_running)
	_was_running = running
	_sending = true
	var token := _generation
	_sent = at
	await socket.send_match_state_async(match_id, 1, JSON.stringify({
		"x": at.x, "z": at.z, "fx": facing.x, "fz": facing.y,
		"moving": 1 if moving else 0, "running": 1 if running else 0,
	}))
	if token == _generation:
		_sending = false


## Run flag from the distance covered and the REAL time it took since the last send.
## Across a hitch (> HITCH_SEC) physics moved less than wall time, so the last flag is kept while moving.
static func run_flag(distance: float, elapsed_sec: float, was_running: bool) -> bool:
	if distance <= 0.02:
		return false
	if elapsed_sec > HITCH_SEC:
		return was_running
	return distance / maxf(elapsed_sec, 0.05) > Movement.SPEED + 0.15


func _send_refresh() -> void:
	if socket == null or match_id.is_empty():
		return
	_sending = true
	var token := _generation
	await socket.send_match_state_async(match_id, 4, '{"v":1}')
	if token == _generation:
		_sending = false


func _snapshot(message) -> void:
	if str(message.match_id) != match_id or int(message.op_code) != 2:
		return
	var payload = JSON.parse_string(message.data)
	if not payload is Dictionary or not payload.get("actors") is Array:
		return
	var online = get_node_or_null("/root/Online")
	var self_id := str(online.session.user_id) if online != null and online.session != null else ""
	# Never pull the local Summoner back to the server's echo (Boss 2026-12-17 "ดึงขา"): the echo is a round trip old, so
	# while walking it always trails the latest sent place by more than the old 0.75 m snap and yanked the player back.
	# The hub is cosmetic; the server only limits what OTHER players see (it keeps the last good place).
	if remotes != null and remotes.has_method("apply_rows"):
		remotes.apply_rows(payload.actors, self_id)


func _drop() -> void:
	_generation += 1
	_joining = false
	_sending = false
	match_id = ""
	_sent = Vector3.INF
	_sent_usec = 0
	_was_running = false
	_last = Vector3.INF
	if socket != null:
		socket.close()
	socket = null
