extends "res://client/hub_service_panel.gd"
## Banner Press (Boss 2026-12-15). Two cosmetic boxes: Summoner outfits and Card looks.
## Display only. A pull is the server command gacha_pull; this screen never rolls or grants.
## The Card box is empty until its pool has entries (the command returns box_empty).
## Shards buy one chosen outfit of that box (command gacha_shard_exchange). The price is that outfit's
## rarity, read from Gacha.shard_offer (each item has cost and affordable). Owned outfits, and any the
## player cannot afford, stay disabled. Choosing one asks first, quoting that outfit's cost.
## Confirm sends the command, and the status line shows the server's answer.
## The diamonds-to-coins exchange stays a hidden stub while data/cosmetics/gacha.json keeps it off.

const Gacha := preload("res://logic/gacha.gd")
const ART_DIR := "res://art/ui/gacha/"
const STAMP_S := 0.8
const HOLD_S := 1.7

var current_box := "summoner"
var last_result: Dictionary = {}
var _tabs := {}
var _banner: Control
var _pull1: Button
var _pull10: Button
var _rates_button: Button
var _pity_label: Label
var _shard_label: Label
var _shard_button: Button
var _picker: Control
var _pending_id := ""
var _empty: Label
var _owned_scroll: ScrollContainer
var _owned: Control
var _sheet: Control
var _sheet_body: Label
var _reveal: Control
var _clip: Control
var _stamp: Panel
var _stamp_lip: ColorRect
var _sheet_card: Panel
var _card_art: TextureRect
var _name_plate: ColorRect
var _card_name: Label
var _card_note: Label
var _ring: Panel
var _summary: Label
var _summary_paper: Panel
var _exchange: Button
var _pulls: Array = []
var _index := 0
var _phase := ""
var _phase_t := 0.0
var _heard := -1
var _slide_sent := false
var _names := {}
var _outfit_ids: Array = []


func _init() -> void:
	service = "gacha"


func build() -> void:
	_load_names()
	for id in ["summoner", "card"]:
		var b := plate(CardTokens.t("gacha_tab_" + id), select_box.bind(id))
		b.name = "Tab_" + id
		body.add_child(b)
		_tabs[id] = b
	_banner = PressBanner.new()
	_banner.name = "Banner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_banner)
	_pull1 = _pull_button("gacha_pull_1", 1)
	_pull10 = _pull_button("gacha_pull_10", 10)
	_rates_button = plate(CardTokens.t("gacha_rates"), _toggle_rates)
	_rates_button.name = "RatesButton"
	body.add_child(_rates_button)
	_pity_label = _line("PityLabel")
	_shard_label = _line("ShardLabel")
	_shard_button = plate(CardTokens.t("gacha_shard_open") % Gacha.shard_cost(current_box), _toggle_picker)
	_shard_button.name = "ShardExchange"
	body.add_child(_shard_button)
	_build_picker()
	_empty = _line("BoxEmpty")
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_owned_scroll = ScrollContainer.new()
	_owned_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_owned_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	body.add_child(_owned_scroll)
	_owned = Control.new()
	_owned.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_owned_scroll.add_child(_owned)
	_sheet = Control.new()
	_sheet.name = "RatesSheet"
	_sheet.visible = false
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	body.add_child(_sheet)
	var paper := Panel.new()
	paper.name = "RatesPaper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(paper)
	_sheet_body = CardTokens.hub_label("", CardTokens.FONT_CHAR_LINE, CardTokens.HUB_INK, 1.0, 0, "medium")
	_sheet_body.name = "RatesBody"
	_sheet_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sheet_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_sheet.add_child(_sheet_body)
	var sheet_close := plate(CardTokens.t("close"), _toggle_rates)
	sheet_close.name = "RatesClose"
	_sheet.add_child(sheet_close)
	_exchange = Button.new()
	_exchange.name = "DiamondExchange"
	_exchange.visible = false
	_exchange.disabled = true
	_exchange.focus_mode = Control.FOCUS_NONE
	body.add_child(_exchange)
	_build_reveal()


func _pull_button(key: String, count: int) -> Button:
	var b := Button.new()
	b.name = "Pull%d" % count
	b.text = CardTokens.t(key)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(_pull.bind(count))
	body.add_child(b)
	return b


func _line(node_name: String) -> Label:
	var label := CardTokens.hub_label("", CardTokens.FONT_CHAR_LINE, CardTokens.HUB_INK, 1.0, 0, "medium")
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(label)
	return label


