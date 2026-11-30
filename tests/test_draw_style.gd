extends RefCounted
## The drawn (ink-and-wash) battle look, client/draw_style/draw_style.gd (Boss 2026-11-13 picked ink_c as default):
## - the graphics setting `drawn_style` defaults to "on" and only takes off / lite / on;
## - the full-screen ink pass runs only at render scale 0.5 (web cost, docs/tech/draw_style.md) and not on a device
##   the slow guard has flagged; "lite" and "off" never run it;
## - the panel words exist in Thai and English;
## - an opaque HP bar quad is moved after the screen pass (stays clean), a lit mesh is left alone;
## - the shaders compile in the project renderer.
## The setting is read and restored around each check, so a saved user://graphics.cfg is left as it was.

const Options := preload("res://client/graphics_options.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")


func run(ctx) -> void:
	var saved_style = Options.value("drawn_style")
	var saved_scale = Options.value("render_scale")
	var had_config := FileAccess.file_exists(Options.PATH)
	var config_text := FileAccess.get_file_as_string(Options.PATH) if had_config else ""
	DrawStyle._override = ""  # (ignore any --style= on the test command line)

	ctx.check("drawn_style is a graphics setting, default on", Options.DRAWN_STYLES == ["off", "lite", "on"] and Options._values.has("drawn_style"))
	ctx.check("drawn_style refuses unknown values", not Options._valid("drawn_style", "ink") and not Options._valid("drawn_style", true) and Options._valid("drawn_style", "lite"))

	Options.set_value("drawn_style", "on")
	Options.set_value("render_scale", 0.5)
	DrawStyle.slow_device = false
	ctx.check("on at render scale 0.5: the screen pass runs", DrawStyle.mode() == "on" and DrawStyle.screen_allowed())
	Options.set_value("render_scale", 1.0)
	ctx.check("on at render scale 1.0: the screen pass is off (materials only)", not DrawStyle.screen_allowed())
	Options.set_value("render_scale", 0.75)
	ctx.check("on at render scale 0.75: the screen pass is off", not DrawStyle.screen_allowed())
	Options.set_value("render_scale", 0.5)
	DrawStyle.slow_device = true
	ctx.check("on, but the device was found slow: the screen pass is off", not DrawStyle.screen_allowed())
	ctx.check("on, but the device was found slow: heroes drop the ink hulls", not DrawStyle.hero_ink())
	DrawStyle.slow_device = false
	_slow_device_checks(ctx)
	Options.set_value("drawn_style", "lite")
	ctx.check("lite: materials only, never the screen pass", DrawStyle.mode() == "lite" and not DrawStyle.screen_allowed())
	ctx.check("lite: heroes keep the ink look (Boss 2026-11-15)", DrawStyle.hero_ink())
	Options.set_value("drawn_style", "off")
	ctx.check("off: the old look", DrawStyle.mode() == "off" and not DrawStyle.screen_allowed())
	ctx.check("off: heroes drop the ink look", not DrawStyle.hero_ink())
	Options.set_value("drawn_style", "on")
	ctx.check("on (the default): heroes get the cards' ink look in battle", DrawStyle.hero_ink())
	var hero = preload("res://client/characters/studio05_character_model.gd").new()
	DrawStyle.dress_hero(hero)
	ctx.check("a battle hero gets the ink look with a line in metres at least the monsters' weight",
		hero.card_ink and hero.ink_line_world >= DrawStyle.MONSTER_OUTLINE_WIDTH and hero.ink_min_pixels >= 1.0 and hero.ink_max_pixels > hero.ink_min_pixels)
	hero.free()
	var studio = preload("res://client/characters/studio05_character_model.gd").new()
	ctx.check("a model nobody dresses (Studio screens) keeps the Studio parity look", not studio.card_ink and studio.ink_line_world == 0.0)
	studio.free()

	# Fight ink must stay thin across camera zoom (Boss 2026-11-16: zoomed in, outlines became black blobs).
	# Real camera numbers from camera_rig.gd: ARENA_VIEW fov, closest ARENA_CLOSEST .. overview arm length.
	var CameraRig := preload("res://client/camera_rig.gd")
	var arena_fov: float = CameraRig.ARENA_VIEW["fov"]
	var arena_far: float = (CameraRig.ARENA_VIEW["offset"] - Vector3(0, CameraRig.ARENA_VIEW["look_y"], 0)).length()
	for viewport_h in [390.0, 720.0, 1080.0]:  # phone landscape, laptop, desktop
		var worst := 0.0
		var first := -1.0
		var last := 0.0
		for step in 7:
			var distance := lerpf(CameraRig.ARENA_CLOSEST, arena_far, step / 6.0)
			var ps := DrawStyle.pixel_size(distance, arena_fov, viewport_h)
			var px := DrawStyle.outline_pixels(DrawStyle.MONSTER_OUTLINE_WIDTH, ps, 1.55, DrawStyle.MONSTER_INK_MIN_PIXELS, DrawStyle.MONSTER_INK_MAX_PIXELS)
			if first < 0.0:
				first = px
			last = px
			worst = maxf(worst, px)
		ctx.check("monster ink at h=%d: never over 2.5 px at any zoom (%.2f)" % [viewport_h, worst], worst <= 2.5)
		ctx.check("monster ink at h=%d: closest zoom is at most 2.5x the overview line (%.2f vs %.2f)" % [viewport_h, first, last], first <= last * 2.5 + 0.001)
		var hero_close := DrawStyle.outline_pixels(DrawStyle.HERO_INK_WIDTH, DrawStyle.pixel_size(CameraRig.ARENA_CLOSEST, arena_fov, viewport_h), 1.0, DrawStyle.HERO_INK_MIN_PIXELS, DrawStyle.HERO_INK_MAX_PIXELS)
		ctx.check("hero ink at h=%d: closest zoom at most 2.5 px incl. wobble (%.2f)" % [viewport_h, hero_close], hero_close * 1.22 <= 2.5)

	var words_ok := true
	for key in DrawStyle.DRAWN_KEYS + ["drawn_style", "drawn_hint"]:
		var entry: Array = DrawStyle.STRINGS.get(key, [])
		words_ok = words_ok and entry.size() == 2 and not str(entry[0]).is_empty() and not str(entry[1]).is_empty() and entry[0] != entry[1]
	ctx.check("the panel words exist in Thai and English", words_ok and DrawStyle.DRAWN_KEYS.size() == Options.DRAWN_STYLES.size())

	var bar := MeshInstance3D.new()
	var bar_material := StandardMaterial3D.new()
	bar_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bar_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bar_material.no_depth_test = true
	bar.material_override = bar_material
	DrawStyle._keep_clean(bar)
	ctx.check("an HP bar quad is drawn after the screen pass (alpha blended, same look)", bar_material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and bar_material.albedo_color.a == 1.0)
	var body := MeshInstance3D.new()
	var body_material := StandardMaterial3D.new()
	body.material_override = body_material
	DrawStyle._keep_clean(body)
	ctx.check("a lit mesh stays opaque", body_material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	bar.free()
	body.free()

	for path in ["res://client/characters/card_ink_hull.gdshader", "res://client/draw_style/ink_world.gdshader", "res://client/draw_style/ink_screen.gdshader", "res://client/draw_style/ink_outline_brush.gdshader"]:
		var shader := load(path) as Shader
		ctx.check("%s loads with its uniforms" % path.get_file(), shader != null and not shader.get_shader_uniform_list().is_empty())
	# Flicker fix (tech-artist 2026-11-30, Boss: Drawn style On flickered on every hit): the screen pass picks the value
	# band from a small neighbourhood with a soft step, so a pixel nudged a little between two frames (camera glide,
	# texture shimmer, a fire light) cannot jump a whole band. The defaults must keep it on.
	var screen_shader := load("res://client/draw_style/ink_screen.gdshader") as Shader
	var code := screen_shader.code
	var soft := _uniform_default(code, "band_soft")
	var blur := _uniform_default(code, "band_blur_px")
	ctx.check("ink screen pass: soft band step and neighbourhood band choice are on by default (%.2f, %.1f px)" % [soft, blur], soft >= 0.1 and blur >= 2.0)
	ctx.check("ink screen pass clamps its output (no NaN/inf single-frame pops)", code.contains("colour = clamp(colour") and code.contains("max(-centre_view.z, 0.0)"))
	# The same band math in GDScript: a 0.02 nudge on a band edge moves the soft band far less than a hard step does.
	var hard_jump := absf(_band(0.5 / 3.0 + 0.01, 3.0, 0.0) - _band(0.5 / 3.0 - 0.01, 3.0, 0.0))
	var soft_jump := absf(_band(0.5 / 3.0 + 0.01, 3.0, 0.15) - _band(0.5 / 3.0 - 0.01, 3.0, 0.15))
	ctx.check("a soft band edge moves %.3f for a 0.02 nudge (a hard step jumps %.3f)" % [soft_jump, hard_jump], soft_jump < hard_jump * 0.5)

	# The painted watercolour set (data/ui/draw_style.json): every texture it names exists and is VRAM-compressed
	# (web size), and every mummy map points at its painted floor GLB.
	var paint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DrawStyle.PAINT_DATA))
	var paths: Array = [paint["paper"]["texture"], paint["sky"]]
	for entry in paint["stages"]:
		for key in ["ground_a", "ground_b"]:
			if entry.has(key): paths.append(entry[key])
		for target in entry.get("atlas", {}).values(): paths.append(target)
	# (the mummy floor and sand are baked into the *_painted.glb floors, tools/blender/bake_mummy_floor_tile.py)
	paths.append("res://art/maps/mummy_tomb/painted/floor_tile.png")
	paths.append("res://art/maps/mummy_tomb/painted/sand.png")
	var textures_ok := true
	for path in paths:
		var import_text := FileAccess.get_file_as_string(str(path) + ".import")
		textures_ok = textures_ok and ResourceLoader.exists(str(path)) and import_text.contains("\"vram_texture\": true")
	ctx.check("the painted textures exist and are VRAM-compressed (%d)" % paths.size(), textures_ok and paths.size() >= 7)
	var maps_ok := true
	for id in ["mummy_arena_a", "mummy_arena_b", "mummy_arena_c"]:
		var map_text := FileAccess.get_file_as_string("res://data/maps/%s.json" % id)
		maps_ok = maps_ok and map_text.contains("%s_painted.glb" % id) and ResourceLoader.exists("res://art/maps/mummy_tomb/%s_painted.glb" % id)
	ctx.check("the mummy maps use their painted floor GLBs", maps_ok)

	DrawStyle._override = "?"
	# Restore the in-memory values, then the file exactly as it was (set_value saves the file each time).
	Options._values["drawn_style"] = saved_style
	Options._values["render_scale"] = saved_scale
	Options.revision += 1
	if had_config:
		var file := FileAccess.open(Options.PATH, FileAccess.WRITE)
		file.store_string(config_text)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	Options.reload_settings()  # (forget the choices set_value marked during the checks)


