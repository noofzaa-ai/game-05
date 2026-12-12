extends RefCounted
## Automatic graphics step-down (Boss 2026-12-12, Lag Reports 2026-12-09..11: a desktop on battery ran the goblin
## quarry at ~20 fps with the sun shadow and MSAA still on). Pure decision logic: fed one frame time and the battery
## state at a time (client/graphics_runtime.gd on a device, fake values in tests/test_auto_quality.gd), it answers
## which options to cut. It never touches the ink look (outline, drawn_style, hero hulls): only STEPS below.
##
## Levels (each one adds a cut; a step whose option is already off or that the player picked is skipped, so every
## level that exists changes something):
##   0 full -> 1 no sun shadow -> 2 no MSAA -> 3 no decorative lights -> 4 render scale one step lower.
## On battery (web navigator.getBattery, discharging) the level is at least BATTERY_LEVEL (shadow + MSAA, like the
## slow-device cuts in graphics_options.gd SLOW_OFF). Sustained low frame rate (LOW_SECONDS of one-second windows
## below the low bar) steps down one level, then waits SETTLE_SECONDS before judging again. Recovery (hysteresis):
## RECOVER_SECONDS in a row at or above the recover bar steps up one level; a recovery that is undone within
## RELAPSE_SECONDS doubles the next recovery wait (no flip-flop on a device sitting at the edge).
## A frame cap (phone 30 fps, graphics_options.gd frame_cap) scales the bars: a capped device is "low" only below
## CAP_LOW_SHARE of the cap and recovers at CAP_RECOVER_SHARE of it.
## Frames longer than HITCH_IGNORE_S (scene loads, a tab switch) end the current window without counting it.

const STEPS: Array[String] = ["shadows", "antialiasing", "decorative_lights", "render_scale"]
const INK_KEYS: Array[String] = ["outline", "drawn_style"]  ## never cut (Boss: the ink style stays on)
const LOW_FPS := 40.0
const RECOVER_FPS := 55.0
const CAP_LOW_SHARE := 0.85
const CAP_RECOVER_SHARE := 0.97
const LOW_SECONDS := 4  ## one-second windows in a row below the low bar before a step down
const SETTLE_SECONDS := 4  ## windows ignored after any level change (the new level's own frame rate)
const RECOVER_SECONDS := 20  ## windows in a row at or above the recover bar before a step up
const RELAPSE_SECONDS := 15.0  ## a step down this soon after a step up doubles the next recovery wait
const MAX_RECOVER_SECONDS := 160
const BATTERY_LEVEL := 2
const HITCH_IGNORE_S := 1.0
const SCALES: Array[float] = [0.5, 0.75, 1.0]  ## graphics_options.gd SCALES (render scale never goes below 0.5)

var level := 0
var on_battery := false
var reason := ""  ## why the level last went down: "battery" / "low_fps" ("" at 0)
var lowered_once := false  ## a step down happened this session (the one-time toast)
var changes := 0  ## level changes so far (tests, report)

var _window_time := 0.0
var _window_frames := 0
var _low_run := 0
var _high_run := 0
var _settle := 0
var _recover_need := RECOVER_SECONDS
var _clock := 0.0
var _last_up_at := -1000.0


## One rendered frame. `base` = the option values before any automatic cut (graphics_options.gd, including the
## player's choices and the slow / phone defaults), `chosen` = the option ids the player picked, `cap` = the frame
## cap in fps (0 = none). Returns true when the level changed.
func frame(delta: float, battery: bool, base: Dictionary, chosen: Array, cap: int = 0) -> bool:
	var changed := false
	if battery != on_battery:
		on_battery = battery
		_low_run = 0
		_high_run = 0  # (fast windows on battery do not count towards the recovery after plugging in)
		if on_battery and level < _battery_floor(base, chosen):
			changed = _set_level(_battery_floor(base, chosen), base, chosen, "battery")
	if delta > HITCH_IGNORE_S:
		_window_time = 0.0
		_window_frames = 0
		return changed
	_clock += delta
	_window_time += delta
	_window_frames += 1
	if _window_time < 1.0:
		return changed
	var fps := float(_window_frames) / _window_time
	_window_time = 0.0
	_window_frames = 0
	return _judge(fps, base, chosen, cap) or changed


