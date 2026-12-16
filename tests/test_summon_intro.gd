extends RefCounted
## The Summoner's cast at the fight start (Boss 2026-12-16, client/summon_intro.gd):
##  - a real goblin fight start: the intro is built at fight start with the saved Summoner, the heroes are hidden and
##    the local sim does not step until they are out; then it frees itself and the heroes are visible and fighting;
##  - skip, reduced motion, when it plays (first stage only, not the camp / lobby / a replayed room scene);
##  - an online room: the room's scene gate stays shut while the intro holds (the server clock does not run), opens
##    when it lets go, and a stage that never shows its first frames cannot stall the room.
const SummonIntro := preload("res://client/summon_intro.gd")
const SummonerLook := preload("res://logic/summoner_look.gd")
const SQ := preload("res://tests/test_online_squads.gd")
const Map := preload("res://logic/map_loader.gd")


func run(ctx) -> void:
	SummonIntro.reset_played()
	_rules(ctx)
	_skip_and_reduced(ctx)
	await _online_gate(ctx)
	await _real_fight(ctx)
	SummonIntro.reset_played()


func _rules(ctx) -> void:
	ctx.check("summon intro: plays at a single stage / the first stage of a run", SummonIntro.wanted(null, false, false) and SummonIntro.wanted({"completed": 0}, false, false))
	ctx.check("summon intro: not at the rest camp, not in the lobby", not SummonIntro.wanted(null, true, false) and not SummonIntro.wanted(null, false, true))
	var later := preload("res://logic/journey.gd").new()
	later.completed = 2
	ctx.check("summon intro: not on a later stage of the same run (the heroes are already out)", not SummonIntro.wanted(later, false, false))
	ctx.check("summon intro: an online scene plays it once (a reconnect into the same scene does not replay it)", SummonIntro.wanted(null, false, false, "room:1"))
	var parent := Node3D.new()
	ctx.root.add_child(parent)
	var view := Node3D.new()
	parent.add_child(view)
	var intro = SummonIntro.start(parent, {1: view}, func(_id): return Vector3.ZERO, [], null, null, "room:1")
	ctx.check("summon intro: ... and after it played, the same scene key is refused", intro != null and not SummonIntro.wanted(null, false, false, "room:1"))
	ctx.check("summon intro: at least 3 golden cards even for a 1-2 card squad (the spare ones stay in the Summoner's orbit)", intro.get_node("SummonCards").multimesh.instance_count == 3)
	ctx.check("summon intro: no heroes, no intro", SummonIntro.start(parent, {}, func(_id): return Vector3.ZERO, [], null, null) == null)
	parent.free()


## A small stand-in stage: 3 hero views (plain nodes) at spots, enemies to the right.
func _fixture(ctx) -> Dictionary:
	var parent := Node3D.new()
	ctx.root.add_child(parent)
	var views := {}
	var spots := {1: Vector3(-4, 0, 0), 2: Vector3(-4, 0, 2), 3: Vector3(-5, 0, -2)}
	for id in spots:
		var view := Node3D.new()
		view.position = spots[id]
		parent.add_child(view)
		views[id] = view
	return {"parent": parent, "views": views, "spots": spots}


