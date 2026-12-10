extends Control
## The character screen's Stats tab (Boss 2026-12-11): the card's FINAL fight stats and, for the tapped stat, where it
## comes from. Content = the damage model's three pairs (logic/build/damage.gd):
##   A  Pierce & Crit  : PENETRATION, crit rate %, crit damage %
##   B  Damage bonus   : damage bonus %, flat damage
##   C  Element damage : element damage % per element (data/build/rules.json types: neutral, fire, frost, storm, blight)
## with a compact header row HP / ATK / MATK / DEF / MDEF. Left: the stat rows (scroll when the screen is short; two
## columns when there is room). Right: the breakdown of the chosen stat (every source with its number, then the lines
## that only count on some hits, which are NOT in the total).
## Display only: every number comes from logic/build/card_stats.gd (the same code a real fight builds its hero with);
## words and look from client/card_tokens.gd. Touch first: every row is a tap target (>= 44 px on a phone).

const CardTokens := preload("res://client/card_tokens.gd")
const CarvedLook := preload("res://client/carved_look.gd")
const HubLook := preload("res://client/hub_look.gd")
const CardStats := preload("res://logic/build/card_stats.gd")
const CardBuild := preload("res://logic/build/card_build.gd")
const BossCards := preload("res://logic/boss_cards.gd")

var card := ""
var sel := "crit_rate"  ## the stat whose breakdown shows
var data: Dictionary = {}  ## CardStats.of result
var _s := 1.0
var _phone := false

var _scroll: ScrollContainer
var _list: Control
var _rows := {}  ## stat id -> Button
var _row_name := {}  ## stat id -> Label
var _row_value := {}  ## stat id -> Label
var _groups := {}  ## "a" | "b" | "c" -> {back: Control, title: Label, sub: Label}
var _detail_box: Control
var _detail_title: Label
var _detail_total: Label
var _detail_scroll: ScrollContainer
var _detail_body: Label
var _side_w := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll = ScrollContainer.new()
	_scroll.name = "StatsScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_list)
	for g in ["a", "b", "c"]:
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_list.add_child(back)
		var title := CardTokens.label(CardTokens.t("stats_group_" + g), CardTokens.FONT_BUILD_READ_TITLE, CardTokens.HUB_INK, 1.0, 0, "display")
		title.clip_text = true
		_list.add_child(title)
		var sub := CardTokens.label(CardTokens.t("stats_group_%s_sub" % g), CardTokens.FONT_BUILD_READ_HEAD, CardTokens.HUB_SUBTEXT, 1.0, 0, "medium")
		sub.clip_text = true
		sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_list.add_child(sub)
		_groups[g] = {"back": back, "title": title, "sub": sub}
	for id in _all_ids():
		var b := Button.new()
		b.name = "Stat_" + id
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(select_stat.bind(id))
		_list.add_child(b)
		_rows[id] = b
		var nm := CardTokens.label(stat_name(id), CardTokens.FONT_BUILD_READ, CardTokens.HUB_INK, 1.0, 0, "medium")
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_child(nm)
		_row_name[id] = nm
		var v := CardTokens.label("", CardTokens.FONT_BUILD_READ, CardTokens.HUB_INK, 1.0, 0, "display")
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_child(v)
		_row_value[id] = v
		if id.begins_with("element_"):
			b.draw.connect(_draw_element_mark.bind(b, id.trim_prefix("element_")))
	_detail_box = Control.new()
	_detail_box.name = "StatsDetail"
	_detail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_box.clip_contents = true
	add_child(_detail_box)
	_detail_title = CardTokens.label("", CardTokens.FONT_BUILD_READ_TITLE, CardTokens.HUB_INK, 1.0, 0, "display")
	_detail_box.add_child(_detail_title)
	_detail_total = CardTokens.label("", CardTokens.FONT_BUILD_READ_HEAD, CardTokens.HUB_SUBTEXT, 1.0, 0, "medium")
	_detail_box.add_child(_detail_total)
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_box.add_child(_detail_scroll)
	_detail_body = CardTokens.label("", CardTokens.FONT_BUILD_READ, CardTokens.HUB_INK, 1.0, 0, "medium")
	_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.add_child(_detail_body)


