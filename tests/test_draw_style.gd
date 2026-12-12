extends RefCounted
## The drawn (ink-and-wash) battle look, client/draw_style/draw_style.gd (Boss 2026-11-13 picked ink_c as default):
## - the graphics setting `drawn_style` defaults to "lite" and only takes off / lite (Boss 2026-11-30 removed "on",
##   the full-screen ink pass: it flickered); an old "on" / ink_* id means lite, and no screen-pass quad is ever built;
## - a slow device drops the hero ink hulls;
## - the shaders compile in the project renderer.
## The setting is read and restored around each check, so a saved user://graphics.cfg is left as it was.

const Options := preload("res://client/graphics_options.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")


func run(ctx) -> void:
	var saved_style = Options.value("drawn_style")
	var saved_scale = Options.value("render_scale")
	var had_config := FileAccess.file_exists(Options.PATH)
	var config_text := FileAccess.get_file_as_string(Options.PATH) if had_config else ""
	# The remembered slow-device verdict is put back only at the very end: restoring it mid-run made the checks below
	# depend on this machine's own verdict (QA 2026-12-12).
	var had_speed := FileAccess.file_exists(DrawStyle.DEVICE_PATH)
	var speed_text := FileAccess.get_file_as_string(DrawStyle.DEVICE_PATH) if had_speed else ""
	DrawStyle._override = ""  # (ignore any --style= on the test command line)

	ctx.check("drawn_style is a graphics setting: off / lite only (On removed 2026-11-30)", Options.DRAWN_STYLES == ["off", "lite"] and Options._values.has("drawn_style"))
	ctx.check("the desktop default is lite", Options.DESKTOP_DEFAULTS["drawn_style"] == "lite" and Options.PHONE_DEFAULTS["drawn_style"] == "lite")
	ctx.check("drawn_style refuses unknown values", not Options._valid("drawn_style", "ink") and not Options._valid("drawn_style", true) and not Options._valid("drawn_style", "on") and Options._valid("drawn_style", "lite"))
	Options.set_value("drawn_style", "off")
	Options.set_value("drawn_style", "on")
	ctx.check("a tool or old caller setting \"on\" gets lite", str(Options.value("drawn_style")) == "lite")
	for old in ["on", "ink_a", "ink_b", "ink_c"]:
		Options._values["drawn_style"] = old  # (a value from an older build in memory)
		ctx.check("mode() maps an old \"%s\" to lite" % old, DrawStyle.mode() == "lite")
	Options.set_value("drawn_style", "lite")
	var probe = DrawStyle.new()
	ctx.check("the screen pass is gone from the code", not probe.has_method("screen_allowed") and not "_screen" in probe and not ResourceLoader.exists("res://client/draw_style/ink_screen.gdshader"))
	probe.free()
	Options.set_value("render_scale", 0.5)
	DrawStyle._decided = true
	DrawStyle.slow_device = true
	ctx.check("lite, but the device was found slow: heroes drop the ink hulls", not DrawStyle.hero_ink())
	DrawStyle.slow_device = false
	_slow_device_checks(ctx)
	Options.set_value("drawn_style", "lite")
	ctx.check("lite: the drawn look", DrawStyle.mode() == "lite")
	ctx.check("lite: heroes keep the ink look (Boss 2026-11-15)", DrawStyle.hero_ink())
	Options.set_value("drawn_style", "off")
	ctx.check("off: the old look", DrawStyle.mode() == "off")
	ctx.check("off: heroes drop the ink look", not DrawStyle.hero_ink())
	Options.set_value("drawn_style", "lite")
	ctx.check("lite (the default): heroes get the cards' ink look in battle", DrawStyle.hero_ink())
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

	for path in ["res://client/characters/card_ink_hull.gdshader", "res://client/draw_style/ink_world.gdshader", "res://client/draw_style/ink_outline_brush.gdshader"]:
		var shader := load(path) as Shader
		ctx.check("%s loads with its uniforms" % path.get_file(), shader != null and not shader.get_shader_uniform_list().is_empty())
	_soft_ink_checks(ctx)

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
	DrawStyle.forget_slow()
	if had_speed:
		var speed := FileAccess.open(DrawStyle.DEVICE_PATH, FileAccess.WRITE)
		speed.store_string(speed_text)
		speed.close()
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


