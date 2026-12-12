extends RefCounted
## Device-local presentation preferences; never affects authoritative combat rules.
##
## Defaults per device class (Boss 2026-11-18, iPhone 27-30 fps in a goblin solo fight): a PHONE starts with the sun
## shadow off, MSAA off and drawn style "lite" (stage ink materials, no screen pass; client/draw_style/draw_style.gd
## also drops the hero ink hulls while that "lite" is the automatic phone default). Desktop and tablets keep
## DESKTOP_DEFAULTS. A value the player picks in the graphics panel is remembered as the player's choice (CHOSEN_KEY)
## and always wins over the device default; a value never picked follows the device class.
## Slow device (draw_style.gd begin_battle, a remembered battle median below SLOW_FPS): shadows and MSAA are off too
## (SLOW_OFF), unless the player chose them.
## Frame cap (Boss 2026-11-19, the iPhone ran 20-30 fps while charging, with stalls that grew as it warmed up): a phone
## renders at most PHONE_DEFAULTS.frame_cap (30) frames a second (Engine.max_fps, applied by client/graphics_runtime.gd). The fight's
## rules do not depend on it: physics and netfox tick at their own fixed 60 Hz and catch up (2 ticks per 30 fps frame).
static var PATH := "user://graphics.cfg"  ## a static var so tests/run_all.gd can point it at user://test_tmp/
const PRESET_VERSION := 5  ## 4: only the player's choices count as fixed (CHOSEN_KEY); 5: drawn_style "on" removed (LEGACY_DRAWN)
const CHOSEN_KEY := "chosen"  ## [graphics] chosen = the option ids the player picked (the rest follow the device)
const SCALES := [0.5, 0.75, 1.0]
const DESKTOP_DEFAULTS := {"combat_vfx": true,
	"outline": true, "metal_glint": true, "shadows": true, "decorative_lights": true, "fog": true, "glow": true,
	"render_scale": 0.5, "antialiasing": 2, "drawn_style": "lite", "frame_cap": 0, "screen_sharpness": "normal"}
const PHONE_DEFAULTS := {"shadows": false, "antialiasing": 0, "drawn_style": "lite", "frame_cap": 30}  ## over DESKTOP_DEFAULTS
const FRAME_CAPS := [30, 0]  ## frames per second; 0 = unlimited (the display's own rate)
const SLOW_OFF := {"shadows": false, "antialiasing": 0}  ## a slow device, for the options the player did not pick
## A phone: a mobile platform whose screen's short side is under this many CSS pixels, or whose screen is at least
## as wide as client/card_tokens.gd PHONE_ASPECT (2.0, a phone in landscape). Tablets keep the desktop defaults.
const PHONE_MAX_SHORT_SIDE := 600.0
const PHONE_ASPECT := 2.0
static var revision := 0
static var _loaded := false
static var _values := DESKTOP_DEFAULTS.duplicate()
static var _chosen: Array = []  ## option ids the player picked (survive a device-default change)
static var _slow := false  ## set by draw_style.gd begin_battle (the slow-device verdict for this battle)
## Automatic step-down (client/auto_quality.gd via graphics_runtime.gd, Boss 2026-12-12): option id -> value that is
## applied on top of the rest while the device is on battery or running slow. Never an ink option, never a chosen one.
static var _auto_cuts: Dictionary = {}
static var device_override := ""  ## "phone" / "desktop" for tests and tools; native `-- --device=phone|desktop`
static var _device := ""
## Drawn (ink-and-wash) battle look, client/draw_style/draw_style.gd: "lite" = stage ink materials + model ink
## outlines (the top look), "off" = the old look. Boss 2026-11-30 removed "on" (the full-screen ink pass flickered):
## a saved "on" (or a prototype id) loads as "lite" (LEGACY_DRAWN), still as the player's choice when it was one.
const DRAWN_STYLES := ["off", "lite"]
const LEGACY_DRAWN := {"on": "lite", "ink_c": "lite", "ink_b": "lite", "ink_a": "lite"}
const OLD_DESKTOP_DRAWN := "on"  ## the desktop default before version 5 (pre-4 files: equal to it = never picked)
## Screen sharpness (Boss 2026-12-12, "lowering the resolution helped; lower it further"): how many canvas pixels the
## web page gives one CSS pixel (window.devicePixelRatio cap, tools/web/play_template.html). The whole frame (3D and
## UI) is drawn at that size, so on a DPR 2 laptop "normal" draws 1/4 of the pixels. Per level [desktop, phone] caps;
## 0 = the screen's own ratio. The template keeps the same table (tests/test_screen_sharpness.gd compares them) and
## reads the level from localStorage[SHARPNESS_STORAGE_KEY] before the engine starts (graphics_runtime.gd writes it).
## Applied live: the page changes the cap at once and Godot resizes the canvas on its next frame.
const SHARPNESS_LEVELS := ["normal", "high", "max"]
const DPR_CAPS := {"normal": [1.0, 1.5], "high": [2.0, 2.0], "max": [0.0, 0.0]}
const SHARPNESS_STORAGE_KEY := "zorxScreenSharpness"

