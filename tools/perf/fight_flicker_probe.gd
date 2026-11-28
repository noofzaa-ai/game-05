extends SceneTree
## Real-fight flicker probe (tech-artist 2026-11-28). Run windowed:
##   godot --path . --script res://tools/perf/fight_flicker_probe.gd -- --journey=orc_waves [--frames=1500] [--shots=<dir>]
## Logs per-frame mean luminance (downsampled) and flags "spike" frames: a frame whose luminance or picture differs
## from BOTH neighbours by more than the threshold while the neighbours agree (a one-frame flash = flicker).
## Prints FLICKER lines with what fired (impact frame, hold, camera fov, time_scale) and a FLICKER_SUMMARY.

var _burst_left := 0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var journey := "orc_waves"
	var frames := 1500
	var shots := ""
	var force := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--journey="): journey = a.substr(10)
		elif a.begins_with("--frames="): frames = int(a.substr(9))
		elif a.begins_with("--shots="): shots = a.substr(8)
		elif a.begins_with("--force="): force = int(a.substr(8))
	DisplayServer.window_set_size(Vector2i(960, 540))
	root.size = Vector2i(960, 540)
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var deck: Dictionary = gs.profile.card_deck
	for pair in [["sword_shield", "human"], ["greatsword", "viking"], ["longbow", "elf"], ["magic", "runeborn"]]:
		if deck["cards"].has(pair[0]): deck["cards"][pair[0]]["race"] = pair[1]
	deck["squad"] = ["sword_shield", "greatsword", "longbow"]
	for z in ["goblin_base", "pyramid", "orc_camp", "elder_tree"]: gs.profile.unlocks["boss_" + z] = true
	for c in deck["cards"]: deck["cards"][c][load("res://logic/card_progress.gd").PROGRESS] = {"level": 30, "xp": 0}
	print("PROBE q=", load("res://logic/zone_quests.gd").progress(gs.profile, "orc_camp"), " auto=", gs.auto_battle, " acct=", gs.account_session)
	seed(7)
	print("PROBE start=", gs.start_journey(journey, 7))
	for i in 240: await process_frame
	print("PROBE scene=", current_scene.name if current_scene else null)
	var lums: Array[float] = []
	var diffs: Array[float] = []
	var info: Array[String] = []
	var imgs: Array = []
	var prev: Image = null
	var MV = load("res://client/monster_vfx.gd")
	var IF = load("res://client/vfx/impact_frame.gd")
	var last_fired := 0
	for f in frames:
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(96, 54, Image.INTERPOLATE_BILINEAR)
		var s := 0.0
		var d := 0.0
		for y in 54:
			for x in 96:
				var c := img.get_pixel(x, y)
				var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
				s += l
				if prev != null:
					var pc := prev.get_pixel(x, y)
					d += absf(l - (pc.r * 0.2126 + pc.g * 0.7152 + pc.b * 0.0722))
		lums.append(s / 5184.0)
		diffs.append(d / 5184.0)
		var cam := root.get_viewport().get_camera_3d()
		var imp = MV.current
		if force > 0 and f % force == 0 and imp != null and is_instance_valid(imp) and cam != null:
			imp._gap = 0.0
			var c3 := cam.project_ray_origin(Vector2(480, 270)) + cam.project_ray_normal(Vector2(480, 270)) * 12.0
			imp.fire("combo" if (f / force) % 2 == 0 else "monster/orc_warlock_cataclysm", Vector3(c3.x, 0.5, c3.z))
		var nf := 0
		var wave := false
		if imp != null and is_instance_valid(imp):
			nf = imp.fired.size()
			wave = imp.wave_active()
		var hudf := 0.0
		var adds := 0
		var hud = current_scene.get("_hud") if current_scene else null
		if hud != null and hud.get("_flash") != null: hudf = hud._flash.color.a
		for g in current_scene.find_children("*", "MeshInstance3D", true, false) if current_scene else []:
			if g.is_visible_in_tree() and g.material_override is ShaderMaterial and g.material_override.shader and g.material_override.shader.resource_path.contains("_add"): adds += 1
		var tag := "hudflash=%.2f adds=%d hold=%d wave=%s fired+%d fov=%.1f ts=%.2f" % [hudf, adds, IF.hold_left(), wave, nf - last_fired, cam.fov if cam else 0.0, Engine.time_scale]
		var last_fired_prev := last_fired
		last_fired = nf
		info.append(tag)
		if not shots.is_empty():
			imgs.append(root.get_texture().get_image())
			if imgs.size() > 3: imgs.pop_front()
		prev = img
		if not shots.is_empty():
			print("ROW %d %.4f %.4f %s" % [f, s / 5184.0, diffs[-1], tag])
			if nf - last_fired_prev > 0: _burst_left = 24
			if _burst_left > 0:
				_burst_left -= 1
				DirAccess.make_dir_recursive_absolute(shots)
				imgs[-1].save_png(shots.path_join("i%04d.png" % f))
			if lums.size() >= 2 and absf(lums[-1] - lums[-2]) > 0.08 and imgs.size() >= 2:
				DirAccess.make_dir_recursive_absolute(shots)
				imgs[-2].save_png(shots.path_join("j%04d_a.png" % f))
				imgs[-1].save_png(shots.path_join("j%04d_b.png" % f))
			if f % 150 == 75:
				for mi in current_scene.find_children("*", "GeometryInstance3D", true, false):
					var g := mi as GeometryInstance3D
					if g.is_visible_in_tree() and g.global_position.y < 1.0 and g.global_position.y > -1.0:
						var mat = g.material_override if g.material_override else (g.get_active_material(0) if g is MeshInstance3D and g.mesh else null)
						var sh := ""
						if mat is ShaderMaterial and mat.shader: sh = mat.shader.resource_path.get_file()
						if sh.begins_with("vfx") or g.get_parent().name.contains("Vfx") or g.get_parent().get_class() == "Node3D" and str(g.get_path()).contains("vfx"):
							print("NODE f=%d %s pos=%s sh=%s mode=%s" % [f, g.get_path(), g.global_position, sh, mat.get_shader_parameter("mode") if mat is ShaderMaterial else ""])
		var n := lums.size()
		if n >= 3:
			var a := lums[n - 3]; var b := lums[n - 2]; var c2 := lums[n - 1]
			if absf(b - a) > 0.03 and absf(b - c2) > 0.03 and absf(a - c2) < 0.015:
				print("FLICKER f=%d lum %.3f -> %.3f -> %.3f diff=%.3f | %s" % [n - 2, a, b, c2, diffs[n - 2], info[n - 2]])
				if not shots.is_empty() and imgs.size() == 3:
					DirAccess.make_dir_recursive_absolute(shots)
					for k in 3: imgs[k].save_png(shots.path_join("f%d_%d.png" % [n - 2, k]))
		await process_frame
	var tot := 0
	for t in info: tot += int(t.get_slice("fired+", 1).get_slice(" ", 0))
	var order := range(diffs.size())
	order.sort_custom(func(x, y): return diffs[x] > diffs[y])
	for k in 8: print("TOPDIFF f=%d diff=%.3f lum=%.3f | %s" % [order[k], diffs[order[k]], lums[order[k]], info[order[k]]])
	print("IMPACTS fired=%d" % tot)
	var big := 0
	for i in range(1, diffs.size() - 1):
		if diffs[i] > 0.06 and diffs[i + 1] > 0.06: big += 1
	print("FLICKER_SUMMARY journey=%s frames=%d pingpong_diff_frames=%d" % [journey, frames, big])
	quit(0)
