extends CanvasLayer
## Impact frame for boss hits and combos (vfx-artist 2026-11-28, technique 5): when a big boss blow or a combo lands the
## effects hold their pose for 2-3 rendered frames, the screen gets ONE frame of ink flash (a multiply tint: the picture
## goes dark-ink for a single frame, no screen copy) and a short shockwave ripple bends the picture round the blow.
## Visual only: Engine.time_scale and the sim / network clock are never touched (the hold only stops the effect ages in
## client/effects.gd and the bundle players in client/monster_vfx.gd for those frames).
## Reduced motion (client/vfx/violence.gd): no hold, no shockwave, the flash at reduced_flash. Low-end tier (a phone or a
## slow device, Violence.phone()): no shockwave (it reads the screen); the ink flash too when data flash_low_end is false
## (vfx-artist 2026-11-28 phone draw-call trim), the hold stays.
## Tunables: data/combat/vfx.json "impact_frame". Everything is built in prepare() while the stage loads and drawn once
## (warm), so nothing is created during the fight.

const Violence := preload("res://client/vfx/violence.gd")
const DATA_PATH := "res://data/combat/vfx.json"
const FLASH_SHADER := preload("res://client/vfx/impact_flash.gdshader")
const WAVE_SHADER := preload("res://client/vfx/impact_wave.gdshader")

static var _hold_left := 0  ## rendered frames the effects still hold

var cfg: Dictionary = {}  ## "impact_frame" of vfx.json
var triggers: Dictionary = {}  ## trigger key -> profile Dictionary
var fired: Array[String] = []  ## trigger keys that fired (tests); the last 32
var low_end := false  ## no shockwave
var calm := false  ## reduced motion
var _flash: ColorRect
var _wave: ColorRect
var _flash_frames := 0
var _wave_age := -1.0
var _wave_seconds := 0.2
var _gap := 0.0
var _warm_frames := 0
var _paper: ColorRect
var _paper_frames := 0
var _paper_fade := 0.0
var _paper_fade_left := 0.0
var _paper_strength := 0.0
var _paper_fading := false


## True while effects must hold their pose (an impact frame is on).
static func held() -> bool:
	return _hold_left > 0


static func load_cfg() -> Dictionary:
	var root = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH)) if FileAccess.file_exists(DATA_PATH) else null
	return root.get("impact_frame", {}) if root is Dictionary and root.get("impact_frame") is Dictionary else {}


func _init() -> void:
	layer = 6
	cfg = load_cfg()
	triggers.clear()
	for key in cfg.get("triggers", {}):
		if not str(key).begins_with("_"):
			triggers[str(key)] = cfg["triggers"][key]
	low_end = Violence.phone()
	calm = Violence.reduced_motion()
	_hold_left = 0


## Builds the flash and the shockwave and draws both once, invisible, so their shaders compile now (no web cache).
func prepare() -> void:
	if _flash != null:
		return
	_flash = ColorRect.new()
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fm := ShaderMaterial.new()
	fm.shader = FLASH_SHADER
	_flash.material = fm
	add_child(_flash)
	_wave = ColorRect.new()
	_wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wm := ShaderMaterial.new()
	wm.shader = WAVE_SHADER
	_wave.material = wm
	add_child(_wave)
	fm.set_shader_parameter("strength", 0.0)
	wm.set_shader_parameter("strength", 0.0)
	_wave.size = Vector2(8.0, 8.0)
	_warm_frames = 2  # (drawn at zero strength for two frames, then hidden)
	_flash.visible = true
	_wave.visible = not low_end


## Fires the impact frame of `key` (a monster move "monster/<move>" or "combo") at the world point `at`.
## Returns true when it played (unknown key, or within min_gap of the last one: false).
func fire(key: String, at: Vector3) -> bool:
	if not triggers.has(key) or _gap > 0.0:
		return false
	prepare()
	var p: Dictionary = triggers[key]
	_gap = float(cfg.get("min_gap", 0.6))
	if not calm:
		_hold_left = maxi(_hold_left, clampi(int(p.get("hold_frames", cfg.get("hold_frames", 2))), 0, 3))
	var flash: Dictionary = cfg.get("flash", {})
	var strength := float(p.get("flash", flash.get("strength", 0.55))) * (float(flash.get("reduced", 0.33)) if calm else 1.0)
	var fm := _flash.material as ShaderMaterial
	fm.set_shader_parameter("strength", strength)
	fm.set_shader_parameter("ink_color", Color.html(str(flash.get("ink", "#100d16"))))
	fm.set_shader_parameter("paper_color", Color.html(str(flash.get("paper", "#f2e6d0"))))
	_flash_frames = clampi(int(flash.get("frames", 1)), 1, 2)
	_flash.visible = not low_end or bool(cfg.get("flash_low_end", true))  # (phone trim: hold only, no ink flash)
	if not low_end and not calm and bool(p.get("shockwave", true)):
		_start_wave(at, p)
	fired.append(key)
	if fired.size() > 32:
		fired.remove_at(0)
	return true


