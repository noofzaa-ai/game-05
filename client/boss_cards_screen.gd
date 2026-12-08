extends Control
## Collection and weapon socket picker. The actual card is CardDeckScreen.HubCard, including its touch tilt.
const InkUi := preload("res://client/ink_ui.gd")
const T := preload("res://client/card_tokens.gd")
const Cards := preload("res://logic/boss_cards.gd")
const Zones := preload("res://logic/world_zones.gd")
signal closed()
signal socket_requested(item_id: String, boss_card: String)
signal unsocket_requested(item_id: String)
var profile
var socket_item
var heading := ""
var revealed_ids := {}  ## Display-only trusted loot summary, while the synced account refresh is in flight.
var cards: Array = []
var detail_card: Control
var _scroll: ScrollContainer
var _row: HBoxContainer
var _title: Label
var _close: Button
var _detail: Control
var _labels: Array[Label] = []
var _entries: Dictionary = {}

func setup(p, item = null) -> void:
	profile = p
	socket_item = item
	_entries = Cards.entries()
	if is_inside_tree(): _build()

func _ready() -> void:
	_build()
	resized.connect(_layout)

func _build() -> void:
	for child in get_children(): child.queue_free()
	cards.clear()
	_labels.clear()
	var back := Panel.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	T.panel(back, T.hub_paper(1.0))
	add_child(back)
	_title = T.label(heading if not heading.is_empty() else T.t("boss_weapon" if socket_item != null else "boss_collection"), T.BOSS_FONT, T.HUB_INK, 1.0)
	add_child(_title)
	_close = Button.new()
	_close.text = T.t("boss_close")
	T.button_skin(_close, "primary", 1.0)
	T.style_text(_close, T.BOSS_FONT, T.HUB_CREAM, 1.0)
	_close.pressed.connect(func(): closed.emit(); queue_free())
	add_child(_close)
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_row = HBoxContainer.new()
	T.gap(_row, 20.0, 1.0)
	_scroll.add_child(_row)
	for id in _entries:
		var entry: Dictionary = _entries[id]
		var col := VBoxContainer.new()
		_row.add_child(col)
		var holder := Control.new()
		col.add_child(holder)
		var card = load("res://client/card_deck_screen.gd").HubCard.new()
		card.boss_id = str(entry.boss)
		card.always_shine = true
		holder.add_child(card)
		card.build("sword_shield")
		card.apply_boss(str(id), entry, not _owned(str(id)))
		card.pressed.connect(open_card.bind(str(id)))
		cards.append(card)
		var zone := Zones.zone(str(entry.zone))
		var label := T.label(T.t("boss_drop_where") % str(zone.get("name_th" if T.language == "th" else "name_en", entry.zone)), T.BOSS_FONT, T.HUB_INK, 1.0)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(label)
		_labels.append(label)
	_layout()
	if socket_item != null and not socket_item.boss_card.is_empty(): open_card.call_deferred(socket_item.boss_card)

func _owned(id: String) -> bool:
	if revealed_ids.has(id): return true
	if profile == null: return false
	return bool(profile.boss_card_collection.get(id, false)) or int(profile.boss_cards.get(id, 0)) > 0

func _layout() -> void:
	if _title == null: return
	_title.position = Vector2(24, 16)
	_title.size = Vector2(maxf(size.x - 180, 100), 40)
	_close.position = Vector2(size.x - 120, 12)
	_close.size = Vector2(100, 44)
	_scroll.position = Vector2(24, 68)
	_scroll.size = Vector2(maxf(size.x - 48, 1), maxf(size.y - 84, 1))
	var width := maxf(138.0, minf(210.0, minf((size.x - 128.0) / 5.0, (size.y - 144.0) / 1.45)))
	for i in cards.size():
		var card = cards[i]
		card.layout(width, 1.0, size.x < 900)
		T.set_font_px(card._name, T.BOSS_NAME_FONT)
		card.base_position = Vector2.ZERO
		card.get_parent().custom_minimum_size = card.size
		_labels[i].custom_minimum_size = Vector2(width, 48)
		_labels[i].size.x = width
	if _detail != null: _detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func open_card(id: String) -> void:
	if not _entries.has(id) or not _owned(id): return
	if _detail != null: _detail.queue_free()
	_detail = Panel.new()
	_detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	T.panel(_detail, T.hub_paper(1.0))
	add_child(_detail)
	var entry: Dictionary = _entries[id]
	detail_card = load("res://client/card_deck_screen.gd").HubCard.new()
	detail_card.boss_id = str(entry.boss)
	detail_card.always_shine = true
	_detail.add_child(detail_card)
	detail_card.build("sword_shield")
	detail_card.layout(minf(320, (size.y - 30) / 1.45), 1.0, size.x < 900)
	detail_card.base_position = Vector2(size.x * 0.18 - detail_card.size.x * 0.5, 15)
	detail_card.position = detail_card.base_position
	detail_card.apply_boss(id, entry, false)
	var detail_title := T.label(heading if not heading.is_empty() else T.t("boss_weapon" if socket_item != null else "boss_collection"), T.BOSS_FONT, T.HUB_INK, 1.0)
	detail_title.position = Vector2(size.x * 0.42, 60)
	detail_title.size = Vector2(size.x * 0.5, 40)
	_detail.add_child(detail_title)
	var info := T.label(T.t("boss_effect") % [int(entry.effect.attack), int(entry.effect.attack)], T.BOSS_FONT, T.HUB_INK, 1.0)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.position = Vector2(size.x * 0.42, size.y * 0.25)
	info.size = Vector2(size.x * 0.5, 100)
	_detail.add_child(info)
	var close := Button.new()
	close.text = T.t("boss_close")
	T.button_skin(close, "primary", 1.0)
	T.style_text(close, T.BOSS_FONT, T.HUB_CREAM, 1.0)
	close.position = Vector2(size.x - 124, 12)
	close.size = Vector2(100, 44)
	close.pressed.connect(func(): _detail.queue_free(); _detail = null; detail_card = null)
	_detail.add_child(close)
	if socket_item != null:
		var action := Button.new()
		action.text = T.t("boss_unsocket" if not socket_item.boss_card.is_empty() else "boss_socket")
		action.disabled = socket_item.boss_card.is_empty() and int(profile.boss_cards.get(id, 0)) < 1
		T.button_skin(action, "primary", 1.0)
		T.style_text(action, T.BOSS_FONT, T.HUB_CREAM, 1.0)
		action.position = Vector2(size.x * 0.42, size.y * 0.65)
		action.size = Vector2(220, 48)
		action.pressed.connect(func():
			if socket_item.boss_card.is_empty(): socket_requested.emit(socket_item.id, id)
			else: unsocket_requested.emit(socket_item.id))
		_detail.add_child(action)

func _process(delta: float) -> void:
	for card in cards: card.animate(delta, true)
	if detail_card != null and is_instance_valid(detail_card): detail_card.animate(delta, true)