## Header + A + B + C stat ids in display order.
static func _all_ids() -> Array:
	var out: Array = []
	out.append_array(CardStats.HEADER)
	out.append_array(CardStats.GROUP_A)
	out.append_array(CardStats.GROUP_B)
	out.append_array(CardStats.group_c())
	return out


static func _group_ids(g: String) -> Array:
	match g:
		"a":
			return CardStats.GROUP_A.duplicate()
		"b":
			return CardStats.GROUP_B.duplicate()
	return CardStats.group_c()


# ================================================================== API
func open_card(class_id: String) -> void:
	card = class_id
	refresh()


## Re-reads the card's stats from the profile (equip, build and card changes all land here).
func refresh() -> void:
	if card.is_empty() or _detail_box == null:
		return
	var p = GameState.profile if GameState.ensure_profile() else null
	data = CardStats.of(p, GameState.item_rules, GameState.camp_data, card)
	_refresh_rows()
	_refresh_detail()


func select_stat(id: String) -> void:
	sel = id
	_refresh_rows()
	_refresh_detail()


## The total of stat `id` as the screen shows it (tests compare it with the fight).
func total_of(id: String) -> float:
	return float(data.get("stats", {}).get(id, {}).get("total", 0.0))


# ================================================================== layout
func layout_in(rect: Rect2, s: float, phone: bool) -> void:
	position = rect.position
	size = rect.size
	_s = s
	_phone = phone
	var gap := CardTokens.BUILD_GAP * s
	_side_w = minf((CardTokens.BUILD_SIDE_W_PHONE if phone else CardTokens.BUILD_SIDE_W) * s, size.x * 0.48)
	var main_w := size.x - _side_w - gap
	_scroll.position = Vector2.ZERO
	_scroll.size = Vector2(main_w, size.y)
	_detail_box.position = Vector2(main_w + gap, 0.0)
	_detail_box.size = Vector2(_side_w, size.y)
	CarvedLook.inset(_detail_box, s)
	_layout_list(main_w - gap * 0.5)
	_refresh_rows()
	_refresh_detail()


func _px(token: int, floor_px: int) -> int:
	return maxi(maxi(int(round(token * _s)), floor_px), CardTokens.FONT_MIN)


func _row_h() -> float:
	var tap := CardTokens.BUILD_TAP * _s * (1.0 if _phone else CardTokens.STATS_ROW_K)
	return maxf(tap, float(_px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR)) * 1.7)


func _layout_list(w: float) -> void:
	var s := _s
	var gap := CardTokens.BUILD_GAP * s
	var row_h := _row_h()
	# header: HP / ATK / MATK / DEF / MDEF chips in one row
	var n := CardStats.HEADER.size()
	var chip_w := (w - gap * 0.5 * float(n - 1)) / float(n)
	var per_row := n
	if chip_w < _header_need():  # too narrow for "MDEF 20.3" on one chip: 3 + 2 chips on two rows
		per_row = 3
		chip_w = (w - gap * 0.5 * float(per_row - 1)) / float(per_row)
	for i in n:
		var b: Button = _rows[CardStats.HEADER[i]]
		b.position = Vector2((i % per_row) * (chip_w + gap * 0.5), (i / per_row) * (row_h + gap * 0.5))
		b.size = Vector2(chip_w, row_h)
	var y0 := ceilf(float(n) / float(per_row)) * (row_h + gap * 0.5) + gap * 0.5
	var two := w >= CardTokens.STATS_TWO_COL_MIN * s * 2.0 + gap
	var col_w := (w - gap) * 0.5 if two else w
	var cols: Array = [["a", "b"], ["c"]] if two else [["a", "b", "c"]]
	var bottom := y0
	for c in cols.size():
		var x := c * (col_w + gap)
		var y := y0
		for g in cols[c]:
			y = _layout_group(g, x, y, col_w, row_h) + gap
		bottom = maxf(bottom, y)
	_list.custom_minimum_size = Vector2(w, bottom)
	_list.size = _list.custom_minimum_size


