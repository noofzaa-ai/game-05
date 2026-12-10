extends Control
## The small skill frames around one squad card's circle in a fight (Boss 2026-12-09): one frame per equipped build
## skill on a flat arc that starts over the top of the card's circle and runs outward over its own name plate
## (`flip` = the arc runs right, for the right-hand unit of the centred pair; client/squad_panel.gd places it). Display only: every number comes from
## Fighter.skill_view["build"] (logic/build/live_fight.gd _publish: slots [{skill, left, trigger, energy}]).
## States, each told by shape as well as tone (colour-blind safe, no glow):
##  ready    bright icon, thick brass edge
##  cooling  darkened icon, a dark clock wipe over the part still to recharge, whole seconds left when >= 1 s
##  charging (trigger skill) a diamond mark on the corner, a dark veil from the top over the energy still missing
##  used     a cream ring that grows and fades for SQUAD_SKILL_USED_S when the skill fires (its cooldown jumps up,
##           or a trigger skill's energy drops)
##  locked   the card is down: every frame grey and dim

const CardTokens := preload("res://client/card_tokens.gd")
const ICONS := "res://art/ui/build_icons/skills/%s_128.png"

## [{skill, tex, left, total, trigger, energy, used}] in skill_view order.
var slots: Array = []
var alive := true
var reduced_motion := false
var center := Vector2.ZERO  ## the circle's centre, local
var orbit := 0.0  ## the arc's height above the circle's centre (its width is SQUAD_SKILL_ARC_RX_K times this)
var flip := false  ## the arc runs to the right (mirrored)
var frame := CardTokens.SQUAD_SKILL_FRAME
var k := 1.0  ## unit scale (phone units are bigger)
static var _icons := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The skill's build icon (art/ui/build_icons/skills, the same art as the Build tab), cached; null when missing.
static func icon_of(skill: String) -> Texture2D:
	if not _icons.has(skill):
		var path := ICONS % skill
		_icons[skill] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _icons[skill]


## Share of the cooldown still to go (0 = ready, 1 = just cast).
static func fraction(left: float, total: float) -> float:
	if left <= 0.0 or total <= 0.0:
		return 0.0
	return clampf(left / total, 0.0, 1.0)


## ready | cooling | charging | locked for one slot of this view.
static func state_of(slot: Dictionary, is_alive: bool) -> String:
	if not is_alive:
		return "locked"
	if bool(slot.get("trigger", false)):
		return "ready" if float(slot.get("energy", 0.0)) >= 1.0 else "charging"
	return "cooling" if float(slot.get("left", 0.0)) > 0.05 else "ready"


## Whole seconds left on a cooling frame ("" under one second: the wipe alone says "nearly").
static func seconds_text(left: float) -> String:
	return str(ceili(left - 0.001)) if left >= 1.0 else ""


## A point of the arc at `deg` (screen degrees, 270 = straight up), mirrored when `mirror`.
static func arc_point(c: Vector2, ry: float, deg: float, mirror: bool) -> Vector2:
	var a := deg_to_rad(deg)
	var p := Vector2(cos(a) * ry * CardTokens.SQUAD_SKILL_ARC_RX_K, sin(a) * ry)
	return c + (Vector2(-p.x, p.y) if mirror else p)


## Frame centres for `n` frames: the first at SQUAD_SKILL_ARC_START (over the circle's top, a little inward), then
## outward (to the right; mirrored = to the left) along the flat arc, `spacing` px apart (arc length).
static func centers(n: int, c: Vector2, ry: float, spacing: float, mirror: bool = false) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if n <= 0:
		return out
	var deg := CardTokens.SQUAD_SKILL_ARC_START
	var prev := arc_point(c, ry, deg, mirror)
	out.append(prev)
	var run := 0.0
	while out.size() < n and deg < 360.0:
		deg += 0.5
		var p := arc_point(c, ry, deg, mirror)
		run += p.distance_to(prev)
		prev = p
		if run >= spacing:
			out.append(p)
			run = 0.0
	return out


