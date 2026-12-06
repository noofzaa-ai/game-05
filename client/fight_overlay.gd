extends CanvasLayer
## The clean fight screen's small overlay (Boss 2026-11-25): status icons over each enemy (our squad's go on its card)
## and the per-fighter floating word lanes of client/fight_text_rules.gd (data/ui/fight_text.json). Display only.
## (It was the status part of the cross-class combo overlay; the combos were removed with the old build layer,
## Boss 2026-12-06.)

const CardTokens := preload("res://client/card_tokens.gd")
const InkPopups := preload("res://client/ink_popups.gd")
const Rules := preload("res://client/fight_text_rules.gd")

## (fighter id) -> Vector2 screen point above the head, or null when off screen. Set by the stage.
var head_point: Callable
var fighter_ids: Callable  ## () -> Array of ids to show icons for
var fighter_of: Callable  ## (id) -> Fighter
## Fight text rules (data/ui/fight_text.json): per-fighter lanes, merge, screen budget.
var rules = Rules.new()
var is_ours: Callable  ## (id) -> bool, our squad (status icons go on its card instead of over the head)
var card_rect: Callable  ## (id) -> Rect2 of our squad card, or null
var keep_out: Array[Rect2] = []

var _draw: Control


func _ready() -> void:
	layer = 4
	_draw = Control.new()
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_paint)
	add_child(_draw)


## A floating word over fighter `id` (see client/fight_text_rules.gd for what each category does). Returns the action.
func say(id: int, category: String, text: String, color: Color = Color.WHITE) -> String:
	return rules.push(id, category, text, color)


func _process(delta: float) -> void:
	rules.tick(delta)
	rules.phone = CardTokens.is_phone(_draw.get_viewport_rect().size) if _draw != null and _draw.is_inside_tree() else rules.phone
	if _draw != null:
		_draw.queue_redraw()


func _paint() -> void:
	var screen := _draw.get_viewport_rect().size
	var s := CardTokens.scale_for(screen)
	var phone := CardTokens.is_phone(screen)
	rules.phone = phone
	var r: float = rules.icon_radius(s)  # data/ui/fight_text.json status_icons.size (phone min so 844x390 reads)
	if not (fighter_ids.is_valid() and head_point.is_valid() and fighter_of.is_valid()):
		return
	for id in fighter_ids.call():
		var fighter = fighter_of.call(id)
		var ours: bool = is_ours.is_valid() and bool(is_ours.call(id))
		var statuses: Array = rules.statuses_of(fighter.effects) if fighter != null else []
		if ours and not statuses.is_empty() and card_rect.is_valid():
			_status_row(card_rect.call(id), statuses, r * 0.8)
		var p = head_point.call(id)
		if p == null:
			continue
		if not ours and not statuses.is_empty():  # enemy statuses: a small icon row, no words
			_status_row_at(p, statuses, r * 0.75)
		_paint_lane(id, p, s, phone, r)


## The fighter's text lane (max lane_lines lines, newest nearest the head).
func _paint_lane(id: int, p: Vector2, s: float, phone: bool, r: float) -> void:
	var lane: Array = rules.lanes.get(id, [])
	if lane.is_empty():
		return
	var font := _lane_font()
	var fs := maxi(int((24.0 if not phone else 30.0) * s), CardTokens.FONT_MIN)
	var screen := _draw.get_viewport_rect().size
	var y := p.y - r * 5.0
	for i in range(lane.size() - 1, -1, -1):
		var line: Dictionary = lane[i]
		var life := float(rules.data.get("line_seconds", 1.1))
		var a := clampf((life - float(line["age"])) / 0.3, 0.0, 1.0)
		var text := str(line["text"])
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else 60.0
		var box := Rect2(Vector2(p.x - w * 0.5, y - fs), Vector2(w, fs * 1.2))
		box.position += preload("res://client/combat_numbers.gd").avoid(box, keep_out, screen)
		var col: Color = line["color"]
		col.a = a
		if _lane_font() != CardTokens.display_font():  # popup_style A: a small dry ink stroke behind the word
			var stroke: Texture2D = InkPopups.tex("bar_brush")
			if stroke != null:
				_draw.draw_texture_rect(stroke, Rect2(box.position - Vector2(fs * 0.5, fs * 0.08), Vector2(w + fs * 1.3, fs * 1.3)), false, Color(InkPopups.col("ink"), 0.72 * a))
		_text(Vector2(box.position.x, box.position.y + fs), text, fs, col, a, _lane_font())
		y -= fs * 1.15


