extends Control
## The character screen's Stats tab (Boss 2026-12-11): the card's FINAL fight stats as one plain list of value rows,
## nothing else (no groups, no breakdown; Boss 2026-12-11 follow-ups). Order: HP, ATK, MATK, DEF, MDEF, PENETRATION,
## crit rate, crit damage, damage bonus, flat damage, then element damage per element (data/build/rules.json types) with
## the element's colour diamond. A crit rate over the cap reads "100% (131)": the capped value, the raw total in
## brackets. Desktop: two columns of rows; phone: one scrolling column.
## Display only: every number comes from logic/build/card_stats.gd (the same code a real fight builds its hero with);
## words and look from client/card_tokens.gd.

const CardTokens := preload("res://client/card_tokens.gd")
const CarvedLook := preload("res://client/carved_look.gd")
const CardStats := preload("res://logic/build/card_stats.gd")

var card := ""
var data: Dictionary = {}  ## CardStats.of result
var _s := 1.0
var _phone := false

var _scroll: ScrollContainer
var _list: Control
var _rows := {}  ## stat id -> Control (a parchment row)
var _row_name := {}  ## stat id -> Label
var _row_value := {}  ## stat id -> Label
var _message: Label  ## the error line (a build that cannot fight)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll = ScrollContainer.new()
	_scroll.name = "StatsScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_list)
	for id in all_ids():
		var row := Control.new()
		row.name = "Stat_" + id
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		_list.add_child(row)
		_rows[id] = row
		var nm := CardTokens.label(stat_name(id), CardTokens.FONT_BUILD_READ, CardTokens.HUB_INK, 1.0, 0, "medium")
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(nm)
		_row_name[id] = nm
		var v := CardTokens.label("", CardTokens.FONT_BUILD_READ, CardTokens.HUB_INK, 1.0, 0, "display")
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v)
		_row_value[id] = v
		if id.begins_with("element_"):
			row.draw.connect(_draw_element_mark.bind(row, id.trim_prefix("element_")))
	_message = CardTokens.label("", CardTokens.FONT_BUILD_READ, CardTokens.BUILD_BAD, 1.0, 0, "medium")
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.visible = false
	add_child(_message)


## Every stat id in display order.
static func all_ids() -> Array:
	var out: Array = []
	out.append_array(CardStats.HEADER)
	out.append_array(CardStats.GROUP_A)
	out.append_array(CardStats.GROUP_B)
	out.append_array(CardStats.group_c())
	return out


# ================================================================== API
func open_card(class_id: String) -> void:
	card = class_id
	refresh()


## Re-reads the card's stats from the profile (equip, build and card changes all land here).
func refresh() -> void:
	if card.is_empty() or _scroll == null:
		return
	var p = GameState.profile if GameState.ensure_profile() else null
	data = CardStats.of(p, GameState.item_rules, GameState.camp_data, card)
	_refresh_rows()


## The total of stat `id` as the screen shows it (tests compare it with the fight).
func total_of(id: String) -> float:
	return float(data.get("stats", {}).get(id, {}).get("total", 0.0))


## The crit chance cap (data/build/rules.json damage.crit_rate_max) of the shown card.
func cap() -> float:
	return float(data.get("crit_cap", 100.0))


# ================================================================== layout
func layout_in(rect: Rect2, s: float, phone: bool) -> void:
	position = rect.position
	size = rect.size
	_s = s
	_phone = phone
	_scroll.position = Vector2.ZERO
	_scroll.size = size
	_message.position = Vector2.ZERO
	_message.size = Vector2(size.x, size.y * 0.3)
	_layout_list(size.x - CardTokens.BUILD_GAP * s)
	_refresh_rows()


func _px(token: int, floor_px: int) -> int:
	return maxi(maxi(int(round(token * _s)), floor_px), CardTokens.FONT_MIN)


func _row_h() -> float:
	var tap := CardTokens.BUILD_TAP * _s * (1.0 if _phone else CardTokens.STATS_ROW_K)
	return maxf(tap, float(_px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR)) * 1.7)


