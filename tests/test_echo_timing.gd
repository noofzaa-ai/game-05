extends RefCounted
## Lag report follow-ups (Boss 2026-11-27, phone reports): app ping split with fake clocks, the long-task fallback
## label on browsers without a longtask observer, and the slow-device verdict clearing after fast battles.
const Echo := preload("res://client/session/echo_timing.gd")
const Probe := preload("res://runtime/diagnostics/session_probe.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")


func run(ctx) -> void:
	# Old bug: the floor was the session poll two frames back (before the send) -> net 0, stall = whole ping.
	var a := Echo.split(1000, 1042, 1030, -1.0, 3)
	ctx.check("poll bound: stall = processing - last multiplayer poll (12)", a.frame_stall_ms == 12)
	ctx.check("poll bound: net = arrival bound - send - server hold (30-3=27)", a.net_rtt_ms == 27 and a.server_hold_ms == 3 and a.rtt_ms == 42)
	var b := Echo.split(1000, 1146, 900, -1.0)
	ctx.check("a floor before the send never makes the whole ping a stall", b.frame_stall_ms == 146 and b.net_rtt_ms == 0 and b.source == "poll_bound")
	var c := Echo.split(1000, 1146, 1100, 104.0, 4)
	ctx.check("browser event age: stall 104, net 42-4=38", c.frame_stall_ms == 104 and c.net_rtt_ms == 38 and c.source == "browser_event")
	ctx.check("age larger than the ping is clamped", Echo.split(1000, 1020, 1010, 500.0).frame_stall_ms == 20)
	ctx.check("hook JS stamps pong frames of the wire version", Echo.HOOK_JS.contains("%d") and Echo.READ_JS.contains("shift"))
	# Server-side pong legs (tech-artist 2026-12-12): one-way legs on the netfox clock + server queue fields
	var legs := Echo.server_legs({"recv_ref_ms": 1030.0, "send_ref_ms": 1031.5, "read_wait_ms": 12.5, "ws_queued_bytes": 0, "tcp_tx_queue": 2400, "tcp_rx_queue": 0}, 1000.0, 1052.0)
	ctx.check("legs: up 30, server 1.5, down 20.5 (sum = arrival - send)", legs.up_ms == 30.0 and legs.server_ms == 1.5 and legs.down_ms == 20.5)
	ctx.check("legs: server queue fields copied", legs.read_wait_ms == 12.5 and legs.tcp_tx_queue == 2400 and legs.ws_queued_bytes == 0)
	ctx.check("old server (no fields) or unsynced clock: no legs", Echo.server_legs({}, 1000.0, 1050.0).is_empty() and not Echo.server_legs({"recv_ref_ms": 1030.0, "send_ref_ms": 1031.0}, -1.0, 1050.0).has("up_ms"))
	var Socket := preload("res://server/rooms/netfox/socket_probe.gd")
	var proc := "  sl  local_address rem_address   st tx_queue rx_queue tr tm->when retrnsmt   uid  timeout inode
