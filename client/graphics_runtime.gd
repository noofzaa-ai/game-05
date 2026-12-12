extends Node
## Applies once when settings change / scene nodes arrive; no scene scan per frame.
## Reads the APPLIED values (graphics_options.gd effective/enabled): phone defaults, the player's choices and the
## slow-device cuts (shadows, MSAA) all arrive through Options.revision.
const Options := preload("res://client/graphics_options.gd")
const AutoQuality := preload("res://client/auto_quality.gd")
const InkUi := preload("res://client/ink_ui.gd")
const CardTokens := preload("res://client/card_tokens.gd")
## Automatic step-down (client/auto_quality.gd, Boss 2026-12-12): off for tools and tests (`-- --no-auto-quality`,
## or set auto_enabled = false), headless runs and the perf benches; the ink look is never part of it.
static var auto_enabled := true
static var battery_override := -1  ## tools/tests: 1 = on battery, 0 = plugged in, -1 = ask the browser (web only)
const BATTERY_JS := "(function(){var b=window.zorxBattery;return b?(b.charging?'ac':'battery'):'';})()"
const TOAST_SECONDS := 3.0
var _auto := AutoQuality.new()
var _battery := false
var _battery_clock := 0.0
var _toast: Label
var _toast_left := 0.0
var _revision := -1
var _lights: Array[WeakRef] = []
var _environments: Array[WeakRef] = []
var _applied_cap := -1  ## the Engine.max_fps this node last set (-1: none yet)
var _applied_sharpness := ""  ## the screen_sharpness level last handed to the web page

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--no-auto-quality") or DisplayServer.get_name() == "headless":
		auto_enabled = false
	if OS.has_feature("web"):
		JavaScriptBridge.eval(preload("res://client/lag_cost.gd").DEVICE_HOOK_JS, true)  # (navigator.getBattery -> window.zorxBattery)
	Options.snapshot()
	get_tree().node_added.connect(_added)
	_scan(get_tree().root)
	_apply_all()

func _added(node: Node) -> void:
	if node is Light3D or node is WorldEnvironment:
		_register.call_deferred(weakref(node))

func _scan(node: Node) -> void:
	if node is Light3D or node is WorldEnvironment: _register(weakref(node))
	for child in node.get_children(): _scan(child)

func _register(reference: WeakRef) -> void:
	var node = reference.get_ref()
	if not is_instance_valid(node): return
	if node is Light3D and not node.has_meta("graphics_base_shadow"):
		node.set_meta("graphics_base_shadow", node.shadow_enabled)
		node.set_meta("graphics_base_cull", node.light_cull_mask)
		_lights.append(reference)
		_apply_light(node)
	elif node is WorldEnvironment and node.environment != null:
		var env: Environment = node.environment
		if not env.has_meta("graphics_base_fog"):
			env.set_meta("graphics_base_fog", env.fog_enabled)
			env.set_meta("graphics_base_glow", env.glow_enabled)
			_environments.append(weakref(env))
		_apply_environment(env)

func _process(delta: float) -> void:
	_watch_quality(delta)
	if _revision != Options.revision: _apply_all()
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left / 0.5, 0.0, 1.0)
		if _toast_left <= 0.0: _toast.get_parent().visible = false


## Feeds client/auto_quality.gd one frame and puts its cuts on graphics_options.gd (applied by _apply_all next).
func _watch_quality(delta: float) -> void:
	if not auto_enabled:
		if not Options.auto_cuts().is_empty(): Options.set_auto_cuts({})
		return
	_battery_clock -= delta
	if battery_override >= 0:
		_battery = battery_override == 1
	elif _battery_clock <= 0.0 and OS.has_feature("web"):
		_battery_clock = 2.0
		_battery = str(JavaScriptBridge.eval(BATTERY_JS, true)) == "battery"
	var base := {}
	for key in AutoQuality.STEPS: base[key] = Options.base_effective(key)
	if Options.scale_penalty(): base["render_scale"] = AutoQuality.SCALES[0]  # (ANGLE/D3D: a lower scale is slower there, never step it)
	var chosen: Array = []
	for key in AutoQuality.STEPS:
		if Options.is_chosen(key): chosen.append(key)
	var was_lowered := _auto.lowered_once
	if _auto.frame(delta, _battery, base, chosen, int(Options.effective("frame_cap"))):
		Options.set_auto_cuts(_auto.cuts(base, chosen))
		print("graphics: auto quality level %d (%s) cuts=%s" % [_auto.level, _auto.reason, Options.auto_cuts()])
		if _auto.lowered_once and not was_lowered: _show_toast()