func _build_reveal() -> void:
	_reveal = Control.new()
	_reveal.name = "Reveal"
	_reveal.visible = false
	_reveal.mouse_filter = Control.MOUSE_FILTER_STOP
	_reveal.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			skip_reveal())
	add_child(_reveal)
	var shade := Panel.new()
	shade.name = "RevealShade"
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal.add_child(shade)
	CardTokens.panel(shade, CardTokens.hub_shade(CardTokens.HUB_DIM))
	_clip = Control.new()
	_clip.name = "PressClip"
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal.add_child(_clip)
	_sheet_card = Panel.new()
	_sheet_card.name = "ResultCard"
	_sheet_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_sheet_card)
	_card_art = TextureRect.new()
	_card_art.name = "ResultArt"
	_card_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_card.add_child(_card_art)
	_ring = Panel.new()
	_ring.name = "LegendaryRing"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.visible = false
	_sheet_card.add_child(_ring)
	_name_plate = ColorRect.new()
	_name_plate.color = CardTokens.HUB_PAPER
	_name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_card.add_child(_name_plate)
	_card_name = CardTokens.hub_label("", CardTokens.FONT_HUB_PANEL_TITLE, CardTokens.HUB_INK, 1.0)
	_card_name.name = "ResultName"
	_card_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sheet_card.add_child(_card_name)
	_card_note = CardTokens.hub_label("", CardTokens.FONT_CHAR_LINE, CardTokens.HUB_INK, 1.0, 0, "medium")
	_card_note.name = "ResultNote"
	_card_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sheet_card.add_child(_card_note)
	_stamp = Panel.new()
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal.add_child(_stamp)
	_stamp_lip = ColorRect.new()
	_stamp_lip.color = CardTokens.HUB_INK
	_stamp_lip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp.add_child(_stamp_lip)
	_summary_paper = Panel.new()
	_summary_paper.name = "SummaryPaper"
	_summary_paper.visible = false
	_summary_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal.add_child(_summary_paper)
	_summary = CardTokens.hub_label("", CardTokens.FONT_CHAR_LINE, CardTokens.HUB_INK, 1.0, 0, "medium")
	_summary.name = "PullSummary"
	_summary.visible = false
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.clip_text = true
	_reveal.add_child(_summary)


func layout_body(area: Vector2) -> void:
	var gap := CardTokens.SVC_PAD * s
	var tab_h := CardTokens.tap(56.0, phone) * s
	var tab_w := (area.x - gap) * 0.5
	var x := 0.0
	for id in ["summoner", "card"]:
		var b: Button = _tabs[id]
		b.position = Vector2(x, 0.0)
		b.size = Vector2(tab_w, tab_h)
		style_plate(b, id == current_box)
		x += tab_w + gap
	var y := tab_h + gap * 0.6
	var banner_h := clampf(area.y * (0.16 if phone else 0.22), (56.0 if phone else 72.0) * s, (110.0 if phone else 180.0) * s)
	_banner.position = Vector2(0.0, y)
	_banner.size = Vector2(area.x, banner_h)
	if _banner.has_method("set_box"):
		_banner.set_box(current_box)
	y += banner_h + gap * 0.5
	var btn_h := CardTokens.tap(64.0, phone) * s
	var btn_w := (area.x - gap) * 0.5
	_pull1.position = Vector2(0.0, y)
	_pull1.size = Vector2(btn_w, btn_h)
	_pull10.position = Vector2(btn_w + gap, y)
	_pull10.size = Vector2(btn_w, btn_h)
	for b in [_pull1, _pull10]:
		CarvedLook.plate_button(b, s)
		CardTokens.hub_fit(b, b.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(b.size), CardTokens.HUB_INK, s, 0, "display", phone)
		CardTokens.readable_disabled(b)
	y += btn_h + gap * 0.4
	var line_h := float(CardTokens.panel_font(CardTokens.FONT_CHAR_LINE, phone)) * s * 1.35
	var rates_w := minf(area.x * 0.34, 220.0 * s)
	_rates_button.position = Vector2(0.0, y)
	_rates_button.size = Vector2(rates_w, line_h * 1.3)
	style_plate(_rates_button, _sheet.visible)
	_pity_label.position = Vector2(rates_w + gap, y)
	_pity_label.size = Vector2(area.x - rates_w - gap, line_h * 1.3)
	y += line_h * 1.45
	var exchange_h := maxf(line_h, CardTokens.tap(52.0, phone) * s)
	_shard_label.position = Vector2(0.0, y + (exchange_h - line_h) * 0.5)
	_shard_label.size = Vector2(area.x * 0.40, line_h)
	_shard_button.position = Vector2(area.x * 0.42, y)
	_shard_button.size = Vector2(area.x * 0.58, exchange_h)
	CarvedLook.plate_button(_shard_button, s)
	CardTokens.hub_fit(_shard_button, _shard_button.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(_shard_button.size), CardTokens.HUB_INK, s, 0, "display", phone)
	CardTokens.readable_disabled(_shard_button)
	y += exchange_h + gap * 0.3
	_empty.position = Vector2(0.0, y)
	_empty.size = Vector2(area.x, line_h * 2.0)
	_owned_scroll.position = Vector2(0.0, y)
	_owned_scroll.size = Vector2(area.x, maxf(area.y - y, line_h))
	_sheet.position = Vector2.ZERO
	_sheet.size = area
	var paper: Panel = _sheet.get_node("RatesPaper")
	paper.position = Vector2.ZERO
	paper.size = area
	CardTokens.panel(paper, CardTokens.hub_paper(s))
	var close_b: Button = _sheet.get_node("RatesClose")
	close_b.size = Vector2(minf(area.x * 0.4, 240.0 * s), btn_h)
	close_b.position = Vector2((area.x - close_b.size.x) * 0.5, area.y - btn_h - gap)
	style_plate(close_b, true)
	_sheet_body.position = Vector2(gap, gap)
	_sheet_body.size = Vector2(area.x - gap * 2.0, close_b.position.y - gap * 2.0)
	_place_picker(area, btn_h, gap)
	_place_reveal()