" + 		"   0: 00000000:1F7D 00000000:0000 0A 00000000:00000000 00:00000000 00000000 10001 0 1 1
" + 		"   1: 0200A8C0:1F7D 0100A8C0:D431 01 00000960:0000000C 01:00000014 00000000 10001 0 2 1
"
	var row := Socket.parse(proc, 8061, 54321)
	ctx.check("/proc/net/tcp: ESTABLISHED row by ports, hex queues", row.get("tx_queue") == 2400 and row.get("rx_queue") == 12)
	ctx.check("/proc/net/tcp: listening row / other peer ignored", Socket.parse(proc, 8061, 1).is_empty())
	ctx.check("/proc/net/tcp: the peer's address must match too (192.168.0.1 yes, 192.168.0.9 no)", Socket.parse(proc, 8061, 54321, "192.168.0.1").get("tx_queue") == 2400 and Socket.parse(proc, 8061, 54321, "192.168.0.9").is_empty())
	ctx.check("address hex: IPv4 as the kernel prints it, plus its ::ffff: tcp6 form", Socket.address_hex("192.168.0.1") == ["0100A8C0", "0000000000000000FFFF00000100A8C0"])
	ctx.check("address hex: IPv6 words in host order, :: expanded", Socket.address_hex("2001:db8::1") == ["B80D0120000000000000000001000000"] and Socket.address_hex("[::1]") == ["00000000000000000000000001000000"])
	ctx.check("address hex: ::ffff:a.b.c.d also matches the tcp row; junk gives nothing", Socket.address_hex("::ffff:192.168.0.1").has("0100A8C0") and Socket.address_hex("not.an.ip").is_empty() and Socket.address_hex("1::2::3").is_empty())
	var proc6 := "  sl  local_address                         remote_address                        st tx_queue rx_queue\n" + \
		"   0: 0000000000000000FFFF00000200A8C0:1F7D 0000000000000000FFFF00000100A8C0:D431 01 00000010:00000000\n" + \
		"   1: B80D0120000000000000000002000000:1F7D B80D0120000000000000000001000000:D431 01 00000020:00000000\n"
	ctx.check("/proc/net/tcp6: a dual-stack IPv4 peer and an IPv6 peer on the same ports are told apart", Socket.parse(proc6, 8061, 54321, "192.168.0.1").get("tx_queue") == 16 and Socket.parse(proc6, 8061, 54321, "2001:db8::1").get("tx_queue") == 32)
	ctx.check("no /proc on this platform -> -1, never an error", OS.get_name() == "Linux" or Socket.queues(8061, 54321).tx_queue == -1)
	var Probe2 := preload("res://tests/net_ping_probe.gd")
	var summary: Dictionary = Probe2.summarize([{"rtt_ms": 10}, {"rtt_ms": 30}, {"rtt_ms": 20, "up_ms": 5.0}])
	ctx.check("probe summary: p50/max over rows, missing fields skipped", summary.n == 3 and summary.rtt_ms.p50 == 20.0 and summary.rtt_ms.max == 30.0 and summary.up_ms.p50 == 5.0)
	var Endpoint := preload("res://server/rooms/netfox/endpoint.gd")
	var ep = Endpoint.new()
	ctx.check("game socket endpoint asks for TCP_NODELAY by default", ep.no_delay == true and FileAccess.get_file_as_string("res://server/rooms/netfox/endpoint.gd").contains("set_no_delay(no_delay)"))
	ep.free()
	# Long tasks
	var safari := Probe.long_task_view({"longtask_supported": false, "tasks": [], "raf": {"over_50ms": 7, "max_ms": 134, "frames": 2000}})
	ctx.check("no observer: counted by rAF gaps, labelled", safari.long_tasks.source == "raf_gap" and safari.long_tasks.over_50ms == 7 and safari.long_tasks.max_gap_ms == 134 and not safari.has("tasks"))
	ctx.check("nothing at all: unsupported, not zero", Probe.long_task_view({"longtask_supported": false}).long_tasks.source == "unsupported")
	ctx.check("chrome: the observer is the source", Probe.long_task_view({"longtask_supported": true, "tasks": [{}, {}]}).long_tasks.count == 2)
	# Slow verdict re-evaluation (hysteresis)
	var saved_fps := Engine.max_fps
	var had := FileAccess.file_exists(DrawStyle.DEVICE_PATH)
	var keep := FileAccess.get_file_as_string(DrawStyle.DEVICE_PATH) if had else ""
	Engine.max_fps = 0
	DrawStyle.forget_slow()
	ctx.check("a slow battle marks the device", DrawStyle.record_battle(20.0, 60.0) and DrawStyle._remembered_slow())
	DrawStyle.record_battle(45.0, 60.0)
	ctx.check("one fast battle is not enough", DrawStyle._remembered_slow())
	DrawStyle.record_battle(33.0, 60.0)
	DrawStyle.record_battle(45.0, 60.0)
	ctx.check("a middling battle (33 fps: above slow, below fast) resets the streak", DrawStyle._remembered_slow())
	DrawStyle.record_battle(45.0, 5.0)
	ctx.check("a short battle does not count", DrawStyle._remembered_slow())
	DrawStyle.record_battle(48.0, 60.0)
	ctx.check("two fast battles in a row clear the verdict", not DrawStyle._remembered_slow())
	Engine.max_fps = 30
	DrawStyle.record_battle(20.0, 60.0)
	DrawStyle.record_battle(29.0, 60.0); DrawStyle.record_battle(29.5, 60.0)
	ctx.check("under a 30 cap, holding ~the cap clears it", not DrawStyle._remembered_slow())
	Engine.max_fps = saved_fps
	DrawStyle.forget_slow()
	if had:
		var f := FileAccess.open(DrawStyle.DEVICE_PATH, FileAccess.WRITE); f.store_string(keep); f.close()