## The arc angle (degrees) where frame `n - 1` sits (for the ink line behind the frames).
static func end_angle(n: int, ry: float, spacing: float) -> float:
	var deg := CardTokens.SQUAD_SKILL_ARC_START
	var prev := arc_point(Vector2.ZERO, ry, deg, false)
	var run := 0.0
	var placed := 1
	while placed < n and deg < 360.0:
		deg += 0.5
		var p := arc_point(Vector2.ZERO, ry, deg, false)
		run += p.distance_to(prev)
		prev = p
		if run >= spacing:
			placed += 1
			run = 0.0
	return deg


## Takes this tick's skill_view slots. A new skill list rebuilds the frames; otherwise the totals and the "used"
## ring follow the numbers (a cooldown that jumps up, or trigger energy that drops, is a cast).
func show_view(view_slots: Array, is_alive: bool) -> void:
	var ids: Array = view_slots.map(func(s): return str((s as Dictionary).get("skill", "")))
	if ids != slots.map(func(s): return s["skill"]):
		slots.clear()
		for s in view_slots:
			var id := str(s.get("skill", ""))
			slots.append({"skill": id, "tex": icon_of(id), "left": float(s.get("left", 0.0)), "total": float(s.get("left", 0.0)),
				"trigger": bool(s.get("trigger", false)), "energy": float(s.get("energy", 0.0)), "used": 0.0})
	else:
		for i in view_slots.size():
			var s: Dictionary = view_slots[i]
			var slot: Dictionary = slots[i]
			var left := float(s.get("left", 0.0))
			var energy := float(s.get("energy", 0.0))
			if left > float(slot["left"]) + 0.25 or (bool(slot["trigger"]) and energy < float(slot["energy"]) - 0.25):
				slot["used"] = CardTokens.SQUAD_SKILL_USED_S
			if left > float(slot["left"]) + 0.25 or left > float(slot["total"]):
				slot["total"] = left
			slot["left"] = left
			slot["energy"] = energy
			slot["trigger"] = bool(s.get("trigger", false))
	alive = is_alive
	queue_redraw()


## Seconds the "used" ring still shows on frame `i` (tests).
func used_left(i: int) -> float:
	return float(slots[i]["used"]) if i < slots.size() else 0.0


func _process(delta: float) -> void:
	var live := false
	for slot in slots:
		if float(slot["used"]) > 0.0:
			slot["used"] = maxf(0.0, float(slot["used"]) - delta)
			live = true
	if live:
		queue_redraw()


func _draw() -> void:
	if slots.is_empty():
		return
	var spacing := frame + CardTokens.SQUAD_SKILL_SPACING * k
	var points := centers(slots.size(), center, orbit, spacing, flip)
	if points.size() < slots.size():  # not laid out yet (no orbit size)
		return
	var line := PackedVector2Array()
	var stop := end_angle(slots.size(), orbit, spacing) + 8.0
	var deg := CardTokens.SQUAD_SKILL_ARC_START - 6.0
	while deg <= stop:
		line.append(arc_point(center, orbit, deg, flip))
		deg += 3.0
	if line.size() >= 2:
		draw_polyline(line, CardTokens.SQUAD_SKILL_ORBIT, CardTokens.SQUAD_SKILL_ARC_W * k, true)
	var font := CardTokens.display_font()
	var px := maxi(int(round(CardTokens.FONT_SQUAD_SKILL_CD * k)), 8)
	for i in slots.size():
		_draw_slot(slots[i], Rect2(points[i] - Vector2(frame, frame) * 0.5, Vector2(frame, frame)), font, px)


