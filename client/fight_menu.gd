extends CanvasLayer
## The fight's gear button and its small menu (beta feedback 2026-12-12: "after entering a stage there's no gear button,
## no way to lower the volume or surrender"). A round carved gear in the top-right corner (the HUD keeps that corner
## free: hud.menu_reserve) opens a carved board with:
##  - Sound: Master / Music / Effects sliders. The values live in client/audio_options.gd (user://audio.cfg, the one
##    place volumes are kept; the Audio autoload applies them at boot). 100% = the bus layout's own mix.
##  - Graphics…: the existing settings panel (client/graphics_panel.gd).
##  - Retreat: only through the EXISTING journey commands, chosen by retreat_option() from the journey's state:
##    at a camp "journey_retreat" (the bag goes home), between stages "journey_abandon" (the bag is lost). Mid-fight
##    the rules have no way out yet, so the button is shown disabled with that reason (no new rule in the client).
##    Pressing it asks first (confirm step); the cost text matches logic/journey.gd retreat() / abandon().
## Not pausing: the auto-battler keeps fighting while it is open (online cannot pause; offline follows the graphics
## panel, which does not pause either). Esc / gamepad B / a tap on the dim closes it.
## Sizes are logical px at the 1280x720 stage base, multiplied by `m` on small windows so text and taps keep their
## real size (a 844x390 phone shows the stage at 0.54). Every word is in client/card_tokens.gd (fm_*).

const CardTokens := preload("res://client/card_tokens.gd")
const CarvedLook := preload("res://client/carved_look.gd")
const AudioOptions := preload("res://client/audio_options.gd")
const GraphicsPanel := preload("res://client/graphics_panel.gd")

## Design sizes (logical px at m = 1).
const GEAR := 52.0
const EDGE := 12.0
const PANEL_COLUMN := 380.0
const PANEL_GAP := 24.0
const PANEL_PAD := 22.0
const ROW_H := 46.0
const BUTTON_H := 50.0
const FONT_TITLE := 26
const FONT_TEXT := 18
const FONT_NOTE := 15
const MIN_REAL_TEXT := 15.0  ## px on the real window: body text never smaller
const TRACK_H := 10.0
const KNOB := 26.0

signal retreat_sent(command: String)

var session  ## the stage's session (LocalSession or the online room)
var hud  ## client/hud.gd: its menu_reserve keeps the corner free
var go_summary: Callable  ## called once the retreat command is accepted (default: GameState.go_journey)
var size_override := 0.0  ## tests / shot tools: force the size multiplier (0 = from the window)

var gear: Button
var panel: Control  ## the open menu (null when closed)
var m := 1.0
var _confirming := false
var _sent_id := -1
var _graphics: CanvasLayer
var _status: Label
var _sliders := {}  ## channel -> HSlider
var _retreat_button: Button
var _note: Label


func _ready() -> void:
	layer = 15  # over the result plate (14) and the squad room HUD (13); the graphics panel is 30
	gear = Button.new()
	gear.name = "FightMenuButton"
	gear.focus_mode = Control.FOCUS_NONE  # (a click must not steal Enter from the result plate)
	gear.tooltip_text = CardTokens.t("fm_open")
	gear.pressed.connect(toggle)
	add_child(gear)
	get_viewport().size_changed.connect(_fit)
	_fit()
	if session != null and session.has_signal("command_completed"):
		session.command_completed.connect(_online_answer)


## Window px per logical px (the stage stretches its 1280x720 base into the window). 1 when the window has no real
## size (headless runs report a tiny window) or a test forces the layout (size_override).
func real_ratio() -> float:
	if size_override > 0.0 or DisplayServer.get_name() == "headless":
		return 1.0 / size_override * 0.9 if size_override > 0.0 else 1.0
	var vp := get_viewport()
	var logical := vp.get_visible_rect().size.y
	var real := 1.0
	if vp is Window and logical > 0.0:
		real = float((vp as Window).size.y) / logical
	elif vp is SubViewport and logical > 0.0:
		real = float((vp as SubViewport).size.y) / logical
	return clampf(real, 0.25, 4.0)


## Size multiplier: 1 on a desktop window, bigger when the stage is shrunk (a phone) so the real size stays.
static func size_factor(real: float) -> float:
	return clampf(0.9 / maxf(real, 0.05), 1.0, 3.5)


func _fit() -> void:
	m = size_override if size_override > 0.0 else size_factor(real_ratio())
	var area := get_viewport().get_visible_rect().size
	var side := GEAR * m
	gear.size = Vector2(side, side)
	gear.position = Vector2(area.x - EDGE * m - side, EDGE * m)
	CarvedLook.round_button(gear, "settings", 1.0)
	if hud != null and "menu_reserve" in hud:
		hud.menu_reserve = side + EDGE * m * 1.5
	if panel != null:
		_build_panel()


