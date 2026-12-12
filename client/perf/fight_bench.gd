extends Node
## Fight cost table (scene version: ships in the web export; web: play.html?bench=1&journey=orc_waves&...)
## Fight cost table (tech-artist 2026-11-27, Boss "the fps drops"). Run windowed with the web renderer:
##   godot --path . --rendering-driver opengl3 --script res://tools/perf/fight_cost.gd -- --journey=orc_waves
##       [--size=1920x987] [--scale=0.75] [--aa=2] [--style=on|lite|off] [--device=phone] [--frames=240]
##       [--shots=<dir>] [--live]
## Opens the zone's wave journey offline with a raised 3-card squad, skips the early waves (their monsters are
## removed in the sim) until the BOSS wave is on the field, lets it fight for a few seconds, then freezes the
## simulation (animations, VFX and HUD keep running) and measures the same frame with each feature on and off:
## "COST <toggle> frame_ms=.. fps=.. draw_ms=.. process_ms=.. dc=.. prims=.. (delta vs base)".
## --live measures the running fight (no freeze) instead of toggles. --flicker counts one-frame pixel pops (drawn-style flicker, see _flicker). Removes user://graphics.cfg afterwards when
## it did not exist before.
const LagCost := preload("res://client/lag_cost.gd")
const Options := preload("res://client/graphics_options.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")

var _t_pre := 0
var _t_proc := 0
var _acc_draw := 0.0
var _acc_proc := 0.0
var _shots := ""


var root: Window
var _moved := false
var process_frame: Signal


func _ready() -> void:
	if _moved:
		return
	var runner := Node.new()
	runner.set_script(get_script())
	runner.set("_moved", true)
	get_tree().root.add_child.call_deferred(runner)
	runner.ready.connect(runner._initialize, CONNECT_DEFERRED | CONNECT_ONE_SHOT)


func quit(code: int = 0) -> void:
	print("COST done")
	if not OS.has_feature("web"): get_tree().quit(code)


func _initialize() -> void:
	root = get_tree().root
	process_frame = get_tree().process_frame
	process_frame.connect(func(): _t_proc = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func():
		_t_pre = Time.get_ticks_usec()
		if _t_proc != 0: _acc_proc += (_t_pre - _t_proc) / 1000.0)
	RenderingServer.frame_post_draw.connect(func(): if _t_pre != 0: _acc_draw += (Time.get_ticks_usec() - _t_pre) / 1000.0)
	call_deferred("run")


func _args() -> Array:
	var out: Array = Array(OS.get_cmdline_user_args())
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("location.search", true)
		for p in str(q).trim_prefix("?").split("&"): out.append("--" + p.uri_decode())
	return out


func _arg(name: String, fallback: String) -> String:
	for a in _args():
		if a.begins_with("--%s=" % name): return a.substr(name.length() + 3)
	return fallback


