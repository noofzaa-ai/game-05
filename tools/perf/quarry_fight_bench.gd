extends SceneTree
## Repeatable fight benchmark on goblin_base_quarry (tech-artist 2026-12-12, Lag Reports 2026-12-09..11: the client
## stalled in "draw" on this map, 379-467k primitives / 200-327 draw calls). Needs a window; run it off-screen:
##   godot --path . --position -3000,0 --script res://tools/perf/quarry_fight_bench.gd -- [--size=1440x746]
##       [--scale=0.5] [--aa=2] [--shadows=1] [--frames=400] [--shots=<dir>] [--tag=before] [--json=<file>]
## Defaults = the reporting desktop's applied settings (desktop preset: render scale 0.5, MSAA 2x, sun shadow, drawn
## style lite, canvas 2880x1492 at DPR 2 = 1440x746 CSS). Offline wave journey (seed picks the quarry arena), the
## starter squad (2 cards), the wave-1 field replaced by the map's own 8 spawns (6 goblins, knight, archer), everyone
## made unkillable. After the fight closes in:
##   LIVE   the running fight: frame ms (mean/p50/p95/max), draw calls, primitives, render CPU/GPU ms;
##   FROZEN the sim paused (animations keep playing): the same frame with one contributor hidden at a time, printed as
##          "PART <name> dc=<calls it costs> prims=<primitives it costs> ms=<frame ms it costs>": each hero (fill /
##          ink hulls), each monster (fill / InkOutline), stage art (fill / InkBrush), VFX, labels, sun shadow, MSAA;
##   VFX    live A/B: every effect root hidden vs shown in alternating windows.
## --probe: light/shadow pass structure and per-group shadow casters; --lod_ab: runtime LODs on the stage kit and
## monster bodies (time stopped), prims and pixels changed (an option, not shipped).
## user://graphics.cfg and user://device_speed.cfg are backed up and restored (the slow-device verdict would change
## the look). Shots: <shots>/<tag>_game.png (the auto camera) and <tag>_close.png (zoomed on a goblin).
const Options := preload("res://client/graphics_options.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")
const QUARRY := "goblin_base_quarry"

var _args := {}
var _report := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	call_deferred("run")


func _arg(key: String, fallback: String) -> String:
	return str(_args.get(key, fallback))