static func enabled(key: String) -> bool:
	return bool(effective(key))

## The value as saved / defaulted (what the graphics panel marks).
static func value(key: String) -> Variant:
	_load_once()
	return _values.get(key)

## The value that is applied: value(), except that a slow device turns off what SLOW_OFF lists unless the player
## picked it.
static func effective(key: String) -> Variant:
	_load_once()
	if key == "render_scale" and scale_penalty():
		return 1.0  # (see scale_penalty: a lower 3D resolution is SLOWER there, so it is drawn at full size)
	if _auto_cuts.has(key) and not _chosen.has(key):
		return _auto_cuts[key]
	return base_effective(key)


## effective() without the automatic step-down: what client/auto_quality.gd steps down from.
static func base_effective(key: String) -> Variant:
	_load_once()
	if key == "render_scale" and scale_penalty():
		return 1.0
	if _slow and SLOW_OFF.has(key) and not _chosen.has(key):
		return SLOW_OFF[key]
	return _values.get(key, true)


## client/graphics_runtime.gd: the automatic step-down's cuts (client/auto_quality.gd cuts()). The ink options are
## refused here as a second guard (Boss: the ink style is never traded for frame rate).
static func set_auto_cuts(cuts: Dictionary) -> void:
	var clean := {}
	for key in cuts:
		if key in ["outline", "drawn_style"] or not DESKTOP_DEFAULTS.has(key): continue
		clean[key] = cuts[key]
	if clean == _auto_cuts: return
	_auto_cuts = clean
	revision += 1


static func auto_cuts() -> Dictionary:
	return _auto_cuts.duplicate()

## Web on Windows (Chrome/Edge draw WebGL through ANGLE on Direct3D 11): a 3D render scale below 1.0 costs ~7 ms a
## frame on its own (tech-artist 2026-11-27, fight_bench --floor in Chrome, RTX 3070 Ti: empty 3D frame 8.7 ms at 0.75,
## 1.6 ms at 1.0; ANGLE on OpenGL: 1.7 ms at both). There the 3D scene is drawn at full size whatever the panel says
## (faster AND sharper). Tests / tools: scale_penalty_override = 1 (yes) / 0 (no) / -1 (detect).
static var scale_penalty_override := -1
static var _scale_penalty := -1

static func scale_penalty() -> bool:
	if scale_penalty_override >= 0: return scale_penalty_override == 1
	if _scale_penalty < 0:
		_scale_penalty = 1 if OS.has_feature("web") and adapter_has_scale_penalty(web_renderer()) else 0
	return _scale_penalty == 1

## The browser's unmasked WebGL renderer (Godot only sees "WebKit WebGL"); "" when the browser hides it.
static func web_renderer() -> String:
	if not OS.has_feature("web"): return RenderingServer.get_video_adapter_name()
	var js := "(function(){try{var g=document.createElement('canvas').getContext('webgl2');var e=g&&g.getExtension('WEBGL_debug_renderer_info');return e?String(g.getParameter(e.UNMASKED_RENDERER_WEBGL)):'';}catch(x){return '';}})()"
	var found = JavaScriptBridge.eval(js, true)
	return str(found) if found != null else ""

## Pure: the canvas pixel-per-CSS-pixel cap for a sharpness level (0.0 = none, the screen's own ratio).
static func dpr_cap(level: String, phone: bool) -> float:
	var row: Array = DPR_CAPS.get(level, DPR_CAPS["normal"])
	return float(row[1 if phone else 0])

## Pure: the ratio the canvas gets on a screen whose own ratio is `real` (a cap never raises it).
static func applied_dpr(level: String, phone: bool, real: float) -> float:
	var cap := dpr_cap(level, phone)
	return minf(real, cap) if cap > 0.0 else real