func run() -> void:
	var parts := _arg("size", "1920x987").split("x")
	var size := Vector2i(int(parts[0]), int(parts[1]))
	var frames := int(_arg("frames", "240"))
	var journey := _arg("journey", "goblin_waves")
	_shots = _arg("shots", "")
	var had_config := FileAccess.file_exists(Options.PATH)
	preload("res://client/graphics_runtime.gd").auto_enabled = false  # (measure the setup asked for: no automatic step-down)
	if _arg("device", "") == "phone": Options.force_device("phone")
	if _arg("penalty", "") != "": Options.scale_penalty_override = int(_arg("penalty", "-1"))  # 0 = render at render_scale like Safari/Metal
	Options.set_value("render_scale", float(_arg("scale", "0.75")))
	Options.set_value("antialiasing", int(_arg("aa", "2")))
	Options.set_value("shadows", _arg("shadows", "0") == "1")
	if _arg("style", "") != "": Options.set_value("drawn_style", _arg("style", "on"))
	if _arg("cap", "") != "": Options.set_value("frame_cap", int(_arg("cap", "0")))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if not OS.has_feature("web") or _arg("size", "") != "":  # web: the page's canvas size (CSS size x the DPR cap) unless asked
		DisplayServer.window_set_size(size)
		root.size = size
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var deck: Dictionary = gs.profile.card_deck
	for id in deck["cards"]:
		deck["cards"][id]["progress"] = {"level": 25, "xp": 0}
	deck["squad"] = ["sword_shield", "greatsword", "longbow"].slice(0, preload("res://logic/card_deck.gd").SQUAD_MAX)
	for z in ["goblin_base", "pyramid", "orc_camp"]: gs.profile.unlocks["boss_" + z] = true
	var PackFetcher = load("res://client/pack_fetcher.gd")
	for i in 6000:  # web: the battle packs (maps, monsters, vfx) download in the background; wait for them
		if PackFetcher.battle_ready(get_tree()): break
		await process_frame
	var seed_value := _seed_for_map(journey, _arg("map", ""))  # --map=goblin_base_quarry: a seed whose fights use that map
	seed(seed_value)
	if not gs.start_journey(journey, seed_value):
		print("COST cannot start ", journey)
		quit(1)
		return
	var stage: Node = null
	for i in 3000:  # count ticks from when the stage is shown: the load time differs run to run
		await process_frame
		stage = get_tree().current_scene
		if stage != null and stage.get("_scene_presented") == true: break
	await _ticks(240)
	stage = get_tree().current_scene
	var sim = gs.session._sim
	# Skip to the boss wave: remove the field's monsters until no wave is queued.
	var guard := 0
	while sim.pending_wave_count() > 0 and guard < 40:
		guard += 1
		for id in sim.fighters:
			var f = sim.fighters[id]
			if f.team == "enemy" and f.is_alive():
				f.hp = 0.0
				f.state = f.State.DEAD
		await _ticks(40)
	for id in sim.fighters:  # keep the squad alive for the measurement
		if sim.fighters[id].team != "enemy": sim.fighters[id].stats["HP"] = 1.0e7; sim.fighters[id].hp = 1.0e7
	await _ticks(420)  # the boss wave walks in and the fight starts (VFX, numbers, statuses)
	var alive := 0
	var hp_sum := 0.0
	for id in sim.fighters:
		if sim.fighters[id].is_alive(): alive += 1
		if sim.fighters[id].team == "enemy": hp_sum += sim.fighters[id].hp
	print("COST state frame=%s enemy_hp=%.1f" % [sim.get("frame"), hp_sum])
	print("COST setup journey=%s size=%s scale=%s aa=%s style=%s device=%s alive=%d views=%d" % [journey, size, Options.value("render_scale"), Options.value("antialiasing"), DrawStyle.mode(), Options.device_class(), alive, stage.get("_views").size()])
	print("COST screen map=%s window=%s screen=%s" % [stage.get("_map_id"), root.size, Options.screen_report()])
	print("COST applied adapter=%s penalty=%s vp_scale=%.2f msaa=%d ssaa=%d screen_pass=%s" % [Options.web_renderer(), Options.scale_penalty(), root.scaling_3d_scale, root.msaa_3d, root.screen_space_aa, _nodes(func(n): return n.name == "InkScreenPass" and n.visible).size()])
	if _args().has("--gate"):  # live: the fight keeps running so the window covers the VFX peaks, not one frozen frame
		var ok := await _gate(journey, frames)
		if not had_config: DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
		quit(0 if ok else 1)
		return
	if _args().has("--matrix"):
		stage.set_physics_process(false)
		await _frames(30)
		await _matrix(frames)
	elif _args().has("--floor"):
		stage.set_physics_process(false)
		await _frames(30)
		await _floor(frames)
	elif _args().has("--fxlog"):  # flicker hunt (tech-artist 2026-11-28): log screen-level effects per frame with the page clock
		var MV = load("res://client/monster_vfx.gd")
		var IF = load("res://client/vfx/impact_frame.gd")
		var hud = stage.get("_hud")
		var last_fired := 0
		if _args().has("--noimpact") and MV.current != null: MV.current.triggers.clear()
		if _args().has("--noflash") and hud != null: hud._flash.visible = false
		var audio = root.get_node_or_null("Audio")
		if audio != null: audio.muted_until_input = _args().has("--mute")  # (web: sound on as after a click, unless muted)
		var hits := [0]
		if audio != null: audio.cue_played.connect(func(cue): if str(cue).begins_with("hit") or str(cue).begins_with("swing"): hits[0] += 1)
		if _args().has("--nomodelflash"):
			for v in stage.get("_views").values(): v.set("_flash_rest", 1.0e9)
		if _args().has("--noeffects"): stage.get("_effects").visible = false  # (client/effects.gd layers)
		if _args().has("--nomonstervfx"): stage.get("_monster_vfx").visible = false  # (baked bundles)
		if _args().has("--nohold") and MV.current != null:
			for key in MV.current.triggers: MV.current.triggers[key]["hold_frames"] = 0

		for i in frames:
			await process_frame
			var imp = MV.current
			var nf: int = imp.fired.size() if imp != null and is_instance_valid(imp) else 0
			var hf: float = hud._flash.color.a if hud != null else 0.0
			var cam := root.get_viewport().get_camera_3d()
			if _args().has("--nomodelflash"):
				for v in stage.get("_views").values(): v.set("_flash_rest", 1.0e9)
			if _args().has("--noshake") and stage.get("_rig") != null: stage.get("_rig").set("_shake_strength", 0.0)
			if hits[0] > 0 or nf != last_fired or IF.hold_left() > 0 or hf > 0.02 or (imp != null and imp.wave_active()) or (cam != null and cam.fov < 39.9):
				var now = JavaScriptBridge.eval("performance.now()", true) if OS.has_feature("web") else Time.get_ticks_msec()
				print("FX t=%.1f fired=%d hold=%d wave=%s hud=%.2f fov=%.1f hits=%d" % [float(now), nf - last_fired, IF.hold_left(), imp != null and imp.wave_active(), hf, cam.fov if cam else 0.0, hits[0]])
				hits[0] = 0
			last_fired = nf
	elif _args().has("--flicker"):
		await _flicker(stage, frames)
	elif _args().has("--live"):
		for i in 6: await _measure("live_%d" % i, frames)
	else:
		stage.set_physics_process(false)
		await _frames(30)
		await _toggles(stage, frames)
	if not had_config: DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	quit()


