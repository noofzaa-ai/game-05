extends Control
## Boss album; keeps the hub's live portraits, foil and touch tilt.
const InkUi := preload("res://client/ink_ui.gd")
const T := preload("res://client/card_tokens.gd")
const Look := preload("res://client/carved_look.gd")
const Cards := preload("res://logic/boss_cards.gd")
const Zones := preload("res://logic/world_zones.gd")
signal closed()
signal socket_requested(item_id: String, boss_card: String)
signal unsocket_requested(item_id: String, boss_card: String)
var profile
var socket_item
var heading := ""
var revealed_ids := {}  ## Trusted loot summary while the account refresh is in flight.
var cards: Array = []
var detail_card: Control
var _board: Panel
var _ribbon: Control
var _title: Label
var _close: Button
var _grid: Control
var _detail: Control
var _info: VBoxContainer
var _action: Button
var _burst: Control
var _labels: Array[Label] = []
var _entries: Dictionary = {}
const ZONE_IDS := ["goblin_base", "pyramid", "orc_camp", "elder_tree"]
var selected_zone := "goblin_base"
var _tabs: HBoxContainer
var _scroll: ScrollContainer
var _info_scroll: ScrollContainer
var _previous: Button
var _next: Button

func album_ids(zone_id: String) -> Array:
	var ids: Array = _entries.keys().filter(func(id): return str(_entries[id].zone) == zone_id)
	ids.sort_custom(func(a, b): return _rank(_entries[a]) < _rank(_entries[b]))
	return ids

func _rank(entry: Dictionary) -> int:
	return 0 if str(entry.get("tier", "gold")) == "gold" else (1 if str(entry.get("rank", "")) == "miniboss" else 2)

func select_zone(zone_id: String) -> void:
	if zone_id not in ZONE_IDS: return
	selected_zone = zone_id
	if _scroll != null:
		_scroll.scroll_horizontal = 0
		_scroll.scroll_vertical = 0
	_layout()

func _configure_card(card, entry: Dictionary) -> void:
	card.boss_id = str(entry.get("monster", entry.get("boss", "")))
	card.card_tier = str(entry.get("tier", "gold"))
	card.card_zone = str(entry.zone)

## Local presentation adapter: class cards elsewhere keep their original lens and locked look.
class AlbumCard extends "res://client/card_deck_screen.gd".HubCard:
	func _set_warp(on: bool) -> void:
		super(on)
		if locked and not boss_id.is_empty():
			_frame.modulate = T.HUB_WHITE
			_frame.material = T.card_locked_material(card_tier == "silver")
			_back.modulate = T.BOSS_MAP_DIM

	func _update_warp() -> void:
		super()
		var focal := T.BOSS_ALBUM_FOCAL * size.x
		for mat in [_tilt_mat, _sheen_mat, _clip_mat]:
			mat.set_shader_parameter("focal", focal)
		if boss_foil != null:
			boss_foil.set_card_warp(size, get_global_transform(), T.BOSS_TILT_ANGLE, focal, true)

## A quiet ink-gold sunburst, drawn behind the reward, with the live foil above it.
class GoldBurst extends Control:
	var silver := false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var centre := size * 0.5
		var radius := minf(size.x, size.y) * 0.48
		for ring in range(12, 0, -1):
			draw_circle(centre, radius * float(ring) / 12.0, T.CARD_SILVER_BURST if silver else T.BOSS_BURST)
		for ray in 24:
			var angle := TAU * float(ray) / 24.0
			var points := PackedVector2Array([
				centre + Vector2.from_angle(angle - 0.025) * radius * 0.35,
				centre + Vector2.from_angle(angle) * radius,
				centre + Vector2.from_angle(angle + 0.025) * radius * 0.35])
			draw_colored_polygon(points, T.CARD_SILVER_RAY if silver else T.BOSS_RAY)

func setup(p, item = null) -> void:
	profile = p
	socket_item = item
	_entries = Cards.entries_all()
	if is_inside_tree(): _build()

func _ready() -> void:
	_build()
	resized.connect(_layout)

func _is_drop() -> bool:
	return not heading.is_empty() and heading == T.t("boss_drop")

