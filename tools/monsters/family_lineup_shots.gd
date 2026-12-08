extends SceneTree
## Side-by-side lineup of the normal monsters of every family (Boss 2026-12-04: the Elder Grove normals must match goblin / mummy /
## orc): per role goblin / mummy / orc / grove next to the player's hero, under the game's own fight camera (the Arena view's pitch
## and fov, desktop 1280x720), real fighter views (ink outline, own materials, own libraries, idle at the same time). The wired types
## come from combat.json (model, model_height, animations, model_tint); the grove types from their sheets (not wired yet).
## Needs a window (run WITHOUT --headless):
##   godot --path . --script res://tools/monsters/family_lineup_shots.gd -- <out_dir> [--size=1280x720]
## Writes <out>/lineup_<melee|knight|archer|mage>.png and lineup_all.png (4 rows: goblin, mummy, orc, grove).

const ROLES := {
	"melee": ["goblin", "mummy", "orc_grunt", "sapling"],
	"knight": ["goblin_knight", "mummy_knight", "", "thorn_guard"],
	"archer": ["goblin_archer", "mummy_archer", "orc_archer", "spore_archer"],
	"mage": ["goblin_mage", "mummy_mage", "orc_mage", "moss_druid"],
}
const ARENA_PITCH := Vector3(0.0, 16.5, 14.0)  ## client/camera_rig.gd ARENA_VIEW offset (direction only)

var _stage: Node
var _camera: Camera3D
var _data


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := "user://family_lineup"
	var size := Vector2i(1280, 720)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			var parts := a.substr(7).split("x")
			size = Vector2i(int(parts[0]), int(parts[1]))
		else:
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	_data = preload("res://logic/combat_data_loader.gd").load_default()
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
			hero = views[id]
		else:
			views[id].visible = false
	var spot: Vector3 = _stage.get("_session")._sim.bodies[1].position  # the hero stays on its own spot (the stage moves it back)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_stage.add_child(_camera)
	_camera.make_current()
	var made := {}
	for role in ROLES:
		for id: String in ROLES[role]:
			if id != "" and not made.has(id):
				made[id] = _view(id)
	var spacing := 1.45
	for role in ROLES:
		for id in made:
			made[id].visible = false
		var ids: Array = ROLES[role]
		for i in ids.size():
			if ids[i] == "":
				continue
			var v: Node3D = made[ids[i]]
			v.visible = true
			v.position = spot + Vector3(spacing * (i + 1), 0, 0)
			_idle(v)
		var centre := spot + Vector3(spacing * 2.5, 0.8, 0)
		_camera.global_position = centre + ARENA_PITCH.normalized() * 11.5
		_camera.look_at(centre)
		await _save(out, "lineup_" + role)
	# overview: four rows (goblin, mummy, orc, grove), columns = roles, the hero at the left of the front row
	for id in made:
		made[id].visible = false
	var roles := ROLES.keys()
	for col in roles.size():
		var ids: Array = ROLES[roles[col]]
		for row in ids.size():
			if ids[row] == "":
				continue
			var v: Node3D = made[ids[row]]
			v.visible = true
			v.position = spot + Vector3(1.8 * (col + 1), 0, -2.2 * (3 - row))
			_idle(v)
	var c2 := spot + Vector3(4.5, 0.5, -3.3)
	_camera.global_position = c2 + ARENA_PITCH.normalized() * 17.0
	_camera.look_at(c2)
	await _save(out, "lineup_all")
	quit()


func _view(id: String) -> Node3D:
	var model := ""
	var height := 1.0
	var library := ""
	var tint := Color.WHITE
	if _data.enemies.has(id):
		var e: Dictionary = _data.enemies[id]
		model = e["model"]
		height = float(e["model_height"])
		library = e["animations"]
		var t: Variant = e.get("model_tint", [1.0, 1.0, 1.0])
		if t is Color:
			tint = t
		elif t is Array and (t as Array).size() >= 3:
			tint = Color(float(t[0]), float(t[1]), float(t[2]))
	else:
		var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/monsters/%s/%s.json" % [id, id]))
		model = sheet["model"]
		height = float(sheet["model_height"])
		library = sheet["animations"]
	var view := Node3D.new()
	view.set_script(load("res://client/fighter_view.gd"))
	view.base_color = Color(0.72, 0.67, 0.54)
	view.monster_clips = {}
	view.monster_tint = tint
	view.ink_outline = true
	view.monster_model_path = model
	view.monster_model_height = height
	view.monster_animations_path = library
	view.monster_nock_mesh = ""
	_stage.add_child(view)
	return view


func _idle(view: Node3D) -> void:
	var anim: RefCounted = view.monster_animation()
	if anim == null or not anim.has_clip("idle"):
		return
	view._anim_clip = "idle"
	view._anim_rate = 0.0
	view._blend = 1.0
	view._anim_time = 0.4
	view._apply_clip()


func _save(dir: String, name: String) -> void:
	await _frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
	print("saved ", name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