func run() -> void:
	var backups := {}
	for path in [Options.PATH, DrawStyle.DEVICE_PATH]:
		backups[path] = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else null
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DrawStyle.forget_slow()
	preload("res://client/graphics_runtime.gd").auto_enabled = false  # (measure the setup asked for: no automatic step-down)
	Options.force_device("desktop")
	var parts := _arg("size", "1440x746").split("x")
	var size := Vector2i(int(parts[0]), int(parts[1]))
	Options.set_value("render_scale", float(_arg("scale", "0.5")))
	Options.set_value("antialiasing", int(_arg("aa", "2")))
	Options.set_value("shadows", _arg("shadows", "1") == "1")
	Options.set_value("drawn_style", "lite")
	Options.set_value("frame_cap", 0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DisplayServer.window_set_size(size)
	root.size = size
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	gs.profile.card_deck["squad"] = ["sword_shield", "greatsword"]
	var seed_value := _quarry_seed(gs)
	seed(seed_value)
	if not gs.start_journey("goblin_waves", seed_value):
		print("BENCH cannot start the journey")
		_finish(backups)
		return
	var stage: Node = null
	for i in 3000:
		await process_frame
		stage = current_scene
		if stage != null and stage.get("_scene_presented") == true: break
	if stage == null or str(stage.get("_map_id")) != QUARRY:
		print("BENCH wrong map: ", stage.get("_map_id") if stage != null else "-")
		_finish(backups)
		return
	await _ticks(30)
	var sim = gs.session._sim
	_replace_field(stage, sim)
	await _ticks(480)  # the field walks in and the fight closes
	_print_setup(stage)
	if _args.has("battery_toast"):  # the automatic step-down on battery: the toast and the measured frame after it
		var Runtime := preload("res://client/graphics_runtime.gd")
		for key in ["shadows", "antialiasing", "decorative_lights"]: Options.clear_choice(key)  # (device defaults, not the player's picks)
		Runtime.auto_enabled = true
		Runtime.battery_override = 1
		await _frames(30)
		await _shot("battery_toast")
		print("BENCH battery cuts=%s shadows=%s msaa=%d" % [Options.auto_cuts(), Options.enabled("shadows"), root.msaa_3d])
		await _live("live_on_battery", int(_arg("frames", "400")))
		Runtime.battery_override = -1
		Runtime.auto_enabled = false
		await _frames(5)
	await _live("live", int(_arg("frames", "400")))
	await _vfx_ab(stage, int(_arg("frames", "400")) / 4)
	await _shot("game")
	stage.set_physics_process(false)
	await _frames(20)
	await _frozen(stage, int(_arg("frames", "400")) / 4)
	await _close_shot(stage)
	if _args.has("json"):
		var f := FileAccess.open(_arg("json", ""), FileAccess.WRITE)
		if f != null: f.store_string(JSON.stringify(_report, " "))
	_finish(backups)


## A seed whose wave journey is played on the quarry (logic/journey.gd: pool[seed % pool size]).
func _quarry_seed(gs) -> int:
	var data = preload("res://logic/journey_data.gd").load_by_id("goblin_waves", preload("res://logic/combat_data_loader.gd").load_default().enemies.keys())
	var pool: Array = data.fight_map_pool()
	for s in range(7, 200):
		if pool[s % pool.size()] == QUARRY: return s
	return 7


## The wave-1 field leaves; the map's own 8 spawns (6 goblins, a knight, an archer) arrive, unkillable, and no
## further wave is queued. The squad is unkillable too.
func _replace_field(stage: Node, sim) -> void:
	sim._waves.clear()
	var views: Dictionary = stage.get("_views")
	for id in sim.fighters.keys():
		var f = sim.fighters[id]
		if f.team == "enemy":
			sim.fighters.erase(id)
			sim.bodies.erase(id)
		else:
			f.stats["HP"] = 1.0e7
			f.hp = 1.0e7
	var map = stage.get("_map")
	var next_id := 900
	for spawn in map.enemy_spawns:
		sim.add_enemy(next_id, spawn["position"], str(spawn["type"]), int(spawn["level"]))
		sim.fighters[next_id].stats["HP"] = 1.0e7
		sim.fighters[next_id].hp = 1.0e7
		stage.call("_add_fighter_view", next_id, str(spawn["type"]), false)
		next_id += 1
	stage.call("_retire_gone_views")


func _print_setup(stage: Node) -> void:
	var heroes := 0
	var monsters := 0
	for id in stage.get("_views"):
		if _is_hero(stage, id): heroes += 1
		else: monsters += 1
	var line := "BENCH setup map=%s size=%s scale=%s aa=%s shadows=%s style=%s hero_ink=%s heroes=%d monsters=%d adapter=%s" % [
		stage.get("_map_id"), root.size, root.scaling_3d_scale, root.msaa_3d, Options.enabled("shadows"), DrawStyle.mode(),
		DrawStyle.hero_ink(), heroes, monsters, RenderingServer.get_video_adapter_name()]
	print(line)
	_report["setup"] = line
	for l in _all(root, func(n): return n is Light3D and n.is_visible_in_tree()):
		print("BENCH light %s %s shadow=%s cull=%d energy=%.2f" % [l.get_path(), l.get_class(), l.shadow_enabled, l.light_cull_mask, l.light_energy])


func _is_hero(stage: Node, id) -> bool:
	var f = stage.get("_session").fighters.get(id)
	return f != null and str(f.team) == "player"


func _live(tag: String, frames: int) -> Dictionary:
	var r := await _measure(frames)
	print("BENCH %s frame_ms=%.2f fps=%.1f p50=%.2f p95=%.2f max=%.1f over50=%d dc=%d prims=%d render_cpu_ms=%.2f render_gpu_ms=%.2f" % [
		tag, r.ms, 1000.0 / r.ms, r.p50, r.p95, r.max, r.over50, r.dc, r.prims, r.cpu, r.gpu])
	_report[tag] = r
	return r


## Every effect root hidden vs shown, in alternating windows of the running fight (4 pairs).
func _vfx_ab(stage: Node, frames: int) -> void:
	var roots: Array = []
	for key in ["_effects", "_build_vfx", "_ranged", "_class_vfx", "_monster_vfx"]:
		var n = stage.get(key)
		if n is Node3D: roots.append(n)
	var on := {"dc": 0.0, "prims": 0.0, "ms": 0.0}
	var off := {"dc": 0.0, "prims": 0.0, "ms": 0.0}
	for i in 4:
		var a := await _measure(frames)
		for n in roots: n.visible = false
		await _frames(3)
		var b := await _measure(frames)
		for n in roots: n.visible = true
		await _frames(3)
		for k in on: on[k] += a[k] / 4.0; off[k] += b[k] / 4.0
	var line := "PART vfx_live dc=%d prims=%d ms=%.2f" % [roundi(on.dc - off.dc), roundi(on.prims - off.prims), on.ms - off.ms]
	print(line)
	_report["vfx_live"] = {"dc": on.dc - off.dc, "prims": on.prims - off.prims, "ms": on.ms - off.ms}


func _frozen(stage: Node, frames: int) -> void:
	if _args.has("probe"):
		await _probe(stage, frames)
	if _args.has("lod_ab"):
		await _lod_ab(stage, frames)
	var base := await _measure(frames)
	print("BENCH frozen frame_ms=%.2f dc=%d prims=%d render_cpu_ms=%.2f render_gpu_ms=%.2f" % [base.ms, base.dc, base.prims, base.cpu, base.gpu])
	_report["frozen"] = base
	var parts := {}
	var views: Dictionary = stage.get("_views")
	var ids := views.keys()
	ids.sort()
	var hero_n := 0
	var monster_n := 0
	for id in ids:
		var view: Node3D = views[id]
		var kind := "hero%d" % hero_n if _is_hero(stage, id) else "%s_%d" % [str(stage.get("_session").fighters[id].enemy_type), monster_n]
		if _is_hero(stage, id): hero_n += 1
		else: monster_n += 1
		parts[kind] = [view]
		var hulls := view.find_children("*", "GeometryInstance3D", true, false).filter(func(n): return str(n.name).ends_with("_StudioInk") or str(n.name) == "InkOutline")
		parts[kind + ":ink"] = hulls
	var art: Array = []
	for name in ["ArtScene", "GoblinCampIsland", "FloatingIsland"]:
		var n := stage.find_child(name, false, false)
		if n != null and n.visible: art.append(n)
	parts["stage_art"] = art
	parts["stage_art:ink"] = _all(stage, func(n): return str(n.name) == "InkBrush")
	parts["all_monster_ink"] = _all(stage, func(n): return str(n.name) == "InkOutline" and n is GeometryInstance3D)
	parts["all_hero_ink"] = _all(stage, func(n): return str(n.name).ends_with("_StudioInk"))
	parts["labels_sprites"] = _all(root, func(n): return (n is Label3D or n is SpriteBase3D) and n.visible)
	parts["vfx_roots"] = []
	for key in ["_effects", "_build_vfx", "_ranged", "_class_vfx", "_monster_vfx"]:
		if stage.get(key) is Node3D: parts["vfx_roots"].append(stage.get(key))
	parts["status_vfx"] = _all(stage, func(n): return n.get_script() != null and str(n.get_script().resource_path).ends_with("status_vfx.gd"))
	parts["omni_lights"] = _all(stage, func(n): return n is OmniLight3D and n.visible)
	parts["character_lights"] = _all(stage, func(n): return n is DirectionalLight3D and str(n.name).begins_with("Character") and n.visible)
	parts["shadow_casting_grass"] = []
	parts["hud_2d"] = _all(root, func(n): return n is CanvasLayer and n.visible)
	_report["parts"] = {}
	for key in parts:
		var nodes: Array = parts[key]
		if nodes.is_empty(): continue
		if key == "status_vfx" or key == "shadow_casting_grass": continue  # (status loops come and go; they are part of vfx_live)
		var ref := await _measure(frames)
		nodes = nodes.filter(func(n): return is_instance_valid(n))
		for n in nodes: n.visible = false
		await _frames(4)
		var without := await _measure(frames)
		for n in nodes:
			if is_instance_valid(n): n.visible = true
		await _frames(4)
		_part(key, ref, without, nodes.size())
	# Sun shadow and MSAA (settings, not nodes).
	var suns := _all(root, func(n): return n is DirectionalLight3D and n.shadow_enabled)
	if not suns.is_empty():
		var ref := await _measure(frames)
		for s in suns: s.shadow_enabled = false
		await _frames(4)
		var without := await _measure(frames)
		for s in suns: s.shadow_enabled = true
		_part("sun_shadow", ref, without, suns.size())
	if root.msaa_3d != Viewport.MSAA_DISABLED:
		var ref := await _measure(frames)
		var was := root.msaa_3d
		root.msaa_3d = Viewport.MSAA_DISABLED
		await _frames(4)
		var without := await _measure(frames)
		root.msaa_3d = was
		_part("msaa", ref, without, 1)
	var tris := _triangle_census(stage)
	print("BENCH census ", JSON.stringify(tris))
	_report["census"] = tris
	_report["stage"] = _stage_census(stage)


## Static frame (time stopped): the stage kit with its shipped LOD meshes (client/mesh_lod.gd) vs the source
## meshes, at the game camera and with the camera close to the back wall: prims, draws and pixels changed.
func _lod_ab(stage: Node, frames: int) -> void:
	Engine.time_scale = 0.0
	var cam := root.get_camera_3d()
	var rig = stage.get("_rig")
	var shots := _arg("shots", "")
	for view in ["game", "close_wall"]:
		if view == "close_wall":
			rig.process_mode = Node.PROCESS_MODE_DISABLED
			var tower := Vector3(-6.0, 1.2, -5.5)
			for g in _all(stage, func(n): return n is MultiMeshInstance3D and n.multimesh != null and str(n.multimesh.mesh.resource_name).begins_with("tower")):
				tower = g.global_transform * g.multimesh.get_instance_transform(0).origin + Vector3(0, 1.2, 0)
			cam.global_position = tower + Vector3(2.5, 1.5, 4.0)
			cam.look_at(tower)
		await _frames(10)
		var pairs := []
		for g in _all(stage, func(n): return n is MultiMeshInstance3D and n.multimesh != null and n.multimesh.mesh != null):
			var src = g.multimesh.mesh.get_meta("zorx_lod_source", null)
			if src != null and src.get_ref() != null: pairs.append([g, g.multimesh.mesh, src.get_ref()])
		var hulls := []
		for h in _all(stage, func(n): return str(n.name) == "InkBrush" and n is MultiMeshInstance3D):
			var parent_mesh = h.get_parent().multimesh.mesh if h.get_parent() is MultiMeshInstance3D else null
			if parent_mesh != null and parent_mesh.has_meta("zorx_lod_source"):
				hulls.append([h, h.multimesh.mesh, preload("res://client/ink_style.gd").outline_mesh(parent_mesh.get_meta("zorx_lod_source").get_ref())])
		var a := await _measure(frames)
		await RenderingServer.frame_post_draw
		var img_lod := root.get_texture().get_image()
		for pair in pairs + hulls: pair[0].multimesh.mesh = pair[2]
		await _frames(6)
		var b := await _measure(frames)
		await RenderingServer.frame_post_draw
		var img_src := root.get_texture().get_image()
		for pair in pairs + hulls: pair[0].multimesh.mesh = pair[1]
		await _frames(4)
		print("LOD_AB %s kit=%d hulls=%d source prims=%d dc=%d -> lod prims=%d dc=%d pixels_changed=%.4f%%" % [view, pairs.size(), hulls.size(), b.prims, b.dc, a.prims, a.dc, _changed(img_lod, img_src) * 100.0])
		if not shots.is_empty():
			DirAccess.make_dir_recursive_absolute(shots)
			img_src.save_png(shots.path_join("lod_%s_source.png" % view))
			img_lod.save_png(shots.path_join("lod_%s_lod.png" % view))
	rig.process_mode = Node.PROCESS_MODE_INHERIT
	Engine.time_scale = 1.0
	await _frames(4)


## Pass structure: stage art prims with each light setting (is the sun drawn as an extra pass in Compatibility?).
func _probe(stage: Node, frames: int) -> void:
	var art := stage.find_child("GoblinCampIsland", false, false) as Node3D
	var sun: DirectionalLight3D = _all(root, func(n): return n is DirectionalLight3D and n.shadow_enabled)[0]
	var omnis := _all(stage, func(n): return n is OmniLight3D)
	for setup in [["shadow", true, true], ["no_shadow", false, true], ["no_shadow_no_omni", false, false], ["shadow_no_omni", true, false]]:
		sun.shadow_enabled = setup[1]
		for o in omnis: o.visible = setup[2]
		await _frames(4)
		var a := await _measure(frames)
		art.visible = false
		await _frames(4)
		var b := await _measure(frames)
		art.visible = true
		print("PROBE %-18s total dc=%d prims=%d | camp_art dc=%d prims=%d" % [setup[0], a.dc, a.prims, a.dc - b.dc, a.prims - b.prims])
	sun.shadow_enabled = true
	for o in omnis: o.visible = true
	await _frames(4)
	# One goblin: its fill with the sun shadow on/off, and with its materials not receiving shadows.
	var views: Dictionary = stage.get("_views")
	var gob: Node3D = null
	for id in views:
		if not _is_hero(stage, id): gob = views[id]; break
	var fills := gob.find_children("*", "MeshInstance3D", true, false).filter(func(n): return str(n.name) != "InkOutline")
	for setup in [["sun_shadow", true, false], ["no_sun_shadow", false, false], ["no_receive", true, true]]:
		sun.shadow_enabled = setup[1]
		for mi in fills:
			for sidx in mi.get_surface_override_material_count():
				var m = mi.get_active_material(sidx)
				if m is BaseMaterial3D: m.disable_receive_shadows = setup[2]
		await _frames(4)
		var a := await _measure(frames)
		for mi in fills: mi.visible = false
		await _frames(4)
		var b := await _measure(frames)
		for mi in fills: mi.visible = true
		print("PROBE goblin_fill %-14s dc=%d prims=%d" % [setup[0], a.dc - b.dc, a.prims - b.prims])
	for mi in fills:
		for sidx in mi.get_surface_override_material_count():
			var m = mi.get_active_material(sidx)
			if m is BaseMaterial3D: m.disable_receive_shadows = false
	sun.shadow_enabled = true
	await _frames(4)
	# Shadow casting per group: the prims / calls saved by turning cast_shadow off for that group only.
	var groups := {}
	for g in _all(stage, func(n): return n is GeometryInstance3D and n.is_visible_in_tree() and n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF):
		var key := "other"
		var p: Node = g
		while p != null and p != stage:
			if views.values().has(p): key = "hero" if p.get("model_path") != "" else "monster"; break
			if str(p.name) == "GoblinCampIsland":
				var mesh: Mesh = g.multimesh.mesh if g is MultiMeshInstance3D else (g.mesh if g is MeshInstance3D else null)
				key = "camp:" + (str(mesh.resource_name) if mesh != null and str(mesh.resource_name) != "" else g.get_class())
				break
			p = p.get_parent()
		if not groups.has(key): groups[key] = []
		groups[key].append(g)
	for key in groups:
		var a := await _measure(frames)
		var was := {}
		for g in groups[key]: was[g] = g.cast_shadow; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		await _frames(4)
		var b := await _measure(frames)
		var img_off := root.get_texture().get_image()
		for g in groups[key]: g.cast_shadow = was[g]
		await _frames(4)
		await RenderingServer.frame_post_draw
		var img_on := root.get_texture().get_image()
		print("CASTER %-40s nodes=%d dc=%d prims=%d pixels_changed=%.4f%%" % [key, groups[key].size(), a.dc - b.dc, a.prims - b.prims, _changed(img_on, img_off) * 100.0])


## Share of pixels that differ by more than 6/255 in any channel (animations keep playing: a few px of noise).
static func _changed(a: Image, b: Image) -> float:
	var n := 0
	var total := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			total += 1
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) > 0.024 or absf(p.g - q.g) > 0.024 or absf(p.b - q.b) > 0.024: n += 1
	return float(n) / float(maxi(total, 1))