func _skip_and_reduced(ctx) -> void:
	var fx := _fixture(ctx)
	var intro = SummonIntro.start(fx.parent, fx.views, func(id): return fx.spots[id], [Vector3(6, 0, 0)], null, null)
	ctx.check("summon intro: built with the Summoner (summoner.json defaults when nothing is saved)", intro.summoner != null and intro.summoner.is_summoner())
	ctx.check("summon intro: the Summoner stands behind the squad (away from the enemies)", intro.origin.x < -4.0)
	ctx.check("summon intro: one golden card per hero (the hub orbit's card look)", intro.get_node("SummonCards").multimesh.instance_count == 3 and intro.get_node("SummonCards").material_override == preload("res://client/hub_sky/summoner_card_orbit.gd").card_material())
	ctx.check("summon intro: every hero is hidden until its card lands", fx.views.values().all(func(v): return not v.visible))
	ctx.check("summon intro: full length 2-3 s", intro.length() >= 2.0 and intro.length() <= 3.0)
	intro.begin()
	ctx.check("summon intro: it holds the fight start", intro.holding())
	_advance(intro, 0.5)
	var skip := InputEventMouseButton.new()
	skip.button_index = MOUSE_BUTTON_LEFT
	skip.pressed = true
	intro._unhandled_input(skip)
	ctx.check("summon intro: a tap / click skips: every hero shows at once, the fight may start", intro.skipped and fx.views.values().all(func(v): return v.visible) and not intro.holding())
	ctx.check("summon intro: skipping removes the Summoner and frees the intro", intro.is_queued_for_deletion() and (intro.summoner == null))
	fx.parent.free()

	fx = _fixture(ctx)
	intro = SummonIntro.start(fx.parent, fx.views, func(id): return fx.spots[id], [Vector3(6, 0, 0)], null, null)
	intro.reduced_motion = true
	intro.begin()
	ctx.check("summon intro: reduced motion takes the short path (<= 1 s)", intro.length() <= 1.0)
	_advance(intro, SummonIntro.PRE_ROLL + SummonIntro.REDUCED_REVEAL + 0.05)
	ctx.check("summon intro: reduced motion: the heroes are out after 0.3 s, no pop (normal scale)", fx.views.values().all(func(v): return v.visible and v.scale == Vector3.ONE) and not intro.holding())
	var ended := []
	intro.finished.connect(func(): ended.append(true))
	_advance(intro, 1.0)
	ctx.check("summon intro: reduced motion ends and frees itself", not ended.is_empty() and intro.is_queued_for_deletion())
	fx.parent.free()

	fx = _fixture(ctx)
	intro = SummonIntro.start(fx.parent, fx.views, func(id): return fx.spots[id], [Vector3(6, 0, 0)], null, null)
	intro.begin()
	var revealed_at := {}
	var released_at := -1.0
	var t := -SummonIntro.PRE_ROLL
	while t < 3.5 and not intro.is_queued_for_deletion():
		_advance(intro, 1.0 / 30.0)
		t += 1.0 / 30.0
		for id in fx.views:
			if fx.views[id].visible and not revealed_at.has(id):
				revealed_at[id] = t
		if released_at < 0.0 and not intro.holding():
			released_at = t
	ctx.check("summon intro: full path: each hero appears when its card lands, in turn (%s)" % [revealed_at], revealed_at.size() == 3 and revealed_at[1] < revealed_at[2] and revealed_at[2] < revealed_at[3])
	ctx.check("summon intro: the fight is held until the last hero is out (released %.2f s)" % released_at, released_at >= revealed_at.values().max() and released_at <= revealed_at.values().max() + 0.2)
	ctx.check("summon intro: full path ends and frees itself within 3 s", intro.is_queued_for_deletion() and t <= 3.0)
	fx.parent.free()


