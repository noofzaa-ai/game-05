extends SceneTree
## Orc boss VFX shots (vfx-artist 2026-11-28): plays the Orc Warlock's cataclysm wind-up + blow (vfx.json layers, the
## violent boss look and the daiyooo bundle) on a plain floor under the battle camera angle and saves frames.
##   godot --path . --script res://tools/perf/orc_boss_vfx_shots.gd -- --shots=<dir> --tag=<before|after> [--phone]
## Run windowed (not --headless). Display only; no fight is simulated.

var shots := "user://orc_boss"
var tag := "shot"


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): shots = a.substr(8)
		elif a.begins_with("--tag="): tag = a.substr(6)
		elif a == "--phone": preload("res://client/vfx/violence.gd").override_phone = 1  # (the phone / low-end trims)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.12, 0.13, 0.2)
	world.add_child(env)
	var floor := MeshInstance3D.new()
	floor.mesh = PlaneMesh.new()
	(floor.mesh as PlaneMesh).size = Vector2(30, 30)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.2, 0.24)
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor.material_override = fm
	world.add_child(floor)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 11, 9)
	cam.look_at(Vector3(0, 0.5, 0))
	cam.fov = 50
	var effects = load("res://client/effects.gd").new()
	world.add_child(effects)
	var mv = load("res://client/monster_vfx.gd").new()
	world.add_child(mv)
	await process_frame
	var hidden := Vector3(0, -20, 0)
	effects.prewarm(hidden)
	mv.prewarm(["orc_warlock/cataclysm"], hidden)
	if mv.get("impact") != null: mv.impact.prepare()
	for i in 10: await process_frame
	var ctx: Dictionary = effects.context(Vector3(0, 1.1, 0), Vector3.ZERO, Vector2.RIGHT, Color.html("#ff7a1a"))
	effects.play("windup/orc_warlock_cataclysm", ctx)
	await _wait(0.3)
	await _shot("1_windup_telegraph")
	await _wait(0.25)
	effects.play("swing/orc_warlock_cataclysm", ctx)
	var vctx: Dictionary = effects.context(Vector3(0, 0.6, 0), Vector3.ZERO, Vector2.RIGHT, Color.html("#ff7a1a"), {"violent": true, "scale": 1.25})
	effects.play("violent/boss/L3", vctx)
	mv._play(mv.spec["attack_active/orc_warlock_cataclysm"], Vector3.ZERO, 1.05, -1)
	if mv.get("impact") != null: mv.impact.fire("monster/orc_warlock_cataclysm", Vector3.ZERO)
	await process_frame
	await _shot("2_impact_frame")
	await _wait(0.25)
	await _shot("3_payload")
	await _wait(0.9)
	await _shot("4_ending")
	quit(0)


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(shots)
	root.get_texture().get_image().save_png(shots.path_join("%s_%s.png" % [tag, name]))
