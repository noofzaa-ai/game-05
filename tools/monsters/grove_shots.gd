extends SceneTree
## Look check of the Elder Grove bosses (2026-12-03): the Grove Warden (boss) and the Bramble Knight (mini-boss) in the real fighter
## view (ink outline, own materials, own clip library) beside the player's hero at game heights. Not wired into combat data yet, so
## the paths and heights come from the monster sheets (art/monsters/<id>/<id>.json). Needs a window (run WITHOUT --headless):
##   godot --path . --script res://tools/monsters/grove_shots.gd -- <out_dir> [--size=844x390] [--strips] [--family]
## Writes <out>/ingame_<pose>_<view>.png and with --strips one strip per clip of each monster.
## --family (2026-12-04): the NORMAL grove types (FAMILY_IDS) in a line with the hero and both bosses for scale:
## <out>/family_<pose>_<view>.png, and with --strips the strips of the normal types only.

const IDS := ["grove_warden", "bramble_knight"]
const POSES := {"idle": ["idle", "idle"], "attack": ["attack_1", "attack_1"], "special": ["stomp", "block"], "sweep": ["sweep", "attack_2"]}
const FAMILY_IDS := ["sapling", "thorn_guard", "spore_archer", "moss_druid"]
const FAMILY_POSES := {"idle": ["idle", "idle", "idle", "idle", "idle", "idle"], "attack": ["attack_1", "attack_1", "attack_1", "attack_1", "shoot", "cast"], "special": ["stomp", "block", "attack_2", "attack_2", "volley", "cast_aoe"]}

var _stage: Node
var _camera: Camera3D
var _out := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := "user://grove_shots"
	var size := Vector2i(1280, 720)
	var strips := false
	var family := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			var parts := a.substr(7).split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
		elif a == "--strips":
			strips = true
		elif a == "--family":
			family = true
		else:
			out = a
	_out = out
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	var game_state = root.get_node("GameState")
	game_state.ensure_profile()
	game_state.start_stage(game_state.Mode.PVE, "practice_field")
	await _frames(10)
	_stage = current_scene
	_stage.set_physics_process(false)
	var views: Dictionary = _stage.get("_views")
	var hero: Node3D = null
	for id in views:
		if hero == null:
			hero = views[id]  # the first view is the player's hero
		else:
			views[id].visible = false
	var spot: Vector3 = _stage.get("_session")._sim.bodies[1].position + Vector3(0, 0.05, -1.0)
	_camera = Camera3D.new()
	_camera.fov = 32.0
	_stage.add_child(_camera)
	_camera.make_current()
	if family:
		await _family(hero, spot, strips)
		quit()
		return
	var monsters := []
	for id in IDS:
		var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/monsters/%s/%s.json" % [id, id]))
		monsters.append(_view(sheet["model"], float(sheet["model_height"]), sheet["animations"]))
	var h := 3.6
	var centre := spot + Vector3(0, h * 0.45, 0)
	for pose in POSES:
		for i in monsters.size():
			_pose(monsters[i], POSES[pose][i])
		for angle in ["front", "top"]:
			monsters[0].position = spot + Vector3(-2.3, 0, 0)
			monsters[1].position = spot + Vector3(1.6, 0, 0)
			hero.position = spot + Vector3(3.6, 0, 0.3)
			hero.rotation = Vector3.ZERO
			var dist := h * 2.6 + 4.0
			match angle:
				"front":
					_camera.global_position = centre + Vector3(0.15, 0.25, 1.0).normalized() * dist
				"top":
					_camera.global_position = centre + Vector3(0.0, 1.0, 0.62).normalized() * dist
			_camera.look_at(centre)
			await _save(out, "ingame_%s_%s" % [pose, angle])
	if strips:
		hero.visible = false
		for i in monsters.size():
			for j in monsters.size():
				monsters[j].visible = i == j
			monsters[i].position = spot
			var anim: RefCounted = monsters[i].monster_animation()
			for clip in anim.clip_names():
				var frames := 6 if anim.is_looping(clip) else 8
				await _strip(monsters[i], anim, clip, frames, spot, Vector3(3.6, 2.0, 7.0), IDS[i] + "_" + clip, 3.6 if i == 0 else 2.0)
			await _strip(monsters[i], anim, "run", 6, spot, Vector3(7.5, 1.2, 0.3), IDS[i] + "_run_side", 3.6 if i == 0 else 2.0)
	quit()


