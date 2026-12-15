extends Control
## First step on the island for a new profile (Boss 2026-12-15): hair, hair colour, eyes and skin, then Confirm.
## Nothing is written until Confirm, and then only through the appearance command. No gender, no name.

signal confirmed

const CardTokens := preload("res://client/card_tokens.gd")
const Carved := preload("res://client/carved_look.gd")
const HubLook := preload("res://client/hub_look.gd")
const Look := preload("res://logic/summoner_look.gd")
const Preview := preload("res://client/summoner_preview.gd")

var _draft := {}
var _preview: Control
var _sheet: Panel
var _title: Label
var _flow: HFlowContainer
var _confirm: Button
var _s := 1.0
var _phone := false


func _ready() -> void:
	name = "SummonerCreate"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_draft = Look.look_of(GameState.profile).duplicate(true)
	var shade := Panel.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	CardTokens.panel(shade, CardTokens.hub_shade(CardTokens.HUB_DIM))
	_sheet = Panel.new()
	add_child(_sheet)
	_preview = Preview.new()
	_sheet.add_child(_preview)
	_title = CardTokens.hub_label(CardTokens.t("summoner_create_title"), CardTokens.FONT_HUB_PANEL_TITLE, CardTokens.HUB_INK, 1.0)
	_sheet.add_child(_title)
	var scroll := ScrollContainer.new()
	scroll.name = "Choices"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet.add_child(scroll)
	_flow = HFlowContainer.new()
	_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_flow)
	_confirm = Button.new()
	_confirm.name = "Confirm"
	_confirm.focus_mode = Control.FOCUS_ALL
	_confirm.text = CardTokens.t("summoner_confirm")
	_confirm.pressed.connect(confirm)
	_sheet.add_child(_confirm)
	resized.connect(_layout)
	_layout()
	_fill()
	_preview.show_look(_draft)


func confirm() -> bool:
	var session = GameState.session
	if session == null:
		return false
	var parts := [
		["summoner_hair", str(_draft["hair"])],
		["summoner_hair_color", str(_draft["hair_color"])],
		["summoner_iris", str(_draft["iris"])],
		["summoner_skin", str(_draft["skin_id"])],
		["summoner_outfit", str(_draft["outfit"])],
		["summoner_made", "1"],
	]
	for pair in parts:
		var result: Dictionary = session.command({"type": "appearance", "part": pair[0], "choice": pair[1]})
		if result.get("pending", false) and session.has_signal("command_completed"):
			var id := int(result.get("id", -1))
			while true:
				var done: Array = await session.command_completed
				if int(done[0]) == id:
					result = done[1]
					break
		if not result.get("ok", false):
			return false
	visible = false
	confirmed.emit()
	return true


func _pick(part: String, id: String) -> void:
	match part:
		"hair":
			_draft["hair"] = id
		"hair_color":
			_draft["hair_color"] = id
		"iris":
			_draft["iris"] = int(id)
		"skin":
			_draft["skin_id"] = id
			_draft["skin"] = Look.skin_color(id)
	_fill()
	_preview.show_look(_draft)


func _fill() -> void:
	for child in _flow.get_children():
		_flow.remove_child(child)
		child.queue_free()
	_section(CardTokens.t("summoner_hair"))
	for row in Look.hairs():
		_chip("Hair_" + str(row["id"]), str(row["name"]), str(row["id"]) == str(_draft["hair"]), _pick.bind("hair", str(row["id"])))
	_section(CardTokens.t("tailor_part_hair_color"))
	for row in Look.hair_colors():
		_chip("Tint_" + str(row["name"]), str(row["name"]), str(row["id"]) == str(_draft["hair_color"]), _pick.bind("hair_color", str(row["id"])), str(row["color"]))
	_section(CardTokens.t("summoner_eyes"))
	for row in Look.eyes():
		var eye_name := CardTokens.t("iris_style_" + str(row["id"]))
		if eye_name == "iris_style_" + str(row["id"]):
			eye_name = str(row["name"])
		_chip("Eye_" + str(row["id"]), eye_name, str(row["id"]) == str(_draft["iris"]), _pick.bind("iris", str(row["id"])), str(row["color"]))
	_section(CardTokens.t("summoner_skin"))
	for row in Look.skins():
		_chip("Skin_" + str(row["id"]), CardTokens.choice_name("skin", str(row["id"])), str(row["id"]) == str(_draft["skin_id"]), _pick.bind("skin", str(row["id"])), str(row["color"]))


func _section(text: String) -> void:
	var caption := CardTokens.hub_label(text, CardTokens.FONT_CHAR_LINE, CardTokens.HUB_INK, _s)
	caption.custom_minimum_size = Vector2(_flow.custom_minimum_size.x, float(CardTokens.FONT_CHAR_LINE) * 1.8 * _s)
	_flow.add_child(caption)