## Screen px a header chip needs for its widest "name value" at the reading size.
func _header_need() -> float:
	var px := _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR)
	var f := HubLook.font_of("medium")
	var need := 0.0
	for id in CardStats.HEADER:
		var t := stat_name(id) + "  " + value_text(id, float(data.get("stats", {}).get(id, {}).get("total", 0.0)))
		need = maxf(need, f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if f != null else px * t.length() * 0.6)
	return need + _row_h() * 0.5


## Lays group `g` at (x, y) `w` wide; returns its bottom.
func _layout_group(g: String, x: float, y: float, w: float, row_h: float) -> float:
	var s := _s
	var pad := CardTokens.BUILD_GAP * s * 0.6
	var parts: Dictionary = _groups[g]
	var title_px := _px(CardTokens.FONT_BUILD_READ_TITLE, CardTokens.FONT_BUILD_READ_TITLE_FLOOR)
	var head_px := _px(CardTokens.FONT_BUILD_READ_HEAD, CardTokens.FONT_BUILD_READ_HEAD_FLOOR)
	var title: Label = parts["title"]
	# one line: the letter, then the plain-language subtitle beside it
	var letter_w := HubLook.font_of("display").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x + pad
	title.position = Vector2(x + pad * 1.4, y + pad * 0.4)
	title.size = Vector2(letter_w, title_px * 1.25)
	CardTokens.hub_text(title, CardTokens.FONT_MIN, CardTokens.HUB_INK, 1.0, 0, "display")
	CardTokens.set_font_px(title, title_px)
	var sub: Label = parts["sub"]
	sub.position = Vector2(title.position.x + letter_w, title.position.y)
	sub.size = Vector2(maxf(w - pad * 2.4 - letter_w, 10.0), title.size.y)
	CardTokens.hub_fit(sub, sub.text, CardTokens.FONT_BUILD_READ_HEAD, sub.size.x, CardTokens.HUB_SUBTEXT, 1.0, 0, "medium")
	CardTokens.set_font_px(sub, mini(head_px, _font_px_of(sub)))
	var ry := title.position.y + title.size.y + pad * 0.2
	for id in _group_ids(g):
		var b: Button = _rows[id]
		b.position = Vector2(x + pad, ry)
		b.size = Vector2(w - pad * 2.0, row_h)
		ry += row_h + pad * 0.4
	var back: Control = parts["back"]
	back.position = Vector2(x, y)
	back.size = Vector2(w, ry - y + pad * 0.4)
	CarvedLook.inset(back, s, CarvedLook.TINT_IDLE)
	return ry + pad * 0.4


func _font_px_of(l: Control) -> int:
	return l.get_theme_font_size("font_size")


# ================================================================== data -> picture
func _refresh_rows() -> void:
	if _rows.is_empty():
		return
	var s := _s
	var stats: Dictionary = data.get("stats", {})
	var read_px := _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR)
	for id in _rows:
		var b: Button = _rows[id]
		var on: bool = id == sel
		CarvedLook.chip_button(b, s, on)
		var header: bool = CardStats.HEADER.has(id)
		var e: Dictionary = stats.get(id, {})
		var total := float(e.get("total", 0.0))
		var value: String = value_text(id, total) if not e.is_empty() else "-"
		var nm: Label = _row_name[id]
		var v: Label = _row_value[id]
		var inset := b.size.y * (0.95 if id.begins_with("element_") else 0.25)
		var dim := e.is_empty() or (absf(total) < 0.0005 and not header)
		var color := CardTokens.HUB_TAB_IDLE if dim else CardTokens.HUB_INK
		if header:  # one line: "HP 1250", name in the medium face, number in the display face
			nm.position = Vector2(b.size.y * 0.2, 0.0)
			nm.size = Vector2(b.size.x * 0.42, b.size.y)
			v.position = Vector2(b.size.x * 0.4, 0.0)
			v.size = Vector2(b.size.x * 0.6 - b.size.y * 0.2, b.size.y)
		else:
			v.size = Vector2(b.size.x * 0.34, b.size.y)
			v.position = Vector2(b.size.x - v.size.x - b.size.y * 0.25, 0.0)
			nm.position = Vector2(inset, 0.0)
			nm.size = Vector2(maxf(v.position.x - inset - 4.0 * s, 10.0), b.size.y)
		nm.text = stat_name(id)
		v.text = value
		CardTokens.hub_fit(nm, nm.text, CardTokens.FONT_BUILD_READ, nm.size.x, color, s, 0, "medium")
		CardTokens.set_font_px(nm, mini(read_px, _font_px_of(nm)))
		CardTokens.hub_fit(v, v.text, CardTokens.FONT_BUILD_READ, v.size.x, color, s, 0, "display")
		CardTokens.set_font_px(v, mini(read_px, _font_px_of(v)))
		b.tooltip_text = stat_name(id)
		b.queue_redraw()


