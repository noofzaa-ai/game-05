extends SceneTree
## Build-skill body animation proof (animator 2026-12-10): a REAL fight with one card whose build has only `skill`;
## from the first cast of that skill it saves `frames` full 1280x720 shots, one every `every` frames, plus a 360x400 crop
## around the caster (for the strip). Run windowed (not headless):
##   godot --path . --script res://tools/shots/skill_anim_shots.gd -- <card> <skill> <out_dir> <tag> [frames] [every] [close_m]
## close_m (default 5): the camera sits close_m from the hero at the pitch of the game's closest zoom (24 degrees, the
## view a player gets zooming in; the default steep view hides the chibi body under the head); 0 keeps the game camera.
## NO_VFX=1 hides the stage's effect layers (the body pose alone). card: magic | greatsword | longbow | sword_shield. In-memory profile only (never saved).
## Frame 0 is the render frame of the build_cast event (the sim's cast tick; the VFX starts here too). Game time runs at
## SLOW (env, default 0.25) so the shots are close together; each SHOT line prints the game seconds since the cast.


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var card := str(args[0])
	var skill := str(args[1])
	var out := str(args[2])
	var tag := str(args[3])
	var frames := int(args[4]) if args.size() > 4 else 10
	var every := int(args[5]) if args.size() > 5 else 4
	var close := float(args[6]) if args.size() > 6 else 5.0  ## camera distance (m) at the game's closest-zoom pitch; 0 = the game camera
	var size := Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	DisplayServer.window_set_size(size)
	root.size = size
	DirAccess.make_dir_recursive_absolute(out)
	var slow := float(OS.get_environment("SLOW")) if OS.get_environment("SLOW") != "" else 0.25
	Engine.time_scale = slow  # the shot loop saves PNGs (~10 fps): slowed game time keeps the frames close together
	await process_frame
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	var Profile := preload("res://logic/profile.gd")
	gs.profile.tutorial = Profile.done_tutorial()
	Deck.set_squad(gs.profile.card_deck, [card])
	gs.profile.card_deck["cards"][card]["progress"] = {"level": 30, "xp": 0}
	Deck.set_build(gs.profile.card_deck, card, {"nodes": [], "skills": [{"id": skill, "runes": []}]})
	gs.squad_size = 1
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		quit(1)
		return
	var seen := -1
	var cast_clock := 0.0
	var shot := 0
	var waited := 0
	while shot < frames and waited < 60 * 90:
		await process_frame
		waited += 1
		var session = gs.get_session()
		if seen < 0 and session != null:
			for e in session.events:
				if str(e.get("type", "")) == "build_cast" and str(e.get("skill", "")) == skill and not bool(e.get("triggered", false)):
					seen = waited
					cast_clock = float(current_scene.get("_views")[current_scene.get("_local_player_id")].get("_clock"))
					print("CAST ", skill, " lock ", e.get("lock"), " at frame ", waited)
		if seen >= 0 and (waited - seen) % every == 0:
			if close > 0.0:
				_close_camera(current_scene, close)
			if OS.get_environment("NO_VFX") == "1":  # body-only proof: the stage's effects layer and build comets hidden
				for key in ["_effects", "_build_vfx"]:
					var node = current_scene.get(key)
					if node != null:
						node.visible = false
				await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := "%s/%s_%s_%02d.png" % [out, skill, tag, shot]
			image.save_png(path)
			var stage := current_scene
			var hero: Node3D = stage.get("_views")[stage.get("_local_player_id")]
			var camera: Camera3D = stage.get("_rig").get("_camera")
			var at := camera.unproject_position(hero.global_position + Vector3(0, 0.45, 0))
			var crop_size := Vector2i(360, 400)
			var r := Rect2i(Vector2i(at) - crop_size / 2, crop_size).intersection(Rect2i(Vector2i.ZERO, size))
			if r.size.x > 8 and r.size.y > 8:
				var crop := image.get_region(r)
				pass  # (full-size crop of the caster)
				crop.save_png(path.trim_suffix(".png") + "_crop.png")
			var shown: Dictionary = hero.build_cast() if hero.has_method("build_cast") else {}
			var over: Dictionary = hero._model.build_motion() if hero._model != null and hero._model.has_method("build_motion") else {}
			print("SHOT ", path, " +%.3fs" % (float(hero.get("_clock")) - cast_clock), " motion ", shown.get("set", "-"), "/", shown.get("family", "-"), " ", over.get("pose", {}).get("clip", "-"), " t=", snappedf(float(over.get("pose", {}).get("time", 0.0)), 0.01), " w=", snappedf(float(over.get("weight", 0.0)), 0.01), " state=", gs.get_session().fighters[stage.get("_local_player_id")].state)
			shot += 1
	if seen < 0:
		print("NO CAST of ", skill)
	quit()


## The camera close to the local hero, on the game camera's own direction (CameraRig.ARENA_VIEW heading, closest-zoom pitch).
func _close_camera(stage: Node, distance: float) -> void:
	var rig = stage.get("_rig")
	rig.process_mode = Node.PROCESS_MODE_DISABLED  # (the rig would move the camera back every frame)
	var camera: Camera3D = rig.get("_camera")
	camera.fov = 40.0
	var hero: Node3D = stage.get("_views")[stage.get("_local_player_id")]
	var view: Dictionary = rig.ARENA_VIEW
	var arm: Vector3 = (view["offset"] as Vector3) - Vector3(0, float(view["look_y"]), 0)
	var flat := Vector3(arm.x, 0, arm.z).normalized().rotated(Vector3.UP, deg_to_rad(70.0))  # orbited (the player's orbit drag) to the hero's side
	var pitch := deg_to_rad(24.0)  # the game's closest zoom (CameraRig ARENA_CLOSEST / ARENA_FACE_Y, as ink_outline_zoom_shots)
	var aim := hero.global_position + Vector3(0, 0.7, 0)
	camera.global_transform = Transform3D(Basis(), aim + (flat * cos(pitch) + Vector3.UP * sin(pitch)) * distance).looking_at(aim, Vector3.UP)