## A seed whose wave journey plays its fights on `map_id` (logic/journey.gd: pool[seed % pool size]); 7 otherwise.
func _seed_for_map(journey: String, map_id: String) -> int:
	if map_id.is_empty(): return 7
	var data = load("res://logic/journey_data.gd").load_by_id(journey, load("res://logic/combat_data_loader.gd").load_default().enemies.keys())
	var pool: Array = data.fight_map_pool()
	for s in range(7, 200):
		if pool[s % pool.size()] == map_id: return s
	return 7


func _nodes(pred: Callable) -> Array:
	return root.find_children("*", "", true, false).filter(pred)


func _toggles(stage: Node, frames: int) -> void:
	var base := await _measure("base", frames, {})
	await _shot("base")
	if _args().has("--hulls"):
		var tally := {}
		for h in _nodes(func(n): return str(n.name).ends_with("_StudioInk") and n.is_visible_in_tree()):
			var tris := 0
			for sf in h.mesh.get_surface_count(): tris += h.mesh.surface_get_array_index_len(sf) / 3
			var key := str(h.name).trim_suffix("_StudioInk")
			tally[key] = int(tally.get(key, 0)) + tris
		var keys := tally.keys()
		keys.sort_custom(func(a, b): return tally[a] > tally[b])
		for k in keys: print("COST hull %s tris=%d" % [k, tally[k]])
	var groups := {
		"screen_pass": _nodes(func(n): return n.name == "InkScreenPass"),
		"stage_brush_hulls": _nodes(func(n): return n.name == "InkBrush"),
		"monster_ink_hulls": _nodes(func(n): return n.name == "InkOutline" and n is GeometryInstance3D),
		"hero_ink_hulls": _nodes(func(n): return str(n.name).ends_with("_StudioInk")),
		"label3d_sprites": _nodes(func(n): return n is Label3D or n is SpriteBase3D),
		"hud_canvas": _nodes(func(n): return n is CanvasLayer and n.visible),
		"omni_lights": _nodes(func(n): return n is OmniLight3D and n.visible),
		"vfx_nodes": _nodes(func(n): return n is GPUParticles3D or n is CPUParticles3D or (n is Node3D and n.get_script() != null and str(n.get_script().resource_path).get_file() in ["effect_player.gd", "violent_vfx.gd", "status_vfx.gd"])),
	}
	groups["all_3d_geometry"] = _nodes(func(n): return n is GeometryInstance3D and n.visible)
	groups["all_2d"] = _nodes(func(n): return n is CanvasLayer and n.visible)
	for key in groups:
		var nodes: Array = groups[key]
		if nodes.is_empty():
			print("COST %s (none)" % key)
			continue
		base = await _measure("  ref", frames / 2, {})  # a fresh reference right before each toggle (A/B, no drift)
		for n in nodes: n.visible = false
		await _frames(10)
		await _measure("no_" + key, frames, base, nodes.size())
		if key == "screen_pass": await _shot("no_screen_pass")
		for n in nodes: n.visible = true
	var env: Environment = null
	for we in _nodes(func(n): return n is WorldEnvironment): env = we.environment
	if env != null:
		var glow := env.glow_enabled
		env.glow_enabled = false
		await _frames(10)
		await _measure("no_glow(was %s)" % glow, frames, base)
		env.glow_enabled = glow
	if env != null:
		for prop in [["background_mode", Environment.BG_COLOR], ["fog_enabled", false], ["adjustment_enabled", false], ["tonemap_mode", Environment.TONE_MAPPER_LINEAR], ["ambient_light_source", Environment.AMBIENT_SOURCE_COLOR], ["reflected_light_source", Environment.REFLECTION_SOURCE_DISABLED]]:
			var was = env.get(prop[0])
			if was == prop[1]: continue
			base = await _measure("  ref", frames / 2, {})
			env.set(prop[0], prop[1])
			await _frames(10)
			await _measure("env_%s=%s(was %s)" % [prop[0], prop[1], was], frames, base)
			env.set(prop[0], was)
		if env.sky != null: print("COST sky material=%s process=%d radiance=%d" % [env.sky.sky_material.get_class() if env.sky.sky_material else "-", env.sky.process_mode, env.sky.radiance_size])
	var cam := root.get_camera_3d()
	if cam != null:
		base = await _measure("  ref", frames / 2, {})
		cam.current = false
		await _frames(10)
		await _measure("no_camera_3d", frames, base)
		cam.current = true
	var vp := root
	base = await _measure("  ref", frames / 2, {})
	var msaa := vp.msaa_3d
	vp.msaa_3d = Viewport.MSAA_DISABLED
	await _frames(10)
	await _measure("msaa_off(was %d)" % msaa, frames, base)
	vp.msaa_3d = msaa
	var sc := vp.scaling_3d_scale
	for s in [0.5, 1.0]:
		base = await _measure("  ref", frames / 2, {})
		vp.scaling_3d_scale = s
		await _frames(10)
		await _measure("scale_%.2f" % s, frames, base)
	vp.scaling_3d_scale = sc
	# Everything 3D except the map: the fighters alone.
	var all_ink := _nodes(func(n): return n.name in ["InkScreenPass", "InkBrush", "InkOutline"] or str(n.name).ends_with("_StudioInk"))
	for n in all_ink: n.visible = false
	await _frames(10)
	await _measure("no_ink_at_all", frames, base)
	await _shot("no_ink_at_all")
	for n in all_ink: n.visible = true
	await _measure("base_again", frames, base)


