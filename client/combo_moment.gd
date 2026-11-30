extends CanvasLayer
## The combo moment (ux-ui 2026-11-28, Boss: "combos are invisible, heroes auto-cast so nobody notices"). When the sim
## sends {type:"combo"} (local GameSim, or the server room's event stream online: the same event), this plays ONE short
## beat: a brief slow-mo (local sessions only), a camera punch toward the two heroes, an ink tether between them, one
## centre banner (combo name + both class icons) and bigger, coloured combo numbers (the stage asks numbers_kind()).
## Display only: it never changes combat. Tunables: data/ui/combo_moment.json. Time here is REAL time (the slow-mo must
## not slow its own clock).
##
## Online: the server owns the clock (snapshots + interpolation run on real ticks), so Engine.time_scale is never touched
## for a remote session: slowing it would slow the client's prediction/interpolation and drift from the server. Online
## gets the camera punch + tether + banner only (slow_mo.local_only).

const CardTokens := preload("res://client/card_tokens.gd")
const ComboUi := preload("res://client/combo_ui.gd")
const InkPopups := preload("res://client/ink_popups.gd")  ## pop-up look options (data/ui/popup_style.json)
const PATH := "res://data/ui/combo_moment.json"

var data: Dictionary = {}
var combos: Dictionary = {}  ## data/combat/combos.json (skills.*.sets: who set a state)
var local_session := true  ## false online: no slow-mo
var reduced_motion := false  ## no slow-mo and no camera move (banner + tether stay)
var rig = null  ## client/camera_rig.gd (focus_pull / punch), or null
## (id) -> Vector3 world position of a fighter's feet, or null when gone.
var position_of: Callable
## (id) -> bool: is this fighter on our team.
var is_ours: Callable

var _casts: Dictionary = {}  ## fighter id -> {"skill", "class", "sets": [...], "at": real seconds}
var _banner: Dictionary = {}  ## {"skill", "name", "classes": [a, b], "count", "age"}
var _queue: Array = []
var _tether: Dictionary = {}  ## {"a", "b", "age"}
var _cam: Dictionary = {}  ## {"point": Vector3, "age"}
var _slow_left := 0.0
var _slowed := false  ## we changed Engine.time_scale and must put it back
var _slow_cool := 0.0
var _now := 0.0
var _last_us := 0
var _draw: Control
var _icons: Dictionary = {}


func _init() -> void:
	data = load_data()
	if FileAccess.file_exists(ComboUi.PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(ComboUi.PATH))
		if parsed is Dictionary:
			combos = parsed


static func load_data() -> Dictionary:
	if FileAccess.file_exists(PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			return parsed
	return {}


func _ready() -> void:
	layer = 5
	_draw = Control.new()
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_paint)
	add_child(_draw)
	_last_us = Time.get_ticks_usec()


func _exit_tree() -> void:
	_end_slow()
	if rig != null and is_instance_valid(rig) and rig.has_method("focus_pull"):
		rig.focus_pull(Vector3.ZERO, 0.0)


func _section(key: String) -> Dictionary:
	return data.get(key, {})


# ------------------------------------------------------------------ events
## Every event of a frame passes here: class skill casts remember who set which state, combos start the moment.
func on_event(event: Dictionary) -> void:
	match str(event.get("type", "")):
		"skill_cast":
			if bool(event.get("class_skill", false)):
				var skill := str(event.get("skill", ""))
				_casts[int(event.get("player", -1))] = {"skill": skill, "class": str(ComboUi.skill_info(skill)["class"]),
					"sets": combos.get("skills", {}).get(skill, {}).get("sets", []), "at": _now}
		"combo":
			on_combo(event)


## The ally whose class skill set one of the paid-off states most recently (within partner_seconds), else -1.
func partner_of(event: Dictionary) -> int:
	var attacker := int(event.get("attacker", -1))
	var states: Array = event.get("states", [])
	var best := -1
	var best_at := -INF
	var window := float(data.get("partner_seconds", 4.0))
	for id in _casts:
		var c: Dictionary = _casts[id]
		if int(id) == attacker or _now - float(c["at"]) > window:
			continue
		if is_ours.is_valid() and is_ours.call(attacker) != is_ours.call(int(id)):
			continue
		var sets_one := false
		for s in states:
			if s in c["sets"]:
				sets_one = true
		if sets_one and float(c["at"]) > best_at:
			best = int(id)
			best_at = float(c["at"])
	return best