func refresh() -> void:
	super.refresh()
	if _pity_label == null:
		return
	var p = _profile()
	var cfg := Gacha.config()
	var pity_at := int(cfg.get("pity_pulls", 60))
	var since := Gacha.pity(p, current_box) if p != null else 0
	_pity_label.text = CardTokens.t("gacha_pity") % [since, pity_at]
	_fit(_pity_label, CardTokens.FONT_CHAR_LINE)
	var n := Gacha.shards(p, current_box) if p != null else 0
	_shard_label.text = CardTokens.t("gacha_shards") % n
	_fit(_shard_label, CardTokens.FONT_CHAR_LINE)
	var offer: Dictionary = Gacha.shard_offer(p, current_box) if p != null else {}
	var price := Gacha.shard_cost(current_box)
	if not offer.is_empty():
		price = int(offer.get("cost", price))
	_shard_button.text = CardTokens.t("gacha_shard_open") % price
	var items: Array = offer.get("items", []) if not offer.is_empty() else []
	_shard_button.disabled = items.is_empty() or _reveal.visible
	_shard_button.tooltip_text = CardTokens.error_text("box_empty") if items.is_empty() else _shard_button.text
	if _picker != null and _picker.visible:
		_fill_picker(offer)
	var pool: Array = Gacha.pool(current_box)
	var empty := pool.is_empty()
	_empty.visible = empty
	_empty.text = CardTokens.t("gacha_empty") if empty else ""
	_fit(_empty, CardTokens.FONT_CHAR_LINE)
	_owned_scroll.visible = not empty
	if not empty:
		_fill_owned(p, pool)
	_apply_pull_buttons(p, empty)
	_fill_rates(cfg, since, pity_at)
	_place_reveal()


func currency_text(p) -> String:
	return "%s  %d" % [CardTokens.t("gacha_coins"), Gacha.coins(p)]


func select_box(id: String) -> void:
	if id != "summoner" and id != "card":
		return
	current_box = id
	_sheet.visible = false
	if _picker != null:
		_picker.visible = false
		_pending_id = ""
	if is_inside_tree():
		_layout()


func first_focus() -> Control:
	return _pull1 if _pull1 != null and not _pull1.disabled else _close


func _apply_pull_buttons(p, empty: bool) -> void:
	var have := Gacha.coins(p) if p != null else 0
	var cost := Gacha.cost()
	for pair in [[_pull1, 1], [_pull10, 10]]:
		var b: Button = pair[0]
		var count: int = pair[1]
		var reason := ""
		if empty:
			reason = "box_empty"
		elif have < cost * count:
			reason = "not_enough_coins"
		b.disabled = not reason.is_empty() or _reveal.visible
		b.tooltip_text = CardTokens.error_text(reason) if not reason.is_empty() else b.text


func _fill_owned(p, pool: Array) -> void:
	for child in _owned.get_children():
		child.free()
	var rows := _catalog(pool)
	if rows.is_empty() or _owned_scroll == null:
		return
	var gap := 8.0 * s
	var width := maxf(_owned_scroll.size.x, 1.0)
	var cols := rows.size()
	var cell_h := minf(maxf(_owned_scroll.size.y, 1.0), 300.0 * s)
	var cell_w := cell_h / 1.34
	var row_w := cell_w * float(cols) + gap * float(maxi(cols - 1, 0))
	if row_w > width:
		cell_w = (width - gap * float(maxi(cols - 1, 0))) / float(cols)
		cell_h = cell_w * 1.34
	var x0 := maxf((width - (cell_w * float(cols) + gap * float(maxi(cols - 1, 0)))) * 0.5, 0.0)
	var i := 0
	for entry in rows:
		if not entry is Dictionary:
			continue
		var id := str(entry.get("id", ""))
		var rarity := str(entry.get("rarity", ""))
		var have := _is_owned(p, id)
		var root := Control.new()
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.position = Vector2(x0 + float(i) * (cell_w + gap), 0.0)
		root.size = Vector2(cell_w, cell_h)
		root.tooltip_text = _item_name(id) if have else "?"
		var frame := Panel.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.position = Vector2.ZERO
		frame.size = root.size
		var edge: Color = _rarity_color(rarity) if have and not rarity.is_empty() else CardTokens.HUB_INK
		CardTokens.panel(frame, CardTokens.flat(CardTokens.HUB_PAPER, edge, 6.0, 8.0, s))
		root.add_child(frame)
		var art := TextureRect.new()
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var inset := 8.0 * s
		art.position = Vector2(inset, inset)
		art.size = root.size - Vector2(inset, inset) * 2.0
		art.texture = _portrait_tex(id)
		if not have:
			art.modulate = CardTokens.HUB_SILHOUETTE
		root.add_child(art)
		if not have:
			var mark := CardTokens.hub_label("?", CardTokens.FONT_HUB_PANEL_TITLE, CardTokens.HUB_CREAM, s, 3)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mark.position = Vector2.ZERO
			mark.size = root.size
			mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			root.add_child(mark)
			CardTokens.hub_fit(mark, "?", CardTokens.FONT_HUB_PANEL_TITLE, cell_w * 0.62, CardTokens.HUB_CREAM, s, 3, "display", phone)
			var cap := int(cell_h * 0.46)
			if mark.get_theme_font_size("font_size") > cap:
				CardTokens.set_font_px(mark, maxi(cap, 14))
		_owned.add_child(root)
		i += 1
	_owned.custom_minimum_size = Vector2(width, cell_h)
	_owned.size = _owned.custom_minimum_size