## Rows top to bottom; two columns (the first half left) when the screen is not a phone and each column gets
## STATS_TWO_COL_MIN.
func _layout_list(w: float) -> void:
	var gap := CardTokens.BUILD_GAP * _s
	var row_h := _row_h()
	var ids := all_ids()
	var two := not _phone and w >= CardTokens.STATS_TWO_COL_MIN * _s * 2.0 + gap * 2.0
	var cols := 2 if two else 1
	var col_w := (w - gap * 2.0 * float(cols - 1)) / float(cols)
	var per_col := ceili(float(ids.size()) / float(cols))
	if two:  # desktop: the whole list fits the tab without scrolling (rows shrink, never under the 44 px floor)
		row_h = maxf(minf(row_h, (size.y - gap * 0.5 * float(per_col)) / float(per_col)), maxf(44.0, float(_px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR)) * 1.4))
	var bottom := 0.0
	for i in ids.size():
		var c := i / per_col
		var r := i % per_col
		var row: Control = _rows[ids[i]]
		row.position = Vector2(c * (col_w + gap * 2.0), r * (row_h + gap * 0.5))
		row.size = Vector2(col_w, row_h)
		CarvedLook.inset(row, _s)
		bottom = maxf(bottom, row.position.y + row_h)
	_list.custom_minimum_size = Vector2(w, bottom + gap * 0.5)
	_list.size = _list.custom_minimum_size


# ================================================================== data -> picture
func _refresh_rows() -> void:
	if _rows.is_empty():
		return
	var s := _s
	var ok := bool(data.get("ok", false))
	_message.visible = not ok and not data.is_empty()
	_scroll.visible = ok or data.is_empty()
	if _message.visible:
		var key := "stats_error_" + str(data.get("error", "no_card"))
		_message.text = CardTokens.t(key if CardTokens.STRINGS_BUILD.has(key) else "stats_error_no_card")
		CardTokens.hub_text(_message, CardTokens.FONT_MIN, CardTokens.BUILD_BAD, 1.0, 0, "medium")
		CardTokens.set_font_px(_message, _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR))
	var stats: Dictionary = data.get("stats", {})
	var read_px := _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR)
	for id in _rows:
		var row: Control = _rows[id]
		var e: Dictionary = stats.get(id, {})
		var total := float(e.get("total", 0.0))
		var nm: Label = _row_name[id]
		var v: Label = _row_value[id]
		var inset := row.size.y * (0.95 if id.begins_with("element_") else 0.3)
		var dim := e.is_empty() or absf(total) < 0.0005
		var color := CardTokens.HUB_TAB_IDLE if dim else CardTokens.HUB_INK
		v.text = shown_value(id, total, cap()) if not e.is_empty() else "-"
		v.size = Vector2(row.size.x * (0.46 if wasted(id, total, cap()) > 0.0 else 0.36), row.size.y)
		v.position = Vector2(row.size.x - v.size.x - row.size.y * 0.3, 0.0)
		nm.position = Vector2(inset, 0.0)
		nm.size = Vector2(maxf(v.position.x - inset - 4.0 * s, 10.0), row.size.y)
		nm.text = stat_name(id)
		CardTokens.hub_fit(nm, nm.text, CardTokens.FONT_BUILD_READ, nm.size.x, color, s, 0, "medium")
		CardTokens.set_font_px(nm, mini(read_px, nm.get_theme_font_size("font_size")))
		CardTokens.hub_fit(v, v.text, CardTokens.FONT_BUILD_READ, v.size.x, color, s, 0, "display")
		CardTokens.set_font_px(v, mini(read_px, v.get_theme_font_size("font_size")))
		row.queue_redraw()


func _draw_element_mark(row: Control, el: String) -> void:
	var h := row.size.y * 0.5
	var c := Vector2(h * 0.95, row.size.y * 0.5)
	var outer := h * 0.62
	var inner := h * 0.46
	row.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -outer), c + Vector2(outer, 0), c + Vector2(0, outer), c + Vector2(-outer, 0)]), CardTokens.BUILD_LABEL_OUTLINE)
	row.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -inner), c + Vector2(inner, 0), c + Vector2(0, inner), c + Vector2(-inner, 0)]), CardTokens.BUILD_ELEMENT.get(el, CardTokens.BUILD_NEUTRAL))


# ================================================================== words
static func stat_name(id: String) -> String:
	if id.begins_with("element_"):
		return CardTokens.t("build_element_" + id.trim_prefix("element_"))
	return CardTokens.t("stats_stat_" + id)


static func _num(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return str(int(roundf(v)))
	return str(snappedf(v, 0.1))


## "89%" / "164" for stat `id`.
static func value_text(id: String, v: float) -> String:
	var pct := CardStats.PCT_STATS.has(id) or id.begins_with("element_")
	return _num(v) + ("%" if pct else "")


## The part of stat `id` over the cap (crit rate only; 0 otherwise).
static func wasted(id: String, total: float, cap_value: float) -> float:
	return maxf(0.0, total - cap_value) if id == "crit_rate" else 0.0


## The value as shown: "100% (131)" for a crit rate over the cap (Boss 2026-12-11: the capped value, the raw total in
## brackets), else value_text.
static func shown_value(id: String, total: float, cap_value: float) -> String:
	if wasted(id, total, cap_value) > 0.0:
		return "%s (%s)" % [value_text(id, cap_value), _num(total)]
	return value_text(id, total)