func _measure(tag: String, frames: int, base: Dictionary = {}, count: int = -1) -> Dictionary:
	var times: Array[float] = []
	var dc := 0.0
	var dc_peak := 0.0
	var vfx_peak := -1
	var dc_at_vfx_peak := 0.0
	var prims := 0.0
	_acc_draw = 0.0
	_acc_proc = 0.0
	var last := Time.get_ticks_usec()
	for i in frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		if times[-1] > 25.0 and _args().has("--hitches"):
			print("COST hitch %s frame=%d ms=%.1f draw_ms=%.1f nodes=%d" % [tag, i, times[-1], (now - _t_pre) / 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		last = now
		var frame_dc := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		dc += frame_dc
		dc_peak = maxf(dc_peak, frame_dc)
		if _sample_vfx:
			var live: int = LagCost.vfx_live
			if live > vfx_peak: vfx_peak = live; dc_at_vfx_peak = frame_dc
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var n := float(frames)
	var mean := 0.0
	for t in times: mean += t
	mean /= n
	times.sort()
	var over50 := times.filter(func(t): return t > 50.0).size()
	var r := {"ms": mean, "p95": times[int(n * 0.95)], "max": times[-1], "over50": over50, "draw": _acc_draw / n, "proc": _acc_proc / n, "dc": dc / n, "dc_peak": dc_peak, "vfx_peak": vfx_peak, "dc_at_vfx_peak": dc_at_vfx_peak, "prims": prims / n}
	var delta := ""
	if not base.is_empty():
		delta = " | d_ms=%+.2f d_draw=%+.2f d_dc=%+d d_prims=%+dk" % [r.ms - base.ms, r.draw - base.draw, roundi(r.dc - base.dc), roundi((r.prims - base.prims) / 1000.0)]
	print("COST %s%s frame_ms=%.2f fps=%.0f p95=%.2f max=%.1f over50=%d draw_ms=%.2f process_ms=%.2f dc=%d dc_peak=%d prims=%dk%s" % [tag, "" if count < 0 else "[%d]" % count, r.ms, 1000.0 / r.ms, r.p95, r.max, r.over50, r.draw, r.proc, roundi(r.dc), roundi(r.dc_peak), roundi(r.prims / 1000.0), delta])
	return r


func _shot(name: String) -> void:
	if _shots.is_empty(): return
	DirAccess.make_dir_recursive_absolute(_shots)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))