func _catalog(pool: Array) -> Array:
	var rarity_of := {}
	for entry in pool:
		if entry is Dictionary:
			rarity_of[str(entry.get("id", ""))] = str(entry.get("rarity", ""))
	if current_box == "summoner" and not _outfit_ids.is_empty():
		var out: Array = []
		for id in _outfit_ids:
			out.append({"id": str(id), "rarity": str(rarity_of.get(str(id), ""))})
		return out
	return pool


func _is_owned(p, id: String) -> bool:
	if p == null:
		return false
	if current_box == "summoner":
		return Gacha.summoner_outfits(p).has(id)
	return Gacha.owns(p, current_box, id)


func _portrait_tex(id: String) -> Texture2D:
	var path := ART_DIR + "portrait_%s.png" % id
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _fill_rates(cfg: Dictionary, since: int, pity_at: int) -> void:
	var lines: PackedStringArray = []
	lines.append(CardTokens.t("gacha_rates"))
	var rates: Dictionary = cfg.get("rates", {})
	for rarity in Gacha.rarities(cfg):
		var key := "rarity_" + str(rarity)
		var name := CardTokens.t(key) if CardTokens.STRINGS.has(key) else str(rarity)
		lines.append(CardTokens.t("gacha_rate_line") % [name, int(rates.get(rarity, 0))])
	lines.append(CardTokens.t("gacha_pity") % [since, pity_at])
	lines.append(CardTokens.t("gacha_pity_note"))
	_sheet_body.text = "\n".join(lines)
	_fit(_sheet_body, CardTokens.FONT_CHAR_LINE)


func _toggle_rates() -> void:
	_sheet.visible = not _sheet.visible
	_layout()


func _pull(count: int) -> void:
	if _busy or _reveal.visible:
		return
	var p = _profile()
	var empty := Gacha.pool(current_box).is_empty()
	var have := Gacha.coins(p) if p != null else 0
	if empty:
		say(CardTokens.error_text("box_empty"), false)
		return
	if have < Gacha.cost() * count:
		say(CardTokens.error_text("not_enough_coins"), false)
		return
	var result: Dictionary = await run({"type": "gacha_pull", "box": current_box, "count": count})
	if not result.get("ok", false):
		return
	last_result = result
	var pulls := _pulls_of(result)
	if pulls.is_empty():
		return
	start_reveal(pulls)


func _pulls_of(result: Dictionary) -> Array:
	if result.get("pulls") is Array:
		return result["pulls"]
	var inner = result.get("result", {})
	if inner is Dictionary and inner.get("pulls") is Array:
		return inner["pulls"]
	return []


## Plays the press. `pulls` is the server result, never a client roll.
func start_reveal(pulls: Array) -> void:
	_pulls = pulls
	_index = 0
	if _picker != null:
		_picker.visible = false
		_pending_id = ""
	_reveal.visible = true
	_summary.visible = false
	if _summary_paper != null:
		_summary_paper.visible = false
	_stamp.visible = true
	_heard = -1
	_slide_sent = false
	if reduced_motion:
		if pulls.size() > 1:
			_show_summary()
		else:
			_show_card(0)
			_phase = "hold"
		_apply_pull_buttons(_profile(), Gacha.pool(current_box).is_empty())
		return
	_fill_card(0)
	_phase = "stamp"
	_phase_t = 0.0
	_ui_sound("gacha_stamp")
	_place_press(0.0)
	_apply_pull_buttons(_profile(), Gacha.pool(current_box).is_empty())


func skip_reveal() -> void:
	if not _reveal.visible:
		return
	if _phase == "summary":
		_end_reveal()
		return
	if _phase == "stamp":
		_show_card(_index)
		_phase = "hold"
		_phase_t = 0.0
		return
	_index += 1
	if _index >= _pulls.size():
		if _pulls.size() > 1:
			_show_summary()
		else:
			_end_reveal()
		return
	_show_card(_index)
	_phase = "hold"
	_phase_t = 0.0


