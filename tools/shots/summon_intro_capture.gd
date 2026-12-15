extends SceneTree
## Records a real fight start with the Summoner's cast (client/summon_intro.gd) on the goblin stage, normal fight
## camera. Run windowed off-screen with Godot's movie writer (fixed fps, every frame written):
##   godot --path . --position -3000,0 --resolution 1280x720 --fixed-fps 30 --write-movie <dir>/f.png
##         --script res://tools/shots/summon_intro_capture.gd -- --seconds=8 [--reduced] [--skip-at=0.8] [--seed=7]
## Flags: --no-intro (the fight start as before, for comparisons), --no-summoner (hide the Summoner: what is left is
## not ours), --cold (do not preload the fight-loading files first, as the hub's FIGHT overlay does).
## Prints one line per intro beat ("BEAT <name> frame=<n> t=<s>") so the stills can be picked from the sequence, and a
## COST line (intro build time, draw calls with / without the intro on screen).

var _frame := 0


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		var text := str(a).trim_prefix("--")
		out[text.get_slice("=", 0)] = text.get_slice("=", 1) if text.contains("=") else "1"
	return out


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := _args()
	var seconds := float(args.get("seconds", "8"))
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.auto_battle = true
	preload("res://client/summon_intro.gd").enabled = not args.has("no-intro")  # (--no-intro: the fight start as before)
	if not args.has("cold"):  # as the hub's FIGHT does: the fight-loading overlay loads these first (--cold: it did not)
		for path in load("res://client/fight_loading.gd").battle_paths():
			load(path)
	if not gs.start_journey("goblin_waves", int(args.get("seed", "7"))):
		print("CAPTURE cannot start goblin_waves")
		quit(1)
		return
	var stage: Node = null
	var intro: Node = null
	var built_us := 0
	for i in 2000:
		await process_frame
		_frame += 1
		stage = current_scene
		if stage != null and stage.get("_summon_intro") != null and intro == null:
			intro = stage.get("_summon_intro")
			if args.has("no-summoner") and intro.summoner != null:
				intro.summoner.visible = false
				intro.summoner.process_mode = Node.PROCESS_MODE_DISABLED
			if args.has("reduced"):
				intro.reduced_motion = true
				intro.call("_land_times")
		if stage != null and stage.get("_scene_presented") == true:
			break
	print("BEAT presented frame=%d" % _frame)
	var scene = stage  # (untyped: stage_view.gd cannot be preloaded by a --script tool, it names the GameState autoload)
	var marks: Dictionary = scene.perf_marks if scene != null else {}
	print("COST intro build (Summoner + cards, inside the stage load) %.1f ms" % (float(marks.get("summon_intro_build", 0)) / 1000.0))
	var worst_ms := 0.0
	var worst_after_ms := 0.0
	var beats := {}
	var skip_at := float(args.get("skip-at", "-1"))
	var draws_intro := 0
	var draws_after := 0
	var total := int(seconds * 30)  # (--fixed-fps 30)
	for i in total:
		await process_frame
		_frame += 1
		var frame_ms := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
		if intro != null and is_instance_valid(intro):
			worst_ms = maxf(worst_ms, frame_ms)
		else:
			worst_after_ms = maxf(worst_after_ms, frame_ms)
		if intro != null and is_instance_valid(intro):
			var t: float = intro.time
			for beat in [["cast", 0.0], ["cards_flying", 1.1], ["landing", 1.55], ["fading", 1.95]]:
				if not beats.has(beat[0]) and t >= beat[1]:
					beats[beat[0]] = true
					print("BEAT %s frame=%d t=%.2f" % [beat[0], _frame, t])
			if t > 0.8 and t < 1.2:
				draws_intro = maxi(draws_intro, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			if skip_at >= 0.0 and t >= skip_at and not intro.skipped:
				var tap := InputEventMouseButton.new()
				tap.button_index = MOUSE_BUTTON_LEFT
				tap.pressed = true
				tap.position = Vector2(640, 360)
				root.push_input(tap)
				print("BEAT skip frame=%d t=%.2f" % [_frame, t])
		elif not beats.has("ended"):
			beats["ended"] = true
			print("BEAT ended frame=%d" % _frame)
		elif i % 10 == 0:
			draws_after = maxi(draws_after, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	print("COST draws during cast (peak) %d, after (peak, fight running) %d" % [draws_intro, draws_after])
	print("COST worst process frame during cast %.1f ms, after %.1f ms" % [worst_ms, worst_after_ms])
	quit()