func on_combo(event: Dictionary) -> void:
	var attacker := int(event.get("attacker", -1))
	var skill := str(event.get("skill", ""))
	var partner := partner_of(event)
	var classes: Array = [str(ComboUi.skill_info(skill)["class"])]
	if partner >= 0:
		classes.push_front(str(_casts[partner]["class"]))
	_push_banner({"skill": skill, "name": str(ComboUi.skill_info(skill)["name"]).to_upper(), "classes": classes, "count": 1, "age": 0.0})
	var other := partner if partner >= 0 else int(event.get("target", -1))
	_tether = {"a": other, "b": attacker, "age": 0.0}
	var pa = position_of.call(attacker) if position_of.is_valid() else null
	var pb = position_of.call(other) if position_of.is_valid() else null
	if pa is Vector3 and not reduced_motion:
		_cam = {"point": (pa + pb) * 0.5 if pb is Vector3 else pa, "age": 0.0}
		if rig != null and rig.has_method("punch"):
			rig.punch(float(_section("camera").get("fov_punch", 6.0)))
	_start_slow()
	var impact = preload("res://client/monster_vfx.gd").current  # (impact frame: visual only, never the clock)
	if impact != null and is_instance_valid(impact) and pb is Vector3:
		impact.fire("combo", pb)


## One banner at a time: the same skill again within merge_seconds counts up ("x2"); another waits (queue_max).
func _push_banner(b: Dictionary) -> void:
	var cfg := _section("banner")
	if _banner.is_empty():
		_banner = b
		return
	if str(_banner["skill"]) == str(b["skill"]) and float(_banner["age"]) <= float(cfg.get("merge_seconds", 1.0)):
		_banner["count"] = int(_banner["count"]) + 1
		_banner["age"] = minf(float(_banner["age"]), float(cfg.get("fade_in", 0.12)))
		return
	for q in _queue:
		if str(q["skill"]) == str(b["skill"]):
			q["count"] = int(q["count"]) + 1
			return
	_queue.append(b)
	while _queue.size() > int(cfg.get("queue_max", 2)):
		_queue.pop_front()


var _cover := Rect2()  ## where the option-look banner was drawn (screen px)


## The combo banner's screen rect while it shows, for the damage-number keep-out (the known landscape-phone overlap).
## Only the popup_style options report it; "current" keeps its old behaviour (Rect2() = nothing).
func keep_out_rect() -> Rect2:
	return _cover.grow(6.0) if InkPopups.on() and not _banner.is_empty() else Rect2()


func banner() -> Dictionary:
	return _banner


func queue_size() -> int:
	return _queue.size()


func banner_text(b: Dictionary = _banner) -> String:
	if b.is_empty():
		return ""
	var word: Array = data.get("text", {}).get("combo", ["คอมโบ", "COMBO"])
	var t := "%s  %s" % [str(word[0 if CardTokens.language == "th" else 1]), str(b["name"])]
	return t + (" x%d" % int(b["count"]) if int(b["count"]) > 1 else "")


func tether() -> Dictionary:
	return _tether


func slowing() -> bool:
	return _slow_left > 0.0


## Damage-number look for a combo payoff: {"kind", "color", "scale"} (client/combat_numbers.gd).
func numbers_look() -> Dictionary:
	var n := _section("numbers")
	var colour := Color(str(n.get("color", "B18CFF")))
	if InkPopups.on():
		colour = InkPopups.col("numbers_color", colour)
	return {"kind": int(n.get("kind", 4)), "color": colour, "scale": float(n.get("scale", 0.95))}


# ------------------------------------------------------------------ time
func _start_slow() -> void:
	var cfg := _section("slow_mo")
	if reduced_motion or _slow_cool > 0.0 or (bool(cfg.get("local_only", true)) and not local_session):
		return
	_slow_left = float(cfg.get("seconds", 0.3))
	_slow_cool = float(cfg.get("cooldown", 1.5))
	Engine.time_scale = float(cfg.get("scale", 0.35))
	_slowed = true


func _end_slow() -> void:
	if _slowed:
		Engine.time_scale = 1.0
	_slowed = false
	_slow_left = 0.0


func _process(_delta: float) -> void:
	var now_us := Time.get_ticks_usec()
	var real := clampf(float(now_us - _last_us) / 1000000.0, 0.0, 0.1)
	_last_us = now_us
	advance(real)
	if _draw != null and (not _banner.is_empty() or not _tether.is_empty()):
		_draw.queue_redraw()


## Moves every part of the moment on by `real` seconds (tests call it directly).
func advance(real: float) -> void:
	_now += real
	_slow_cool = maxf(0.0, _slow_cool - real)
	if _slow_left > 0.0:
		_slow_left -= real
		if _slow_left <= 0.0:
			_end_slow()
	var cfg := _section("banner")
	if not _banner.is_empty():
		_banner["age"] = float(_banner["age"]) + real
		if float(_banner["age"]) >= float(cfg.get("seconds", 1.3)):
			_banner = _queue.pop_front() if not _queue.is_empty() else {}
	if not _tether.is_empty():
		_tether["age"] = float(_tether["age"]) + real
		if float(_tether["age"]) >= float(_section("tether").get("seconds", 0.9)):
			_tether = {}
	_update_camera(real)
	if _draw != null:
		_draw.queue_redraw()


