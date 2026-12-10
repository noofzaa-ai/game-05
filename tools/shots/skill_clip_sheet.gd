extends SceneTree
## Contact sheet of studio05 class clips (animator review, choosing build-skill clips):
##   CLS=magic CLIPS=a,b,c godot --path . --script res://tools/shots/skill_clip_sheet.gd
## CLIPS entries may be clip@from@to (seconds); N frames each (default 10) evenly over that range (default the whole clip).
## HIGH=1: the fight's steep top-down view instead of the side view. Saves build/skill_clip_sheet/<class>_<clip>_<i>.png.
func _initialize():
	call_deferred("run")


func run():
	var cls := OS.get_environment("CLS") if OS.get_environment("CLS") != "" else "magic"
	var clips := OS.get_environment("CLIPS").split(",", false)
	var high := OS.get_environment("HIGH") == "1"
	DirAccess.make_dir_recursive_absolute("res://build/skill_clip_sheet")
	root.size = Vector2i(360, 420)
	var scene := Node3D.new()
	root.add_child(scene)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("c8c0b0")
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	scene.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	scene.add_child(sun)
	var model = load("res://client/characters/studio05_character_model.gd").new()
	model.class_id = cls
	scene.add_child(model)
	model.load_model()
	model.set_class(cls)
	var camera := Camera3D.new()
	camera.fov = 32
	scene.add_child(camera)
	if high:
		camera.position = Vector3(0.0, 4.2, 2.4)
	else:
		camera.position = Vector3(2.6, 1.0, 2.0)
	camera.look_at(Vector3(0, 0.6, 0))
	camera.current = true
	var count := int(OS.get_environment("N")) if OS.get_environment("N") != "" else 10
	for spec in clips:
		var parts := str(spec).split("@")
		var clip := parts[0]
		if not model._library.has_clip(clip):
			print("MISSING ", clip)
			continue
		var length: float = model._library.length(clip)
		var meta: Dictionary = model._library._clips[clip]["meta"]
		print("CLIP ", clip, " length ", length, " ", meta)
		var a := float(parts[1]) if parts.size() > 1 else 0.0
		var b := float(parts[2]) if parts.size() > 2 else length
		for i in count:
			var t := lerpf(a, b, float(i) / float(count - 1))
			print("T %s %d %.3f" % [clip, i, t])
			model._skill_clip = {"set": model._library, "clip": clip, "time": t}
			model._pose["facing"] = Vector2(1, 0)
			model.apply_pose(1.0)
			for f in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://build/skill_clip_sheet/%s_%s_%d.png" % [cls, clip.replace("@", "_"), i])
	quit()