func _part(key: String, ref: Dictionary, without: Dictionary, count: int) -> void:
	var row := {"dc": ref.dc - without.dc, "prims": ref.prims - without.prims, "ms": ref.ms - without.ms, "gpu": ref.gpu - without.gpu, "nodes": count}
	print("PART %-26s dc=%4d prims=%7d ms=%+.2f gpu=%+.2f nodes=%d" % [key, roundi(row.dc), roundi(row.prims), row.ms, row.gpu, count])
	_report["parts"][key] = row


## Mesh triangles (source surfaces, not passes) per fighter kind, and the hero's surface count.
func _triangle_census(stage: Node) -> Dictionary:
	var out := {}
	var views: Dictionary = stage.get("_views")
	for id in views:
		var key := "hero" if _is_hero(stage, id) else str(stage.get("_session").fighters[id].enemy_type)
		if out.has(key): continue
		var tris := 0
		var surfaces := 0
		var hull_surfaces := 0
		var materials := {}
		for mi in views[id].find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree() or mi.mesh == null: continue
			var hull: bool = str(mi.name).ends_with("_StudioInk") or str(mi.name) == "InkOutline"
			for s in mi.mesh.get_surface_count():
				if hull:
					hull_surfaces += 1
					continue
				surfaces += 1
				tris += _surface_tris(mi.mesh, s)
				var m = mi.get_active_material(s)
				if m != null: materials[m.get_instance_id()] = true
		out[key] = {"tris": tris, "surfaces": surfaces, "hull_surfaces": hull_surfaces, "materials": materials.size()}
	return out


