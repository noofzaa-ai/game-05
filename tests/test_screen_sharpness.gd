extends RefCounted
## Screen sharpness (tech-artist, Boss 2026-12-12: "lowering the resolution helped; lower it further"): the web canvas
## pixel-per-CSS-pixel cap. Checks the levels and their caps (normal = 1 desktop / 1.5 phone, high = 2, max = none),
## that a cap never raises a low screen ratio, that an old graphics.cfg without the option loads as "normal" (not a
## player choice), that a bad saved value is ignored, that the panel has the row with Thai + English words, and that
## tools/web/play_template.html keeps the same table, storage key and live setter. The player's file is put back.

const Options := preload("res://client/graphics_options.gd")
const CardTokens := preload("res://client/card_tokens.gd")
const SettingsUi := preload("res://client/graphics_panel.gd")
const TEMPLATE := "res://tools/web/play_template.html"


func run(ctx) -> void:
	var had_config := FileAccess.file_exists(Options.PATH)
	var config_text := FileAccess.get_file_as_string(Options.PATH) if had_config else ""
	var saved_override := Options.device_override

	_caps(ctx)
	_defaults_and_migration(ctx)
	_panel(ctx)
	_template(ctx)

	Options.force_device(saved_override)
	if had_config:
		var file := FileAccess.open(Options.PATH, FileAccess.WRITE)
		file.store_string(config_text)
		file.close()
	elif FileAccess.file_exists(Options.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
	Options.reload_settings()


func _caps(ctx) -> void:
	ctx.check("sharpness levels are normal / high / max", Options.SHARPNESS_LEVELS == ["normal", "high", "max"])
	ctx.check("normal caps a desktop at DPR 1 and a phone at 1.5", Options.dpr_cap("normal", false) == 1.0 and Options.dpr_cap("normal", true) == 1.5)
	ctx.check("high caps at DPR 2 everywhere", Options.dpr_cap("high", false) == 2.0 and Options.dpr_cap("high", true) == 2.0)
	ctx.check("max has no cap", Options.dpr_cap("max", false) == 0.0 and Options.dpr_cap("max", true) == 0.0)
	ctx.check("an unknown level falls back to normal", Options.dpr_cap("ultra", false) == 1.0)
	ctx.check("desktop DPR 2 at normal draws at 1 (1/4 of the pixels)", Options.applied_dpr("normal", false, 2.0) == 1.0)
	ctx.check("phone DPR 3 at normal draws at 1.5", Options.applied_dpr("normal", true, 3.0) == 1.5)
	ctx.check("a cap never raises a DPR 1 screen", Options.applied_dpr("high", false, 1.0) == 1.0 and Options.applied_dpr("normal", true, 1.0) == 1.0)
	ctx.check("max keeps the screen's own ratio", Options.applied_dpr("max", false, 2.5) == 2.5)


func _defaults_and_migration(ctx) -> void:
	for device in ["desktop", "phone"]:
		if FileAccess.file_exists(Options.PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(Options.PATH))
		Options.force_device(device)
		ctx.check("%s default is normal, not a player choice" % device, str(Options.value("screen_sharpness")) == "normal" and not Options.is_chosen("screen_sharpness"))
	# A version-5 file written before the option existed: it loads as normal and other choices stay.
	var config := ConfigFile.new()
	config.set_value("graphics", "fog", false)
	config.set_value("graphics", Options.CHOSEN_KEY, ["fog"])
	config.set_value("graphics", "preset_version", 5)
	config.save(Options.PATH)
	Options.force_device("desktop")
	ctx.check("old file: sharpness loads as normal, the old choice stays", str(Options.effective("screen_sharpness")) == "normal" and not Options.enabled("fog"))
	# A saved bad value is dropped.
	config.set_value("graphics", "screen_sharpness", "ultra")
	config.set_value("graphics", Options.CHOSEN_KEY, ["fog", "screen_sharpness"])
	config.save(Options.PATH)
	Options.reload_settings()
	ctx.check("a bad saved level is ignored", str(Options.value("screen_sharpness")) == "normal" and not Options.is_chosen("screen_sharpness"))
	Options.set_value("screen_sharpness", "ultra")
	ctx.check("set_value refuses an unknown level", str(Options.value("screen_sharpness")) == "normal")
	Options.set_value("screen_sharpness", "high")
	Options.reload_settings()
	ctx.check("a picked level is saved and reloads as the player's choice", str(Options.value("screen_sharpness")) == "high" and Options.is_chosen("screen_sharpness"))
	var applied: Dictionary = Options.report().get("applied", {})
	ctx.check("the lag report names the level and the cap", str(applied.get("screen_sharpness", "")) == "high" and float(applied.get("dpr_cap", -1.0)) == 2.0)
	ctx.check("the lag report has the screen section (page numbers on the web)", Options.report().has("screen"))
	Options.clear_choice("screen_sharpness")
	ctx.check("forgetting the choice goes back to normal", str(Options.value("screen_sharpness")) == "normal")


func _panel(ctx) -> void:
	var row: Array = []
	for r in SettingsUi.QUALITY:
		if r[0] == "screen_sharpness": row = r
	ctx.check("the Quality section has the Screen sharpness row", not row.is_empty() and row[2] == Options.SHARPNESS_LEVELS)
	var missing: Array = []
	for key in ["gfx_sharpness", "gfx_sharp_normal", "gfx_sharp_high", "gfx_sharp_max", "gfx_sharp_hint"]:
		if not CardTokens.STRINGS.has(key) or str(CardTokens.STRINGS[key][0]).is_empty() or str(CardTokens.STRINGS[key][1]).is_empty():
			missing.append(key)
	ctx.check("sharpness words in Thai and English %s" % [missing], missing.is_empty())
	ctx.check("the row is called ความคมชัดหน้าจอ / Screen sharpness", CardTokens.STRINGS.get("gfx_sharpness", []) == ["ความคมชัดหน้าจอ", "Screen sharpness"])


func _template(ctx) -> void:
	var page := FileAccess.get_file_as_string(TEMPLATE)
	ctx.check("the web template exists", not page.is_empty())
	var table := "normal: [%s, %s], high: [%s, %s], max: [%s, %s]" % [_js(Options.DPR_CAPS["normal"][0]), _js(Options.DPR_CAPS["normal"][1]),
		_js(Options.DPR_CAPS["high"][0]), _js(Options.DPR_CAPS["high"][1]), _js(Options.DPR_CAPS["max"][0]), _js(Options.DPR_CAPS["max"][1])]
	ctx.check("the template's DPR table equals graphics_options.gd (%s)" % table, page.contains(table))
	ctx.check("the template reads the same storage key", page.contains("'%s'" % Options.SHARPNESS_STORAGE_KEY))
	ctx.check("the template has the live setter Godot calls", page.contains("window.zorxSetScreenSharpness = function"))
	ctx.check("the template keeps the ?dpr= override", page.contains("get('dpr')"))
	var phone_js := "const phone = mobileUa && (shortSide < %s || longSide / Math.max(shortSide, 1) >= %s);" % [_js(Options.PHONE_MAX_SHORT_SIDE), _js(Options.PHONE_ASPECT)]
	ctx.check("the template's phone test is graphics_options.gd is_phone_screen (%s)" % phone_js, page.contains(phone_js) and page.contains("const mobileUa = /Android|iPhone|iPad|iPod/i.test(ua)"))
	ctx.check("is_phone_screen: phone portrait/landscape yes, iPad and desktop no", Options.is_phone_screen(true, Vector2(390, 844)) and Options.is_phone_screen(true, Vector2(915, 412))
		and not Options.is_phone_screen(true, Vector2(820, 1180)) and not Options.is_phone_screen(false, Vector2(390, 844)))
	ctx.check("the template guards localStorage", page.contains("try { const saved = localStorage.getItem(SHARPNESS_KEY)"))


## A float as the template writes it (1.0 -> "1", 1.5 -> "1.5").
func _js(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else str(v)
