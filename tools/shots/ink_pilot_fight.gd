extends SceneTree
## Real-fight capture for the ink pilot (goblin_waves on goblin_base, normal camera).
## The squad is in memory only. The pilot flag is set on the shared recipe object, never written to JSON.
##   godot --path . --resolution 1280x720 --position -3000,0 --fixed-fps 30 --write-movie <avi> --script res://tools/shots/ink_pilot_fight.gd -- <frames_dir> [seconds] [pilot 0|1] --fight-seed=777
const CardBuild := preload("res://logic/build/card_build.gd")
const Deck := preload("res://logic/card_deck.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const Motion := preload("res://client/skills/build_skill_motion.gd")
const ImpactFrame := preload("res://client/vfx/impact_frame.gd")
## Close-ups use the arena camera's axis, brought in, at a quarter of fight speed.
## New swing kinds only. The three approved close-ups stay in ink_pilot_v2.mp4.
## The class is one of the two heroes in this fight, so the clip set is magic or greatsword.
const CLOSEUPS := [
	{"skill": "clean_stroke", "class": "greatsword"},
	{"skill": "stroke_flurry", "class": "magic"},
	{"skill": "rising_stroke", "class": "greatsword"},
	{"skill": "drawn_line", "class": "greatsword"},
	{"skill": "ember_bolt", "class": "magic"},
	{"skill": "scatter_fan", "class": "magic"},
	{"skill": "tidal_sweep", "class": "greatsword"},
	{"skill": "cinder_field", "class": "magic"},
	{"skill": "rot_bloom", "class": "magic"},
	{"skill": "ink_orb", "class": "magic"},
	{"skill": "ink_cyclone", "class": "greatsword"},
	{"skill": "holding_stance", "class": "magic"},
	{"skill": "mending_ink", "class": "greatsword"},
	{"skill": "rallying_cry", "class": "magic"},
	{"skill": "snare_seal", "class": "magic"},
	{"skill": "chain_spark", "class": "magic"},
	{"skill": "bulwark_charge", "class": "greatsword"},
]
const SIZE := Vector2i(1280, 720)
## Greatsword carries the two melee pilot skills. Magic carries Thunder Seal (wit 25). Both are real heroes.
const SQUAD := {
	"magic": [{"id": "ember_bolt", "runes": [{"id": "fork", "tier": 1}]}, {"id": "frost_lance", "runes": []}, {"id": "chain_spark", "runes": []}, {"id": "thunder_seal", "runes": []}],
	"greatsword": [{"id": "wide_reap", "runes": []}, {"id": "clean_stroke", "runes": []}, {"id": "crater_drop", "runes": [{"id": "aftershock", "tier": 1}]}, {"id": "stroke_flurry", "runes": []}],
}
const NODES := {"magic": ["cold_eye", "weak_point"], "greatsword": ["cold_eye", "weak_point"]}

var ticks := 0
var casts_total := 0
var pending: Array = []
var pilot_on := false
var recording := false
var record_i := -1


func _initialize() -> void:
	call_deferred("run")


func _frame() -> void:
	await process_frame
	ticks += 1


func _apply_pilot() -> void:
	var ink = InkRecipe.shared()
	if ink.pilot is Dictionary:
		ink.pilot["enabled"] = pilot_on
	# Brush yaw uses this generator once it exists. The fight itself is seeded by
	# --fight-seed on the stage, not by this generator.
	if current_scene == null:
		return
	var effects = current_scene.get("_effects")
	if effects != null and "rng" in effects and effects.rng == null:
		var isolated := RandomNumberGenerator.new()
		isolated.seed = 404
		effects.rng = isolated
		print("FIGHTCLIP vfx rng isolated")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "C:/Users/wanwi/tmp/ink_pilot_fight/frames"
	var seconds := float(args[1]) if args.size() > 1 else 16.0
	pilot_on = str(args[2]) == "1" if args.size() > 2 else false
	var closeups := str(args[3]) == "close" if args.size() > 3 else false
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(SIZE)
	root.size = SIZE
	seed(777)
	_apply_pilot()
	await _frame()
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	# The test kit is rolled from its own generator. Rebuild it from the capture seed
	# so both takes wear the same gear before the builds below are applied.
	var kit_rng := RandomNumberGenerator.new()
	kit_rng.seed = 777
	gs.session.create_profile(kit_rng, true)
	gs.profile = gs.session.profile
	gs.profile.tutorial = preload("res://logic/profile.gd").done_tutorial()
	var ids: Array = SQUAD.keys()
	for id in ids:
		gs.profile.card_deck["cards"][id]["progress"] = {"level": 30, "xp": 0}
		var b := CardBuild.empty()
		for n in NODES[id]:
			if CardBuild.allocate_problem(b, id, 30, n).is_empty():
				b = CardBuild.with_node(b, id, 30, n, "fire")
		b["skills"] = SQUAD[id]
		var weapon := CardBuild.weapon_of(gs.profile, id)
		print("FIGHTCLIP ", id, " weapon=", weapon, " problems=", CardBuild.problems(b, id, 30, weapon))
		Deck.set_build(gs.profile.card_deck, id, b)
	print("FIGHTCLIP squad ok=", Deck.set_squad(gs.profile.card_deck, ids), " pilot=", pilot_on)
	gs.squad_size = ids.size()
	_apply_pilot()
	seed(777)
	if not gs.start_journey("goblin_waves", 777):
		print("FIGHTCLIP START FAILED")
		quit(1)
		return
	physics_frame.connect(_read_events.bind(gs))
	var waited := 0
	while waited < 30 * 30:
		await _frame()
		waited += 1
		_live_look()
		if current_scene != null and current_scene.get("_rig") != null and waited > 30 * 6 and casts_total >= 2:
			break
	var map_id := ""
	if current_scene != null:
		map_id = str(current_scene.get("_map_id"))
	print("FIGHTCLIP ready after ", waited, " frames, casts seen ", casts_total, " scene ", current_scene.name if current_scene != null else "none", " map ", map_id)
	print("FIGHTCLIP start_tick ", ticks, " physics ", Engine.get_physics_frames(), " sig ", _state_sig(gs.get_session()))
	pending.clear()
	recording = true
	record_i = 0
	var total := int(round(seconds * 30.0))
	for i in total:
		record_i = i
		await _frame()
		_live_look()
		while not pending.is_empty():
			var cast: Dictionary = pending.pop_front()
			print("FIGHTCLIP cast png=%d tick=%d skill=%s sig=%s" % [i, ticks, str(cast["skill"]), str(cast["sig"])])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/f_%05d.png" % [out, i])
	print("FIGHTCLIP frames ", total, " pilot ", pilot_on, " physics ", Engine.get_physics_frames(), " sig ", _state_sig(gs.get_session()))
	var close_end := total
	if pilot_on and closeups:
		close_end = await _closeups(gs, out, total)
		print("FIGHTCLIP closeups end png ", close_end)
	Engine.time_scale = 1.0
	quit()


func _read_events(gs) -> void:
	var session = gs.get_session()
	if session == null or not "events" in session:
		return
	for e in session.events:
		if str(e.get("type", "")) == "build_cast":
			casts_total += 1
			var sig := _state_sig(session)
			if recording:
				pending.append({"skill": str(e.get("skill", "")), "sig": sig})
			else:
				print("FIGHTCLIP warmup tick=%d skill=%s sig=%s" % [ticks, str(e.get("skill", "")), sig])


func _state_sig(session) -> String:
	if session == null:
		return "none"
	var ids: Array = session.bodies.keys()
	ids.sort()
	var acc := 0
	for id in ids:
		var body = session.bodies[id]
		var fighter = session.fighters[id]
		acc = int((acc * 131 + int(id) * 17 + int(body.position.x * 10.0) + int(body.position.z * 10.0) * 13 + int(fighter.hp)) & 0x7fffffff)
	return "%d/%d" % [acc, ids.size()]


## Each pilot skill again, on the hero who cast it, slowed to 0.25x under a closer camera on the same axis.
func _closeups(gs, out: String, start: int) -> int:
	var scene = current_scene
	if scene == null:
		print("CLOSEUP no scene")
		return start
	_apply_pilot()
	_live_look()
	scene.set("_scene_presented", false)
	var rig = scene.get("_rig")
	if rig != null:
		rig.set_process(false)
	var hud = scene.get("_hud")
	if hud != null:
		hud.visible = false
	Engine.time_scale = 0.25
	var effects = scene.get("_effects")
	var build = scene.get("_build_vfx")
	var views = scene.get("_views")
	var session = gs.get_session()
	var index := start
	var step := 0.25 / 30.0
	for spec in CLOSEUPS:
		var found := _hero(session, views, str(spec["class"]))
		if found.is_empty():
			print("CLOSEUP missing ", spec["class"])
			continue
		var view = found["view"]
		var fighter = found["fighter"]
		var id := int(found["id"])
		view.set_process(false)
		fighter.direction = Vector2i(0, 1)
		var feet: Vector3 = view.position
		var event := {
			"type": "build_cast", "player": id, "skill": str(spec["skill"]), "runes": [],
			"triggered": false, "shape": "single", "from": feet, "to": feet,
			"aim": feet + Vector3(0.0, 0.0, 1.6), "target": -1, "radius": 2.0, "lock": 90,
			"count": 1, "pierce": 0, "chain": 0,
		}
		if effects != null and effects.has_method("clear"):
			effects.clear()
		view.play_build_cast(event, str(fighter.style))
		if build != null:
			build._cast(event)
		var cast: Dictionary = view.build_cast()
		var segs: Array = cast.get("segs", [])
		var length := float(cast.get("length", 0.8))
		var rel := Motion.release_of(segs)
		var frames := int(ceil(length / step)) + 6
		var elapsed := 0.0
		print("CLOSEUP start png=%d skill=%s frames=%d release=%.3f" % [index, spec["skill"], frames, rel])
		for _i in frames:
			await _frame()
			if ImpactFrame.hold_left() <= 0:
				elapsed = minf(length, elapsed + step)
			if view._model != null and not segs.is_empty():
				view._model.show_build_motion(Motion.frame(segs, elapsed), 1.0, false)
				view._model.set_pose("idle", 0.0, 0.0, true, Vector2(0, 1), false)
				view._model._turn.rotation.y = 0.0
				view._model.apply_pose(10.0)
			_aim_close(rig, feet)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/f_%05d.png" % [out, index])
			if absf(elapsed - rel) <= step:
				print("CLOSEUP release png=%d skill=%s" % [index, spec["skill"]])
			index += 1
		view.set_process(true)
	return index


func _hero(session, views, cls: String) -> Dictionary:
	if session == null or views == null:
		return {}
	for id in session.fighters:
		var fighter = session.fighters[id]
		if str(fighter.team) != "player" or not views.has(id):
			continue
		var view = views[id]
		if str(view.looks.get("class", "")) == cls:
			return {"id": id, "view": view, "fighter": fighter}
	return {}


func _aim_close(rig, feet: Vector3) -> void:
	if rig == null or rig._camera == null:
		return
	var focus := feet + Vector3(0.0, 1.15, 0.0)
	rig._camera.global_position = feet + Vector3(0.0, 6.3, 5.3)
	rig._camera.look_at(focus, Vector3.UP)


func _live_look() -> void:
	_apply_pilot()
	for material in DrawStyle._world_cache.values():
		if (material as ShaderMaterial).get_shader_parameter("tonal_hatch") != false:
			(material as ShaderMaterial).set_shader_parameter("tonal_hatch", false)
