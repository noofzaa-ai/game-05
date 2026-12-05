extends SceneTree
## VFX audit shots (vfx-artist 2026-12-05, Boss "our VFX is still bad"): plays a real wave fight under the game camera and
## saves frames when an effect moment happens, so every category can be judged in context.
##   godot --path . --script res://tools/vfx/vfx_audit_shots.gd -- --journey=orc_waves --shots=<dir> [--boss]
##       [--size=1280x720] [--device=phone] [--squad=sword_shield,greatsword,longbow] [--seconds=40] [--tag=before]
## Run windowed (not --headless). Each moment saves 3 frames (+2, +8, +18 rendered frames after the event):
## <dir>/<tag>_<journey>_<category>_<n>_<k>.png. Categories: hit_<style>, crit, skill_<id>, ult, combo, status_<id>,
## windup_<move>, blow_<move>, area_<kind>, shot_<look>, death, loot. The squad cannot die (HP raised) so the fight runs.
const Options := preload("res://client/graphics_options.gd")
const OFFSETS := [2, 8, 18]

var _shots := ""
var _tag := "shot"
var _journey := "goblin_waves"
var _count: Dictionary = {}
var _queue: Array = []  ## [frames_left, name]
var _frame := 0
var _quota := 2


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var size := Vector2i(1280, 720)
	var squad := ["sword_shield", "greatsword", "longbow"]
	var seconds := 40.0
	var boss := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			var parts := a.substr(7).split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
		elif a.begins_with("--shots="): _shots = a.substr(8)
		elif a.begins_with("--tag="): _tag = a.substr(6)
		elif a.begins_with("--journey="): _journey = a.substr(10)
		elif a.begins_with("--squad="): squad = Array(a.substr(8).split(","))
		elif a.begins_with("--seconds="): seconds = float(a.substr(10))
		elif a.begins_with("--quota="): _quota = int(a.substr(8))
		elif a == "--boss": boss = true
		elif a == "--device=phone": Options.force_device("phone")
	var had_config := FileAccess.file_exists(Options.PATH)
	Options.set_value("drawn_style", "on")
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var deck: Dictionary = gs.profile.card_deck
	var races := ["human", "viking", "elf", "runeborn"]
	for i in squad.size():
		if deck["cards"].has(squad[i]):
			deck["cards"][squad[i]]["race"] = races[i % races.size()]
	for id in deck["cards"]:
		deck["cards"][id]["progress"] = {"level": 25, "xp": 0}
	deck["squad"] = squad
	for z in ["goblin_base", "pyramid", "orc_camp", "elder_tree"]: gs.profile.unlocks["boss_" + z] = true
	seed(11)
	if not gs.start_journey(_journey, 11):
		print("AUDIT cannot start ", _journey)
		quit(1)
		return
	var stage: Node = null
	for i in 3000:
		await process_frame
		stage = current_scene
		if stage != null and stage.get("_scene_presented") == true: break
	await _ticks(200)
	stage = current_scene
	var sim = gs.session._sim
	if boss:
		var guard := 0
		while sim.pending_wave_count() > 0 and guard < 40:
			guard += 1
			for id in sim.fighters:
				var f = sim.fighters[id]
				if f.team == "enemy" and f.is_alive():
					f.hp = 0.0
					f.state = f.State.DEAD
			await _ticks(40)
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var seen := -1
	while Time.get_ticks_msec() < end:
		for id in sim.fighters:
			var f = sim.fighters[id]
			if f.team != "enemy" and f.is_alive():
				f.stats["HP"] = 1.0e7
				f.hp = 1.0e7
		await process_frame
		_frame += 1
		if int(sim.tick_count) != seen:
			seen = int(sim.tick_count)
			_scan(sim, sim.events)
		await _drain()
	while not _queue.is_empty():
		await process_frame
		await _drain()
	if not had_config: DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	print("AUDIT done ", _count)
	quit(0)


func _scan(sim, events: Array) -> void:
	for e in events:
		var t := str(e.get("type", ""))
		match t:
			"hit":
				var who = sim.fighters.get(int(e.get("attacker", -1)))
				if who == null: continue
				var side: String = ("hit_" + str(who.style)) if who.team == "player" else ("mhit_" + str(who.enemy_type))
				if bool(e.get("crit", false)): side = "crit"
				_want(side)
			"class_skill_release": _want("skill_" + str(e.get("skill", "")))
			"ultimate_cast": _want("ult_" + str(e.get("race", "")) + "_" + str(e.get("class", "")))
			"combo": _want("combo")
			"effect_applied": _want("status_" + str(e.get("effect", "")))
			"attack_started":
				var f = sim.fighters.get(int(e.get("player", -1)))
				if f != null and f.team == "enemy" and sim.combat.moves.has(str(e.get("move", ""))) and bool(sim.combat.moves[str(e["move"])].get("telegraph", false)):
					_want("windup_" + str(e["move"]), [10, 30, 45])
			"attack_active":
				var f = sim.fighters.get(int(e.get("player", -1)))
				if f != null and f.team == "enemy" and sim.combat.moves.has(str(e.get("move", ""))) and bool(sim.combat.moves[str(e["move"])].get("telegraph", false)):
					_want("blow_" + str(e["move"]))
			"area_placed": _want("area_" + str(e.get("kind", "")), [10, 40, 70])
			"projectile_fired": _want("shot_" + str(e.get("projectile", "")), [4, 10, 16])
			"killed": _want("death")
			"loot": _want("loot", [4, 20, 45])


func _want(cat: String, offsets: Array = OFFSETS) -> void:
	var n := int(_count.get(cat, 0))
	if n >= _quota: return
	if _queue.any(func(q): return str(q[1]).begins_with(cat + "_")): return
	_count[cat] = n + 1
	for k in offsets.size():
		_queue.append([int(offsets[k]), "%s_%d_%d" % [cat, n, k]])


func _drain() -> void:
	var due: Array = []
	for q in _queue:
		q[0] = int(q[0]) - 1
		if int(q[0]) <= 0: due.append(q)
	if due.is_empty(): return
	for q in due: _queue.erase(q)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_shots)
	for q in due:
		img.save_png(_shots.path_join("%s_%s_%s.png" % [_tag, _journey, q[1]]))


func _ticks(n: int) -> void:
	for i in n: await physics_frame