## Camera weight: ease in, hold, ease out (data camera.*). 0 = the normal camera.
func camera_weight() -> float:
	if _cam.is_empty():
		return 0.0
	var c := _section("camera")
	var t := float(_cam["age"])
	var t_in := float(c.get("in_seconds", 0.12))
	var hold := float(c.get("hold_seconds", 0.25))
	var t_out := float(c.get("out_seconds", 0.45))
	var w := 1.0
	if t < t_in:
		w = smoothstep(0.0, t_in, t)
	elif t > t_in + hold:
		w = 1.0 - smoothstep(t_in + hold, t_in + hold + t_out, t)
	return w * float(c.get("pull", 0.35))


func _update_camera(real: float) -> void:
	if _cam.is_empty():
		return
	_cam["age"] = float(_cam["age"]) + real
	var c := _section("camera")
	var done: bool = float(_cam["age"]) >= float(c.get("in_seconds", 0.12)) + float(c.get("hold_seconds", 0.25)) + float(c.get("out_seconds", 0.45))
	var w := 0.0 if done else camera_weight()
	if rig != null and is_instance_valid(rig) and rig.has_method("focus_pull"):
		rig.focus_pull(_cam["point"], w)
	if done:
		_cam = {}


# ------------------------------------------------------------------ drawing
func _icon(class_id: String) -> Texture2D:
	if not _icons.has(class_id):
		_icons[class_id] = CardTokens.carved(CardTokens.CARVED_ICON_PREFIX + class_id)
	return _icons[class_id]


func _paint() -> void:
	var screen := _draw.get_viewport_rect().size
	_paint_tether()
	if _banner.is_empty():
		return
	var cfg := _section("banner")
	var phone := CardTokens.is_phone(screen)
	var s := CardTokens.scale_for(screen)
	var key := "phone" if phone else "desktop"
	var fs := maxi(int(float(cfg.get("font_px", {}).get(key, 40)) * s * (1.6 if phone else 1.0)), CardTokens.FONT_MIN + 8)
	var ip := maxf(float(cfg.get("icon_px", {}).get(key, 54)) * s * (1.6 if phone else 1.0), 38.0)
	var age := float(_banner["age"])
	var life := float(cfg.get("seconds", 1.3))
	var a := clampf(age / maxf(float(cfg.get("fade_in", 0.12)), 0.01), 0.0, 1.0) * clampf((life - age) / maxf(float(cfg.get("fade_out", 0.35)), 0.01), 0.0, 1.0)
	var pop := 1.0 + 0.18 * (1.0 - clampf(age / 0.18, 0.0, 1.0))
	var font := CardTokens.display_font()
	var text := banner_text()
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else 200.0
	var classes: Array = _banner["classes"]
	var icons_w := classes.size() * ip + maxf(0, classes.size() - 1) * ip * 0.35
	var total := icons_w + ip * 0.4 + tw
	var centre := Vector2(screen.x * 0.5, screen.y * float(cfg.get("y_fraction", 0.3)))
	if InkPopups.on():
		_paint_ink(screen, fs, ip, a, pop, classes)
		return
	_draw.draw_set_transform(centre, 0.0, Vector2.ONE * pop)
	# Ink brush band behind the banner (two offset dark strokes), no box: reads on any ground.
	var ink := Color(str(_section("tether").get("ink", "1A120C")))
	var half := total * 0.5 + ip * 0.5
	_draw.draw_line(Vector2(-half, 0), Vector2(half, 0), Color(ink, 0.62 * a), ip * 1.2)
	_draw.draw_line(Vector2(-half * 0.92, -ip * 0.08), Vector2(half * 1.04, ip * 0.05), Color(ink, 0.35 * a), ip * 1.35)
	var x := -total * 0.5
	var accent := numbers_look()["color"] as Color
	for i in classes.size():
		var tex := _icon(str(classes[i]))
		var r := Rect2(Vector2(x, -ip * 0.5), Vector2(ip, ip))
		_draw.draw_circle(r.get_center(), ip * 0.56, Color(accent, 0.9 * a))
		if tex != null:
			_draw.draw_texture_rect(tex, r, false, Color(1, 1, 1, a))
		x += ip
		if i < classes.size() - 1:
			_text(Vector2(x + ip * 0.02, fs * 0.36), "+", int(fs * 0.9), Color(1, 1, 1, a), a)
			x += ip * 0.35
	x += ip * 0.4
	_text(Vector2(x, fs * 0.36), text, fs, Color(accent.lerp(Color.WHITE, 0.45), a), a)
	_draw.draw_set_transform(Vector2.ZERO)