static func _surface_tris(mesh: Mesh, s: int) -> int:
	var arrays := mesh.surface_get_arrays(s)
	var idx = arrays[Mesh.ARRAY_INDEX]
	if idx is PackedInt32Array and idx.size() > 0: return idx.size() / 3
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


## Stage art: triangles x instances per drawn node, shadow casting, and the totals.
func _stage_census(stage: Node) -> Dictionary:
	var rows := []
	var total := 0
	var casting := 0
	for name in ["ArtScene", "GoblinCampIsland", "FloatingIsland"]:
		var art := stage.find_child(name, false, false)
		if art == null or not art.visible: continue
		for g in art.find_children("*", "GeometryInstance3D", true, false):
			if not g.is_visible_in_tree() or str(g.name) == "InkBrush": continue
			var mesh: Mesh = null
			var count := 1
			if g is MeshInstance3D: mesh = g.mesh
			elif g is MultiMeshInstance3D and g.multimesh != null:
				mesh = g.multimesh.mesh
				count = g.multimesh.visible_instance_count if g.multimesh.visible_instance_count >= 0 else g.multimesh.instance_count
			if mesh == null: continue
			var tris := 0
			for s in mesh.get_surface_count(): tris += _surface_tris(mesh, s)
			total += tris * count
			if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: casting += tris * count
			var label := str(mesh.resource_name) if str(mesh.resource_name) != "" else str(mesh.resource_path).get_file()
			rows.append([tris * count, "%s/%s[%s] x%d tris=%d surfaces=%d shadow=%d" % [art.name, g.name, label, count, tris, mesh.get_surface_count(), g.cast_shadow]])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows.slice(0, 25): print("STAGE %7d %s" % [r[0], r[1]])
	print("STAGE total_tris=%d shadow_casting_tris=%d nodes=%d" % [total, casting, rows.size()])
	return {"total": total, "casting": casting, "nodes": rows.size()}