func reveal_tick(delta: float) -> void:
	if _phase != "stamp" and _phase != "hold":
		return
	if reduced_motion:
		return
	_phase_t += delta
	if _phase == "stamp":
		_place_press(clampf(_phase_t / STAMP_S, 0.0, 1.0))
		if not _slide_sent and _phase_t >= STAMP_S * 0.22:
			_slide_sent = true
			_ui_sound("gacha_slide")
		if _phase_t >= STAMP_S:
			_show_card(_index)
			_phase = "hold"
			_phase_t = 0.0
	elif _phase_t >= HOLD_S:
		skip_reveal()
	else:
		_place_flourish()


func _process(delta: float) -> void:
	reveal_tick(delta)


func _fill_card(index: int) -> void:
	if index < 0 or index >= _pulls.size():
		return
	var row: Dictionary = _pulls[index]
	var rarity := str(row.get("rarity", "common"))
	_summary.visible = false
	_summary_paper.visible = false
	_sheet_card.visible = true
	_stamp.visible = true
	var pulled := str(row.get("id", ""))
	_card_name.text = _item_name(pulled)
	_card_art.texture = _portrait_tex(pulled)
	if bool(row.get("new", false)):
		_card_note.text = CardTokens.t("gacha_new")
	else:
		_card_note.text = CardTokens.t("gacha_dup") % int(row.get("shards", 0))
	_ring.visible = rarity == "legendary"


func _ui_sound(action: String) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("play_ui"):
		audio.play_ui(action)


## Slide plus the rarity sting, once per card. Common has no sting. The first card's slide
## already played while the sheet came out; later cards have no stamp, so they slide here.
func _hear_card(index: int) -> void:
	if _heard == index:
		return
	_heard = index
	if not _slide_sent:
		_ui_sound("gacha_slide")
	_slide_sent = false
	var rarity := "common"
	if index >= 0 and index < _pulls.size():
		rarity = str(_pulls[index].get("rarity", "common"))
	if rarity == "legendary":
		_ui_sound("gacha_legendary")
	elif rarity == "rare":
		_ui_sound("gacha_rare")


func _show_card(index: int) -> void:
	_fill_card(index)
	_phase = "hold"
	_place_press(1.0)
	_fit_card()
	_hear_card(index)


func _show_summary() -> void:
	_phase = "summary"
	_sheet_card.visible = false
	_stamp.visible = false
	_summary_paper.visible = true
	_summary.visible = true
	var lines: PackedStringArray = [CardTokens.t("gacha_summary") % _pulls.size()]
	for i in _pulls.size():
		var row: Dictionary = _pulls[i]
		var note := CardTokens.t("gacha_new") if bool(row.get("new", false)) else CardTokens.t("gacha_dup") % int(row.get("shards", 0))
		lines.append("%d. %s  %s" % [i + 1, _item_name(str(row.get("id", ""))), note])
	_summary.text = "\n".join(lines)
	_place_reveal()


## A still of the press for screenshots. `at` is seconds into the stamp (0 = press up, STAMP_S = sheet out).
func show_pull_frame(pulls: Array, at: float) -> void:
	reduced_motion = false
	_pulls = pulls
	_index = 0
	_reveal.visible = true
	_summary.visible = false
	if at < STAMP_S:
		_fill_card(0)
		_phase = "stamp"
		_phase_t = at
		_place_press(clampf(at / STAMP_S, 0.0, 1.0))
	else:
		_show_card(0)
		_phase_t = at - STAMP_S
		_place_flourish()


func show_summary_frame(pulls: Array) -> void:
	_pulls = pulls
	_reveal.visible = true
	_show_summary()


func _end_reveal() -> void:
	_phase = ""
	_reveal.visible = false
	_summary.visible = false
	_summary_paper.visible = false
	_sheet_card.visible = false
	if is_inside_tree():
		refresh()


func close() -> void:
	_end_reveal()
	super.close()


func _place_reveal() -> void:
	if _reveal == null or _box == null:
		return
	_reveal.position = Vector2.ZERO
	_reveal.size = size
	var shade := _reveal.get_node_or_null("RevealShade") as Control
	if shade != null:
		shade.position = Vector2.ZERO
		shade.size = size
	if _summary.visible and _summary_paper != null:
		_place_summary()


## The ×10 page keeps every pull on its own line. The font shrinks to the page, not the other way around.
func _place_summary() -> void:
	var pad := 18.0 * s
	var rows := maxi(_summary.text.count("\n") + 1, 1)
	var paper_w := minf(size.x * 0.9, 960.0 * s)
	var text_w := maxf(paper_w - pad * 2.0, 1.0)
	var paper_h := maxf(size.y * 0.86, 120.0 * s)
	var inner_h := maxf(paper_h - pad * 2.0, 1.0)
	CardTokens.hub_fit(_summary, _summary.text, CardTokens.FONT_CHAR_LINE, text_w, CardTokens.HUB_INK, s, 0, "medium", phone)
	var fitted := maxi(_summary.get_theme_font_size("font_size"), 1)
	# 1.7 leaves room for the font's real line gap, so the last pull is not cut to "…".
	var height_px := int(floor(inner_h / (float(rows) * 1.7)))
	var px := mini(fitted, maxi(height_px, 14))
	CardTokens.set_font_px(_summary, px)
	_summary.clip_text = true
	_summary.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var paper_size := Vector2(paper_w, paper_h)
	_summary_paper.position = (size - paper_size) * 0.5
	_summary_paper.size = paper_size
	CardTokens.panel(_summary_paper, CardTokens.hub_paper(s))
	_summary.position = _summary_paper.position + Vector2(pad, pad)
	_summary.size = Vector2(text_w, inner_h)