func _build() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	cards.clear()
	_labels.clear()
	_detail = null
	detail_card = null
	_info = null
	_action = null
	_burst = null
	_info_scroll = null
	_board = Panel.new()
	add_child(_board)
	Look.board(_board, 1.0)
	_tabs = HBoxContainer.new()
	add_child(_tabs)
	T.gap(_tabs, 8.0, 1.0)
	for zone_id in ZONE_IDS:
		var tab := Button.new()
		tab.text = _zone({"zone": zone_id})
		tab.custom_minimum_size = Vector2(0.0, 44.0)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		T.style_text(tab, T.BOSS_CAPTION_FONT, T.HUB_INK, 1.0)
		tab.pressed.connect(select_zone.bind(zone_id))
		_tabs.add_child(tab)
		Look.plate_button(tab, 1.0)
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Keep horizontal scrolling (arrows and touch drag), without a bar over the row.
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(_scroll)
	_grid = Control.new()
	_scroll.add_child(_grid)
	_previous = Button.new()
	_next = Button.new()
	for button in [_previous, _next]:
		add_child(button)
		T.style_text(button, T.BOSS_FONT, T.HUB_INK, 1.0)
		button.custom_minimum_size = Vector2(44.0, 44.0)
	_previous.text = "‹"
	_next.text = "›"
	_previous.tooltip_text = T.t("card_previous")
	_next.tooltip_text = T.t("card_next")
	_previous.pressed.connect(func(): _scroll.scroll_horizontal -= 164)
	_next.pressed.connect(func(): _scroll.scroll_horizontal += 164)
	for id in _entries:
		var entry: Dictionary = _entries[id]
		var card := AlbumCard.new()
		_configure_card(card, entry)
		card.always_shine = true
		_grid.add_child(card)
		card.build("sword_shield")
		card.apply_boss(str(id), entry, not _owned(str(id)))
		card.pressed.connect(open_card.bind(str(id)))
		cards.append(card)
		var caption := T.label("", T.BOSS_CAPTION_FONT, T.HUB_INK, 1.0)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_grid.add_child(caption)
		_labels.append(caption)
	_ribbon = Control.new()
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ribbon)
	Look.ribbon(_ribbon)
	_title = T.label(heading if not heading.is_empty() else T.t("boss_collection"), T.BOSS_TITLE_FONT, T.HUB_INK, 1.0)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_close = Button.new()
	_close.tooltip_text = T.t("boss_close")
	_close.pressed.connect(_back)
	add_child(_close)
	_layout()
	if socket_item != null and not Cards.cards_of(socket_item).is_empty():
		open_card.call_deferred(str(Cards.cards_of(socket_item)[0]))

func _owned(id: String) -> bool:
	if revealed_ids.has(id): return true
	if profile == null: return false
	return bool(profile.boss_card_collection.get(id, false)) or int(profile.boss_cards.get(id, 0)) > 0

func _zone(entry: Dictionary) -> String:
	var zone := Zones.zone(str(entry.zone))
	return str(zone.get("name_th" if T.language == "th" else "name_en", entry.zone))

func _drop_rate(entry: Dictionary, short: bool = false) -> String:
	var pct := snappedf(float(entry.get("drop_chance", 0.01)) * 100.0, 0.01)
	var percent := str(int(pct)) if is_equal_approx(pct, roundf(pct)) else str(pct)  # (1 not 1.0)
	if str(entry.get("tier", "gold")) == "silver" and not short: return T.t("card_drop_kill") % percent  # (album: the short form)
	return T.t("boss_drop_short" if short else "boss_drop_rate") % percent

func _back() -> void:
	if _detail != null and not _is_drop():
		_detail.queue_free()
		_detail = null
		detail_card = null
		_info = null
		_action = null
		_burst = null
		_info_scroll = null
		_scroll.show()
		_tabs.show()
		_previous.show()
		_next.show()
		_layout()
	else:
		closed.emit()
		queue_free()