## Boss 2026-12-09: the fight outlines were "too dark, abnormally black when zooming". Heroes and monsters share one
## soft ink (warm sepia, tinted with the piece's own colour, fading when the camera is far out), on the same hulls.
func _soft_ink_checks(ctx) -> void:
	var ink := DrawStyle.INK_COLOR
	ctx.check("the battle ink is a warm brown, not near-black (luma %.2f)" % ink.get_luminance(), ink.get_luminance() >= 0.12 and ink.get_luminance() <= 0.3 and ink.r > ink.g and ink.g > ink.b)
	ctx.check("the ink takes some of the piece's colour, the line stays darker than it", DrawStyle.INK_TINT > 0.0 and DrawStyle.INK_TINT <= 0.5 and DrawStyle.INK_SHADE < 0.5)
	ctx.check("a far line fades but never vanishes", DrawStyle.INK_FADE_FLOOR > 0.3 and DrawStyle.INK_FADE_FLOOR < 1.0)
	var hero = preload("res://client/characters/studio05_character_model.gd").new()
	DrawStyle.dress_hero(hero)
	ctx.check("a battle hero gets the soft ink (same values as the monsters)", is_equal_approx(hero.ink_tint, DrawStyle.INK_TINT) and is_equal_approx(hero.ink_fade_floor, DrawStyle.INK_FADE_FLOOR) and hero.ink_color == DrawStyle.INK_COLOR and is_equal_approx(hero.ink_shade, DrawStyle.INK_SHADE))
	hero.free()
	var card = preload("res://client/characters/studio05_character_model.gd").new()
	ctx.check("card portraits keep the card ink (no tint, no fade)", card.ink_tint == 0.0 and card.ink_fade_floor == 1.0)
	card.free()
	# The monster brush: one material per surface look, tinted with that look's colour/texture.
	var green := MeshInstance3D.new()
	green.mesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.4, 0.8, 0.3)
	green.mesh.surface_set_material(0, material)
	var brush := DrawStyle.monster_brush(green)
	ctx.check("a monster's brush line is the soft ink with its own colour", brush.shader == DrawStyle.BRUSH_SHADER
		and is_equal_approx(float(brush.get_shader_parameter("ink_tint")), DrawStyle.INK_TINT)
		and is_equal_approx(float(brush.get_shader_parameter("fade_floor")), DrawStyle.INK_FADE_FLOOR)
		and (brush.get_shader_parameter("surface_color") as Color).is_equal_approx(Color(0.4, 0.8, 0.3))
		and is_equal_approx(float(brush.get_shader_parameter("max_pixels")), DrawStyle.MONSTER_INK_MAX_PIXELS))
	var twin := MeshInstance3D.new()
	twin.mesh = green.mesh
	ctx.check("monsters of the same look share one brush material", DrawStyle.monster_brush(twin) == brush)
	ctx.check("a monster without a mesh still gets a brush", DrawStyle.monster_brush(null) is ShaderMaterial)
	green.free()
	twin.free()
	# The card ink shader and the brush both keep the old look when the tint is off (cards, scenery pen).
	for path in ["res://client/characters/card_ink_hull.gdshader", "res://client/draw_style/ink_outline_brush.gdshader"]:
		var names := (load(path) as Shader).get_shader_uniform_list().map(func(u): return str(u["name"]))
		ctx.check("%s has the soft-ink uniforms" % path.get_file(), names.has("ink_tint") and names.has("ink_shade") and names.has("fade_floor"))


## PO 2026-11-15: the slow-device verdict is made once when a battle loads, from a remembered earlier battle (or a
## software renderer), never mid-battle; a battle only records its median for the next one.
## The caller (run) puts the device's own verdict file back at the end; this leaves the device "not slow".
func _slow_device_checks(ctx) -> void:
	DrawStyle.forget_slow()
	DrawStyle.begin_battle()
	ctx.check("a device with no slow battle on record starts a battle with the full look", not DrawStyle.slow_device and DrawStyle.hero_ink())
	ctx.check("a short or fast battle does not mark the device slow", not DrawStyle.record_battle(10.0, 5.0) and not DrawStyle.record_battle(DrawStyle.SLOW_FPS + 5.0, 120.0))
	ctx.check("a slow battle is remembered", DrawStyle.record_battle(DrawStyle.SLOW_FPS - 5.0, 120.0) and FileAccess.file_exists(DrawStyle.DEVICE_PATH))
	ctx.check("... but the battle in progress keeps its look (no mid-battle switch)", not DrawStyle.slow_device and DrawStyle.hero_ink())
	DrawStyle.begin_battle()
	ctx.check("the next battle loads with the light look: no hero ink hulls", DrawStyle.slow_device and not DrawStyle.hero_ink())
	var driver = DrawStyle.new()
	ctx.check("the battle driver has no mid-battle guard any more", not driver.has_method("_slow_windows") and not "_slow_windows" in driver)
	driver.free()
	DrawStyle.forget_slow()
	DrawStyle.begin_battle()
	ctx.check("forgetting the verdict restores the full look", not DrawStyle.slow_device and DrawStyle.hero_ink())
