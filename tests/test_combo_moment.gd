extends RefCounted
## The combo moment (client/combo_moment.gd, data/ui/combo_moment.json, Boss 2026-11-28): partner detection from class
## skill casts, one banner at a time (merge + queue), slow-mo only for local sessions and always restored, the camera
## pull eases in and back to zero, the tether fades, combo numbers have their own look, and the server relays the event.
const ComboMoment := preload("res://client/combo_moment.gd")
const CombatNumbers := preload("res://client/combat_numbers.gd")


func run(ctx) -> void:
	var data := ComboMoment.load_data()
	ctx.check("combo moment: data loads", not data.is_empty() and data.has("banner") and data.has("slow_mo"))
	ctx.check("combo moment: slow-mo is short (<= 0.5 s real time)", float(data["slow_mo"]["seconds"]) <= 0.5 and float(data["slow_mo"]["scale"]) > 0.0)

	var m := ComboMoment.new()
	var ours := func(id): return id < 100
	m.is_ours = ours
	m.position_of = func(id): return Vector3(float(id), 0, 0)
	m.local_session = true
	# Hook Sweep (sets cluster) by hero 2, then Starfall by hero 3 pays off cluster on enemy 200.
	m.on_event({"type": "skill_cast", "player": 2, "skill": "hook_sweep", "class_skill": true})
	m.on_event({"type": "skill_cast", "player": 7, "skill": "heartseeker_shot", "class_skill": true})  # sets mark, not paid off
	var combo := {"type": "combo", "attacker": 3, "target": 200, "skill": "starfall", "states": ["cluster"], "damage": 40.0}
	ctx.check("combo moment: partner = the ally who set the state", m.partner_of(combo) == 2)
	m.on_event(combo)
	ctx.check("combo moment: banner shows both classes", m.banner()["classes"] == ["greatsword", "magic"])
	ctx.check("combo moment: banner text names the combo", "STARFALL" in m.banner_text())
	ctx.check("combo moment: tether joins the two heroes", m.tether()["a"] == 2 and m.tether()["b"] == 3)
	ctx.check("combo moment: local session slows time", m.slowing() and Engine.time_scale < 1.0)
	m.on_event(combo)
	ctx.check("combo moment: same combo merges x2, no second banner", m.banner()["count"] == 2 and m.queue_size() == 0 and m.banner_text().ends_with("x2"))
	m.on_event({"type": "combo", "attacker": 2, "target": 200, "skill": "hook_sweep", "states": ["airborne"]})
	m.on_event({"type": "combo", "attacker": 2, "target": 200, "skill": "breaker_slam", "states": ["airborne"]})
	m.on_event({"type": "combo", "attacker": 2, "target": 200, "skill": "reaping_arc", "states": ["sunder"]})
	ctx.check("combo moment: other combos queue, capped", m.queue_size() == int(data["banner"]["queue_max"]))
	var peak := 0.0
	for i in 20:
		m.advance(0.05)
		peak = maxf(peak, m.camera_weight())
	ctx.check("combo moment: slow-mo restored after its time", not m.slowing() and is_equal_approx(Engine.time_scale, 1.0))
	ctx.check("combo moment: camera pulls in", peak > 0.1)
	for i in 100:
		m.advance(0.05)
	ctx.check("combo moment: camera back to normal, tether gone, queue drained", m.camera_weight() == 0.0 and m.tether().is_empty() and m.banner().is_empty() and m.queue_size() == 0)
	# No partner: the tether runs attacker -> target and the banner shows one class.
	m.on_event({"type": "combo", "attacker": 3, "target": 201, "skill": "starfall", "states": ["stagger"]})
	ctx.check("combo moment: no partner -> one class, tether to target", m.banner()["classes"].size() == 1 and m.tether()["a"] == 201)
	m.free()
	Engine.time_scale = 1.0

	# Online: never touches Engine.time_scale (the server owns the clock).
	var online := ComboMoment.new()
	online.local_session = false
	online.on_event({"type": "combo", "attacker": 1, "target": 9, "skill": "starfall", "states": ["cluster"]})
	ctx.check("combo moment: online has no slow-mo", not online.slowing() and is_equal_approx(Engine.time_scale, 1.0))
	ctx.check("combo moment: online still shows the banner", not online.banner().is_empty())
	online.free()
	var calm := ComboMoment.new()
	calm.reduced_motion = true
	calm.on_event({"type": "combo", "attacker": 1, "target": 9, "skill": "starfall", "states": ["cluster"]})
	ctx.check("combo moment: reduced motion -> no slow-mo, no camera", not calm.slowing() and calm.camera_weight() == 0.0)
	calm.free()

	# Combo numbers: their own kind, larger than a normal hit and a distinct colour.
	var look := ComboMoment.new().numbers_look()
	ctx.check("combo moment: combo number kind is COMBO", int(look["kind"]) == CombatNumbers.COMBO)
	ctx.check("combo moment: combo numbers larger than normal hits", float(look["scale"]) > 0.76)
	var numbers := CombatNumbers.new()
	numbers.slots = [{"age": 9.0}]
	numbers.show_amount(Vector3.ZERO, 12, CombatNumbers.COMBO)
	ctx.check("combo moment: number slot keeps the combo kind", numbers.slots[0]["kind"] == CombatNumbers.COMBO)
	numbers.free()

	# Online relay: the server room forwards every sim event (combo included) into its EVENTS stream.
	var room_src := FileAccess.get_file_as_string("res://server/rooms/room.gd")
	ctx.check("combo moment: room relays every sim event", "for event in sim.events:" in room_src and "events.append({\"sequence\": event_sequence" in room_src)
	var audio = JSON.parse_string(FileAccess.get_file_as_string("res://data/audio/audio.json"))
	ctx.check("combo moment: combo has its own sound cue", audio["events"].has("combo") and audio["cues"].has("combo_sting"))