func _layout() -> void:
	if _title == null: return
	if size.x < 100.0 or size.y < 100.0: return
	var phone := size.y < 500.0 or size.x < 900.0
	var edge := 12.0 if phone else 20.0
	_board.position = Vector2(edge, edge)
	_board.size = size - Vector2.ONE * edge * 2.0
	Look.board(_board, 0.7 if phone else 1.0)
	var header_h := 52.0 if phone else 68.0
	_ribbon.position = Vector2(size.x * 0.5 - minf(size.x - 160.0, 620.0) * 0.5, edge)
	_ribbon.size = Vector2(minf(size.x - 160.0, 620.0), header_h)
	_title.position = _ribbon.position
	_title.size = _ribbon.size
	T.set_font_px(_title, T.BOSS_FONT if phone else T.BOSS_TITLE_FONT)
	_close.position = Vector2(edge + 12.0, edge + 4.0)
	_close.size = Vector2.ONE * (48.0 if phone else 56.0)
	_close.visible = not (_detail != null and _is_drop())
	Look.round_button(_close, "back", 1.0)
	var area := Rect2(edge + 24.0, edge + header_h + 12.0, size.x - edge * 2.0 - 48.0, size.y - edge * 2.0 - header_h - 36.0)
	if _detail != null:
		_layout_detail(area, phone)
		return
	_tabs.position = area.position
	_tabs.size = Vector2(area.size.x, 44.0)
	for i in ZONE_IDS.size():
		_tabs.get_child(i).set_pressed_no_signal(ZONE_IDS[i] == selected_zone)
		Look.plate_button(_tabs.get_child(i), 1.0, "chosen" if ZONE_IDS[i] == selected_zone else "")
	area.position.y += 52.0
	area.size.y -= 52.0
	_previous.position = area.position + Vector2(-20.0, maxf(0.0, (area.size.y - 44.0) * 0.5))
	_next.position = area.position + Vector2(area.size.x - 24.0, maxf(0.0, (area.size.y - 44.0) * 0.5))
	for button in [_previous, _next]:
		button.size = Vector2(44.0, 44.0)
		Look.plate_button(button, 1.0)
	area.position.x += 28.0
	area.size.x -= 56.0
	_scroll.position = area.position
	_scroll.size = area.size
	var ids := album_ids(selected_zone)
	var gap := 24.0
	var caption_h := 24.0 if phone else 38.0
	var row_pad := 16.0 if phone else 32.0
	var ratio := T.HUB_CARD.y / T.HUB_CARD.x
	# Height is the limit: no minimum width may push the plates/captions out of the panel.
	var width := maxf(1.0, minf(260.0, (area.size.y - caption_h - row_pad) / ratio / T.BOSS_ALBUM_ENVELOPE))
	var card_h := width * ratio
	var envelope_h := card_h * T.BOSS_ALBUM_ENVELOPE
	var row_w := (width + gap) * ids.size() + gap
	var row_h := envelope_h + caption_h + row_pad - 8.0
	_grid.custom_minimum_size = Vector2(maxf(area.size.x, row_w), row_h)
	_grid.size = _grid.custom_minimum_size
	var top := maxf(0.0, (area.size.y - row_h) * 0.5)
	var offset := maxf(gap, (area.size.x - row_w) * 0.5 + gap)
	for i in cards.size():
		var card = cards[i]
		var slot := ids.find(card.boss_card_id)
		card.visible = slot >= 0
		_labels[i].visible = slot >= 0
		if slot < 0: continue
		card.layout(width, 1.0, phone)
		_card_text(card)
		var x := offset + slot * (width + gap)
		card.base_position = Vector2(x, top + (envelope_h - card_h) * 0.5 + 8.0)
		card.position = card.base_position
		_labels[i].text = _drop_rate(_entries[card.boss_card_id], true)
		_labels[i].position = Vector2(x - gap * 0.5, top + envelope_h + (4.0 if phone else 12.0))
		_labels[i].size = Vector2(width + gap, caption_h)

func _card_text(card) -> void:
	T.set_font_px(card._name, T.BOSS_NAME_FONT)
	card._name.clip_text = true
	card._name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card._name.autowrap_mode = TextServer.AUTOWRAP_OFF
	card._name.max_lines_visible = 1
	var name_rect := T.HUB_CARD_NAME
	card._name.position = name_rect.position * card.size
	card._name.size = name_rect.size * card.size
	var name_skin: Node = card._name.get_node_or_null("CarvedSkin")
	if name_skin != null: name_skin.hide()
	var font: Font = card._name.get_theme_font("font")
	if font.get_string_size(card._name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, T.BOSS_NAME_FONT).x > card._name.size.x:
		# A short card needs a taller top plate, not smaller-than-16px or truncated names.
		# Keep this local to the album; the shared class-card frame and desktop stay unchanged.
		card._name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card._name.max_lines_visible = 2
		card._name.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		var plate_w: float = card.size.x * 0.94
		var plate_h: float = font.get_height(T.BOSS_NAME_FONT) * 2.0 + 4.0
		card._name.position = Vector2((card.size.x - plate_w) * 0.5, card.size.y * 0.035)
		card._name.size = Vector2(plate_w, plate_h)
		Look.skin_of(card._name).set_strip(Look.PLAQUE, Look.PLAQUE_CAP, Look.PLAQUE_CENTRE)
		Look.skin_of(card._name).show()
	T.set_font_px(card._squad_label, T.BOSS_NAME_FONT)
	if card._squad_label.get_theme_font("font").get_string_size(card._squad_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, T.BOSS_NAME_FONT).x > card._squad_label.size.x:
		card._squad_label.position.x = card.size.x * 0.03
		card._squad_label.size.x = card.size.x * 0.94

func _info_line(text: String, font: int = T.BOSS_FONT) -> Label:
	var line := T.label(text, font, T.HUB_INK, 1.0)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_child(line)
	return line