func _status_row(rect, statuses: Array, r: float) -> void:
	if rect == null:
		return
	var box: Rect2 = rect
	var shown := statuses.slice(0, rules.max_icons())
	var x := box.end.x - r * 1.3
	var y := box.position.y + r * 1.1
	for i in shown.size():
		_status_icon(Vector2(x - i * r * 2.3, y), r, str(shown[i]))
	if statuses.size() > shown.size():
		_text(Vector2(x - shown.size() * r * 2.3 - r, y + r * 0.45), "+%d" % (statuses.size() - shown.size()), int(r * 1.4), Color.WHITE)


func _status_row_at(p: Vector2, statuses: Array, r: float) -> void:
	var shown := statuses.slice(0, rules.max_icons())
	var x0: float = p.x - (shown.size() - 1) * r * 1.15
	for i in shown.size():
		_status_icon(Vector2(x0 + i * r * 2.3, p.y - r * 2.2), r, str(shown[i]))


func _status_icon(c: Vector2, r: float, effect_id: String) -> void:
	var look: Dictionary = rules.status_icon(effect_id)
	if look.is_empty():
		return
	var outer := shape(str(look["shape"]), c, r + maxf(1.5, r * 0.18))
	_draw.draw_colored_polygon(outer, Color(0.1, 0.07, 0.05))
	_draw.draw_colored_polygon(shape(str(look["shape"]), c, r), look["color"])
	var font := CardTokens.display_font()
	if font != null and r >= 6.0:
		var fs := int(r * 1.2)
		var glyph := str(look["glyph"])
		var gw := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var light: bool = (look["color"] as Color).get_luminance() > 0.6
		_draw.draw_string(font, c + Vector2(-gw.x * 0.5, fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.1, 0.07, 0.05) if light else Color.WHITE)


## A status icon outline: star, triangle(_down), diamond, square, hexagon, shield, else a circle.
static func shape(kind: String, c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match kind:
		"star":
			for i in 10:
				var a := -PI * 0.5 + i * PI / 5.0
				pts.append(c + Vector2.from_angle(a) * (r if i % 2 == 0 else r * 0.55))
		"triangle":
			for i in 3:
				pts.append(c + Vector2.from_angle(-PI * 0.5 + i * TAU / 3.0) * r * 1.12)
		"triangle_down":
			for i in 3:
				pts.append(c + Vector2.from_angle(PI * 0.5 + i * TAU / 3.0) * r * 1.12)
		"diamond":
			for i in 4:
				pts.append(c + Vector2.from_angle(-PI * 0.5 + i * TAU / 4.0) * r * 1.1)
		"square":
			for i in 4:
				pts.append(c + Vector2.from_angle(PI * 0.25 + i * TAU / 4.0) * r * 1.05)
		"hexagon":
			for i in 6:
				pts.append(c + Vector2.from_angle(i * TAU / 6.0) * r)
		"shield":
			pts.append_array([c + Vector2(-r, -r * 0.85), c + Vector2(r, -r * 0.85), c + Vector2(r * 0.9, r * 0.2), c + Vector2(0, r * 1.05), c + Vector2(-r * 0.9, r * 0.2)])
		_:
			for i in 16:
				pts.append(c + Vector2.from_angle(i * TAU / 16.0) * r)
	return pts


## The floating words' face: the readable medium face on an ink stroke with a popup_style battle_ui block, else display.
func _lane_font() -> Font:
	if InkPopups.on() and str(InkPopups.section("battle_ui").get("lane_face", "")) == "medium":
		return CardTokens.medium_font()
	return CardTokens.display_font()


func _text(at: Vector2, text: String, fs: int, col: Color, a: float = 1.0, face: Font = null) -> void:
	var font := face if face != null else CardTokens.display_font()
	if font == null:
		return
	_draw.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(4, fs / 5), Color(0.1, 0.07, 0.05, a))
	_draw.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
