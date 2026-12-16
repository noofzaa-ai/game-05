extends SceneTree
## Summoner v3 review stills (Boss 2026-12-14: 4 outfits on the existing Studio hairs; the v3 hairs were rejected). The real studio05 model in the card ink (card camera:
## front, 3/4, back) and the battle ink (DrawStyle.dress_hero) at the hub/fight camera position (camera_rig.gd key 8 "High":
## offset (0, 7, 7)), zoomed onto the character. Motion frames sample the class clips (walk, run, cast) to check skinning.
##   godot --path . --position -3000,0 --script res://tools/shots/summoner_v3_shots.gd
## env ZORX_OUTFITS="academy,..."  ZORX_HAIR="e" (Studio letter, default summoner.json default_hair)
##     ZORX_PARTS="outfits,motion,lineup,hairpick"  (hairpick = Studio E vs F at the fight camera, to pick the default)
## Frames land in art_source/summoner/v3/_frames/; tools/shots/summoner_v3_sheet.py builds the sheets.

const Model := preload("res://client/characters/studio05_character_model.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const CharacterLight := preload("res://client/character_light.gd")
const OUT := "res://art_source/summoner/v3/_frames/"
const VIEWS := [["front", 0.0], ["three", 35.0], ["back", 180.0]]
const FIGHT_EYE := Vector3(0.0, 7.0, 7.0)
const FIGHT_FOV := 55.0
const HAIR_COLOR := "#6b4226"
## Clips of the magic class body (data/classes/magic.json): [label, clip, seconds into the clip]
const MOTION := [["walk", "mg_loco_walk_forward", 0.30], ["run", "mg_loco_run_forward", 0.22],
	["cast", "mg_spell_2h_cast_spell_01", 0.55], ["attack", "mg_spell_1h_magic_attack_02", 0.40]]


func _initialize() -> void:
	call_deferred("run")


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _stage(size: Vector2i, fight: bool) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("efe6d6") if not fight else Color("d9cfbb")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = CardTokens.PORTRAIT_AMBIENT
	env.ambient_light_energy = CardTokens.PORTRAIT_AMBIENT_ENERGY
	var world := WorldEnvironment.new()
	world.environment = env
	vp.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = CardTokens.PORTRAIT_LIGHT_ANGLE
	sun.light_color = CardTokens.PORTRAIT_LIGHT
	sun.light_energy = CardTokens.PORTRAIT_LIGHT_ENERGY
	vp.add_child(sun)
	CharacterLight.light_scene(vp, env, CardTokens.PORTRAIT_KEY_ENERGY, CardTokens.PORTRAIT_RIM_ENERGY)
	var cam := Camera3D.new()
	vp.add_child(cam)
	return {"vp": vp, "cam": cam}


func _save(vp: SubViewport, name: String) -> void:
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await _frames(3)
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	var err := image.save_png(ProjectSettings.globalize_path(OUT + name))
	print("shot ", name, " err ", err)


func _pose(model, seconds: float = 0.6) -> void:
	model.set_pose("idle", 0.0, 0.0, true, Vector2(0.0, 1.0), false, "", "", "")
	for _i in int(seconds / 0.05):
		model.apply_pose(0.05)


func _clip(model, clip: String, time: float) -> void:
	model.show_class_skill_frame({"clip": clip, "time": time})
	for _i in 4:
		model.apply_pose(0.02)


func _aim(cam: Camera3D, view_height: float, center_y: float) -> void:
	cam.fov = CardTokens.PORTRAIT_FOV
	var target := Vector3(0.0, center_y, 0.0)
	cam.position = target + Vector3(0.0, 0.0, view_height / (2.0 * tan(deg_to_rad(cam.fov * 0.5))))
	cam.look_at(target)


func _frame_card(model, cam: Camera3D, mode: String) -> void:
	var bounds: AABB = model.preview_bounds()
	var top := bounds.position.y + bounds.size.y
	var height := maxf(bounds.size.y, 0.2)
	var f_top := CardTokens.PORTRAIT_FRAME_TOP
	var f_bottom := CardTokens.PORTRAIT_FRAME_BOTTOM
	if mode == "bust":
		f_top = CardTokens.PORTRAIT_BUST_TOP
		f_bottom = CardTokens.PORTRAIT_BUST_BOTTOM
	var view_height := height / maxf(f_bottom - f_top, 0.1)
	_aim(cam, view_height, top + f_top * view_height - view_height * 0.5)


func _fight(cam: Camera3D, fov: float, look: Vector3) -> void:
	cam.fov = fov
	cam.look_at_from_position(FIGHT_EYE, look)


func _card_model(parent: Node):
	var model = Model.new()
	model.card_ink = true
	model.card_ink_line = CardTokens.PORTRAIT_INK_LINE
	parent.add_child(model)
	return model


func _fight_model(parent: Node):
	var model = Model.new()
	DrawStyle.dress_hero(model)
	parent.add_child(model)
	return model


func _triangles(model, label: String) -> void:
	var total := 0
	var parts := []
	for mesh in model._meshes:
		if is_instance_valid(mesh) and mesh.is_visible_in_tree() and not str(mesh.name).ends_with("_StudioInk"):
			var tris: int = Model._triangles(mesh.mesh)
			total += tris
			parts.append("%s=%d" % [mesh.name, tris])
	print("TRIS ", label, " ", total, "  ", ", ".join(parts))


func _list(env: String, rows: Array) -> Array:
	var wanted := OS.get_environment(env)
	var ids := []
	for row in rows:
		if wanted.is_empty() or str(row["id"]) in wanted.split(","):
			ids.append(str(row["id"]))
	return ids


func run() -> void:
	DisplayServer.window_set_position(Vector2i(-3000, 0))
	DisplayServer.window_set_size(Vector2i(320, 240))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var parts := OS.get_environment("ZORX_PARTS")
	if parts.is_empty():
		parts = "outfits,motion,lineup"
	var data: Dictionary = Model.summoner_data()
	var outfits := _list("ZORX_OUTFITS", data.get("outfits", []))
	var card := _stage(Vector2i(440, 620), false)
	var bust := _stage(Vector2i(440, 520), false)
	var fight := _stage(Vector2i(420, 560), true)
	var line := _stage(Vector2i(1500, 560), true)
	var default_hair := OS.get_environment("ZORX_HAIR") if not OS.get_environment("ZORX_HAIR").is_empty() else str(data.get("default_hair", ""))

	if "outfits" in parts:
		for oid in outfits:
			var m = _card_model(card["vp"])
			if not m.load_summoner(default_hair, -1, HAIR_COLOR, oid):
				print("SUMMONER LOAD FAILED ", oid)
				continue
			_triangles(m, "outfit_" + oid)
			_pose(m)
			for view in VIEWS:
				m.rotation.y = deg_to_rad(view[1])
				_frame_card(m, card["cam"], "card")
				await _save(card["vp"], "%s_card_%s.png" % [oid, view[0]])
			m.queue_free()
			var f = _fight_model(fight["vp"])
			f.load_summoner(default_hair, -1, HAIR_COLOR, oid)
			_pose(f)
			for view in VIEWS:
				f.rotation.y = deg_to_rad(view[1])
				_fight(fight["cam"], 8.0, Vector3(0.0, 0.6, 0.0))
				await _save(fight["vp"], "%s_fight_%s.png" % [oid, view[0]])
			f.queue_free()
			await process_frame

	if "motion" in parts:
		for oid in outfits:
			var mm = _card_model(card["vp"])
			mm.load_summoner(default_hair, -1, HAIR_COLOR, oid)
			_pose(mm)
			for mo in MOTION:
				for view in [["three", 35.0], ["back", 160.0]]:
					mm.rotation.y = deg_to_rad(view[1])
					_clip(mm, mo[1], mo[2])
					_frame_card(mm, card["cam"], "card")
					await _save(card["vp"], "%s_motion_%s_%s.png" % [oid, mo[0], view[0]])
			mm.queue_free()
			await process_frame

	if "hairpick" in parts:  # the Studio hairs E and F on the default outfit at the real fight camera (body cover)
		for letter in ["e", "f"]:
			for view in [["front", 0.0], ["three", 35.0], ["side", 90.0]]:
				var f2 = _fight_model(fight["vp"])
				f2.load_summoner(letter, -1, HAIR_COLOR, str(data.get("default_outfit", "")))
				_pose(f2)
				f2.rotation.y = deg_to_rad(view[1])
				_fight(fight["cam"], 8.0, Vector3(0.0, 0.6, 0.0))
				await _save(fight["vp"], "hairpick_%s_%s.png" % [letter, view[0]])
				f2.queue_free()
				await process_frame

	if "lineup" in parts:
		var all_outfits := _list("", data.get("outfits", []))
		var models := []
		for i in all_outfits.size():
			var c = _card_model(line["vp"])
			c.load_summoner(default_hair, -1, HAIR_COLOR, all_outfits[i])
			c.position = Vector3((i - (all_outfits.size() - 1) * 0.5) * 0.75, 0.0, 0.0)
			_pose(c)
			models.append(c)
		line["cam"].fov = 20.0
		line["cam"].look_at_from_position(Vector3(0.0, 0.75, 4.0), Vector3(0.0, 0.66, 0.0))
		await _save(line["vp"], "lineup_card.png")
		for c in models:
			c.queue_free()
		await process_frame
		models = []
		for i in all_outfits.size():
			var c2 = _fight_model(line["vp"])
			c2.load_summoner(default_hair, -1, HAIR_COLOR, all_outfits[i])
			c2.position = Vector3((i - (all_outfits.size() - 1) * 0.5) * 0.75, 0.0, 0.0)
			_pose(c2)
			models.append(c2)
		_fight(line["cam"], 11.0, Vector3(0.0, 0.55, 0.0))
		await _save(line["vp"], "lineup_fight.png")
		for c2 in models:
			c2.queue_free()
		await process_frame
	print("SUMMONER V3 SHOTS DONE")
	quit()
