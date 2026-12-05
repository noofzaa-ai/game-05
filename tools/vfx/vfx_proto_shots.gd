extends SceneTree
## Before/after shots of the VFX prototypes (vfx-artist 2026-12-05). Opens the Elder Grove boss wave (the Grove Warden + the
## squad, real stage, real camera, drawn style on), freezes the simulation and plays each prototype through the SAME stage
## paths the fight uses (client/effects.gd keys, projectile_view.gd, status_vfx via fighter_view, monster_vfx impact frame +
## violent look, the stage's wind-up warning), so the same script captures the old and the new look.
##   godot --path . --script res://tools/vfx/vfx_proto_shots.gd -- --shots=<dir> --tag=before|after [--size=844x390 --device=phone]
## Run windowed. Writes <dir>/<tag>_<WxH>_<proto>_<beat>.png for melee, projectile, zone, status, boss, loot.
const Options := preload("res://client/graphics_options.gd")
const Effects := preload("res://client/effects.gd")
const Combat := preload("res://logic/combat.gd")
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")

var _shots := ""
var _tag := "shot"
var _size := Vector2i(1280, 720)
var stage: Node
var sim
var hero := 1
var boss := -1
var spot_a := Vector3.ZERO  ## two clear ground points on screen (left / right of the lower middle), same for before / after
var spot_b := Vector3.ZERO


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			var parts := a.substr(7).split("x")
			_size = Vector2i(int(parts[0]), int(parts[1]))
		elif a.begins_with("--shots="): _shots = a.substr(8)
		elif a.begins_with("--tag="): _tag = a.substr(6)
		elif a == "--device=phone": Options.force_device("phone")
	if _tag == "before":
		InkRecipe.shared().enabled = false  # (the same build captures the old look: every ink play / tint / glyph off)
	var had_config := FileAccess.file_exists(Options.PATH)
	Options.set_value("drawn_style", "on")
	DisplayServer.window_set_size(_size)
	root.size = _size
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var deck: Dictionary = gs.profile.card_deck
	var squad := ["sword_shield", "greatsword", "magic"]
	var races := ["human", "viking", "elf"]
	for i in 3:
		deck["cards"][squad[i]]["race"] = races[i]
	for id in deck["cards"]:
		deck["cards"][id]["progress"] = {"level": 25, "xp": 0}
	deck["squad"] = squad
	for z in ["goblin_base", "pyramid", "orc_camp", "elder_tree"]: gs.profile.unlocks["boss_" + z] = true
	seed(5)
	if not gs.start_journey("elder_waves", 5):
		print("PROTO cannot start elder_waves")
		quit(1)
		return
	for i in 3000:
		await process_frame
		stage = current_scene
		if stage != null and stage.get("_scene_presented") == true: break
	await _ticks(120)
	sim = gs.session._sim
	var guard := 0
	while sim.pending_wave_count() > 0 and guard < 40:
		guard += 1
		for id in sim.fighters:
			var f = sim.fighters[id]
			if f.team == "enemy" and f.is_alive():
				f.hp = 0.0
				f.state = f.State.DEAD
		await _ticks(40)
	for id in sim.fighters:
		if sim.fighters[id].team != "enemy":
			sim.fighters[id].stats["HP"] = 1.0e7
			sim.fighters[id].hp = 1.0e7
	await _ticks(150)
	for id in sim.fighters:
		if sim.fighters[id].team == "enemy" and sim.fighters[id].is_alive() and str(sim.fighters[id].enemy_type) == "grove_warden":
			boss = id
	if boss < 0:
		print("PROTO no boss")
		quit(1)
		return
	for id in sim.fighters:  # quiet frame: no statuses from the fight
		sim.fighters[id].effects.clear()
	stage.set_physics_process(false)
	for i in 30: await process_frame
	var cam := root.get_camera_3d()
	var floor_y := _feet(boss).y
	spot_a = _ground(cam, Vector2(0.34, 0.66), floor_y)
	spot_b = _ground(cam, Vector2(0.62, 0.62), floor_y)
	await _melee()
	await _projectile()
	await _zone()
	await _status()
	await _boss()
	await _loot()
	if not had_config: DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	print("PROTO done")
	quit(0)


func _ground(cam: Camera3D, at: Vector2, y: float) -> Vector3:
	var px := Vector2(root.size) * at
	var o := cam.project_ray_origin(px)
	var d := cam.project_ray_normal(px)
	return o + d * ((y - o.y) / minf(-0.001, d.y))


func _feet(id: int) -> Vector3:
	return sim.bodies[id].position


func _dir(a: int, b: int) -> Vector2:
	var d := _feet(b) - _feet(a)
	return Vector2(d.x, d.z).normalized()


func _melee() -> void:
	var fx = stage.get("_effects")
	var dd := spot_b - spot_a
	var d := Vector2(dd.x, dd.z).normalized()
	var feet := spot_b - Vector3(d.x, 0, d.y) * 1.3
	var hitbox := feet + Vector3(d.x, 0, d.y) * 1.0 + Vector3.UP
	var color: Color = stage.call("_color_of", hero)
	fx.play("swing/light_1", Effects.context(hitbox, feet, d, color, {"hitbox": hitbox}))
	await _wait(0.06)
	var at := spot_b + Vector3(0, 1.1, 0)
	var ctx := Effects.context(at, spot_b, d, color, {"scale": 1.3})
	for key in ["hit", "hit/heavy"]:
		fx.play(key, ctx)
	await _strip("melee", [0.01, 0.05, 0.1, 0.2, 0.35])
	await _wait(1.0)


