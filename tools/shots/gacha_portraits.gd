extends SceneTree
## Card art for Banner Press: the real studio05 summoner, card ink, one bust per outfit.
##   godot --path . --position -3000,0 --script res://tools/shots/gacha_portraits.gd
## Writes res://art/ui/gacha/portrait_<outfit>.png (transparent ground).

const Model := preload("res://client/characters/studio05_character_model.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const CharacterLight := preload("res://client/character_light.gd")
const OUT := "res://art/ui/gacha/"
const SIZE := Vector2i(480, 640)
const KEY := Color(1.0, 0.0, 1.0)


func _initialize() -> void:
	call_deferred("run")


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _stage() -> Dictionary:
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = KEY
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


func _aim(cam: Camera3D, view_height: float, look: Vector3) -> void:
	cam.fov = CardTokens.PORTRAIT_FOV
	cam.position = look + Vector3(0.0, 0.0, view_height / (2.0 * tan(deg_to_rad(cam.fov * 0.5))))
	cam.look_at(look)


func _frame(model, cam: Camera3D) -> void:
	# Whole outfit, including the book beside the body. Bust framing only showed the head.
	var bounds: AABB = model.preview_bounds()
	var aspect := float(SIZE.x) / float(SIZE.y)
	var need_h := maxf(bounds.size.y, 0.2) * 1.18
	var need_w := maxf(bounds.size.x, bounds.size.y * 0.62) * 1.35
	var view_height := maxf(need_h, need_w / aspect)
	var look := bounds.get_center()
	look.z = 0.0
	print("PORTRAIT bounds ", bounds)
	_aim(cam, view_height, look)


func _key(image: Image) -> int:
	image.convert(Image.FORMAT_RGBA8)
	var kept := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			var magenta := c.r > 0.55 and c.b > 0.55 and c.g < 0.42 and absf(c.r - c.b) < 0.35
			if magenta:
				image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			elif c.a > 0.05:
				kept += 1
	return kept


func _pose(model) -> void:
	model.set_pose("idle", 0.0, 0.0, true, Vector2(0.0, 1.0), false, "", "", "")
	for _i in 12:
		model.apply_pose(0.05)


func run() -> void:
	DisplayServer.window_set_position(Vector2i(-3000, 0))
	DisplayServer.window_set_size(Vector2i(480, 320))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var data: Dictionary = Model.summoner_data()
	var stage := _stage()
	var vp: SubViewport = stage["vp"]
	var cam: Camera3D = stage["cam"]
	var hair := str(data.get("default_hair", "e"))
	var tint := str(data.get("default_hair_color", ""))
	var iris := int(data.get("default_iris", 11))
	for outfit in data.get("outfits", []):
		if not outfit is Dictionary:
			continue
		var oid := str(outfit.get("id", ""))
		var model = Model.new()
		model.card_ink = true
		model.card_ink_line = CardTokens.PORTRAIT_INK_LINE
		vp.add_child(model)
		if not model.load_summoner(hair, iris, tint, oid):
			print("PORTRAIT FAIL ", oid)
			model.queue_free()
			continue
		model.rotation.y = 0.0
		_pose(model)
		await _frames(2)
		_frame(model, cam)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await _frames(3)
		await RenderingServer.frame_post_draw
		var image := vp.get_texture().get_image()
		var kept := _key(image)
		var path := ProjectSettings.globalize_path(OUT + "portrait_%s.png" % oid)
		var err := image.save_png(path)
		print("PORTRAIT ", oid, " kept ", kept, " err ", err)
		model.queue_free()
		await process_frame
	print("PORTRAITS DONE")
	quit()