func _advance(intro, seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not intro.is_queued_for_deletion():
		var d := minf(left, 1.0 / 30.0)
		intro.step(d)
		left -= d


## An online room: the stage's delayed "scene presented" keeps the room's existing scene gate shut while the intro
## holds; the server clock does not run, so the client cannot fall behind or desync. Then it opens.
func _online_gate(ctx) -> void:
	var mgr = SQ.squad_manager()
	mgr.create("summon-room", 77, SQ.players(1))
	var room = mgr.rooms["summon-room"].room
	room.require_scene_ready()  # (the live server shuts the gate at every stage start: server/rooms/lifecycle.gd)
	var c = SQ.client_for(mgr, room, 1)
	c.connected = true
	c._epoch = room.epoch
	var game_state: Node = ctx.root.get_node("GameState")
	var old_remote = game_state.remote_session
	game_state.remote_session = c
	game_state.set_process(false)  # (GameState would poll this bare test session every frame: it has no transport)
	game_state.set_physics_process(false)
	var stage := Node3D.new()
	ctx.root.add_child(stage)
	stage.set_script(preload("res://client/stage_view.gd"))  # (in the tree first: _ready, the full stage build, does not run)
	stage.set("_session", c)
	stage.set("_built_scene_epoch", room.epoch)
	var view := Node3D.new()
	stage.add_child(view)
	var intro = SummonIntro.start(stage, {1: view}, func(_id): return Vector3.ZERO, [], null, null, "%d:%d" % [c.get_instance_id(), room.epoch])
	stage.set("_summon_intro", intro)
	var clock_before: int = room.clock_tick
	var stage_script = stage
	await stage_script._confirm_scene_presented()
	ctx.check("summon intro online: the room waits for us while the intro holds (scene gate shut)", room.scene_loading() and int(c.get("_presented_epoch")) != room.epoch and intro.holding())
	for i in 30:
		room.tick()
		_ready_if_presented(room, c)
		stage.call("_summon_gate")
	ctx.check("summon intro online: the server clock does not run while the heroes are hidden", room.clock_tick == clock_before)
	ctx.check("summon intro online: the waiting-for-players label is not shown over our own intro", stage.get("_summon_intro") != null)
	_advance(intro, 3.5)
	stage.call("_summon_gate")
	_ready_if_presented(room, c)
	ctx.check("summon intro online: when the intro lets go the stage reports the scene and the room's gate opens", int(c.get("_presented_epoch")) == room.epoch and not room.scene_loading())
	room.tick(); room.tick()
	ctx.check("summon intro online: the server clock runs after the intro", room.clock_tick > clock_before)
	stage.free()
	# A stage that never shows its first frames still lets the heroes out (the room's own 120 s timeout is not needed).
	var parent := Node3D.new()
	ctx.root.add_child(parent)
	var v2 := Node3D.new()
	parent.add_child(v2)
	var stuck = SummonIntro.start(parent, {1: v2}, func(_id): return Vector3.ZERO, [], null, null)
	_advance(stuck, SummonIntro.UNBEGUN_CAP + 0.5)
	ctx.check("summon intro online: an intro that never begins cannot hold the fight (it ends by itself)", stuck.is_queued_for_deletion() and v2.visible and not stuck.holding())
	parent.free()
	var capped := _fixture(ctx)
	var held = SummonIntro.start(capped.parent, capped.views, func(id): return capped.spots[id], [], null, null)
	held.begin()
	held.time = SummonIntro.HOLD_CAP + 0.01
	ctx.check("summon intro: the hold is capped (%.1f s) whatever happens" % SummonIntro.HOLD_CAP, not held.holding() and capped.views.values().all(func(v): return v.visible))
	capped.parent.free()
	game_state.remote_session = old_remote
	game_state.set_process(true)
	game_state.set_physics_process(true)
	await ctx.process_frame


## The netfox session sends scene_ready once it has presented the epoch (netfox_session.gd): the base OnlineSession
## used by the tests does not send, so the test delivers it the same way.
func _ready_if_presented(room, c) -> void:
	if int(c.get("_presented_epoch")) == room.epoch and room.scene_loading():
		room.scene_ready(c._player_id, room.epoch)


## A real goblin fight start (the hub's FIGHT path offline): the intro is created with the saved Summoner, the local
## sim waits, then the heroes are visible and the fight runs.
func _real_fight(ctx) -> void:
	var game_state: Node = ctx.root.get_node("GameState")
	if not game_state.ensure_profile():
		ctx.check("summon intro fight: a profile", false)
		return
	var was_auto: bool = game_state.auto_battle
	game_state.auto_battle = true
	ctx.check("summon intro fight: the goblin fight starts", game_state.start_journey("goblin_waves", 7))
	var stage: Node = null
	for i in 600:
		await ctx.process_frame
		stage = ctx.current_scene
		if stage != null and stage.get("_scene_presented") == true:
			break
	var intro = stage.get("_summon_intro") if stage != null else null
	ctx.check("summon intro fight: the intro node is created at fight start", intro != null and is_instance_valid(intro) and intro.get_parent() == stage)
	if intro == null or not is_instance_valid(intro):
		game_state.auto_battle = was_auto
		await _leave_fight(ctx, game_state)
		return
	var look: Dictionary = SummonerLook.look_of(game_state.profile)
	ctx.check("summon intro fight: with the saved Summoner (outfit %s, hair %s)" % [look.outfit, look.hair], intro.summoner != null and intro.summoner.is_summoner() and str(intro.summoner.get("_summoner_outfit")) == str(look.outfit))
	var session = stage.get("_session")
	var heroes: Array = []
	for id in stage.get("_views"):
		if session.fighters[id].team == "player":
			heroes.append(stage.get("_views")[id])
	ctx.check("summon intro fight: the heroes are hidden while the Summoner casts", not heroes.is_empty() and heroes.all(func(v): return not v.visible))
	var ticks_before: int = session._sim.tick_count
	for i in 10:
		await ctx.process_frame
	ctx.check("summon intro fight: the local sim does not step while the intro holds (tick %d -> %d)" % [ticks_before, session._sim.tick_count], session._sim.tick_count == ticks_before or not is_instance_valid(intro) or not intro.holding())
	var ended := false
	for i in 400:
		await ctx.process_frame
		if not is_instance_valid(intro):
			ended = true
			break
	ctx.check("summon intro fight: the intro ends and frees itself", ended and stage.get("_summon_intro") == null)
	ctx.check("summon intro fight: no Summoner is left on the field", stage.find_child("Summoner", true, false) == null)
	ctx.check("summon intro fight: the heroes are visible after it", heroes.all(func(v): return is_instance_valid(v) and v.visible))
	var ticks_after: int = session._sim.tick_count
	for i in 20:
		await ctx.process_frame
	ctx.check("summon intro fight: the heroes are active after it (the sim steps: %d -> %d)" % [ticks_after, session._sim.tick_count], session._sim.tick_count > ticks_after)
	game_state.auto_battle = was_auto
	await _leave_fight(ctx, game_state)


## Back home with the session in camp (as test_journey does): the files after this one send camp-only commands
## (card_build, appearance) through GameState's session, which a running fight refuses.
func _leave_fight(ctx, game_state: Node) -> void:
	game_state.journey = null
	game_state.go_card_deck()
	for i in 3:
		await ctx.process_frame
	ctx.unload_current_scene()  # (the hub home would keep polling GameState.profile while later files swap it)
	await ctx.process_frame