func _chip(node_name: String, text: String, on: bool, callback: Callable, swatch: String = "") -> void:
	var b := Button.new()
	b.name = node_name
	b.focus_mode = Control.FOCUS_ALL
	b.clip_text = true
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT if not swatch.is_empty() else HORIZONTAL_ALIGNMENT_CENTER
	var col := clampf((_flow.custom_minimum_size.x - 8.0 * _s) * 0.5, 200.0 * _s, 320.0 * _s)
	var h := maxf(CardTokens.tap(46.0, _phone) * _s, float(CardTokens.FONT_MIN) + 14.0 * _s)
	if _phone:
		h = maxf(h, float(CardTokens.PHONE_TEXT_FLOOR) * 2.3 + 8.0 * _s)
	b.custom_minimum_size = Vector2(col, h)
	b.pressed.connect(callback)
	_flow.add_child(b)
	Carved.chip_button(b, _s, on)
	var room := col - 28.0 * _s - (26.0 * _s if not swatch.is_empty() else 0.0)
	HubLook.fit(b, ("✓ " if on else "") + text, CardTokens.FONT_CHAR_LINE, room, CardTokens.HUB_INK, _s, 2 if _phone else 1, "medium", 0, "", _phone)
	if not swatch.is_empty() and Color.html_is_valid(swatch):
		var disc := Panel.new()
		disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var d := 18.0 * _s
		disc.size = Vector2(d, d)
		disc.position = Vector2(6.0 * _s, (b.custom_minimum_size.y - d) * 0.5)
		CardTokens.panel(disc, CardTokens.hub_box(Color(swatch), CardTokens.HUB_INK, 1.0, 9.0, _s))
		b.add_child(disc)


func _layout() -> void:
	var screen := get_viewport_rect().size
	if screen.x < 2.0:
		screen = get_viewport().get_visible_rect().size
	_s = CardTokens.scale_for(screen)
	_phone = CardTokens.is_phone(screen)
	var margin := 28.0 * _s
	var sheet := Vector2(screen.x - margin * 2.0, screen.y - margin * 2.0)
	if not _phone:
		sheet.x = minf(sheet.x, 1100.0 * _s)
	_sheet.position = (screen - sheet) * 0.5
	_sheet.size = sheet
	CardTokens.panel(_sheet, CardTokens.flat(CardTokens.HUB_PAPER, CardTokens.HUB_INK, 3.0, 12.0, _s))
	var pad := 18.0 * _s
	var title_h := float(CardTokens.panel_font(CardTokens.FONT_HUB_PANEL_TITLE, _phone)) * 1.6 * _s
	_title.position = Vector2(pad, pad * 0.45)
	_title.size = Vector2(sheet.x - pad * 2.0, title_h)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.clip_text = true
	CardTokens.hub_text(_title, CardTokens.FONT_HUB_PANEL_TITLE, CardTokens.HUB_INK, _s, 0, "display", _phone)
	var confirm_h := CardTokens.tap(52.0, _phone) * _s
	_confirm.position = Vector2(pad, sheet.y - confirm_h - pad)
	_confirm.size = Vector2(sheet.x - pad * 2.0, confirm_h)
	Carved.chip_button(_confirm, _s, true)
	CardTokens.hub_fit(_confirm, _confirm.text, CardTokens.FONT_CHAR_ITEM, _confirm.size.x - 16.0 * _s, CardTokens.HUB_INK, _s, 0, "display", _phone)
	var body_y := _title.position.y + title_h + pad * 0.4
	var body_h := _confirm.position.y - body_y - pad * 0.5
	var preview_w := sheet.x * 0.42
	var preview_h := body_h
	var preview_x := pad
	if _phone:
		preview_h = minf(body_h * 0.46, 300.0 * _s)
		preview_w = preview_h * 0.72
		preview_x = (sheet.x - preview_w) * 0.5
	_preview.position = Vector2(preview_x, body_y)
	_preview.size = Vector2(preview_w - (0.0 if _phone else pad), preview_h)
	var scroll := _flow.get_parent() as Control
	if _phone:
		scroll.position = Vector2(pad, body_y + preview_h + pad * 0.3)
		scroll.size = Vector2(sheet.x - pad * 2.0, _confirm.position.y - scroll.position.y - pad * 0.3)
	else:
		scroll.position = Vector2(preview_w + pad * 0.5, body_y)
		scroll.size = Vector2(sheet.x - scroll.position.x - pad, body_h)
	_flow.custom_minimum_size = Vector2(scroll.size.x - 8.0 * _s, 0.0)
	CardTokens.flow_gap(_flow, 8.0, _s)
	if is_node_ready():
		_fill()