## PO 2026-11-15: the slow-device verdict is made once when a battle loads, from a remembered earlier battle (or a
## software renderer), never mid-battle; a battle only records its median for the next one.
func _slow_device_checks(ctx) -> void:
	var had := FileAccess.file_exists(DrawStyle.DEVICE_PATH)
	var saved := FileAccess.get_file_as_string(DrawStyle.DEVICE_PATH) if had else ""
	DrawStyle.forget_slow()
	DrawStyle.begin_battle()
	ctx.check("a device with no slow battle on record starts a battle with the full look", not DrawStyle.slow_device and DrawStyle.screen_allowed() and DrawStyle.hero_ink())
	ctx.check("a short or fast battle does not mark the device slow", not DrawStyle.record_battle(10.0, 5.0) and not DrawStyle.record_battle(DrawStyle.SLOW_FPS + 5.0, 120.0))
	ctx.check("a slow battle is remembered", DrawStyle.record_battle(DrawStyle.SLOW_FPS - 5.0, 120.0) and FileAccess.file_exists(DrawStyle.DEVICE_PATH))
	ctx.check("... but the battle in progress keeps its look (no mid-battle switch)", not DrawStyle.slow_device and DrawStyle.screen_allowed() and DrawStyle.hero_ink())
	DrawStyle.begin_battle()
	ctx.check("the next battle loads with the light look: no screen pass, no hero ink hulls", DrawStyle.slow_device and not DrawStyle.screen_allowed() and not DrawStyle.hero_ink())
	var driver = DrawStyle.new()
	ctx.check("the battle driver has no mid-battle guard any more", not driver.has_method("_slow_windows") and not "_slow_windows" in driver)
	driver.free()
	DrawStyle.forget_slow()
	DrawStyle.begin_battle()
	ctx.check("picking On again forgets the verdict", not DrawStyle.slow_device and DrawStyle.hero_ink())
	if had:
		var file := FileAccess.open(DrawStyle.DEVICE_PATH, FileAccess.WRITE)
		file.store_string(saved)
		file.close()
	DrawStyle._decided = false
	DrawStyle.slow_device = false


## ink_screen.gdshader's band step (k + smoothstep(0.5 - soft, 0.5 + soft, x - k)) / bands, for the checks above.
static func _band(value: float, bands: float, soft: float) -> float:
	var x := value * bands
	var k := floorf(x)
	return (k + smoothstep(0.5 - soft, 0.5 + soft + 0.0001, x - k)) / bands


## The default of `uniform float <name> = <value>;` in shader code (-1 when absent; the headless renderer has no defaults).
static func _uniform_default(code: String, name: String) -> float:
	var regex := RegEx.create_from_string("uniform[ ]+float[ ]+" + name + "[ ]*=[ ]*([0-9.]+)")
	var found := regex.search(code)
	return float(found.get_string(1)) if found != null else -1.0