var _sample_vfx := false


func _frames(n: int) -> void:
	for i in n: await process_frame


## Setup waits count physics ticks (the sim's fixed step), not rendered frames: with vsync off the render rate
## changes how far the fight got, which made the gate's frozen frame (and its draw calls) differ run to run.
func _ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame


## The cost of an empty 3D frame: hide every mesh, then remove one more thing at a time (cumulative).
func _floor(frames: int) -> void:
	await _measure("floor_base", frames)
	for n in _nodes(func(n): return n is GeometryInstance3D and n.visible): n.visible = false
	await _frames(10)
	await _measure("floor_no_geometry", frames)
	for l in _nodes(func(n): return n is Light3D and n.visible): l.visible = false
	await _frames(10)
	await _measure("floor_+no_lights", frames)
	var vp := root
	vp.msaa_3d = Viewport.MSAA_DISABLED
	await _frames(10)
	await _measure("floor_+msaa_off", frames)
	for we in _nodes(func(n): return n is WorldEnvironment): we.environment = null
	var cam := root.get_camera_3d()
	if cam != null: cam.environment = null
	await _frames(10)
	await _measure("floor_+no_environment", frames)
	vp.scaling_3d_scale = 1.0
	await _frames(10)
	await _measure("floor_+scale_1", frames)
	print("COST floor viewport flags: transparent_bg=%s use_hdr_2d=%s debanding=%s screen_space_aa=%d scaling_mode=%d" % [vp.transparent_bg, vp.use_hdr_2d, vp.use_debanding, vp.screen_space_aa, vp.scaling_3d_mode])
	for v in _nodes(func(n): return n is SubViewport): print("COST subviewport %s size=%s update=%d" % [v.get_path(), v.size, v.render_target_update_mode])