func _place_press(along: float) -> void:
	_place_reveal()
	if _reveal == null or _clip == null:
		return
	var card_w := minf(size.x * 0.30, size.y * 0.40)
	var card_h := card_w * 1.38
	if card_h > size.y * 0.62:
		card_h = size.y * 0.62
		card_w = card_h / 1.38
	# The slot sits below centre so the plate has a long drop from the top of the screen.
	var slot := Vector2((size.x - card_w) * 0.5, (size.y - card_h) * 0.58)
	# The sheet stays top-aligned and the clip grows downward, so the portrait comes out from under the plate.
	var slide_t := clampf((along - 0.08) / 0.92, 0.0, 1.0)
	slide_t = slide_t * slide_t * (3.0 - 2.0 * slide_t)
	var shown := lerpf(card_h * 0.04, card_h, slide_t)
	_clip.position = slot
	_clip.size = Vector2(card_w, shown)
	_sheet_card.position = Vector2.ZERO
	_sheet_card.size = Vector2(card_w, card_h)
	var bar_h := maxf(48.0 * s, card_h * 0.18)
	var bar_w := card_w * 1.16
	_stamp.size = Vector2(bar_w, bar_h)
	var down_y := slot.y - bar_h * 0.62
	var up_y := 6.0 * s
	var press_t := clampf(along / 0.42, 0.0, 1.0)
	press_t = press_t * press_t * (3.0 - 2.0 * press_t)
	_stamp.position = Vector2((size.x - bar_w) * 0.5, lerpf(up_y, down_y, press_t))
	CardTokens.panel(_stamp, CardTokens.flat(CardTokens.HUB_PAPER_EDGE, CardTokens.HUB_INK, 3.0, 3.0, s))
	var lip_h := maxf(5.0 * s, bar_h * 0.2)
	_stamp_lip.position = Vector2(bar_w * 0.08, (bar_h - lip_h) * 0.55)
	_stamp_lip.size = Vector2(bar_w * 0.84, lip_h)
	_fit_card()


func _fit_card() -> void:
	if not _sheet_card.visible:
		return
	var rarity := "common"
	if _index >= 0 and _index < _pulls.size():
		rarity = str(_pulls[_index].get("rarity", "common"))
	var frame := 16.0 * s
	CardTokens.panel(_sheet_card, CardTokens.flat(CardTokens.HUB_PAPER, _rarity_color(rarity), 16.0, 10.0, s))
	var foot := _sheet_card.size.y * 0.24
	_card_art.position = Vector2(frame, frame)
	_card_art.size = Vector2(_sheet_card.size.x - frame * 2.0, maxf(_sheet_card.size.y - foot - frame, frame))
	_name_plate.position = Vector2(frame * 0.35, _sheet_card.size.y - foot)
	_name_plate.size = Vector2(_sheet_card.size.x - frame * 0.7, foot - frame * 0.35)
	var inset := frame * 0.45
	_ring.position = Vector2(inset, inset)
	_ring.size = _sheet_card.size - Vector2(inset, inset) * 2.0
	if _ring.visible:
		CardTokens.panel(_ring, CardTokens.ring(_rarity_color("legendary"), 3.0, 10.0, s))
	_card_name.position = _name_plate.position + Vector2(inset, inset * 0.2)
	_card_name.size = Vector2(_name_plate.size.x - inset * 2.0, foot * 0.46)
	_card_note.position = Vector2(_card_name.position.x, _card_name.position.y + _card_name.size.y)
	_card_note.size = Vector2(_card_name.size.x, foot * 0.38)
	CardTokens.hub_fit(_card_name, _card_name.text, CardTokens.FONT_HUB_PANEL_TITLE, _card_name.size.x, CardTokens.HUB_INK, s, 0, "display", phone)
	CardTokens.hub_fit(_card_note, _card_note.text, CardTokens.FONT_CHAR_LINE, _card_note.size.x, _rarity_color(rarity), s, 0, "medium", phone)
	_place_flourish()


func _place_flourish() -> void:
	if not _ring.visible:
		_sheet_card.scale = Vector2.ONE
		return
	var k := 1.0
	if _phase == "hold" and not reduced_motion:
		k = 1.0 + 0.04 * sin(_phase_t * 8.0)
	_sheet_card.scale = Vector2(k, k)
	_sheet_card.pivot_offset = _sheet_card.size * 0.5