## One finished one-second window at `fps`.
func _judge(fps: float, base: Dictionary, chosen: Array, cap: int) -> bool:
	if _settle > 0:
		_settle -= 1
		return false
	var low_bar := LOW_FPS
	var high_bar := RECOVER_FPS
	if cap > 0:
		low_bar = minf(LOW_FPS, cap * CAP_LOW_SHARE)
		high_bar = minf(RECOVER_FPS, cap * CAP_RECOVER_SHARE)
	_low_run = _low_run + 1 if fps < low_bar else 0
	_high_run = _high_run + 1 if fps >= high_bar else 0
	if _low_run >= LOW_SECONDS:
		_low_run = 0
		var next := _next_level(level, base, chosen, 1)
		if next != level:
			if _clock - _last_up_at < RELAPSE_SECONDS:
				_recover_need = mini(_recover_need * 2, MAX_RECOVER_SECONDS)
			return _set_level(next, base, chosen, "low_fps")
	if _high_run >= _recover_need:
		_high_run = 0
		var floor_level := _battery_floor(base, chosen) if on_battery else 0
		var up := _next_level(level, base, chosen, -1)
		if level > 0 and up >= floor_level:
			_last_up_at = _clock
			return _set_level(up, base, chosen, reason if up > 0 else "")
	return false


func _set_level(new_level: int, base: Dictionary, chosen: Array, why: String) -> bool:
	if new_level == level:
		return false
	if new_level > level:
		lowered_once = true
		reason = why
	elif new_level == 0:
		reason = ""
	level = new_level
	changes += 1
	_settle = SETTLE_SECONDS
	_low_run = 0
	_high_run = 0
	return true


## The battery floor: BATTERY_LEVEL, or lower when the steps up to it do nothing here (already off / chosen).
func _battery_floor(base: Dictionary, chosen: Array) -> int:
	var top := 0
	for i in range(1, BATTERY_LEVEL + 1):
		if _step_does_something(i, base, chosen): top = i
	return top


## The nearest level from `from` in direction `dir` (+1 down in quality, -1 up) whose step changes something;
## `from` itself when there is none that way (0 is always reachable going up).
func _next_level(from: int, base: Dictionary, chosen: Array, dir: int) -> int:
	var i := from + dir
	while i >= 1 and i <= STEPS.size():
		if _step_does_something(i, base, chosen):
			return i
		i += dir
	return 0 if dir < 0 else from


func _step_does_something(step_level: int, base: Dictionary, chosen: Array) -> bool:
	if step_level < 1 or step_level > STEPS.size(): return false
	var key: String = STEPS[step_level - 1]
	if chosen.has(key): return false
	match key:
		"shadows", "decorative_lights": return bool(base.get(key, false))
		"antialiasing": return int(base.get(key, 0)) > 0
		"render_scale": return _lower_scale(float(base.get(key, 0.5))) < float(base.get(key, 0.5))
	return false


static func _lower_scale(scale: float) -> float:
	var lower := scale
	for s in SCALES:
		if s < scale - 0.001: lower = s
	return lower


## The cuts of the current level: option id -> value, only for steps that change something (never an ink key).
func cuts(base: Dictionary, chosen: Array) -> Dictionary:
	var out := {}
	for i in range(1, level + 1):
		if not _step_does_something(i, base, chosen): continue
		var key: String = STEPS[i - 1]
		match key:
			"shadows", "decorative_lights": out[key] = false
			"antialiasing": out[key] = 0
			"render_scale": out[key] = _lower_scale(float(base.get(key, 0.5)))
	return out


func report() -> Dictionary:
	return {"level": level, "reason": reason, "battery": on_battery, "changes": changes}