## The once-per-session notice that the graphics went down by themselves (data: CardTokens "gfx_auto_lowered").
func _show_toast() -> void:
	if _toast == null:
		var layer := CanvasLayer.new()
		layer.layer = 90
		add_child(layer)
		_toast = InkUi.hud_text("prompt", InkUi.HUD_TEXT, 4)
		_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH  # (a longer text widens both ways: stays centred)
		_toast.offset_top = 64.0
		layer.add_child(_toast)
	_toast.text = CardTokens.dt("gfx_auto_lowered")
	_toast.get_parent().visible = true
	_toast.modulate.a = 1.0
	_toast_left = TOAST_SECONDS


## The automatic step-down's state for the lag report (graphics_options.gd report() "auto_quality").
func auto_report() -> Dictionary:
	return _auto.report()

func _apply_all() -> void:
	_revision = Options.revision
	get_viewport().scaling_3d_scale = float(Options.effective("render_scale"))  # (full size where a lower scale is slower: Options.scale_penalty)
	var aa := int(Options.effective("antialiasing"))  # (a slow device drops it unless the player picked it)
	if Options.scale_penalty():
		# ANGLE/D3D11 at full size: MSAA makes the ink screen pass resolve the multisampled colour+depth every frame
		# (+6 ms in Chrome, fight_bench --matrix); FXAA gives the edges for ~0.3 ms (tech-artist 2026-11-27).
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if aa == 0 else Viewport.SCREEN_SPACE_AA_FXAA
	else:
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if aa == 0 else (Viewport.MSAA_2X if aa == 2 else Viewport.MSAA_4X)
	_apply_frame_cap(int(Options.effective("frame_cap")))
	_apply_sharpness(str(Options.effective("screen_sharpness")))
	_lights = _lights.filter(func(ref: WeakRef): return is_instance_valid(ref.get_ref()))
	_environments = _environments.filter(func(ref: WeakRef): return is_instance_valid(ref.get_ref()))
	for ref in _lights: _apply_light(ref.get_ref())
	for ref in _environments: _apply_environment(ref.get_ref())

## Screen sharpness (graphics_options.gd DPR_CAPS): the web page caps window.devicePixelRatio and Godot resizes the
## canvas on its next frame (live). The level is also stored in localStorage so the page applies it before the
## engine starts on the next load. Native builds: nothing to do (the window is drawn at its own size).
func _apply_sharpness(level: String) -> void:
	if level == _applied_sharpness or not OS.has_feature("web"): return
	_applied_sharpness = level
	JavaScriptBridge.eval("window.zorxSetScreenSharpness && window.zorxSetScreenSharpness(%s)" % JSON.stringify(level), true)

## The render frame cap (graphics_options.gd frame_cap: 30 on a phone, 0 = unlimited). Only the drawing slows down:
## physics (60 Hz, up to 8 steps a frame) and netfox (its own 60 Hz clock, up to 8 ticks a frame) catch up, so the
## fight's rules, the input ticks and the network rate are the same at any cap. A cap set by someone else (a perf tool
## or walk.gd --fps) is left alone.
func _apply_frame_cap(cap: int) -> void:
	if _applied_cap >= 0 and Engine.max_fps != _applied_cap:
		return  # someone else set Engine.max_fps after us: theirs wins
	if _applied_cap < 0 and Engine.max_fps != 0:
		return  # already set before this node started (command line / tool)
	Engine.max_fps = maxi(0, cap)
	_applied_cap = Engine.max_fps

func _apply_light(light: Light3D) -> void:
	light.shadow_enabled = bool(light.get_meta("graphics_base_shadow")) and Options.enabled("shadows")
	# Keep sun/character key lights so low settings remain readable.
	if light is OmniLight3D or light is SpotLight3D:
		light.light_cull_mask = int(light.get_meta("graphics_base_cull")) if Options.enabled("decorative_lights") else 0

func _apply_environment(env: Environment) -> void:
	env.fog_enabled = bool(env.get_meta("graphics_base_fog")) and Options.enabled("fog")
	env.glow_enabled = bool(env.get_meta("graphics_base_glow")) and Options.enabled("glow")