## Render scale x MSAA x screen pass on the same frozen frame (the screen pass forced visible or hidden).
func _matrix(frames: int) -> void:
	var screens := _nodes(func(n): return n.name == "InkScreenPass")
	for sc in [1.0, 0.75, 0.5]:
		for aa in [2, 0, -1]:  # -1 = FXAA (screen-space), no MSAA
			for screen in [false, true]:
				if screens.is_empty() and screen: continue
				root.scaling_3d_scale = sc
				root.msaa_3d = Viewport.MSAA_2X if aa == 2 else Viewport.MSAA_DISABLED
				root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa == -1 else Viewport.SCREEN_SPACE_AA_DISABLED
				for n in screens: n.visible = screen
				await _frames(15)
				await _measure("matrix scale=%.2f aa=%d screen=%s" % [sc, aa, screen], frames)
				if sc == 1.0 and aa == 2: await _shot("matrix_s100_aa2_screen%d" % int(screen))
				if sc == 1.0 and aa == -1: await _shot("matrix_s100_fxaa_screen%d" % int(screen))
				if sc == 1.0 and aa == 0: await _shot("matrix_s100_aa0_screen%d" % int(screen))
				if sc == 0.75 and aa == 2: await _shot("matrix_s075_aa2_screen%d" % int(screen))
				if sc == 0.5 and aa == 0: await _shot("matrix_s050_aa0_screen%d" % int(screen))


## Budget gate (data/perf/budgets.json): the frozen boss-wave frame against this zone's draw calls / primitives and
## the CPU part of the frame (process + draw submission). Prints "GATE PASS|FAIL ...".
func _gate(journey: String, frames: int) -> bool:
	var budgets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/perf/budgets.json"))
	var profile := "phone" if Options.device_class() == "phone" else "desktop"
	var row: Dictionary = budgets["zones"].get(journey, {}).get(profile, {})
	_sample_vfx = true
	var r := await _measure("gate", frames)
	_sample_vfx = false
	var cpu := float(r.proc)
	var fails := []
	if r.dc > float(row.get("draw_calls", 1e9)): fails.append("draw_calls %d > %d" % [r.dc, row.draw_calls])
	if r.prims > float(row.get("primitives", 1e12)): fails.append("primitives %d > %d" % [r.prims, row.primitives])
	if cpu > float(budgets["frame_cpu_ms"][profile]): fails.append("process_ms %.2f > %.2f" % [cpu, budgets["frame_cpu_ms"][profile]])
	print("GATE %s %s %s dc_mean=%d dc_peak=%d vfx_peak=%d dc_at_vfx_peak=%d fps=%.0f p95=%.2f prims=%d process_ms=%.2f %s" % ["PASS" if fails.is_empty() else "FAIL", journey, profile, r.dc, r.dc_peak, r.vfx_peak, r.dc_at_vfx_peak, 1000.0 / r.ms, r.p95, r.prims, cpu, ", ".join(fails)])
	return fails.is_empty()


## Drawn-style flicker meter (tech-artist 2026-11-30, Boss: "flickers on every hit with Drawn style On"). The fight
## keeps running; every rendered frame is read back, shrunk to FLICK_W px wide (nearest: a band or line flip stays a
## hard change) and compared with its two neighbours. A pixel "pops" when it differs from the frame before AND the
## frame after by more than FLICK_POP luma while those two agree (within FLICK_SAME): a one-frame flash, not motion.
## A "pop frame" has more than FLICK_AREA of its pixels popping. Prints per-frame FLICK rows for the worst frames and
## "FLICKER pop_frames=.. pop_px_mean=.. mean_luma_delta=.. ..." for the run. --shots=<dir> keeps the 3 full frames of
## the worst pops as PNG strips. Switches: --noshake (no camera wobble), --style=on|lite|off.
const FLICK_W := 240
const FLICK_POP := 0.10
const FLICK_SAME := 0.04
const FLICK_AREA := 0.01