func is_open() -> bool:
	return panel != null and is_instance_valid(panel)


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	Audio.play_ui("open")
	_confirming = false
	gear.visible = false  # the board's own Close takes its place (on a phone the board reaches the corner)
	_build_panel()


func close() -> void:
	if is_open():
		AudioOptions.save()
		panel.queue_free()
		panel = null
		gear.visible = true
		Audio.play_ui("close")


## The screen rect of the gear (layout tests).
func gear_rect() -> Rect2:
	return gear.get_global_rect()


# ------------------------------------------------------------------ retreat rules (read only)

## What leaving would do now, from the journey's state (the rules are logic/journey.gd + logic/commands.gd /
## server/rooms/room.gd; this only reads them): {"command": "journey_retreat" | "journey_abandon" | "",
## "text": the fm_ key explaining the cost or why not}. online / leader: an online room only takes it from its leader.
static func retreat_option(journey, online: bool = false, leader: bool = true, lobby: bool = false) -> Dictionary:
	if journey == null or lobby:
		return {"command": "", "text": "fm_no_journey"}
	if journey.is_over():
		return {"command": "", "text": "fm_no_over"}
	var at_camp: bool = journey.is_at_camp()
	var state := str(journey.state)
	if not at_camp and not state in ["choosing", "at_node"]:
		return {"command": "", "text": "fm_no_mid_fight"}
	if online and not leader:
		return {"command": "", "text": "fm_no_leader"}
	if at_camp:
		return {"command": "journey_retreat", "text": "fm_cost_retreat"}
	if bool(journey.get("treasure_pending")):
		return {"command": "", "text": "fm_no_mid_fight"}
	return {"command": "journey_abandon", "text": "fm_cost_abandon"}


## "In the bag: 3 items · 45 gold" from the run's bag ("" without one).
static func bag_text(journey) -> String:
	var trip = journey.get("run") if journey != null else null
	if trip == null or trip.get("bag") == null:
		return ""
	return CardTokens.t("fm_bag") % [trip.bag.items.size(), int(trip.bag.gold)]


func _option() -> Dictionary:
	var online: bool = session != null and session.has_method("is_remote")
	# an online room takes route commands from its leader only (server/rooms/room.gd); a 1-player room has no other
	var leader: bool = not online or not session.has_method("is_leader") or session.is_leader() or session.party_view().is_empty()
	var lobby: bool = session != null and session.has_method("is_lobby") and session.is_lobby()
	var journey = session.get("journey") if session != null else null
	return retreat_option(journey, online, leader, lobby)


# ------------------------------------------------------------------ the panel

func _build_panel() -> void:
	if is_open():
		panel.queue_free()
	_sliders.clear()
	var area := get_viewport().get_visible_rect().size
	var root := Control.new()
	root.name = "FightMenu"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	panel = root
	var shade := Panel.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	CardTokens.panel(shade, CardTokens.hub_shade(Color(0.02, 0.015, 0.01, 0.45)))
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
			close())
	root.add_child(shade)
	var board := Panel.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(board)
	var k := m * 0.5  # carved frame art scale (the hub uses s ~0.67 at 1280x720)
	CarvedLook.board(board, k)
	var frame := CarvedLook.board_frame(k)
	var pad := PANEL_PAD * m
	var column_w := PANEL_COLUMN * m
	var two := area.x >= (column_w * 2.0 + PANEL_GAP * m + (pad + frame) * 2.0) + EDGE * m * 2.0
	var box := VBoxContainer.new()
	box.name = "Content"
	CardTokens.gap(box, 10.0, m)
	board.add_child(box)
	# title row: the word and the round close button
	var head := HBoxContainer.new()
	CardTokens.gap(head, 10.0, m)
	box.add_child(head)
	var title := _label(CardTokens.t("fm_title"), FONT_TITLE, CardTokens.HUB_INK, "display")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_b := Button.new()
	close_b.name = "Close"
	close_b.tooltip_text = CardTokens.t("close")
	close_b.custom_minimum_size = Vector2.ONE * BUTTON_H * m
	close_b.focus_mode = Control.FOCUS_ALL
	close_b.pressed.connect(close)
	head.add_child(close_b)
	close_b.size = close_b.custom_minimum_size
	CarvedLook.round_button(close_b, "close", 1.0)
	var columns: BoxContainer = HBoxContainer.new() if two else VBoxContainer.new()
	CardTokens.gap(columns, PANEL_GAP if two else 14.0, m)
	box.add_child(columns)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for c in [left, right]:
		c.custom_minimum_size.x = column_w
		CardTokens.gap(c, 8.0, m)
		columns.add_child(c)
	_sound(left)
	_leave(right)
	_status = _label(CardTokens.t("fm_keeps_running"), FONT_NOTE, CardTokens.HUB_TAB_IDLE, "medium")
	_status.name = "Status"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = column_w
	box.add_child(_status)
	var content := box.get_combined_minimum_size()
	var inner := pad + frame
	board.size = content + Vector2(inner, inner) * 2.0
	# under the gear on the right; never off screen (a short screen: centred, the top bar may be covered)
	var bx := clampf(area.x - EDGE * m - board.size.x, EDGE, maxf(EDGE, area.x - board.size.x - EDGE))
	var by := clampf(EDGE * m * 2.0 + GEAR * m, EDGE, maxf(EDGE, area.y - board.size.y - EDGE))
	if board.size.x > area.x - EDGE * 2.0:
		bx = (area.x - board.size.x) * 0.5
	board.position = Vector2(bx, by)
	box.position = Vector2(inner, inner)
	box.size = content
	(_sliders.get("master", close_b) as Control).grab_focus.call_deferred()