func _draw_element_mark(b: Button, el: String) -> void:
	var h := b.size.y * 0.5
	var c := Vector2(h * 0.95, b.size.y * 0.5)
	var outer := h * 0.62
	var inner := h * 0.46
	b.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -outer), c + Vector2(outer, 0), c + Vector2(0, outer), c + Vector2(-outer, 0)]), CardTokens.BUILD_LABEL_OUTLINE)
	b.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -inner), c + Vector2(inner, 0), c + Vector2(0, inner), c + Vector2(-inner, 0)]), CardTokens.BUILD_ELEMENT.get(el, CardTokens.BUILD_NEUTRAL))


func _refresh_detail() -> void:
	if _detail_box == null or _detail_box.size.x <= 1.0:
		return
	var s := _s
	var pad := 12.0 * s
	var w := _detail_box.size.x - pad * 2.0
	var lines: Array = []
	var title := stat_name(sel)
	if sel.begins_with("element_"):
		title = "%s: %s" % [CardTokens.t("stats_group_c_sub"), title]
	var total_line := ""
	if not bool(data.get("ok", false)):
		title = CardTokens.t("tab_stats")
		lines.append(CardTokens.t("stats_error_" + str(data.get("error", "no_card"))) if CardTokens.STRINGS_BUILD.has("stats_error_" + str(data.get("error", ""))) else CardTokens.t("stats_error_no_card"))
	else:
		var e: Dictionary = data["stats"].get(sel, {})
		var total := float(e.get("total", 0.0))
		total_line = CardTokens.t("stats_total") % value_text(sel, total)
		var sources: Array = e.get("sources", [])
		if sel == "crit_rate" and total > float(data.get("crit_cap", 100.0)):
			lines.append(CardTokens.t("stats_crit_cap") % _num(float(data.get("crit_cap", 100.0))))
			lines.append("")
		if sources.is_empty():
			lines.append(CardTokens.t("stats_none_element" if sel.begins_with("element_") else "stats_none"))
		else:
			lines.append(CardTokens.t("stats_from"))
			for x in sources:
				lines.append(source_line(sel, x))
		var sit: Array = e.get("situational", [])
		if not sit.is_empty():
			lines.append("")
			lines.append(CardTokens.t("stats_situational"))
			for x in sit:
				lines.append(source_line(sel, x) + _condition(x))
	var title_px := _px(CardTokens.FONT_BUILD_READ_TITLE, CardTokens.FONT_BUILD_READ_TITLE_FLOOR)
	var head_px := _px(CardTokens.FONT_BUILD_READ_HEAD, CardTokens.FONT_BUILD_READ_HEAD_FLOOR)
	var y := pad * 0.4
	var fit: Dictionary = HubLook.fit_text(title, title_px, w, 1.0, 2, "display")
	_detail_title.text = fit["text"]
	CardTokens.hub_text(_detail_title, CardTokens.FONT_MIN, CardTokens.HUB_INK, 1.0, 0, "display")
	CardTokens.set_font_px(_detail_title, int(fit["px"]))
	var th := float(int(fit["lines"])) * HubLook.font_of("display").get_height(int(fit["px"]))
	_detail_title.position = Vector2(pad, y)
	_detail_title.size = Vector2(w, th)
	y += th
	_detail_total.text = total_line
	CardTokens.hub_text(_detail_total, CardTokens.FONT_MIN, CardTokens.HUB_SUBTEXT, 1.0, 0, "display")
	CardTokens.set_font_px(_detail_total, head_px)
	_detail_total.visible = not total_line.is_empty()
	var tl := head_px * 1.35 if _detail_total.visible else 0.0
	_detail_total.position = Vector2(pad, y)
	_detail_total.size = Vector2(w, tl)
	y += tl + 6.0 * s
	_detail_scroll.position = Vector2(pad, y)
	_detail_scroll.size = Vector2(w, maxf(_detail_box.size.y - y - pad * 0.5, 10.0))
	_detail_body.custom_minimum_size = Vector2(w - 10.0 * s, 0.0)
	_detail_body.text = "\n".join(lines)
	CardTokens.hub_text(_detail_body, CardTokens.FONT_MIN, CardTokens.HUB_INK, 1.0, 0, "medium")
	CardTokens.set_font_px(_detail_body, _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR))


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