func _projectile() -> void:
	var ranged = stage.get("_ranged")
	var fake := {"projectiles": [], "areas": [], "combat": sim.combat}
	var from := spot_b + Vector3(0, 1.1, 0)
	var to := spot_a + Vector3(0, 1.1, 0)
	var vel := (to - from).normalized() * 8.5
	var steps := maxi(10, int(from.distance_to(to) / 8.5 * 60.0))
	var fx = stage.get("_effects")
	fx.play("shot/bolt", Effects.context(from, from - Vector3(0, 0.6, 0), Vector2(vel.x, vel.z), Color(0.72, 0.4, 1.0)))
	for i in steps:
		var p := from.lerp(to, float(i) / float(steps))
		fake["projectiles"] = [{"id": 9001, "def": "grove_moss_bolt", "pos": p, "vel": vel}]
		ranged.show_state(fake)
		await process_frame
		if i == steps / 2: await _save("projectile_1_flight")
	fake["projectiles"] = []
	ranged.show_state(fake)
	ranged.handle_events([{"type": "projectile_ended", "reason": "hit", "pos": to, "shot": 9001, "projectile": "grove_moss_bolt", "look": "bolt"}], func(_id): return Color.WHITE)
	fx.play("hit/grove_moss_druid_bolt", Effects.context(to, spot_a, Vector2(vel.x, vel.z), Color(0.72, 0.4, 1.0)))
	await _strip("projectile_2_impact", [0.02, 0.08, 0.18, 0.35])
	await _wait(1.0)


func _zone() -> void:
	var ranged = stage.get("_ranged")
	var fake := {"projectiles": [], "areas": [], "combat": sim.combat}
	var center := spot_b
	for i in 67:
		fake["areas"] = [{"id": 9002, "def": "grove_roots", "pos": center, "radius": 1.6, "age": i, "delay": 66}]
		ranged.show_state(fake)
		await process_frame
		if i in [20, 45, 64]: await _save("zone_%d_telegraph" % i)
	ranged.handle_events([{"type": "area_detonated", "player": boss, "area": 9002, "kind": "grove_roots", "look": "hex_circle", "pos": center, "radius": 1.6}], func(_id): return Color.WHITE)
	fake["areas"] = []
	ranged.show_state(fake)
	await _strip("zone_burst", [0.03, 0.12, 0.3, 0.6])
	await _wait(1.2)


func _status() -> void:
	var views: Dictionary = stage.get("_views")
	var data = stage.get("_combat_data")
	var sets := {}
	var ids: Array = []
	for id in sim.fighters:
		if sim.fighters[id].is_alive() and views.has(id): ids.append(id)
	var looks := [["burn"], ["slow", "stun"], ["poison"], ["shock", "sunder"]]
	for i in mini(ids.size(), looks.size()):
		var f = sim.fighters[ids[i]]
		for e in looks[i]:
			f.effects[e] = {"left": 600, "stacks": 1, "dps": 0.0, "age": 0, "source": 0}
		sets[ids[i]] = true
	for k in 40:
		for id in sets:
			views[id].show_state(sim.bodies[id], sim.fighters[id], data)
		await process_frame
		if k == 20: await _save("status_a")
		if k == 38: await _save("status_b")
	for id in sets:
		sim.fighters[id].effects.clear()
		views[id].show_state(sim.bodies[id], sim.fighters[id], data)
	await _wait(0.4)


func _boss() -> void:
	var f = sim.fighters[boss]
	var data = stage.get("_combat_data")
	var mv = stage.get("_monster_vfx")
	var d := _dir(boss, hero)
	f.direction = Vector2i(roundi(d.x), roundi(d.y))
	if f.direction == Vector2i.ZERO: f.direction = Vector2i(1, 0)
	f.move_id = "grove_warden_stomp"
	f.state = f.State.ATTACK
	var startup := float(data.moves["grove_warden_stomp"]["startup"])
	f.move_frame = 0.0
	stage.call("_play_move", "windup/grove_warden_stomp", boss)
	mv.handle_events([{"type": "attack_started", "player": boss, "move": "grove_warden_stomp"}])
	var clock := 0.0
	for i in int(startup):
		f.move_frame = float(i)
		clock += 1.0 / 60.0
		stage.call("_show_telegraph", boss, Combat.telegraph_shape(boss, sim.fighters, sim.bodies, data), clock)
		await process_frame
		if i in [8, 26, 48]: await _save("boss_windup_%02d" % i)
	f.move_frame = startup
	stage.call("_show_telegraph", boss, {}, clock)
	stage.call("_play_move", "swing/grove_warden_stomp", boss)
	mv.handle_events([{"type": "attack_active", "player": boss, "move": "grove_warden_stomp"}])
	await _strip("boss_impact", [0.0, 0.05, 0.15, 0.4, 0.8])
	f.state = f.State.IDLE
	f.move_id = ""
	await _wait(1.5)


func _loot() -> void:
	var fx = stage.get("_effects")
	var spot := spot_a
	fx.play("loot", Effects.context(spot, spot, Vector2.RIGHT, Color(1.0, 0.63, 0.05)))
	await _strip("loot", [0.05, 0.3, 0.8])
	await _wait(1.0)


func _strip(name: String, times: Array) -> void:
	var start := Time.get_ticks_msec()
	for i in times.size():
		while (Time.get_ticks_msec() - start) / 1000.0 < float(times[i]):
			await process_frame
		await _save("%s_%d" % [name, i])


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_shots)
	root.get_texture().get_image().save_png(_shots.path_join("%s_%dx%d_%s.png" % [_tag, _size.x, _size.y, name]))


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


func _ticks(n: int) -> void:
	for i in n: await physics_frame
