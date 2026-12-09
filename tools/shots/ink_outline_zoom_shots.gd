extends SceneTree
## Ink outline A/B at three camera zooms in a REAL build fight (tech-artist 2026-12-09, Boss: outlines too dark,
## "abnormally black" when zooming). Run windowed (not headless):
##   godot --path . --script res://tools/shots/ink_outline_zoom_shots.gd -- <out_dir> <W>x<H> <tag> [wait_frames]
## Pauses the fight a few seconds after the first build cast, then shoots the farthest (board overview), default
## (the auto framing at that moment) and closest (ARENA_CLOSEST on the first hero) views, plus a crop of each.
## If ZORX_INK_AB=1 it also shoots every view with the ink set back to the old (pre 2026-12-09) values, tagged
## "<tag>_old", so before/after are the same frozen frame. ZORX_INK_CALM=1: shoot <wait_frames> after the stage opens
## instead (before the skill effects cover the fighters). In-memory profile only (never saved).
const CameraRig := preload("res://client/camera_rig.gd")
const SQUAD := {
	"greatsword": {"nodes": [], "skills": [{"id": "wide_reap", "runes": []}, {"id": "clean_stroke", "runes": []}]},
	"magic": {"nodes": [], "skills": [{"id": "ember_bolt", "runes": []}, {"id": "frost_lance", "runes": []}]},
}
## The ink values before 2026-12-09 (shader defaults then): applied at runtime for the in-run A/B.
const OLD_HERO := {"ink_linear": Vector3(0.010, 0.0045, 0.0025), "ink_tint": 0.0, "max_pixels": 1.8}
const OLD_MONSTER := {"ink_color": Color(0.10, 0.08, 0.07, 1.0), "ink_tint": 0.0, "min_pixels": 1.0, "max_pixels": 2.0}


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := str(args[0]) if args.size() > 0 else "res://build/ink_outline"
	var dims := (str(args[1]) if args.size() > 1 else "1280x720").split("x")
	var tag := str(args[2]) if args.size() > 2 else "after"
	var wait := int(args[3]) if args.size() > 3 else 240
	var size := Vector2i(int(dims[0]), int(dims[1]))
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var gs = root.get_node("GameState")
	gs.ensure_profile()
	var Deck := preload("res://logic/card_deck.gd")
	var Profile := preload("res://logic/profile.gd")
	gs.profile.tutorial = Profile.done_tutorial()
	Deck.set_squad(gs.profile.card_deck, SQUAD.keys())
	for card in SQUAD:
		gs.profile.card_deck["cards"][card]["progress"] = {"level": 30, "xp": 0}
		Deck.set_build(gs.profile.card_deck, card, SQUAD[card])
	gs.squad_size = SQUAD.size()
	if not gs.start_journey("goblin_waves", 4242):
		print("START FAILED")
		quit(1)
		return
	var waited := 0
	var calm := OS.get_environment("ZORX_INK_CALM") == "1"
	var first := -1
	while waited < 60 * 120:
		await process_frame
		waited += 1
		var session = gs.get_session()
		if session != null and first < 0:
			for e in session.events:
				if str(e.get("type", "")) == "build_cast":
					first = waited
		if first >= 0 and waited >= first + wait:
			break
		if calm and session != null and waited >= wait:
			break  # ZORX_INK_CALM=1: a calm frame before the skills (no effects over the fighters)
	var stage := current_scene
	var rig = stage.get("_rig")
	var camera: Camera3D = rig.get("_camera")
	paused = true
	await process_frame
	var hero: Node3D = stage.get("_views")[stage.get("_local_player_id")]
	var views := {}
	views["default"] = camera.global_transform
	var arm: Vector3 = CameraRig.ARENA_VIEW["offset"] - Vector3(0, CameraRig.ARENA_VIEW["look_y"], 0)
	var over_look := Vector3(0, CameraRig.ARENA_VIEW["look_y"], 0)
	views["farthest"] = Transform3D(Basis(), over_look + arm).looking_at(over_look, Vector3.UP)
	var flat := Vector3(arm.x, 0, arm.z).normalized()
	var pitch := deg_to_rad(24.0)
	var face := hero.global_position + Vector3(0, CameraRig.ARENA_FACE_Y, 0)
	var close_pos := face + (flat * cos(pitch) + Vector3.UP * sin(pitch)) * CameraRig.ARENA_CLOSEST
	views["closest"] = Transform3D(Basis(), close_pos).looking_at(face, Vector3.UP)
	camera.fov = CameraRig.ARENA_VIEW["fov"]
	var passes := [tag]
	if OS.get_environment("ZORX_INK_AB") == "1":
		passes = [tag + "_old", tag]
	var now := _snapshot(stage)
	for p in passes:
		if str(p).ends_with("_old"):
			_set_old(stage)
		else:
			_restore(now)
		for name in ["farthest", "default", "closest"]:
			camera.global_transform = views[name]
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := "%s/%s_%dx%d_%s.png" % [out, p, size.x, size.y, name]
			image.save_png(path)
			# crop: 2x zoom of the hero's neighbourhood
			var at := _crop_centre(stage, camera, hero, size)
			var crop_size := Vector2i(size.x / 4, size.y / 4)
			var r := Rect2i(Vector2i(at) - crop_size / 2, crop_size).intersection(Rect2i(Vector2i.ZERO, size))
			if r.size.x > 8 and r.size.y > 8:
				var crop := image.get_region(r)
				crop.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
				crop.save_png(path.trim_suffix(".png") + "_crop.png")
			print("SHOT ", path, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	paused = false
	quit()


## The crop centre: the first hero if it is on screen and not under the HUD, else the middle of the fighters on screen.
static func _crop_centre(stage: Node, camera: Camera3D, hero: Node3D, size: Vector2i) -> Vector2:
	var safe := Rect2(Vector2(0, 0), Vector2(size.x, size.y * 0.78))
	var at := camera.unproject_position(hero.global_position + Vector3(0, 0.6, 0))
	if safe.has_point(at) and not camera.is_position_behind(hero.global_position):
		return at
	var sum := Vector2.ZERO
	var n := 0
	for view in stage.get("_views").values():
		var p := camera.unproject_position(view.global_position + Vector3(0, 0.6, 0))
		if safe.has_point(p) and not camera.is_position_behind(view.global_position):
			sum += p
			n += 1
	return sum / n if n > 0 else Vector2(size) * 0.4


static func _inks(stage: Node) -> Array:
	var found: Array = []
	for node in stage.find_children("*", "MeshInstance3D", true, false):
		var m := (node as MeshInstance3D).material_override as ShaderMaterial
		if m == null:
			continue
		if node.has_meta("studio05_ink") or str(node.name) == "InkOutline":
			if not found.has(m):
				found.append(m)
	return found


static func _snapshot(stage: Node) -> Dictionary:
	var keep := {}
	for m in _inks(stage):
		var values := {}
		for key in ["ink_linear", "ink_color", "ink_tint", "min_pixels", "max_pixels"]:
			values[key] = m.get_shader_parameter(key)
		keep[m] = values
	return keep


static func _restore(keep: Dictionary) -> void:
	for m in keep:
		for key in keep[m]:
			m.set_shader_parameter(key, keep[m][key])


static func _set_old(stage: Node) -> void:
	for m in _inks(stage):
		var old: Dictionary = OLD_HERO if str(m.shader.resource_path).contains("card_ink_hull") else OLD_MONSTER
		for key in old:
			m.set_shader_parameter(key, old[key])