func _all(from: Node, pred: Callable) -> Array:
	return from.find_children("*", "", true, false).filter(pred)


func _measure(frames: int) -> Dictionary:
	await _frames(2)
	var times: Array[float] = []
	var dc := 0.0
	var prims := 0.0
	var cpu := 0.0
	var gpu := 0.0
	var rid := root.get_viewport_rid()
	var last := Time.get_ticks_usec()
	for i in frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var n := float(frames)
	var total := 0.0
	for t in times: total += t
	times.sort()
	return {"ms": total / n, "p50": times[int(n * 0.5)], "p95": times[int(n * 0.95)], "max": times[-1],
		"over50": times.filter(func(t): return t > 50.0).size(), "dc": dc / n, "prims": prims / n, "cpu": cpu / n, "gpu": gpu / n}


func _shot(name: String) -> void:
	var dir := _arg("shots", "")
	if dir.is_empty(): return
	DirAccess.make_dir_recursive_absolute(dir)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [_arg("tag", "bench"), name]))


## The camera zoomed in on the first goblin (a close look at the monster meshes and their ink line).
func _close_shot(stage: Node) -> void:
	if _arg("shots", "").is_empty(): return
	var rig = stage.get("_rig")
	var views: Dictionary = stage.get("_views")
	for id in views:
		if not _is_hero(stage, id) and str(stage.get("_session").fighters[id].enemy_type) == "goblin":
			stage.set("_focus_id", id)
			rig.target = views[id]
			break
	for i in 12: rig._orbit(Vector2.ZERO, 0.8)
	stage.set_physics_process(true)
	await _frames(2)
	stage.set_physics_process(false)
	await _frames(60)
	await _shot("close")


func _finish(backups: Dictionary) -> void:
	Options.set_auto_cuts({})
	if current_scene != null:  # (its draw_style driver records this battle's speed on exit: let it, then put the files back)
		current_scene.queue_free()
		await process_frame
		await process_frame
	for path in backups:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if backups[path] != null:
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_string(backups[path])
	print("BENCH done")
	quit()


func _frames(n: int) -> void:
	for i in n: await process_frame


func _ticks(n: int) -> void:
	for i in n: await physics_frame