func _fit(label: Label, token: int) -> void:
	if label == null:
		return
	CardTokens.hub_fit(label, label.text, token, maxf(label.size.x, 1.0), CardTokens.HUB_INK, s, 0, "medium", phone)


func _build_picker() -> void:
	_picker = Control.new()
	_picker.name = "ShardPicker"
	_picker.visible = false
	_picker.mouse_filter = Control.MOUSE_FILTER_STOP
	body.add_child(_picker)
	var paper := Panel.new()
	paper.name = "ShardPaper"
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(paper)
	var title := CardTokens.hub_label("", CardTokens.FONT_CHAR_LINE, CardTokens.HUB_INK, 1.0, 0, "medium")
	title.name = "ShardTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_picker.add_child(title)
	var list := Control.new()
	list.name = "ShardList"
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picker.add_child(list)
	var ask := CardTokens.hub_label("", CardTokens.FONT_CHAR_LINE, CardTokens.HUB_INK, 1.0, 0, "medium")
	ask.name = "ShardAsk"
	ask.visible = false
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_picker.add_child(ask)
	var yes := plate(CardTokens.t("gacha_shard_yes"), _exchange_confirm)
	yes.name = "ShardConfirm"
	yes.visible = false
	_picker.add_child(yes)
	var back := plate(CardTokens.t("gacha_shard_back"), _exchange_back)
	back.name = "ShardBack"
	back.visible = false
	_picker.add_child(back)
	var close := plate(CardTokens.t("close"), _toggle_picker)
	close.name = "ShardClose"
	_picker.add_child(close)


func _place_picker(area: Vector2, btn_h: float, gap: float) -> void:
	if _picker == null:
		return
	_picker.position = Vector2.ZERO
	_picker.size = area
	var paper: Panel = _picker.get_node("ShardPaper")
	paper.position = Vector2.ZERO
	paper.size = area
	CardTokens.panel(paper, CardTokens.hub_paper(s))
	var title: Label = _picker.get_node("ShardTitle")
	title.position = Vector2(gap, gap)
	title.size = Vector2(area.x - gap * 2.0, btn_h * 0.7)
	_fit(title, CardTokens.FONT_CHAR_LINE)
	var close: Button = _picker.get_node("ShardClose")
	close.size = Vector2(minf(area.x * 0.4, 240.0 * s), btn_h)
	close.position = Vector2((area.x - close.size.x) * 0.5, area.y - btn_h - gap)
	style_plate(close, true)
	var ask: Label = _picker.get_node("ShardAsk")
	var yes: Button = _picker.get_node("ShardConfirm")
	var back: Button = _picker.get_node("ShardBack")
	var showing := not _pending_id.is_empty()
	ask.visible = showing
	yes.visible = showing
	back.visible = showing
	var list_bottom := close.position.y
	if showing:
		var half := (area.x - gap * 3.0) * 0.5
		back.size = Vector2(half, btn_h)
		yes.size = Vector2(half, btn_h)
		back.position = Vector2(gap, close.position.y - btn_h - gap * 0.4)
		yes.position = Vector2(gap * 2.0 + half, back.position.y)
		style_plate(back, true)
		style_plate(yes, true)
		ask.position = Vector2(gap, back.position.y - btn_h * 0.8 - gap * 0.25)
		ask.size = Vector2(area.x - gap * 2.0, btn_h * 0.8)
		_fit(ask, CardTokens.FONT_CHAR_LINE)
		list_bottom = ask.position.y
	var list: Control = _picker.get_node("ShardList")
	list.position = Vector2(gap, title.position.y + title.size.y + gap * 0.4)
	list.size = Vector2(area.x - gap * 2.0, list_bottom - list.position.y - gap)
	var y := 0.0
	var row_h := maxf(btn_h * 0.85, CardTokens.tap(48.0, phone) * s)
	for child in list.get_children():
		if not child is Button:
			continue
		var b := child as Button
		b.position = Vector2(0.0, y)
		b.size = Vector2(list.size.x, row_h)
		style_plate(b, not b.disabled)
		if b.disabled:
			CardTokens.readable_disabled(b, CardTokens.HUB_SLOT_TEXT)
		y += row_h + gap * 0.35


func _toggle_picker() -> void:
	if _picker == null or (_shard_button.disabled and not _picker.visible):
		return
	_picker.visible = not _picker.visible
	if not _picker.visible:
		_pending_id = ""
	if _picker.visible:
		var p = _profile()
		var offer: Dictionary = Gacha.shard_offer(p, current_box) if p != null else {}
		_fill_picker(offer)
	if is_inside_tree():
		_layout()


func _exchange_label(item: Dictionary) -> String:
	var id := str(item.get("id", ""))
	var label := "%s · %s" % [_item_name(id), CardTokens.t("gacha_shard_open") % _item_cost(item, id)]
	if bool(item.get("owned", false)):
		label = "%s · %s" % [label, CardTokens.t("gacha_owned")]
	return label