## The normal types beside the hero and the two bosses (Warden, hero, Knight, archer, druid, left to right), front and top, then strips.
func _family(hero: Node3D, spot: Vector3, strips: bool) -> void:
	var ids: Array = IDS + FAMILY_IDS
	var monsters := []
	for id in ids:
		var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/monsters/%s/%s.json" % [id, id]))
		monsters.append(_view(sheet["model"], float(sheet["model_height"]), sheet["animations"]))
	var xs := [-3.3, 1.6, 3.0, 4.3, 5.6, 6.9]  # the hero keeps its own spot (x 0): the stage moves its view back each frame
	for pose in FAMILY_POSES:
		for i in monsters.size():
			_pose(monsters[i], FAMILY_POSES[pose][i])
		for angle in ["front", "top", "close"]:
			for i in monsters.size():
				monsters[i].position = spot + Vector3(xs[i], 0, 0)
			var centre := spot + Vector3(1.8, 1.5, 0)
			var dist := 16.0
			match angle:
				"front":
					_camera.global_position = centre + Vector3(0.1, 0.2, 1.0).normalized() * dist
				"top":
					_camera.global_position = centre + Vector3(0.0, 1.0, 0.62).normalized() * dist
				"close":
					centre = spot + Vector3(4.4, 0.8, 0)
					_camera.global_position = centre + Vector3(0.15, 0.25, 1.0).normalized() * 9.5
			_camera.look_at(centre)
			await _save(_out, "family_%s_%s" % [pose, angle])
	if strips:
		hero.visible = false
		for i in range(2, monsters.size()):
			for j in monsters.size():
				monsters[j].visible = i == j
			monsters[i].position = spot
			var anim: RefCounted = monsters[i].monster_animation()
			for clip in anim.clip_names():
				var frames := 6 if anim.is_looping(clip) else 8
				await _strip(monsters[i], anim, clip, frames, spot, Vector3(3.6, 2.0, 7.0), ids[i] + "_" + clip, 1.8)
			await _strip(monsters[i], anim, "run", 6, spot, Vector3(7.5, 1.2, 0.3), ids[i] + "_run_side", 1.8)


func _view(path: String, height: float, library: String) -> Node3D:
	var view := Node3D.new()
	view.set_script(load("res://client/fighter_view.gd"))
	view.base_color = Color(0.72, 0.67, 0.54)
	view.monster_clips = {}
	view.monster_tint = Color.WHITE
	view.ink_outline = true
	view.monster_model_path = path
	view.monster_model_height = height
	view.monster_animations_path = library
	view.monster_nock_mesh = ""
	_stage.add_child(view)
	return view


func _pose(view: Node3D, clip: String) -> void:
	var anim: RefCounted = view.monster_animation()
	if anim == null:
		return
	var t := 1.2
	if clip != "idle" and anim.has_clip(clip):
		t = float(anim._clips[clip]["meta"].get("strike_end", anim.length(clip) * 0.5))
		if clip == "block":
			t = anim.length(clip) * 0.7  # the held guard
	view._anim_clip = clip if anim.has_clip(clip) else "idle"
	view._anim_rate = 0.0
	view._blend = 1.0
	view._anim_time = t
	view._apply_clip()


func _strip(view: Node3D, anim: RefCounted, clip: String, frames: int, spot: Vector3, offset: Vector3, label: String, height: float) -> void:
	var k := height / 1.8
	_camera.global_position = spot + offset * k * 0.7
	_camera.look_at(spot + Vector3(0, 0.95 * k, 0))
	var length: float = anim.length(clip)
	var crop := Vector2i(root.size.x / 3, root.size.y)
	var images: Array[Image] = []
	for i in frames:
		var t: float = length * float(i) / float(frames) if anim.is_looping(clip) else length * float(i) / float(maxi(1, frames - 1))
		view._anim_clip = clip
		view._anim_rate = 0.0
		view._blend = 1.0
		view._anim_time = t
		view._apply_clip()
		await _frames(3)
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var scale := Vector2(shot.get_size()) / Vector2(root.get_visible_rect().size)
		var c := _camera.unproject_position(spot + Vector3(0, 1.0 * k, 0)) * scale
		crop = Vector2i(shot.get_width() / 3, shot.get_height())
		var box := Rect2i(Vector2i(c) - crop / 2, crop).intersection(Rect2i(Vector2i.ZERO, shot.get_size()))
		images.append(shot.get_region(box))
	var strip := Image.create(crop.x * frames, crop.y, false, images[0].get_format())
	strip.fill(Color(0.05, 0.05, 0.07))
	for i in images.size():
		strip.blit_rect(images[i], Rect2i(Vector2i.ZERO, images[i].get_size()), Vector2i(crop.x * i, 0))
	strip.save_png(_out.path_join("strip_%s.png" % label))
	print("saved strip ", label)


func _save(dir: String, name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
	print("saved ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