func _start_wave(at: Vector3, p: Dictionary) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or cam.is_position_behind(at):
		return
	var wave: Dictionary = cfg.get("shockwave", {})
	var screen := get_viewport().get_visible_rect().size
	var radius_px := float(wave.get("radius", 0.22)) * float(p.get("wave_scale", 1.0)) * screen.y
	var center := cam.unproject_position(at)
	_wave.size = Vector2(radius_px, radius_px) * 2.0  # (only the ripple's box is drawn, not the whole screen)
	_wave.position = center - _wave.size * 0.5
	_wave_seconds = maxf(0.05, float(wave.get("seconds", 0.22)))
	_wave_age = 0.0
	var wm := _wave.material as ShaderMaterial
	wm.set_shader_parameter("strength", float(wave.get("strength", 0.018)))
	wm.set_shader_parameter("progress", 0.0)
	_wave.visible = true


## Is the shockwave rippling now (tests).
func wave_active() -> bool:
	return _wave_age >= 0.0


func _process(delta: float) -> void:
	step(delta)


## One rendered frame (tests call it directly).
func step(delta: float) -> void:
	_gap = maxf(0.0, _gap - delta)
	if _hold_left > 0:
		_hold_left -= 1
	if _warm_frames > 0:
		_warm_frames -= 1
		if _warm_frames == 0:
			_flash.visible = false
			_wave.visible = false
		return
	if _flash != null and _flash.visible:
		_flash_frames -= 1
		if _flash_frames <= 0:
			_flash.visible = false
	if _paper != null and _paper.visible:
		if not _paper_fading:
			_paper_frames -= 1
			if _paper_frames <= 0:
				if _paper_fade <= 0.001:
					_paper.visible = false
				else:
					_paper_fading = true
					_paper_fade_left = _paper_fade
		else:
			_paper_fade_left = maxf(0.0, _paper_fade_left - delta)
			var u := 0.0 if _paper_fade <= 0.001 else _paper_fade_left / _paper_fade
			_paper.color.a = _paper_strength * clampf(u, 0.0, 1.0)
			if _paper_fade_left <= 0.0:
				_paper.visible = false
	if _wave_age >= 0.0:
		_wave_age += delta
		var t := _wave_age / _wave_seconds
		if t >= 1.0:
			_wave_age = -1.0
			_wave.visible = false
		else:
			(_wave.material as ShaderMaterial).set_shader_parameter("progress", t)


## Tests: frames still held.
static func hold_left() -> int:
	return _hold_left


static func reset() -> void:
	_hold_left = 0


## Holds effect ages for a few rendered frames. No flash, no ripple, and the sim clock is left alone.
static func pose(frames: int) -> void:
	_hold_left = maxi(_hold_left, clampi(frames, 0, 3))


## Paper-white full-screen flash for the ink pilot. frames and strength are the caller's knobs.
## Phones get it. There is no shockwave. Boss and combo flashes stay on fire().
func paper(frames: int, strength: float, fade_seconds: float, color: Color) -> void:
	if strength <= 0.001:
		return  # (Boss 2026-12-12: no full-screen flash; data/vfx/ink_recipes.json flash_strength 0)
	_ensure_paper()
	_paper_frames = clampi(frames, 1, 8)
	_paper_strength = clampf(strength, 0.0, 1.0)
	_paper_fade = maxf(fade_seconds, 0.0)
	_paper_fading = false
	_paper_fade_left = 0.0
	_paper.color = Color(color.r, color.g, color.b, _paper_strength)
	_paper.visible = true


func _ensure_paper() -> void:
	if _paper != null:
		return
	_paper = ColorRect.new()
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paper.color = Color(0.97, 0.945, 0.89, 0.0)
	_paper.visible = false
	add_child(_paper)