## The banner in a popup_style option look (client/ink_popups.gd): the combo word as the small tag, the combo name big,
## the class icons (or seals) in front. Placed by the option's combo.y_fraction.
func _paint_ink(screen: Vector2, fs: int, ip: float, a: float, pop: float, classes: Array) -> void:
	var sec := InkPopups.section("combo")
	var centre := Vector2(screen.x * 0.5, screen.y * float(sec.get("y_fraction", 0.26)))
	var icons: Array = []
	for c in classes:
		icons.append(_icon(str(c)))
	var word: Array = data.get("text", {}).get("combo", ["คอมโบ", "COMBO"])
	var name := str(_banner["name"]).capitalize() if InkPopups.str_key("font") == "brush" else str(_banner["name"])
	if int(_banner["count"]) > 1:
		name += "  x%d" % int(_banner["count"])
	if InkPopups.wipe_seconds() > 0.0:
		pop = 1.0  # (the option's wipe-in replaces the scale pop)
	_draw.draw_set_transform(centre * (1.0 - pop), 0.0, Vector2.ONE * pop)
	_cover = InkPopups.paint(_draw, "combo", centre, screen.x * 0.8, ip * 1.15, {"name": name, "tag": str(word[0 if CardTokens.language == "th" else 1]),
		"icons": icons, "alpha": a, "wipe": 1.0 if reduced_motion or InkPopups.wipe_seconds() <= 0.0 else clampf(float(_banner["age"]) / InkPopups.wipe_seconds(), 0.0, 1.0), "s": float(fs) / maxf(float(sec.get("name_px", 40)), 1.0), "race_color": numbers_look()["color"]})
	_draw.draw_set_transform(Vector2.ZERO)


## Ink tether: two wobbly brush strokes from one hero to the other that draw in, then fade. 2 polylines, tiny cost.
func _paint_tether() -> void:
	if _tether.is_empty() or not position_of.is_valid():
		return
	var camera := _draw.get_viewport().get_camera_3d()
	var pa = position_of.call(int(_tether["a"]))
	var pb = position_of.call(int(_tether["b"]))
	if camera == null or not (pa is Vector3) or not (pb is Vector3):
		return
	pa += Vector3(0, 1.1, 0)
	pb += Vector3(0, 1.1, 0)
	if camera.is_position_behind(pa) or camera.is_position_behind(pb):
		return
	var a2 := camera.unproject_position(pa)
	var b2 := camera.unproject_position(pb)
	var cfg := _section("tether")
	var life := float(cfg.get("seconds", 0.9))
	var age := float(_tether["age"])
	var grow := clampf(age / 0.15, 0.0, 1.0)
	var alpha := clampf((life - age) / 0.35, 0.0, 1.0)
	var segs := int(cfg.get("segments", 10))
	var wob := float(cfg.get("wobble_px", 5.0)) * CardTokens.scale_for(_draw.get_viewport_rect().size) * 2.0
	var width := float(cfg.get("width_px", 6.0)) * clampf(CardTokens.scale_for(_draw.get_viewport_rect().size) * 1.6, 0.8, 1.6)
	var normal := (b2 - a2).orthogonal().normalized()
	var ink := Color(str(cfg.get("ink", "1A120C")))
	var accent := numbers_look()["color"] as Color
	for k in int(cfg.get("strokes", 2)):
		var pts := PackedVector2Array()
		for i in segs + 1:
			var t := float(i) / segs * grow
			var bow := sin(t * PI) * wob * (1.6 if k == 0 else -1.0)
			pts.append(a2.lerp(b2, t) + normal * (bow + sin(t * 23.0 + k * 2.0) * wob * 0.3))
		if k == 0:
			_draw.draw_polyline(pts, Color(ink, 0.85 * alpha), width * 1.7)
			_draw.draw_polyline(pts, Color(accent, float(cfg.get("glow_alpha", 0.55)) * alpha), width * 0.7)
		else:
			_draw.draw_polyline(pts, Color(ink, 0.5 * alpha), width * 0.6)
	_draw.draw_circle(a2, width * 1.3, Color(ink, 0.8 * alpha))
	_draw.draw_circle(a2.lerp(b2, grow), width * 1.3, Color(ink, 0.8 * alpha))


func _text(at: Vector2, text: String, fs: int, col: Color, a: float = 1.0) -> void:
	var font := CardTokens.display_font()
	if font == null:
		return
	_draw.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(4, fs / 5), Color(0.1, 0.07, 0.05, a))
	_draw.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