## "+22.3%  Earring · Chief's War Earring" for one source `x` of stat `id`.
static func source_line(id: String, x: Dictionary) -> String:
	var v := float(x.get("value", 0.0))
	var num := ("+" if v >= 0.0 else "-") + value_text(id, absf(v))
	return "%s  %s" % [num, source_name(x)]


static func source_name(x: Dictionary) -> String:
	var th := CardTokens.language == "th"
	match str(x.get("kind", "")):
		"base":
			return CardTokens.t("stats_src_base")
		"item":
			var slot := CardTokens.slot_name(str(x.get("slot", "")))
			var rules = GameState.item_rules
			var entry: Dictionary = rules.catalog.entry(str(x.get("item_id", ""))) if rules != null else {}
			var nm := str(entry.get("name_th" if th else "name", entry.get("name", "")))
			return slot if nm.is_empty() else "%s · %s" % [slot, nm]
		"set":
			return CardTokens.t("stats_src_set")
		"boss_set":
			return CardTokens.t("stats_src_boss_set")
		"card":
			var c: Dictionary = BossCards.entries_all().get(str(x.get("card", "")), {})
			return CardTokens.t("stats_src_card") % str(c.get("name_th" if th else "name", c.get("name", x.get("card", ""))))
		"card_pct":
			var names: Array = (x.get("cards", []) as Array).map(func(id):
				var c: Dictionary = BossCards.entries_all().get(str(id), {})
				return str(c.get("name_th" if th else "name", c.get("name", id))))
			return CardTokens.t("stats_src_card") % ", ".join(names)
		"camp":
			var camp = GameState.camp_data
			for skill in camp.skills if camp != null else []:
				if str(skill.get("id", "")) == str(x.get("skill", "")):
					return CardTokens.t("stats_src_camp") % str(skill.get("name", ""))
			return CardTokens.t("stats_src_camp") % str(x.get("skill", ""))
		"class":
			return CardTokens.t("stats_src_class_solo" if bool(x.get("solo", false)) else "stats_src_class") % str(x.get("name", ""))
		"tree":
			return CardTokens.t("stats_src_tree")
		"node":
			var n: Dictionary = CardBuild.content().data.nodes.get(str(x.get("node", "")), {})
			return CardTokens.t("stats_src_node") % str(n.get("name", x.get("node", "")))
		"attr":
			return CardTokens.t("stats_src_attr") % [CardTokens.t("build_attr_" + str(x.get("attr", ""))), int(x.get("points", 0))]
		"share":
			return CardTokens.t("stats_src_share")
		"skill":
			return CardTokens.t("stats_src_skill") % str(CardBuild.content().skills.get(str(x.get("skill", "")), {}).get("name", x.get("skill", "")))
	return str(x.get("kind", ""))


## " (heavy hits)" / " (while guarding)" / " (vs hexed)": when a situational line counts.
static func _condition(x: Dictionary) -> String:
	var parts: Array = []
	if x.has("tags"):
		parts.append(CardTokens.t("stats_when_tags") % ", ".join(x["tags"]))
	if x.has("while"):
		parts.append(CardTokens.t("stats_when_while") % ", ".join(x["while"]))
	if x.has("against"):
		parts.append(CardTokens.t("stats_when_against") % ", ".join(x["against"]))
	if x.has("kit"):
		parts.append(CardTokens.t("stats_when_kit") % ", ".join(x["kit"]))
	if str(x.get("kind", "")) == "skill":
		parts.append(CardTokens.t("stats_when_skill"))
	return "" if parts.is_empty() else " (%s)" % "; ".join(parts)