## Web: what the page applied (real ratio, cap, ratio Godot sees, canvas size, level); {} elsewhere.
static func screen_report() -> Dictionary:
	if not OS.has_feature("web"): return {}
	var js := "(function(){try{var c=document.getElementById('canvas');return JSON.stringify({real_dpr:window.zorxRealDpr||window.devicePixelRatio,dpr_cap:window.zorxDprCap||0,dpr:window.devicePixelRatio,level:window.zorxScreenSharpness||'',canvas:c?c.width+'x'+c.height:'',css:c?c.clientWidth+'x'+c.clientHeight:''});}catch(e){return '{}';}})()"
	var parsed = JSON.parse_string(str(JavaScriptBridge.eval(js, true)))
	return parsed if parsed is Dictionary else {}

## Pure: the WebGL renderer string of ANGLE on Direct3D (e.g. "ANGLE (NVIDIA, ... Direct3D11 vs_5_0 ps_5_0, D3D11)").
static func adapter_has_scale_penalty(adapter: String) -> bool:
	var a := adapter.to_lower()
	return a.contains("direct3d") or a.contains("d3d11")

static func set_enabled(key: String, on: bool) -> void:
	set_value(key, on)

## The player's choice (graphics panel, tools): remembered as chosen, so a device default never replaces it.
static func set_value(key: String, new_value: Variant) -> void:
	_load_once()
	new_value = _migrated(key, new_value)  # (tools still pass --style=on: it means lite)
	if not _valid(key, new_value): return
	_values[key] = new_value
	if not _chosen.has(key): _chosen.append(key)
	revision += 1
	_save()

## True when the player picked this option (it no longer follows the device default).
static func is_chosen(key: String) -> bool:
	_load_once()
	return _chosen.has(key)

## Forgets the player's choice: the option follows the device default again.
static func clear_choice(key: String) -> void:
	_load_once()
	if not _values.has(key): return
	_chosen.erase(key)
	_values[key] = device_defaults()[key]
	revision += 1
	_save()

## The options the graphics panel shows (frame_cap: "Frame rate 30 / 60"; 0 = unlimited, shown as 60).
static func snapshot() -> Dictionary:
	_load_once()
	var shown := _values.duplicate()
	return shown

## Tests / tools: pretend this device class ("phone", "desktop", "" = detect). Reloads the saved file.
static func force_device(device: String) -> void:
	device_override = device
	reload_settings()

## "phone" or "desktop" (desktop also covers tablets and large screens).
static func device_class() -> String:
	if device_override in ["phone", "desktop"]: return device_override
	if _device.is_empty():
		_device = "desktop"
		for arg in OS.get_cmdline_user_args():
			if arg in ["--device=phone", "--device=desktop"]:
				_device = arg.substr(9)
				return _device
		var mobile := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
		if mobile and is_phone_screen(true, _screen_css()):
			_device = "phone"
	return _device

## Pure: a mobile platform with a phone-sized screen (CSS pixels). Tests walk real device sizes through it.
static func is_phone_screen(mobile: bool, css_screen: Vector2) -> bool:
	if not mobile: return false
	var short_side := minf(css_screen.x, css_screen.y)
	var long_side := maxf(css_screen.x, css_screen.y)
	return short_side < PHONE_MAX_SHORT_SIDE or long_side / maxf(short_side, 1.0) >= PHONE_ASPECT

static func _screen_css() -> Vector2:
	if OS.has_feature("web"):
		var text = JavaScriptBridge.eval("screen.width + 'x' + screen.height", true)
		var parts := str(text).split("x")
		if parts.size() == 2 and float(parts[0]) > 0.0: return Vector2(float(parts[0]), float(parts[1]))
	var size := Vector2(DisplayServer.screen_get_size())
	return size / maxf(DisplayServer.screen_get_scale(), 1.0)

static func device_defaults() -> Dictionary:
	var defaults := DESKTOP_DEFAULTS.duplicate()
	if device_class() == "phone": defaults.merge(PHONE_DEFAULTS, true)
	return defaults

## The automatic phone look is on for this option (phone, and the player has not picked it).
static func phone_auto(key: String) -> bool:
	return device_class() == "phone" and not is_chosen(key)

## draw_style.gd begin_battle / forget_slow: the slow-device verdict for this battle.
static func set_slow(slow: bool) -> void:
	if slow == _slow: return
	_slow = slow
	revision += 1

static func is_slow() -> bool:
	return _slow

## "phone", "desktop" or "slow" (the slow device's extra cuts apply), with "+custom" when the player picked anything.
static func preset_name() -> String:
	_load_once()
	return ("slow" if _slow else device_class()) + ("+custom" if not _chosen.is_empty() else "")