func _item_cost(item: Dictionary, id: String) -> int:
	if typeof(item.get("cost")) in [TYPE_INT, TYPE_FLOAT]:
		return int(item.get("cost"))
	return Gacha.shard_cost(current_box, id)


func _row_disabled(item: Dictionary) -> bool:
	if bool(item.get("owned", false)):
		return true
	return not bool(item.get("affordable", false))


func _offer_item(offer: Dictionary, id: String) -> Dictionary:
	for item in offer.get("items", []):
		if item is Dictionary and str(item.get("id", "")) == id:
			return item
	return {}


## Updates the rows in place. refresh() runs from inside a buy, so freeing the pressed button here
## would drop the signal that is still on the stack. A new id list is the only time rows are rebuilt.
func _fill_picker(offer: Dictionary) -> void:
	if _picker == null:
		return
	var title: Label = _picker.get_node("ShardTitle")
	title.text = _shard_button.text
	var list: Control = _picker.get_node("ShardList")
	var wanted: Array = []
	for item in offer.get("items", []):
		if item is Dictionary and not str(item.get("id", "")).is_empty():
			wanted.append(item)
	var same := list.get_child_count() == wanted.size()
	if same:
		for i in wanted.size():
			var child := list.get_child(i)
			if not child is Button or str(child.name) != "Exchange_%s" % str(wanted[i].get("id", "")):
				same = false
				break
	if not same:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
		for item in wanted:
			var id := str(item.get("id", ""))
			var made := plate(_exchange_label(item), _exchange_ask.bind(id))
			made.name = "Exchange_%s" % id
			made.disabled = _row_disabled(item)
			list.add_child(made)
	else:
		for i in wanted.size():
			var row := list.get_child(i) as Button
			row.text = _exchange_label(wanted[i])
			row.disabled = _row_disabled(wanted[i])
	if is_inside_tree() and body != null:
		_place_picker(body.size, CardTokens.tap(64.0, phone) * s, CardTokens.SVC_PAD * s)


func _offer_now() -> Dictionary:
	var p = _profile()
	if p == null:
		return {}
	return Gacha.shard_offer(p, current_box)


func _exchange_ask(id: String) -> void:
	if _busy or _reveal.visible:
		return
	var offer := _offer_now()
	var item := _offer_item(offer, id)
	if bool(item.get("owned", false)):
		say(CardTokens.t("gacha_have_outfit"), false)
		return
	var price := _item_cost(item, id)
	if not bool(item.get("affordable", false)):
		say(CardTokens.error_text("not_enough_shards"), false)
		return
	_pending_id = id
	var ask: Label = _picker.get_node("ShardAsk")
	ask.text = CardTokens.t("gacha_shard_ask") % [price, _item_name(id)]
	if is_inside_tree() and body != null:
		_place_picker(body.size, CardTokens.tap(64.0, phone) * s, CardTokens.SVC_PAD * s)


func _exchange_back() -> void:
	_pending_id = ""
	if is_inside_tree() and body != null:
		_place_picker(body.size, CardTokens.tap(64.0, phone) * s, CardTokens.SVC_PAD * s)


func _exchange_confirm() -> void:
	if _busy or _pending_id.is_empty() or _reveal.visible:
		return
	var id := _pending_id
	_pending_id = ""
	var result: Dictionary = await run({"type": "gacha_shard_exchange", "box": current_box, "id": id})
	if is_inside_tree() and body != null:
		_place_picker(body.size, CardTokens.tap(64.0, phone) * s, CardTokens.SVC_PAD * s)
	if not result.get("ok", false):
		if str(result.get("error", "")) == "already_owned":
			say(CardTokens.t("gacha_have_outfit"), false)
		return
	say(CardTokens.t("gacha_exchanged") % _item_name(str(result.get("id", id))), true)


func _item_name(id: String) -> String:
	return str(_names.get(id, id.capitalize()))


func _load_names() -> void:
	_names = {}
	_outfit_ids = []
	var text := FileAccess.get_file_as_string(Gacha.SUMMONER_PATH) if FileAccess.file_exists(Gacha.SUMMONER_PATH) else ""
	var data = JSON.parse_string(text) if not text.is_empty() else null
	if not data is Dictionary:
		return
	for outfit in data.get("outfits", []):
		if outfit is Dictionary:
			var id := str(outfit.get("id", ""))
			_names[id] = str(outfit.get("name", id))
			if not id.is_empty():
				_outfit_ids.append(id)


func _rarity_color(rarity: String) -> Color:
	var axis: Dictionary = CardTokens.BUILD_AXIS
	if rarity == "rare":
		return axis["arcana"]
	if rarity == "legendary":
		return axis["grace"]
	return CardTokens.HUB_INK


class PressBanner extends TextureRect:
	const BANNERS := "res://art/ui/gacha/"
	var box_id := ""

	func _init() -> void:
		expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_box(id: String) -> void:
		if id == box_id and texture != null:
			return
		box_id = id
		var path := BANNERS + "banner_%s.png" % id
		texture = load(path) as Texture2D if ResourceLoader.exists(path) else null