func open_card(id: String) -> void:
	if not _entries.has(id) or not _owned(id): return
	if _detail != null:
		remove_child(_detail)
		_detail.queue_free()
	_scroll.hide()
	_tabs.hide()
	_previous.hide()
	_next.hide()
	_detail = Control.new()
	add_child(_detail)
	# Header and back stay above the detail layer.
	move_child(_ribbon, get_child_count() - 1)
	move_child(_title, get_child_count() - 1)
	move_child(_close, get_child_count() - 1)
	var entry: Dictionary = _entries[id]
	_info = null
	_action = null
	_burst = null
	if _is_drop():
		_burst = GoldBurst.new()
		_burst.silver = str(entry.get("tier", "gold")) == "silver"
		_detail.add_child(_burst)
	detail_card = AlbumCard.new()
	_configure_card(detail_card, entry)
	detail_card.always_shine = true
	_detail.add_child(detail_card)
	detail_card.build("sword_shield")
	detail_card.apply_boss(id, entry, false)
	if not _is_drop():
		_info_scroll = ScrollContainer.new()
		_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_detail.add_child(_info_scroll)
		_info = VBoxContainer.new()
		_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_info_scroll.add_child(_info)
		T.gap(_info, 8.0, 1.0)
		_info_line(str(entry.get("name_th" if T.language == "th" else "name", id)), T.BOSS_DETAIL_FONT)
		_info_line(_zone(entry))
		_info_line(T.card_effect_text(entry.effect))
		_info_line(_drop_rate(entry))
		if socket_item != null:
			var rules = preload("res://logic/item_rules_loader.gd").load_default()
			_info_line(preload("res://client/hub_item_details.gd").item_name(socket_item, rules))
			# Boss 2026-12-08: two card sockets, both open; one line per socket
			var socketed: Array = Cards.cards_of(socket_item)
			for n in Cards.sockets():
				var state := T.t("boss_socket_empty_short")
				if n < socketed.size():
					var cid := str(socketed[n])
					state = str(Cards.entries_all()[cid].get("name_th" if T.language == "th" else "name", cid))
				_info_line(T.t("boss_socket_state_n") % [n + 1, state])
	if _is_drop() or socket_item != null:
		_action = Button.new()
		_action.custom_minimum_size = Vector2(220.0, 48.0)
		var in_this: bool = socket_item != null and socket_item.cards.has(id)
		_action.text = T.t("boss_take") if _is_drop() else T.t("boss_unsocket" if in_this else "boss_socket")
		T.style_text(_action, T.BOSS_FONT, T.HUB_INK, 1.0)
		if _is_drop():
			_detail.add_child(_action)
			_action.pressed.connect(_back)
		else:
			_info.add_child(_action)
			_action.disabled = not in_this and (profile == null or int(profile.boss_cards.get(id, 0)) < 1 or socket_item.cards.size() >= Cards.sockets())
			_action.pressed.connect(func():
				if not in_this: socket_requested.emit(socket_item.id, id)
				else: unsocket_requested.emit(socket_item.id, id))
	_layout()

func _layout_detail(area: Rect2, phone: bool) -> void:
	_detail.position = area.position
	_detail.size = area.size
	var ratio := T.HUB_CARD.y / T.HUB_CARD.x
	var envelope := T.BOSS_ALBUM_ENVELOPE
	var room_h := area.size.y - (64.0 if _is_drop() else 16.0)
	var width := minf(380.0, room_h / ratio / envelope)
	var centre := Vector2(area.size.x * (0.5 if _is_drop() else 0.28), room_h * 0.5 + 8.0)
	if not _is_drop():
		width = minf(width, area.size.x * 0.42 / envelope)
	detail_card.layout(width, 1.0, phone)
	_card_text(detail_card)
	detail_card.base_position = centre - detail_card.size * 0.5
	detail_card.position = detail_card.base_position
	if _is_drop():
		_burst.position = Vector2(centre.x - room_h * 0.5, 0.0)
		_burst.size = Vector2.ONE * room_h
		_action.position = Vector2((area.size.x - 220.0) * 0.5, area.size.y - 48.0)
		_action.size = Vector2(220.0, 48.0)
	else:
		var info_w := minf(560.0, area.size.x * 0.46)
		T.gap(_info, 4.0 if phone else 12.0, 1.0)
		_info_scroll.position = Vector2(area.size.x * 0.51, 0.0)
		_info_scroll.size = Vector2(info_w, area.size.y)
		_info.custom_minimum_size.x = info_w - 16.0
		for line in _info.get_children():
			if line is Label:
				T.set_font_px(line, (T.BOSS_PHONE_NAME_FONT if line == _info.get_child(0) else T.BOSS_CAPTION_FONT) if phone else (T.BOSS_DETAIL_FONT if line == _info.get_child(0) else T.BOSS_FONT))
		_info.queue_sort()
	if _action != null: Look.plate_button(_action, 1.0)

func _process(delta: float) -> void:
	if _detail == null:
		for card in cards:
			if card.visible: card.animate(delta, true)
	if detail_card != null and is_instance_valid(detail_card): detail_card.animate(delta, true)