func _sound(column: VBoxContainer) -> void:
	column.add_child(_label(CardTokens.t("fm_sound"), FONT_TEXT + 2, CardTokens.HUB_INK, "display"))
	column.add_child(CarvedLook.divider(maxf(6.0, round(8.0 * m))))
	for channel in AudioOptions.CHANNELS:
		var row := HBoxContainer.new()
		row.name = "Row_" + channel
		CardTokens.gap(row, 10.0, m)
		column.add_child(row)
		var name_label := _label(CardTokens.t("fm_" + channel), FONT_TEXT, CardTokens.HUB_INK, "medium")
		name_label.custom_minimum_size = Vector2(110.0 * m, ROW_H * m)
		row.add_child(name_label)
		var slider := HSlider.new()
		slider.name = "Slider_" + channel
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = AudioOptions.value(channel)
		slider.focus_mode = Control.FOCUS_ALL
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(150.0 * m, ROW_H * m)
		_skin_slider(slider)
		row.add_child(slider)
		var shown := _label(_percent(slider.value), FONT_TEXT, CardTokens.HUB_INK, "medium")
		shown.name = "Value"
		shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		shown.custom_minimum_size = Vector2(64.0 * m, ROW_H * m)
		row.add_child(shown)
		slider.value_changed.connect(func(v: float) -> void:
			AudioOptions.set_value(channel, v, false)
			shown.text = _percent(v))
		slider.drag_ended.connect(func(_changed: bool) -> void: AudioOptions.save())
		_sliders[channel] = slider
	var graphics := _plate(CardTokens.t("fm_graphics"), _open_graphics)
	graphics.name = "Graphics"
	column.add_child(graphics)


func _leave(column: VBoxContainer) -> void:
	column.add_child(_label(CardTokens.t("fm_leave"), FONT_TEXT + 2, CardTokens.HUB_INK, "display"))
	column.add_child(CarvedLook.divider(maxf(6.0, round(8.0 * m))))
	var option := _option()
	var possible := not str(option["command"]).is_empty()
	if _confirming and possible:
		var ask := _label(CardTokens.t("fm_confirm_q"), FONT_TEXT, CardTokens.HUB_BAD, "display")
		column.add_child(ask)
	_note = _label(CardTokens.t(str(option["text"])), FONT_NOTE if not possible else FONT_TEXT - 1, CardTokens.HUB_INK if possible else CardTokens.HUB_TAB_IDLE, "medium")
	_note.name = "RetreatNote"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = PANEL_COLUMN * m
	column.add_child(_note)
	var bag := bag_text(session.get("journey") if session != null else null)
	if possible and not bag.is_empty():
		var bag_label := _label(bag, FONT_TEXT - 1, CardTokens.HUB_INK, "medium")
		bag_label.name = "BagLine"
		column.add_child(bag_label)
	if _confirming and possible:
		var row := HBoxContainer.new()
		CardTokens.gap(row, 10.0, m)
		column.add_child(row)
		var yes := _plate(CardTokens.t("fm_confirm_yes"), _send_retreat)
		yes.name = "ConfirmRetreat"
		yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(yes)
		var no := _plate(CardTokens.t("fm_confirm_no"), func() -> void:
			_confirming = false
			_build_panel())
		no.name = "CancelRetreat"
		no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(no)
		_retreat_button = yes
		no.grab_focus.call_deferred()  # (the safe choice has the focus: Enter does not surrender by accident)
		return
	_retreat_button = _plate(CardTokens.t("fm_retreat"), func() -> void:
		_confirming = true
		_build_panel())
	_retreat_button.name = "Retreat"
	_retreat_button.disabled = not possible
	column.add_child(_retreat_button)