func _draw_slot(slot: Dictionary, r: Rect2, font: Font, px: int) -> void:
	var state := state_of(slot, alive)
	var ci := get_canvas_item()
	CardTokens.flat(CardTokens.SQUAD_SKILL_EDGE, CardTokens.SQUAD_SKILL_EDGE, 0.0, CardTokens.SQUAD_SKILL_RADIUS, k).draw(ci, r)
	var inner := r.grow(-CardTokens.SQUAD_SKILL_INSET * k)
	var tint := CardTokens.HUB_WHITE
	if state == "locked":
		tint = CardTokens.SQUAD_SKILL_LOCKED_TINT
	elif state != "ready":
		tint = CardTokens.SQUAD_SKILL_COOL_TINT
	if slot["tex"] != null:
		draw_texture_rect(slot["tex"], inner, false, tint)
	if state == "cooling":
		_wipe(inner, fraction(float(slot["left"]), float(slot["total"])))
	elif state == "charging":
		var missing := 1.0 - clampf(float(slot["energy"]), 0.0, 1.0)
		draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * missing)), CardTokens.SQUAD_SKILL_WIPE)
	var ready := state == "ready"
	CardTokens.ring(CardTokens.SQUAD_SKILL_READY if ready else CardTokens.SQUAD_SKILL_EDGE,
		CardTokens.SQUAD_SKILL_READY_W if ready else CardTokens.SQUAD_SKILL_EDGE_W, CardTokens.SQUAD_SKILL_RADIUS, k).draw(ci, r)
	if bool(slot["trigger"]):
		_diamond(r.position + Vector2(r.size.x, 0.0), frame * 0.2)
	if state == "cooling" and font != null:
		var text := seconds_text(float(slot["left"]))
		if text != "":
			var y := r.get_center().y + (font.get_ascent(px) - font.get_descent(px)) * 0.5
			var at := Vector2(r.position.x, y)
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px, maxi(2, int(round(3.0 * k))), CardTokens.HUB_OUTLINE)
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px, CardTokens.SQUAD_SKILL_NUMBER)
	var used := float(slot["used"])
	if used > 0.0 and alive:
		var t := 1.0 - used / CardTokens.SQUAD_SKILL_USED_S  # 0 -> 1
		var grow := frame * (0.12 if reduced_motion else 0.06 + 0.3 * t)
		CardTokens.ring(Color(CardTokens.SQUAD_SKILL_USED, 1.0 - t), CardTokens.SQUAD_SKILL_USED_W,CardTokens.SQUAD_SKILL_RADIUS + grow / k, k).draw(ci, r.grow(grow))


## The dark clock wipe: covers the share `f` still to recharge, ending at 12 o'clock (the bright part grows clockwise
## from the top as the skill recharges).
func _wipe(r: Rect2, f: float) -> void:
	if f <= 0.0:
		return
	var c := r.get_center()
	var start := -90.0 + 360.0 * (1.0 - f)
	var angles: Array[float] = [start]
	var a := ceilf(start / 6.0) * 6.0
	while a < 270.0:
		angles.append(a)
		a += 6.0
	for corner in [-45.0, 45.0, 135.0, 225.0]:
		if corner > start:
			angles.append(corner)
	angles.append(270.0)
	angles.sort()
	var pts := PackedVector2Array([c])
	var h := r.size * 0.5
	for deg in angles:
		var d := Vector2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)))
		var s := minf(h.x / maxf(absf(d.x), 0.0001), h.y / maxf(absf(d.y), 0.0001))
		pts.append(c + d * s)
	if pts.size() >= 3:
		draw_colored_polygon(pts, CardTokens.SQUAD_SKILL_WIPE)


## A trigger skill's mark: a small cream diamond with a dark edge on the frame's top-right corner.
func _diamond(at: Vector2, s: float) -> void:
	var pts := PackedVector2Array([at + Vector2(0, -s), at + Vector2(s, 0), at + Vector2(0, s), at + Vector2(-s, 0)])
	draw_colored_polygon(pts, CardTokens.SQUAD_SKILL_TRIGGER)
	pts.append(pts[0])
	draw_polyline(pts, CardTokens.SQUAD_SKILL_EDGE, maxf(1.0, 1.5 * k), true)