func _luma_small(img: Image, w: int, h: int) -> PackedFloat32Array:
	var small := img.duplicate() as Image
	small.convert(Image.FORMAT_RGB8)
	small.resize(w, h, Image.INTERPOLATE_NEAREST)
	var data := small.get_data()
	var out := PackedFloat32Array()
	out.resize(w * h)
	for i in w * h:
		out[i] = (data[i * 3] * 0.2126 + data[i * 3 + 1] * 0.7152 + data[i * 3 + 2] * 0.0722) / 255.0
	return out


func _flicker(stage: Node, frames: int) -> void:
	var rig = stage.get("_rig")
	var no_shake := _args().has("--noshake")
	# --freeze: the fight stops (animations and VFX too: Engine.time_scale 0 is not used, the sim and every effect node
	# pause) and only the camera moves, by the game's own hit shake every 20 frames (--shake=<m>, default 0.05): what
	# remains is the screen pass's own temporal (in)stability.
	var freeze := _args().has("--freeze")
	var forced_shake := float(_arg("shake", "0.05"))
	var pan := float(_arg("pan", "0"))
	if pan > 0.0 and rig != null: rig.process_mode = Node.PROCESS_MODE_DISABLED
	if freeze:
		stage.set_physics_process(false)
		for n in stage.get_children():
			if n != rig and n.name != "DrawStyleScreen": n.process_mode = Node.PROCESS_MODE_DISABLED
		await _frames(10)
	# A/B switches for the hunt: --ink=name:value,name:value sets screen-pass uniforms; --steadylights stops the fire
	# lights' flicker tweens (stage_props.gd ART_LIGHTS); --novfx hides the effect layers.
	for pair in _arg("ink", "").split(",", false):
		for q in _nodes(func(x): return x.name == "InkScreenPass"):
			(q.material_override as ShaderMaterial).set_shader_parameter(pair.get_slice(":", 0), float(pair.get_slice(":", 1)))
	if _args().has("--steadylights"):
		for l in _nodes(func(x): return x is OmniLight3D):
			for t in l.get_tree().get_processed_tweens(): t.kill()
	if _args().has("--lockcam") and rig != null:
		rig.process_mode = Node.PROCESS_MODE_DISABLED  # the camera stays put while the fight runs
	if _args().has("--novfx"):
		stage.get("_effects").visible = false
		if stage.get("_monster_vfx") != null: stage.get("_monster_vfx").visible = false
	if _arg("lookab", "") != "":  # --lookab=<dir>: the same frozen frame with each --look<N>=uniforms set, then exit
		stage.set_physics_process(false)
		for n in stage.get_children(): n.process_mode = Node.PROCESS_MODE_DISABLED
		await _frames(10)
		DirAccess.make_dir_recursive_absolute(_arg("lookab", ""))
		for k in 4:
			var spec := _arg("look%d" % k, "-")
			if spec == "-": continue
			for pair in spec.split(",", false):
				for q in _nodes(func(x): return x.name == "InkScreenPass"):
					(q.material_override as ShaderMaterial).set_shader_parameter(pair.get_slice(":", 0), float(pair.get_slice(":", 1)))
			await _frames(4)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(_arg("lookab", "").path_join("look%d.png" % k))
		return
	var vp_size := root.get_texture().get_size()
	var w := mini(int(_arg("flickw", str(FLICK_W))), vp_size.x)
	var h := int(round(FLICK_W * float(vp_size.y) / float(vp_size.x)))
	var lumas: Array = []  # last 3 small luma frames
	var fulls: Array = []  # last 3 full images (only with --shots)
	var shakes: Array = []
	var pop_frames := 0
	var pop_sum := 0.0
	var delta_sum := 0.0
	var shake_frames := 0
	var pop_while_shake := 0
	var worst: Array = []  # [pop share, frame]
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for f in frames:
		if no_shake and rig != null: rig.set("_shake_strength", 0.0)
		if freeze and rig != null and f % 20 == 0 and not no_shake: rig.shake(forced_shake, 0.3)
		if pan > 0.0 and rig != null:  # --pan=<m per frame>: the auto framing's glide, back and forth, same every run
			var cam: Camera3D = rig.get("_camera")
			cam.global_position += cam.global_transform.basis.x * pan * (1.0 if (f / 60) % 2 == 0 else -1.0)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		var img := root.get_texture().get_image()
		if f == 0 and _arg("still", "") != "": img.save_png(_arg("still", ""))  # (--still=<png>: the first frame, for look A/B)
		last = Time.get_ticks_usec()  # (the readback is not part of the game's frame time)
		lumas.append(_luma_small(img, w, h))
		if not _shots.is_empty(): fulls.append(img)
		var shake := 0.0
		if rig != null:
			var cam: Camera3D = rig.get("_camera")
			shake = Vector2(cam.h_offset, cam.v_offset).length()
			if _args().has("--camlog"):
				var cp := cam.global_position
				print("CAM f=%d ms=%.1f pos=%.4f,%.4f,%.4f fov=%.3f h=%.4f v=%.4f" % [f, times[-1], cp.x, cp.y, cp.z, cam.fov, cam.h_offset, cam.v_offset])
		shakes.append(shake)
		if lumas.size() > 3:
			lumas.pop_front(); shakes.pop_front()
			if not fulls.is_empty(): fulls.pop_front()
		if lumas.size() == 3:
			var a: PackedFloat32Array = lumas[0]
			var b: PackedFloat32Array = lumas[1]
			var c: PackedFloat32Array = lumas[2]
			var pops := 0
			var d := 0.0
			for i in a.size():
				var ab := absf(b[i] - a[i])
				d += ab
				if ab > FLICK_POP and absf(b[i] - c[i]) > FLICK_POP and absf(c[i] - a[i]) < FLICK_SAME: pops += 1
			var share := float(pops) / float(a.size())
			pop_sum += share
			delta_sum += d / float(a.size())
			var shaking: bool = shakes[1] > 0.0005
			if shaking: shake_frames += 1
			if share > FLICK_AREA:
				pop_frames += 1
				if shaking: pop_while_shake += 1
			worst.append([share, f - 1])
			if share > FLICK_AREA and not _shots.is_empty() and fulls.size() == 3:
				var ok := worst.filter(func(x): return x[0] > share).size() < 6  # keep only the worst few on disk
				if ok:
					DirAccess.make_dir_recursive_absolute(_shots)
					var strip := Image.create(fulls[0].get_width() * 3, fulls[0].get_height(), false, Image.FORMAT_RGB8)
					for k in 3:
						var fk: Image = fulls[k].duplicate()
						fk.convert(Image.FORMAT_RGB8)
						strip.blit_rect(fk, Rect2i(Vector2i.ZERO, fk.get_size()), Vector2i(fk.get_width() * k, 0))
					strip.save_png(_shots.path_join("pop_f%04d_%03d.png" % [f - 1, int(share * 1000.0)]))
			if _args().has("--camlog"): print("POP f=%d share=%.4f" % [f - 1, share])
			if share > FLICK_AREA * 3.0: print("FLICK f=%d pop=%.3f shake=%.3f" % [f - 1, share, shakes[1]])
		await process_frame
	var n := float(maxi(1, frames - 2))
	var mean_ms := 0.0
	for t in times: mean_ms += t
	mean_ms /= maxf(1.0, float(times.size()))
	worst.sort_custom(func(x, y): return x[0] > y[0])
	print("FLICKER freeze=%s style=%s screen_pass=%s noshake=%s frames=%d pop_frames=%d pop_frames_shaking=%d shake_frames=%d pop_px_mean=%.5f mean_luma_delta=%.5f worst=%.3f@%d fps=%.0f" % [freeze, DrawStyle.mode(), _nodes(func(x): return x.name == "InkScreenPass" and x.visible).size() > 0, no_shake, frames, pop_frames, pop_while_shake, shake_frames, pop_sum / n, delta_sum / n, worst[0][0] if not worst.is_empty() else 0.0, worst[0][1] if not worst.is_empty() else -1, 1000.0 / maxf(mean_ms, 0.001)])