func _open_graphics() -> void:
	if is_instance_valid(_graphics):
		return
	_graphics = GraphicsPanel.new()
	add_child(_graphics)


## Sends the existing journey command. Offline: the answer is immediate; online: it comes back (command_completed).
func _send_retreat() -> void:
	var option := _option()
	var command := str(option["command"])
	if command.is_empty() or session == null:
		_confirming = false
		_build_panel()
		return
	var result: Dictionary = session.command({"type": command})
	retreat_sent.emit(command)
	if result.get("pending", false):
		_sent_id = int(result.get("id", -1))
		_say(CardTokens.t("fm_sending"), true)
		if _retreat_button != null: _retreat_button.disabled = true
		return
	_answer(result)


func _online_answer(id: int, result: Dictionary) -> void:
	if id == _sent_id:
		_sent_id = -1
		_answer(result)


func _answer(result: Dictionary) -> void:
	if result.get("ok", false):
		close()
		if go_summary.is_valid(): go_summary.call()
		else: GameState.go_journey()  # the summary screen shows RETREATED / LEFT and what was kept
		return
	_confirming = false
	if is_open():
		_build_panel()
	_say(CardTokens.t("fm_failed") % CardTokens.error_text(str(result.get("error", ""))), false)


func _say(text: String, good: bool) -> void:
	if _status != null and is_instance_valid(_status):
		_status.text = text
		_status.add_theme_color_override("font_color", CardTokens.HUB_GOOD if good else CardTokens.HUB_BAD)


func _unhandled_input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ widgets

func _label(text: String, size: int, color: Color, face: String) -> Label:
	var l := CardTokens.label(text, 1, color, 1.0, 0, face, CardTokens.HUB_OUTLINE)
	l.add_theme_font_size_override("font_size", _px(size))
	return l


## A font size in logical px: the design size times m, never under MIN_REAL_TEXT real px.
func _px(size: int) -> int:
	return maxi(roundi(size * m), ceili(MIN_REAL_TEXT / maxf(real_ratio(), 0.05)))


func _plate(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.clip_text = true
	b.custom_minimum_size = Vector2(0.0, BUTTON_H * m)
	b.size = Vector2(PANEL_COLUMN * m, BUTTON_H * m)
	b.pressed.connect(callback)
	CarvedLook.plate_button(b, 1.0)
	CardTokens.style_text(b, 1, CardTokens.HUB_INK, 1.0, 0, "display")
	b.add_theme_font_size_override("font_size", _px(FONT_TEXT))
	return b


static func _percent(v: float) -> String:
	return CardTokens.t("fm_off") if v <= 0.0 else AudioOptions.percent_text(v)


## Parchment track with an ink fill and a round cream knob with an ink rim (state by shape + number, not colour).
func _skin_slider(slider: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(CardTokens.HUB_INK, 0.25)
	track.set_corner_radius_all(roundi(TRACK_H * m * 0.5))
	track.border_color = CardTokens.HUB_INK
	track.set_border_width_all(maxi(1, roundi(1.5 * m)))
	track.content_margin_top = TRACK_H * m * 0.5
	track.content_margin_bottom = TRACK_H * m * 0.5
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = CardTokens.HUD_HP
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := _knob(roundi(KNOB * m), false)
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", _knob(roundi(KNOB * m), true))
	slider.add_theme_icon_override("grabber_disabled", knob)
	slider.add_theme_stylebox_override("focus", CardTokens.hub_focus(1.0, 10.0 * m))


static var _knobs := {}

static func _knob(size: int, hot: bool) -> Texture2D:
	var key := "%d|%s" % [size, hot]
	if _knobs.has(key):
		return _knobs[key]
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size, size) * 0.5
	var r := size * 0.5 - 1.0
	var rim := maxf(2.0, size * 0.12)
	var face := CardTokens.HUB_PAPER if not hot else Color(1.0, 0.97, 0.88)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d > r + 0.5:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var col: Color = CardTokens.HUB_INK if d > r - rim else face
			col.a = clampf(r + 0.5 - d, 0.0, 1.0)
			image.set_pixel(x, y, col)
	var texture := ImageTexture.create_from_image(image)
	_knobs[key] = texture
	return texture