## The graphics section of the lag report (runtime/diagnostics/session_probe.gd): the saved values plus which preset
## is active and what is actually applied. Small (a few hundred bytes).
static func report() -> Dictionary:
	_load_once()
	var section := _values.duplicate()
	section["preset"] = preset_name()
	section["device_class"] = device_class()
	section["slow_device"] = _slow
	section["chosen"] = _chosen.duplicate()
	section["auto_cuts"] = _auto_cuts.duplicate()
	section["applied"] = {"render_scale": float(effective("render_scale")), "full_size_web": scale_penalty(), "shadows": enabled("shadows"), "antialiasing": int(effective("antialiasing")), "drawn_style": str(effective("drawn_style")),
		"frame_cap": int(effective("frame_cap")), "max_fps": Engine.max_fps, "decorative_lights": enabled("decorative_lights"),
		"screen_sharpness": str(effective("screen_sharpness")), "dpr_cap": dpr_cap(str(effective("screen_sharpness")), device_class() == "phone")}
	section["screen"] = screen_report()  # web: real DPR, applied DPR, canvas size (the page's numbers)
	section["auto_quality"] = _auto_quality_report()
	return section


## The automatic step-down's state (client/graphics_runtime.gd auto_report: level, reason, change count, relapses,
## browser 30 fps cap); {} when the Graphics autoload is not running (tools, tests).
static func _auto_quality_report() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var runtime: Node = tree.root.get_node_or_null("Graphics") if tree != null else null
	if runtime == null or not runtime.has_method("auto_report"): return {}
	var out: Dictionary = runtime.auto_report()
	out["enabled"] = bool(runtime.get("auto_enabled"))
	return out

static func _valid(key: String, candidate: Variant) -> bool:
	if not _values.has(key): return false
	if key == "render_scale": return candidate is float and candidate in SCALES
	if key == "antialiasing": return candidate is int and candidate in [0, 2, 4]
	if key == "drawn_style": return candidate is String and candidate in DRAWN_STYLES
	if key == "frame_cap": return candidate is int and candidate in FRAME_CAPS
	if key == "screen_sharpness": return candidate is String and candidate in SHARPNESS_LEVELS
	return candidate is bool

static func _save() -> void:
	var config := ConfigFile.new()
	for id in _values: config.set_value("graphics", id, _values[id])
	config.set_value("graphics", CHOSEN_KEY, _chosen.duplicate())
	config.set_value("graphics", "preset_version", PRESET_VERSION)
	config.save(PATH)

## Test hook: forget what was loaded (the next read loads PATH again with the current device class).
static func reload_settings() -> void:
	_loaded = false
	_device = ""
	revision += 1

static func _load_once() -> void:
	if _loaded: return
	_loaded = true
	_values = device_defaults()
	_chosen = []
	var config := ConfigFile.new()
	if config.load(PATH) != OK: return
	var preset_version := int(config.get_value("graphics", "preset_version", 0))
	var saved_scale: Variant = config.get_value("graphics", "render_scale", 0.5)
	if preset_version >= 4:
		var chosen: Variant = config.get_value("graphics", CHOSEN_KEY, [])
		for id in (chosen if chosen is Array else []):
			var saved: Variant = _migrated(str(id), config.get_value("graphics", str(id), null))
			if _valid(str(id), saved):
				_values[str(id)] = saved
				_chosen.append(str(id))
		if preset_version < PRESET_VERSION: _save()  # (rewrite a migrated file once)
		return
	# Before version 4 every value was written whenever any one changed: a value that differs from the old (desktop)
	# default was the player's choice, a value equal to it is treated as never picked (it follows the device).
	for id in _values:
		var raw: Variant = config.get_value("graphics", id, null)
		var saved: Variant = _migrated(id, raw)
		var old_default: Variant = OLD_DESKTOP_DRAWN if id == "drawn_style" else DESKTOP_DEFAULTS[id]
		if _valid(id, saved) and raw != old_default:
			_values[id] = saved
			_chosen.append(id)
	# Preserve the selected tier while migrating its approved resolution percentage.
	if preset_version < 3:
		_chosen.erase("render_scale")
		_values["render_scale"] = 0.5
		if preset_version == 2 and saved_scale is float:
			if is_equal_approx(saved_scale, 0.85): _values["render_scale"] = 0.75
			elif is_equal_approx(saved_scale, 1.0): _values["render_scale"] = 1.0
		if not is_equal_approx(float(_values["render_scale"]), 0.5): _chosen.append("render_scale")
	_save()

## A saved value from an older build: drawn_style "on" (removed 2026-11-30) and the prototype ids load as "lite".
static func _migrated(key: String, saved: Variant) -> Variant:
	if key == "drawn_style" and saved is String and LEGACY_DRAWN.has(saved): return LEGACY_DRAWN[saved]
	return saved
