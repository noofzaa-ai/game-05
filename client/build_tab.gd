extends Control
## The character screen's Build tab (build system step 3, Boss 2026-12-06): the card's round tree, its 4 skills and the
## runes on each, as the Game Studio's tree + plan editor (tools/game_studio/js/tree_full.js, plan.js) but in the game's
## carved ink look and touch first (every tap target >= BUILD_TAP, 44 px on a phone in landscape).
## Two views share the right column (counters + details + actions):
##   Tree   : client/build_tree_view.gd. Tap a node -> its name, kind, mods text, cost; Allocate (the shortest path) /
##            Refund (never disconnects others or breaks a chosen skill); points left; Reset. A CHOSEN element node on the
##            path (Boss 2026-12-09) first opens the element picker (fire / frost / storm / blight plates, one node at a
##            time); the pick is saved with the build and shown on the node (colour + letter); refund / reset frees it.
##   Skills : 4 skill rows, each with its rune sockets (sockets open by card level); tap a skill / socket -> a picker
##            of the 50 skills / 61 runes (locked ones greyed with the reason); Preview opens the VFX preview
##            (client/vfx/vfx_preview.gd) over the screen with the summary under it. Ink meter.
## Display only: every rule is logic/build/card_build.gd; each change sends the whole build with the `card_build`
## command (logic/commands.gd, server-checked) through `run` and redraws from the profile.

const CardTokens := preload("res://client/card_tokens.gd")
const CarvedLook := preload("res://client/carved_look.gd")
const CardBuild := preload("res://logic/build/card_build.gd")
const CardProgress := preload("res://logic/card_progress.gd")
const BuildTreeView := preload("res://client/build_tree_view.gd")
const VfxPreview := preload("res://client/vfx/vfx_preview.gd")
const HubLook := preload("res://client/hub_look.gd")
const TEXT_PATH := "res://data/build/build_text.json"
const ICONS := "res://art/ui/build_icons/%s/%s_128.png"

## (request: Dictionary) -> Dictionary, may be a coroutine (the character screen's _run: busy guard + error line).
var run: Callable
## (text: String) -> void: a short status line.
var say: Callable

var card := ""
var view := "tree"
var tree_view: BuildTreeView
var build: Dictionary = {}
var level := 1
var weapon := ""
var sel_node := ""
var sel_skill := -1  ## the skill row shown in the details (-1 none)
var picker_kind := ""  ## "" | "skill" | "rune"
var picker_slot := -1
var picker_socket := -1
var picker_choice := ""  ## the highlighted entry of the open picker
var preview: Control  ## the open preview popup (null when closed)
var preview_view  ## its VfxPreview
var preview_list: Array = []  ## [{id, runes: [rune ids], slot}] the skills the open preview switches between (slot -1 = a picker entry)
var preview_index := -1  ## the one shown now
var _s := 1.0
var _phone := false
var _text := {}
var _reset_armed := false
var _detail_raw := ["", "", ""]  ## title, kind, note before fitting (fit_text adds line breaks)
var _detail_note_good := false
var _detail_top := 0.0  ## y of the details box in the right column (under the counters)
var _counters_top := 0.0  ## y of the Points / Ink row
var _main_size := Vector2.ZERO  ## the left area (tree / skill rows)

var _side: Control
var _view_tabs := {}
var _points: Label
var _ink_label: Label
var _ink_bar: Control
var _detail_box: Control
var _detail_title: Label
var _detail_kind: Label
var _detail_body: Label
var _detail_scroll: ScrollContainer
var _detail_note: Label
var _act_main: Button
var _act_second: Button
var _act_third: Button
var _reset: Button
var _fit: Button
var _skills_page: Control
var _skill_rows: Array = []  ## [{back, skill: Button, name: Label, sockets: [Button]}]
var _skills_hint: Label
var _picker: Control
var _picker_title: Label
var _picker_scroll: ScrollContainer
var _picker_grid: GridContainer
var _picker_cells: Array = []
var _picker_info: Label
var _picker_info_scroll: ScrollContainer
var _picker_note: Label
var _picker_choose: Button
var _picker_close: Button
var _picker_preview: Button
var _picker_title_raw := ""
var _picker_note_good := false
var _picker_note_raw := ""
var _picker_info_rect := Rect2()
var _element: Control  ## the element picker (shown while picking the element of a chosen node on an allocation path)
var _element_title: Label
var _element_hint: Label
var _element_buttons := {}  ## element -> Button
var _element_close: Button
var element_queue: Array = []  ## chosen element nodes of the pending allocation still to pick (nearest first)
var element_picks := {}  ## picks made so far for the pending allocation


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(TEXT_PATH)) if FileAccess.file_exists(TEXT_PATH) else null
	_text = parsed if parsed is Dictionary else {}
	tree_view = BuildTreeView.new()
	tree_view.node_tapped.connect(select_node)
	add_child(tree_view)
	theme = CardTokens.tooltip_theme(CardTokens.FONT_BUILD_TOOLTIP_FLOOR)  # (sized per screen in layout_in)
	_skills_page = Control.new()
	_skills_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_skills_page)
	_skills_hint = CardTokens.label(CardTokens.t("build_skills_hint"), CardTokens.FONT_BUILD_READ_HEAD, CardTokens.HUB_INK, 1.0, 0, "medium")
	_skills_page.add_child(_skills_hint)
	for i in CardBuild.MAX_SKILLS:
		var row := {}
		var back := Control.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_skills_page.add_child(back)
		row["back"] = back
		var sb := _icon_button(func() -> void: _on_skill_cell(i))
		sb.name = "SkillSlot%d" % i
		_skills_page.add_child(sb)
		row["skill"] = sb
		var nm := CardTokens.label("", CardTokens.FONT_BUILD_READ, CardTokens.HUB_INK, 1.0, 0, "medium")
		nm.clip_text = true
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nm.max_lines_visible = 2  # (name + the wrong-weapon reason under it)
		_skills_page.add_child(nm)
		row["name"] = nm
		var sockets: Array = []
		for k in 3:
			var rb := _icon_button(func() -> void: _on_socket(i, k))
			rb.name = "Rune%d_%d" % [i, k]
			_skills_page.add_child(rb)
			sockets.append(rb)
		row["sockets"] = sockets
		_skill_rows.append(row)
	_side = Control.new()
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_side)
	for v in ["tree", "skills"]:
		var b := Button.new()
		b.name = "View" + v.capitalize()
		b.focus_mode = Control.FOCUS_ALL
		b.text = CardTokens.t("build_view_" + v)
		b.pressed.connect(show_view.bind(v))
		_side.add_child(b)
		_view_tabs[v] = b
	_points = CardTokens.label("", CardTokens.FONT_BUILD_COUNT, CardTokens.HUB_INK, 1.0, 0, "display")
	_side.add_child(_points)
	_ink_label = CardTokens.label("", CardTokens.FONT_BUILD_COUNT, CardTokens.HUB_INK, 1.0, 0, "display")
	_ink_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_side.add_child(_ink_label)
	_ink_bar = Control.new()
	_ink_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink_bar.draw.connect(_draw_ink)
	_side.add_child(_ink_bar)
	_detail_box = Control.new()
	_detail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_box.clip_contents = true
	_side.add_child(_detail_box)
	_detail_title = CardTokens.label("", CardTokens.FONT_BUILD_NAME, CardTokens.HUB_INK, 1.0, 0, "display")
	_detail_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_detail_title.clip_text = true
	_detail_box.add_child(_detail_title)
	_detail_kind = CardTokens.label("", CardTokens.FONT_BUILD_SMALL, CardTokens.HUB_SUBTEXT, 1.0, 0, "medium")
	_detail_box.add_child(_detail_kind)
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_box.add_child(_detail_scroll)
	_detail_body = CardTokens.label("", CardTokens.FONT_BUILD_BODY, CardTokens.HUB_INK, 1.0, 0, "medium")
	_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.add_child(_detail_body)
	_detail_note = CardTokens.label("", CardTokens.FONT_BUILD_SMALL, CardTokens.BUILD_BAD, 1.0, 0, "medium")
	_detail_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_detail_box.add_child(_detail_note)
	_act_main = _plate("ActMain", _on_main)
	_act_second = _plate("ActSecond", _on_second)
	_act_third = _plate("ActThird", _on_third)
	_fit = _plate("Fit", func() -> void: tree_view.fit_all())
	_reset = _plate("Reset", _on_reset)
	for b in [_fit, _reset]:  # over the tree's top corners
		_side.remove_child(b)
		tree_view.add_child(b)
	_build_picker()
	_build_element_picker()


func _plate(id: String, callback: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(callback)
	_side.add_child(b)
	return b


func _icon_button(callback: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	if callback.is_valid():
		b.pressed.connect(callback)
	return b


func _build_picker() -> void:
	_picker = Control.new()
	_picker.name = "Picker"
	_picker.visible = false
	_picker.mouse_filter = Control.MOUSE_FILTER_STOP
	_picker.draw.connect(func() -> void: _picker.draw_rect(Rect2(-_picker.position, get_viewport_rect().size), CardTokens.BUILD_SHADE))
	add_child(_picker)
	var board := Control.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	_picker.add_child(board)
	_picker_title = CardTokens.label("", CardTokens.FONT_BUILD_NAME, CardTokens.HUB_INK, 1.0, 0, "display")
	_picker_title.clip_text = true
	_picker_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	board.add_child(_picker_title)
	_picker_scroll = ScrollContainer.new()
	_picker_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_picker_scroll.follow_focus = true
	board.add_child(_picker_scroll)
	_picker_grid = GridContainer.new()
	_picker_scroll.add_child(_picker_grid)
	_picker_note = CardTokens.label("", CardTokens.FONT_BUILD_SMALL, CardTokens.BUILD_BAD, 1.0, 0, "medium")
	_picker_note.name = "PickerNote"
	_picker_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_picker_note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	board.add_child(_picker_note)
	_picker_info_scroll = ScrollContainer.new()
	_picker_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	board.add_child(_picker_info_scroll)
	_picker_info = CardTokens.label("", CardTokens.FONT_BUILD_BODY, CardTokens.HUB_INK, 1.0, 0, "medium")
	_picker_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_picker_info.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_picker_info_scroll.add_child(_picker_info)
	_picker_choose = Button.new()
	_picker_choose.name = "PickerChoose"
	_picker_choose.focus_mode = Control.FOCUS_ALL
	_picker_choose.text = CardTokens.t("build_choose")
	_picker_choose.pressed.connect(_choose_picked)
	board.add_child(_picker_choose)
	_picker_close = Button.new()
	_picker_close.name = "PickerClose"
	_picker_close.focus_mode = Control.FOCUS_ALL
	_picker_close.text = CardTokens.t("build_close")
	_picker_close.pressed.connect(close_picker)
	board.add_child(_picker_close)
	_picker_preview = Button.new()
	_picker_preview.name = "PickerPreview"
	_picker_preview.focus_mode = Control.FOCUS_ALL
	_picker_preview.text = CardTokens.t("build_preview")
	_picker_preview.pressed.connect(preview_picked)
	board.add_child(_picker_preview)


## The element picker: a board over the tab with one plate per element (colour swatch + name: shape + text, not hue
## only) and Close. Tap = pick for the node named in the title.
func _build_element_picker() -> void:
	_element = Control.new()
	_element.name = "ElementPicker"
	_element.visible = false
	_element.mouse_filter = Control.MOUSE_FILTER_STOP
	_element.draw.connect(func() -> void: _element.draw_rect(Rect2(-_element.position, get_viewport_rect().size), CardTokens.BUILD_SHADE))
	add_child(_element)
	var board := Control.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	_element.add_child(board)
	_element_title = CardTokens.label("", CardTokens.FONT_BUILD_NAME, CardTokens.HUB_INK, 1.0, 0, "display")
	_element_title.clip_text = true
	_element_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	board.add_child(_element_title)
	_element_hint = CardTokens.label(CardTokens.t("build_pick_element_hint"), CardTokens.FONT_BUILD_SMALL, CardTokens.HUB_INK, 1.0, 0, "medium")
	_element_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	board.add_child(_element_hint)
	for el in preload("res://logic/build/vocab.gd").PICKABLE:
		var b := Button.new()
		b.name = "Element_" + el
		b.focus_mode = Control.FOCUS_ALL
		b.text = CardTokens.t("build_element_" + el)
		b.pressed.connect(pick_element.bind(el))
		b.draw.connect(_draw_element_swatch.bind(b, el))
		board.add_child(b)
		_element_buttons[el] = b
	_element_close = Button.new()
	_element_close.name = "ElementClose"
	_element_close.focus_mode = Control.FOCUS_ALL
	_element_close.text = CardTokens.t("build_close")
	_element_close.pressed.connect(close_element_picker)
	board.add_child(_element_close)


func _draw_element_swatch(b: Button, el: String) -> void:
	var h := b.size.y * 0.5
	var c := Vector2(h * 0.9, b.size.y * 0.5)
	var pts := PackedVector2Array([c + Vector2(0, -h * 0.6), c + Vector2(h * 0.6, 0), c + Vector2(0, h * 0.6), c + Vector2(-h * 0.6, 0)])
	b.draw_colored_polygon(pts, CardTokens.BUILD_LABEL_OUTLINE)
	var pts2 := PackedVector2Array([c + Vector2(0, -h * 0.45), c + Vector2(h * 0.45, 0), c + Vector2(0, h * 0.45), c + Vector2(-h * 0.45, 0)])
	b.draw_colored_polygon(pts2, CardTokens.BUILD_ELEMENT[el])


func _layout_element_picker() -> void:
	if _element == null:
		return
	var s := _s
	var gap := CardTokens.BUILD_GAP * s
	var tap := CardTokens.BUILD_TAP * s
	var w := minf(size.x, 760.0 * s)
	var h := minf(size.y, tap * 5.7 + CardTokens.FONT_BUILD_NAME * 1.4 * s + CardTokens.FONT_BUILD_SMALL * 3.2 * s + gap * 4.0)
	_element.position = Vector2.ZERO
	_element.size = size
	var board: Control = _element.get_node("Board")
	board.size = Vector2(w, h)
	board.position = (size - board.size) * 0.5
	CarvedLook.board(board, s)
	var frame := CarvedLook.board_frame(s) + gap * 0.5
	var inner := Rect2(Vector2(frame, frame), board.size - Vector2(frame, frame) * 2.0)
	var title_h := CardTokens.FONT_BUILD_NAME * 1.4 * s
	_element_title.position = inner.position
	_element_title.size = Vector2(inner.size.x, title_h)
	var hint_h := maxf(CardTokens.FONT_BUILD_SMALL * s, CardTokens.FONT_MIN) * 3.0
	_element_hint.position = inner.position + Vector2(0.0, title_h)
	_element_hint.size = Vector2(inner.size.x, hint_h)
	var y := inner.position.y + title_h + hint_h + gap * 0.5
	var half := (inner.size.x - gap) * 0.5
	var i := 0
	for el in preload("res://logic/build/vocab.gd").PICKABLE:
		var b: Button = _element_buttons[el]
		b.position = Vector2(inner.position.x + (i % 2) * (half + gap), y + (i / 2) * (tap + gap * 0.5))
		b.size = Vector2(half, tap)
		CarvedLook.plate_button(b, s)
		CardTokens.hub_fit(b, b.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(b.size), CardTokens.HUB_INK, s)
		i += 1
	_element_close.size = Vector2(minf(320.0 * s, inner.size.x * 0.5), tap)
	_element_close.position = Vector2(inner.position.x + (inner.size.x - _element_close.size.x) * 0.5, inner.end.y - tap)
	CarvedLook.plate_button(_element_close, s)
	CardTokens.hub_fit(_element_close, _element_close.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(_element_close.size), CardTokens.HUB_INK, s)
	CardTokens.hub_text(_element_title, CardTokens.FONT_BUILD_NAME, CardTokens.HUB_INK, s)
	CardTokens.hub_text(_element_hint, CardTokens.FONT_BUILD_SMALL, CardTokens.HUB_INK, s, 0, "medium")


## Starts the allocation of `node`: every chosen element node on its path asks its element first (nearest first), then
## the whole path is sent at once. No element node on the path: sent at once.
func begin_allocate(node: String) -> void:
	element_queue = CardBuild.element_nodes_on_path(build, card, node)
	element_picks = {}
	if element_queue.is_empty():
		await _send(CardBuild.with_node(build, card, level, node))
		return
	_show_element_picker()


func _show_element_picker() -> void:
	var nid := str(element_queue[0])
	_element_title.text = CardTokens.t("build_pick_element_title") % str(CardBuild.content().data.nodes[nid].get("name", nid))
	_element.visible = true
	_layout_element_picker()
	(_element_buttons["fire"] as Button).grab_focus.call_deferred()


## Picks `el` for the element node at the head of the queue; the last pick sends the allocation.
func pick_element(el: String) -> void:
	if element_queue.is_empty():
		return
	element_picks[str(element_queue.pop_front())] = el
	if not element_queue.is_empty():
		_show_element_picker()
		return
	_element.visible = false
	if sel_node != "" and CardBuild.allocate_problem(build, card, level, sel_node).is_empty():
		await _send(CardBuild.with_node(build, card, level, sel_node, "", element_picks))
	element_picks = {}


func close_element_picker() -> void:
	element_queue = []
	element_picks = {}
	if _element != null:
		_element.visible = false


# ================================================================== API
## Shows card `class_id` (the profile's saved build, its level and held weapon).
func open_card(class_id: String) -> void:
	var first := card != class_id
	card = class_id
	sel_node = ""
	sel_skill = 0
	_reset_armed = false
	close_picker()
	close_preview()
	refresh()
	if first or tree_view.zoom <= 0.0:
		tree_view.fit_all.call_deferred()


func show_view(v: String) -> void:
	view = v
	close_picker()
	_layout_view()
	_refresh_view()


## Re-reads the build from the profile and redraws.
func refresh() -> void:
	var p = _profile()
	if p == null or card.is_empty():
		return
	level = CardProgress.level_of(p.card_deck, card)
	weapon = CardBuild.weapon_of(p, card)
	build = CardBuild.of(p.card_deck, card)
	tree_view.show_build(CardBuild.start_of(card), build["nodes"], CardBuild.elements_of(build))
	if sel_skill >= (build["skills"] as Array).size() + 1:
		sel_skill = -1
	_refresh_view()


func select_node(id: String) -> void:
	sel_node = id
	_reset_armed = false
	var path: Array = CardBuild.path_to(build, card, id)
	tree_view.set_selection(id, path)
	_refresh_view()


func select_skill(i: int) -> void:
	sel_skill = i
	_refresh_view()


# ================================================================== layout
func layout_in(rect: Rect2, s: float, phone: bool) -> void:
	position = rect.position
	size = rect.size
	_s = s
	_phone = phone
	var gap := CardTokens.BUILD_GAP * s
	var tap := CardTokens.BUILD_TAP * s
	var side_w := minf((CardTokens.BUILD_SIDE_W_PHONE if phone else CardTokens.BUILD_SIDE_W) * s, size.x * 0.48)
	var main := Rect2(Vector2.ZERO, Vector2(size.x - side_w - gap, size.y))
	tree_view.s = s
	tree_view.position = main.position
	tree_view.size = main.size
	_skills_page.position = main.position
	_skills_page.size = main.size
	_side.position = Vector2(main.size.x + gap, 0.0)
	_side.size = Vector2(side_w, size.y)
	# right column: view switch, counters + Ink bar, details, actions
	var y := 0.0
	var half := (side_w - gap) * 0.5
	var i := 0
	for v in ["tree", "skills"]:
		var b: Button = _view_tabs[v]
		b.position = Vector2(i * (half + gap), y)
		b.size = Vector2(half, tap)
		i += 1
	_counters_top = tap + gap * 0.5
	theme = CardTokens.tooltip_theme(_px(CardTokens.FONT_BUILD_TOOLTIP, CardTokens.FONT_BUILD_TOOLTIP_FLOOR))
	var corner := Vector2(minf(220.0 * s, main.size.x * 0.3), tap)
	_fit.position = Vector2(gap * 0.6, gap * 0.6)
	_fit.size = corner
	_reset.position = Vector2(main.size.x - corner.x - gap * 0.6, gap * 0.6)
	_reset.size = corner
	_main_size = main.size
	_layout_view()
	_layout_picker()
	_layout_element_picker()
	_layout_preview()
	_refresh_view()


## True on a phone's Skills view (Boss 2026-12-11): the skill rows are shorter (no hint line, cells at the 44 px tap
## floor) and the Change / Preview / Remove row sits under them, so the details box gets the whole right column.
func _compact() -> bool:
	return _phone and view == "skills" and CardTokens.BUILD_PHONE_COMPACT_SKILLS


## The view-dependent part of the layout: the details box, the action row and the skill rows.
func _layout_view() -> void:
	if _side == null or _main_size == Vector2.ZERO:
		return
	var s := _s
	var gap := CardTokens.BUILD_GAP * s
	var tap := CardTokens.BUILD_TAP * s
	var side_w := _side.size.x
	var compact := _compact()
	# counters: Points + Ink over a full-width Ink bar; compact = Ink only (Points are spent on the Tree view) with the
	# bar beside it on the same line
	var y := _counters_top
	var half := (side_w - gap) * 0.5
	var count_h := maxf(CardTokens.FONT_BUILD_COUNT * s, CardTokens.FONT_MIN) * 1.45
	var bar_h := maxf(CardTokens.BUILD_INK_BAR_H * s, 8.0)
	_points.visible = not compact
	_points.position = Vector2(0.0, y)
	_points.size = Vector2(half, count_h)
	if compact:
		_ink_label.position = Vector2(0.0, y)
		_ink_label.size = Vector2(half, count_h)
		_ink_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_ink_bar.position = Vector2(half + gap, y + (count_h - bar_h) * 0.5)
		_ink_bar.size = Vector2(half, bar_h)
		y += count_h + gap * 0.4
	else:
		_ink_label.position = Vector2(half + gap, y)
		_ink_label.size = Vector2(half, count_h)
		_ink_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_ink_bar.position = Vector2(0.0, y + count_h)
		_ink_bar.size = Vector2(side_w, bar_h)
		y += count_h + bar_h + gap * 0.6
	_detail_top = y
	_detail_box.position = Vector2(0.0, _detail_top)
	_detail_box.size = Vector2(side_w, maxf(size.y - _detail_top - (0.0 if compact else tap + gap * 0.6), tap))
	CarvedLook.inset(_detail_box, s)
	_layout_detail()
	# the actions: under the details box, or (compact) under the skill rows across the left area
	var row_x := -_side.position.x if compact else 0.0
	var row_w := _main_size.x if compact else side_w
	var third := (row_w - gap * 2.0) / 3.0
	var ay := size.y - tap
	_act_main.position = Vector2(row_x, ay)
	_act_second.position = Vector2(row_x + third + gap, ay)
	_act_third.position = Vector2(row_x + (third + gap) * 2.0, ay)
	for b in [_act_main, _act_second, _act_third]:
		b.size = Vector2(third, tap)
	_layout_skills(_main_size)


func _layout_skills(area: Vector2) -> void:
	var s := _s
	var gap := CardTokens.BUILD_GAP * s
	var compact := _compact()
	_skills_hint.visible = not compact  # (the same hint is the details text when no skill is chosen)
	var hint_h := 0.0
	if not compact:
		hint_h = _fit_into(_skills_hint, CardTokens.t("build_skills_hint"), _px(CardTokens.FONT_BUILD_READ_HEAD, CardTokens.FONT_BUILD_READ_HEAD_FLOOR), area.x, 2, "medium", CardTokens.HUB_INK) + gap * 0.4
	_skills_hint.position = Vector2(0.0, 0.0)
	_skills_hint.size = Vector2(area.x, hint_h)
	var rows_h := area.y - hint_h - gap
	if compact:
		rows_h = area.y - CardTokens.BUILD_TAP * s - gap * 0.6  # (the action row under them)
	var row_h := minf((rows_h - gap * 3.0) / 4.0, CardTokens.BUILD_SKILL_CELL * s + gap)
	var cell := maxf(minf(row_h - gap * 0.6, CardTokens.BUILD_SKILL_CELL * s), CardTokens.BUILD_TAP * s * 0.9)
	if compact:
		cell = maxf(cell, CardTokens.BUILD_TAP * s)  # (BUILD_TAP is 44 px at the phone scale)
	for i in _skill_rows.size():
		var row: Dictionary = _skill_rows[i]
		var y := (0.0 if compact else hint_h + gap) + i * (row_h + gap)
		var back: Control = row["back"]
		back.position = Vector2(0.0, y)
		back.size = Vector2(area.x, row_h)
		CarvedLook.inset(back, s)
		var sb: Button = row["skill"]
		sb.position = Vector2(gap * 0.6, y + (row_h - cell) * 0.5)
		sb.size = Vector2(cell, cell)
		var sockets: Array = row["sockets"]
		var rune_x := area.x - gap * 0.6 - 3.0 * cell - 2.0 * gap * 0.5
		for k in sockets.size():
			var rb: Button = sockets[k]
			rb.position = Vector2(rune_x + k * (cell + gap * 0.5), y + (row_h - cell) * 0.5)
			rb.size = Vector2(cell, cell)
		var nm: Label = row["name"]
		nm.position = Vector2(sb.position.x + cell + gap, y)
		nm.size = Vector2(maxf(rune_x - nm.position.x - gap, 10.0), row_h)


func _layout_picker() -> void:
	var s := _s
	var screen := get_viewport_rect().size
	var gap := CardTokens.BUILD_GAP * s
	var tap := CardTokens.BUILD_TAP * s
	# the picker covers the whole tab area (and a bit more on a phone)
	_picker.position = Vector2.ZERO
	_picker.size = size
	var board: Control = _picker.get_node("Board")
	board.position = Vector2.ZERO
	board.size = size
	CarvedLook.board(board, s)
	var frame := CarvedLook.board_frame(s) + gap * 0.5
	var inner := Rect2(Vector2(frame, frame), size - Vector2(frame, frame) * 2.0)
	var info_w := minf(inner.size.x * 0.42, (CardTokens.BUILD_SIDE_W_PHONE if _phone else CardTokens.BUILD_SIDE_W) * s)
	var title_h := _fit_into(_picker_title, _picker_title_raw, _px(CardTokens.FONT_BUILD_READ_TITLE, CardTokens.FONT_BUILD_READ_TITLE_FLOOR), inner.size.x - info_w - gap, 1, "display", CardTokens.HUB_INK) + gap * 0.2
	_picker_title.position = inner.position
	_picker_title.size = Vector2(inner.size.x - info_w - gap, title_h)
	_picker_scroll.position = inner.position + Vector2(0.0, title_h + gap * 0.4)
	_picker_scroll.size = Vector2(inner.size.x - info_w - gap, inner.size.y - title_h - gap * 0.4)
	var cell := maxf(CardTokens.BUILD_PICK_CELL * s, tap * 0.9)
	_picker_grid.columns = maxi(1, int((_picker_scroll.size.x + gap * 0.5) / (cell + gap * 0.5)))
	CardTokens.flow_gap(_picker_grid, CardTokens.BUILD_GAP * 0.5, s)
	for c in _picker_cells:
		(c as Control).custom_minimum_size = Vector2(cell, cell)
	_picker_info_rect = Rect2(inner.end.x - info_w, inner.position.y, info_w, inner.size.y - tap - gap * 0.6)
	var third := (info_w - gap) / 3.0
	var bx := inner.end.x - info_w
	for b in [_picker_choose, _picker_preview, _picker_close]:
		b.position = Vector2(bx, inner.end.y - tap)
		b.size = Vector2(third, tap)
		bx += third + gap * 0.5
		CarvedLook.plate_button(b, s)
		CardTokens.hub_fit(b, b.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(b.size), CardTokens.HUB_INK, s)
	_layout_pick_info()
	if screen.x <= 0.0:
		return


# ================================================================== data -> picture
func _profile():
	return GameState.profile if GameState.ensure_profile() else null


func _refresh_view() -> void:
	if _side == null or card.is_empty():
		return
	var s := _s
	tree_view.visible = view == "tree"
	_skills_page.visible = view == "skills"
	for v in _view_tabs:
		var b: Button = _view_tabs[v]
		var on: bool = v == view
		CarvedLook.plate_button(b, s, "chosen" if on else "idle")
		CardTokens.hub_fit(b, b.text, CardTokens.FONT_CHAR_TAB, CarvedLook.plate_room(b.size), CardTokens.HUB_INK if on else CardTokens.HUB_TAB_IDLE, s)
		b.button_pressed = on
	var spent := CardBuild.spent(build)
	var total := CardBuild.points_at(level)
	_points.text = CardTokens.t("build_points") % [total - spent, total]
	CardTokens.hub_text(_points, CardTokens.FONT_BUILD_COUNT, CardTokens.HUB_INK, s)
	var used := CardBuild.ink_used(build)
	var cap := CardBuild.ink_cap(build, card, level, weapon)
	_ink_label.text = CardTokens.t("build_ink") % [used, cap]
	CardTokens.hub_text(_ink_label, CardTokens.FONT_BUILD_COUNT, CardTokens.BUILD_BAD if used > cap else CardTokens.HUB_INK, s)
	_ink_bar.set_meta("ink", [used, cap])
	_ink_bar.queue_redraw()
	if view == "tree":
		_refresh_tree_detail()
	else:
		_refresh_skills()
	if view == "tree":  # two wide actions (Whole / Reset sit over the tree)
		var half := (_side.size.x - CardTokens.BUILD_GAP * s) * 0.5
		_act_main.size.x = half
		_act_second.position.x = half + CardTokens.BUILD_GAP * s
		_act_second.size.x = half
		_act_third.visible = false
	else:
		var row_w: float = _main_size.x if _compact() else _side.size.x
		var row_x: float = -_side.position.x if _compact() else 0.0
		var third := (row_w - CardTokens.BUILD_GAP * s * 2.0) / 3.0
		_act_main.size.x = third
		_act_second.position.x = row_x + third + CardTokens.BUILD_GAP * s
		_act_second.size.x = third
	for b in [_act_main, _act_second, _act_third, _reset, _fit]:
		CarvedLook.plate_button(b, s)
		CardTokens.hub_fit(b, b.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(b.size), CardTokens.HUB_INK, s)
		CardTokens.readable_disabled(b, CardTokens.HUB_TAB_IDLE)
	_detail_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_detail_kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_detail_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_detail_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _draw_ink() -> void:
	var v: Array = _ink_bar.get_meta("ink", [0, 1])
	var r := Rect2(Vector2.ZERO, _ink_bar.size)
	_ink_bar.draw_rect(r, CardTokens.BUILD_INK_BACK)
	var cap := maxi(int(v[1]), 1)
	var used := int(v[0])
	var w := r.size.x * clampf(float(used) / float(cap), 0.0, 1.0)
	_ink_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(w, r.size.y)), CardTokens.BUILD_INK_OVER if used > cap else CardTokens.BUILD_INK_FILL)
	for i in range(1, cap):  # one notch per Ink point (count, not colour only)
		var x := r.size.x * float(i) / float(cap)
		_ink_bar.draw_line(Vector2(x, 0.0), Vector2(x, r.size.y), CardTokens.HUB_PAPER, maxf(1.0, _s * 2.0))
	_ink_bar.draw_rect(r, CardTokens.HUB_INK, false, maxf(1.0, _s * 2.0))


func _set_detail(title: String, kind: String, body: String, note: String, note_good: bool = false) -> void:
	_detail_raw = [title, kind, note]
	_detail_note_good = note_good
	_detail_body.text = body
	_layout_detail()


## Screen px of a Build reading size: the token scaled, never under its own floor (nor FONT_MIN).
func _px(size: int, floor_px: int) -> int:
	return maxi(maxi(int(round(size * _s)), floor_px), CardTokens.FONT_MIN)


## Puts `text` in `l` at `px`: each paragraph shrinks (never under FONT_MIN) then wraps to `max_lines`
## (client/hub_look.gd fit_text, all paragraphs at one size). Returns the height the label needs.
func _fit_into(l: Label, text: String, px: int, width: float, max_lines: int, face: String, color: Color) -> float:
	CardTokens.hub_text(l, CardTokens.FONT_MIN, color, 1.0, 0, face)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	if text.is_empty() or width <= 1.0:
		l.text = text
		return 0.0
	var pars := text.split("\n")
	var low := px
	for par in pars:
		low = mini(low, int(HubLook.fit_text(par, px, width, 1.0, max_lines, face)["px"]))
	var out: Array = []
	var lines := 0
	for par in pars:
		var f: Dictionary = HubLook.fit_text(par, low, width, 1.0, max_lines, face)
		out.append(f["text"])
		lines += int(f["lines"])
	l.text = "\n".join(out)
	CardTokens.set_font_px(l, low)
	var font := HubLook.font_of(face)
	return float(lines) * (font.get_height(low) if font != null else low * CardTokens.FIT_LINE_HEIGHT)


## The details box: name, kind / tags and the note at their fitted heights, the description scrolls under them.
func _layout_detail() -> void:
	if _detail_box == null or _detail_box.size.x <= 1.0:
		return
	var pad := 12.0 * _s
	var w := _detail_box.size.x - pad * 2.0
	var head_px := _px(CardTokens.FONT_BUILD_READ_HEAD, CardTokens.FONT_BUILD_READ_HEAD_FLOOR)
	var y := pad * 0.4
	var h := _fit_into(_detail_title, str(_detail_raw[0]), _px(CardTokens.FONT_BUILD_READ_TITLE, CardTokens.FONT_BUILD_READ_TITLE_FLOOR), w, 2, "display", CardTokens.HUB_INK)
	_detail_title.position = Vector2(pad, y)
	_detail_title.size = Vector2(w, h)
	y += h
	h = _fit_into(_detail_kind, str(_detail_raw[1]), head_px, w, 2, "medium", CardTokens.HUB_SUBTEXT)
	_detail_kind.position = Vector2(pad, y)
	_detail_kind.size = Vector2(w, h)
	y += h
	h = _fit_into(_detail_note, str(_detail_raw[2]), head_px, w, CardTokens.BUILD_DETAIL_NOTE_LINES, "medium", CardTokens.BUILD_GOOD if _detail_note_good else CardTokens.BUILD_BAD)
	_detail_note.visible = h > 0.0  # (an empty label still keeps one line of height)
	_detail_note.position = Vector2(pad, y)
	_detail_note.size = Vector2(w, h)
	y += h + 6.0 * _s
	_detail_scroll.position = Vector2(pad, y)
	_detail_scroll.size = Vector2(w, maxf(_detail_box.size.y - y - pad * 0.5, 10.0))
	_detail_body.custom_minimum_size = Vector2(w - 10.0 * _s, 0.0)
	CardTokens.hub_text(_detail_body, CardTokens.FONT_MIN, CardTokens.HUB_INK, 1.0, 0, "medium")
	CardTokens.set_font_px(_detail_body, _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR))
	_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _action(b: Button, text: String, on: bool, show: bool = true) -> void:
	b.visible = show
	b.text = text
	b.disabled = not on


# ------------------------------------------------------------------ tree details
func _refresh_tree_detail() -> void:
	var data = CardBuild.content().data
	_reset.text = CardTokens.t("build_reset_confirm") if _reset_armed else CardTokens.t("build_reset")
	_reset.visible = true
	_reset.disabled = (build["nodes"] as Array).is_empty()
	_fit.text = CardTokens.t("build_fit")
	if sel_node == "" or not data.nodes.has(sel_node):
		_set_detail(CardTokens.class_name_of(card), CardTokens.t("build_level") % level, CardTokens.t("build_tap_node"), "")
		_action(_act_main, CardTokens.t("build_allocate") % 0, false)
		_action(_act_second, CardTokens.t("build_refund"), false)
		return
	var n: Dictionary = data.nodes[sel_node]
	var lines: Array = []
	var attrs: Dictionary = n.get("attributes", {})
	if not attrs.is_empty():
		var parts: Array = []
		for a in ["weight", "wit", "heart", "flick"]:
			if attrs.has(a):
				parts.append("+%d %s" % [int(attrs[a]), CardTokens.t("build_attr_" + a)])
		lines.append("  ".join(parts))
	for m in n.get("mods", []):
		lines.append(mod_text(m))
	if str(n.get("text", "")) != "":
		lines.append(CardTokens.desc(n, "text"))
	var req: Dictionary = n.get("requires", {})
	if not req.is_empty():
		var rq: Array = []
		for ax in req:
			rq.append("%s %d" % [str(ax).capitalize(), int(req[ax])])
		lines.append(CardTokens.t("build_needs_axes") % ", ".join(rq))
	if CardBuild.is_element_node(sel_node):
		var picked := str(CardBuild.elements_of(build).get(sel_node, ""))
		lines.append(CardTokens.t("build_element_chosen") % CardTokens.t("build_element_" + picked) if picked != "" else CardTokens.t("build_element_pick_first"))
	var taken: bool = (build["nodes"] as Array).has(sel_node)
	var note := ""
	var good := false
	var path := CardBuild.path_to(build, card, sel_node)
	if taken:
		var why := CardBuild.refund_problem(build, card, level, sel_node)
		note = CardTokens.t("build_allocated") if why.is_empty() else _reason("build_no_refund_", why)
		good = why.is_empty()
		_action(_act_main, CardTokens.t("build_allocate") % 0, false)
		_action(_act_second, CardTokens.t("build_refund"), why.is_empty())
	else:
		var why := CardBuild.allocate_problem(build, card, level, sel_node)
		if why.is_empty():
			note = CardTokens.t("build_cost_one") if path.size() == 1 else CardTokens.t("build_cost") % path.size()
			good = true
		else:
			note = _reason("build_no_alloc_", why)
		_action(_act_main, CardTokens.t("build_allocate") % path.size(), why.is_empty())
		_action(_act_second, CardTokens.t("build_refund"), false)
	_set_detail(str(n.get("name", sel_node)), CardTokens.t("build_kind_" + str(n["kind"])), "\n".join(lines), note, good)


func _reason(prefix: String, why: Dictionary) -> String:
	var key := prefix + str(why.get("key", ""))
	var args: Array = why.get("args", [])
	var text := CardTokens.t(key)
	if args.is_empty():
		return text
	var shown: Array = args.map(func(a): return CardTokens.t("build_attr_" + str(a)) if a is String and ["weight", "wit", "heart", "flick"].has(a) else a)
	return text % shown


## A tree / buff mod as a short line ("+5% damage (heavy)").
static func mod_text(m: Dictionary) -> String:
	var stat := str(m.get("stat", ""))
	var v := float(m.get("value", 0.0))
	var words := stat.replace("_", " ")
	var t := ""
	match stat:
		"stat_as":
			t = "%d%% of %s counts as %s" % [int(round(v * 100.0)), str(m.get("from", "")).to_upper(), str(m.get("to", "")).to_upper()]
		"gain_as":
			t = "gain %d%% of %s as %s" % [int(round(v * 100.0)), str(m.get("from", "")), str(m.get("to", ""))]
		_:
			match str(m.get("kind", "")):
				"increased":
					t = "%s%d%% %s" % ["+" if v >= 0.0 else "", int(round(v * 100.0)), words]
				"more":
					t = "%d%% %s %s" % [int(round(absf(v) * 100.0)), "more" if v >= 0.0 else "less", words]
				_:
					t = "%s%s %s" % ["+" if v >= 0.0 else "", str(int(v)) if v == floor(v) else str(v), words]
	var tags: Array = m.get("tags", [])
	if stat == "element_bonus":  # Boss 2026-12-09: the ONE element stat; a chosen node's element is the player's pick
		t = t.replace("element bonus", CardTokens.t("build_element_damage"))
	if m.has("type"):
		t += " (%s)" % (CardTokens.t("build_element_your_pick") if str(m["type"]) == "chosen" else str(m["type"]))
	if not tags.is_empty():
		t += " (%s)" % ", ".join(tags)
	if m.has("kit"):
		t += " [%s]" % ", ".join(m["kit"])
	if m.has("while"):
		t += " while %s" % str(m["while"])
	return t


# ------------------------------------------------------------------ skills page
func _refresh_skills() -> void:
	var c = CardBuild.content()
	var skills: Array = build["skills"]
	var lr := CardBuild.level_rules(level)
	var extra := 1 if CardBuild.flags_of(build["nodes"]).has("extra_rune") else 0
	var sockets := mini(3, int(lr["sockets"])) + extra
	var max_s := int(CardBuild.flags_of(build["nodes"]).get("max_skills", CardBuild.MAX_SKILLS))
	_skills_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for i in _skill_rows.size():
		var row: Dictionary = _skill_rows[i]
		var has := i < skills.size()
		var sid: String = str(skills[i]["id"]) if has else ""
		var sb: Button = row["skill"]
		var open_slot := i < max_s
		# Boss 2026-12-08: a kept skill the held weapon cannot use stays in its slot, drawn solid-dimmed with the reason
		var off_weapon := has and not CardBuild.weapon_problem(weapon, sid).is_empty()
		_cell_look(sb, icon("skills", sid) if has else null, i == sel_skill, not open_slot or off_weapon)
		sb.disabled = not open_slot
		var nm: Label = row["name"]
		var line := ""
		if has:
			line = str(c.skills[sid].get("name", sid))
			if off_weapon:
				line += "
" + CardTokens.t("build_weapon_mismatch") % str(c.skills[sid]["requires"])
		elif i == skills.size() and open_slot:
			line = CardTokens.t("build_choose_skill")
		else:
			line = CardTokens.t("build_slot_empty")
		_fit_into(nm, line, _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR), nm.size.x, 1 if line.contains("\n") else 2, "medium",
			CardTokens.HUB_INK if has and not off_weapon else CardTokens.HUB_TAB_IDLE)
		for part in [row["back"], row["skill"], row["name"]] + (row["sockets"] as Array):
			(part as CanvasItem).modulate.a = 0.55 if off_weapon else 1.0  # (the whole row dims, runes too)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var runes: Array = skills[i]["runes"] if has else []
		for k in (row["sockets"] as Array).size():
			var rb: Button = row["sockets"][k]
			var open := has and k < sockets
			var rid: String = str(runes[k]["id"]) if k < runes.size() else ""
			rb.visible = has
			_cell_look(rb, icon("runes", rid) if rid != "" else null, false, not open)
			rb.disabled = not open
			rb.tooltip_text = "" if open else CardTokens.t("build_socket_locked") % _socket_level(k + 1)
	_refresh_skill_detail(sockets)


func _socket_level(count: int) -> int:
	for pair in CardBuild.content().rules.get("level", {}).get("sockets_by_level", []):
		if int(pair[1]) >= count:
			return int(pair[0])
	return 50


func _refresh_skill_detail(_sockets: int) -> void:
	var c = CardBuild.content()
	var skills: Array = build["skills"]
	_action(_act_third, CardTokens.t("build_remove"), false)
	if sel_skill < 0 or sel_skill >= skills.size():
		var body := CardTokens.t("build_skills_hint")
		_set_detail(CardTokens.class_name_of(card), CardTokens.t("build_level") % level, body, CardTokens.t("build_no_skill") if skills.is_empty() else "")
		_action(_act_main, CardTokens.t("build_choose_skill"), skills.size() < int(CardBuild.flags_of(build["nodes"]).get("max_skills", CardBuild.MAX_SKILLS)))
		_action(_act_second, CardTokens.t("build_preview"), false)
		return
	var sid := str(skills[sel_skill]["id"])
	var d: Dictionary = c.skills.get(sid, {})
	var tx: Dictionary = _text.get("skills", {}).get(sid, {})
	var lines: Array = []
	lines.append(CardTokens.t("build_skill_line") % [_num(float(d.get("cd", 0))), _requires_text(str(d.get("requires", "none")))])
	if not tx.is_empty():
		lines.append(CardTokens.desc(tx, "delivery"))
		lines.append(CardTokens.desc(tx, "text"))
	for r in skills[sel_skill]["runes"]:
		var rd: Dictionary = c.runes.get(str(r["id"]), {})
		var rt: Dictionary = _text.get("runes", {}).get(str(r["id"]), {})
		lines.append("%s %s: %s" % [str(rd.get("name", r["id"])), CardTokens.BUILD_ROMAN[clampi(int(r["tier"]), 1, 3)], CardTokens.desc(rt, "text")])
	var problems: Array = CardBuild.problems(build, card, level, weapon)
	var note := ""
	for pr in problems:
		if str(pr).contains(sid):
			note = str(pr)
			break
	var title := str(d.get("name", sid))
	_set_detail(title, ", ".join(d.get("tags", [])), "\n".join(lines), note)
	_action(_act_main, CardTokens.t("build_change_skill"), true)
	_action(_act_second, CardTokens.t("build_preview"), true)
	_action(_act_third, CardTokens.t("build_remove"), true)


func _requires_text(req: String) -> String:
	if req == "none" or req == "weapon":
		return CardTokens.t("build_requires_" + req)
	return CardTokens.t("build_needs_weapon") % req


static func _num(v: float) -> String:
	return str(int(v)) if v == floor(v) else "%.1f" % v


## The build icon of a skill / rune (art/ui/build_icons/<kind>/<id>_128.png), null when missing.
static func icon(kind: String, id: String) -> Texture2D:
	if id == "":
		return null
	var path := ICONS % [kind, id]
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## A skill / rune cell: icon on a parchment chip; chosen = dark-gold ring; locked = greyed + a diagonal bar (shape, not
## colour only); empty = "+".
func _cell_look(b: Button, tex: Texture2D, chosen: bool, locked: bool) -> void:
	CarvedLook.chip_button(b, _s, chosen, locked)
	b.icon = tex
	b.text = "" if tex != null or locked else "+"
	CardTokens.hub_text(b, CardTokens.FONT_BUILD_NAME, CardTokens.HUB_TAB_IDLE, _s)
	b.set_meta("locked", locked)
	if not b.draw.is_connected(_draw_cell_mark.bind(b)):
		b.draw.connect(_draw_cell_mark.bind(b))
	b.queue_redraw()


func _draw_cell_mark(b: Button) -> void:
	if not bool(b.get_meta("locked", false)):
		return
	var r := Rect2(Vector2.ZERO, b.size).grow(-b.size.x * 0.08)
	b.draw_rect(r, CardTokens.BUILD_LOCKED)
	var w := maxf(3.0 * _s, 2.0)
	b.draw_line(r.position + Vector2(r.size.x * 0.18, r.size.y * 0.82), r.position + Vector2(r.size.x * 0.82, r.size.y * 0.18), CardTokens.BUILD_LABEL_OUTLINE, w * 1.8)
	b.draw_line(r.position + Vector2(r.size.x * 0.18, r.size.y * 0.82), r.position + Vector2(r.size.x * 0.82, r.size.y * 0.18), CardTokens.HUB_PAPER, w)


# ================================================================== actions
func _on_main() -> void:
	if view == "tree":
		if sel_node != "" and CardBuild.allocate_problem(build, card, level, sel_node).is_empty():
			await begin_allocate(sel_node)
	elif sel_skill >= 0 and sel_skill < (build["skills"] as Array).size():
		open_skill_picker(sel_skill)
	else:
		open_skill_picker((build["skills"] as Array).size())


func _on_second() -> void:
	if view == "tree":
		if sel_node != "" and CardBuild.refund_problem(build, card, level, sel_node).is_empty():
			await _send(CardBuild.without_node(build, level, sel_node))
	elif sel_skill >= 0 and sel_skill < (build["skills"] as Array).size():
		open_preview(sel_skill)


func _on_third() -> void:
	if sel_skill >= 0 and sel_skill < (build["skills"] as Array).size():
		var b := build.duplicate(true)
		(b["skills"] as Array).remove_at(sel_skill)
		sel_skill = mini(sel_skill, (b["skills"] as Array).size() - 1)
		await _send(b)


func _on_reset() -> void:
	if not _reset_armed:
		_reset_armed = true
		_refresh_view()
		return
	_reset_armed = false
	var b := CardBuild.trimmed({"nodes": [], "skills": build["skills"]}, card, level, weapon)
	if await _send(b):
		_say(CardTokens.t("build_reset_done"))


func _on_skill_cell(i: int) -> void:
	var skills: Array = build["skills"]
	if i < skills.size():
		if sel_skill == i:
			open_skill_picker(i)
		else:
			select_skill(i)
	else:
		open_skill_picker(skills.size())  # any empty slot adds the next skill


func _on_socket(i: int, k: int) -> void:
	sel_skill = i
	open_rune_picker(i, mini(k, (build["skills"][i]["runes"] as Array).size()))


## Sends the whole build; true when the server took it.
func _send(b: Dictionary) -> bool:
	if not run.is_valid():
		return false
	var result: Dictionary = await run.call({"type": "card_build", "class": card, "build": CardBuild.canonical(b)})
	refresh()
	if sel_node != "":
		tree_view.set_selection(sel_node, CardBuild.path_to(build, card, sel_node))
	return result.get("ok", false)


func _say(text: String) -> void:
	if say.is_valid():
		say.call(text)


# ================================================================== pickers
## Opens the skill picker for slot `slot` (a new skill when slot == the skill count).
func open_skill_picker(slot: int) -> void:
	picker_kind = "skill"
	picker_slot = slot
	picker_socket = -1
	var skills: Array = build["skills"]
	picker_choice = str(skills[slot]["id"]) if slot < skills.size() else ""
	_picker_title_raw = CardTokens.t("build_pick_skill_title") % (slot + 1)
	var ids: Array = CardBuild.content().skills.keys()
	ids.sort_custom(func(a, b2) -> bool:
		var la := not _skill_lock(a).is_empty()
		var lb := not _skill_lock(b2).is_empty()
		return (not la and lb) or (la == lb and str(CardBuild.content().skills[a]["name"]) < str(CardBuild.content().skills[b2]["name"])))
	_fill_picker(ids, "skills")


## Opens the rune picker for skill `slot`, socket `socket`.
func open_rune_picker(slot: int, socket: int) -> void:
	if slot < 0 or slot >= (build["skills"] as Array).size():
		return
	picker_kind = "rune"
	picker_slot = slot
	picker_socket = socket
	var runes: Array = build["skills"][slot]["runes"]
	picker_choice = str(runes[socket]["id"]) if socket < runes.size() else ""
	var sname := str(CardBuild.content().skills[str(build["skills"][slot]["id"])]["name"])
	_picker_title_raw = CardTokens.t("build_pick_rune_title") % [sname, socket + 1]
	var cats: Array = preload("res://logic/build/vocab.gd").RUNE_CATEGORIES
	var ids: Array = CardBuild.content().runes.keys()
	ids.sort_custom(func(a, b2) -> bool:
		var la := not _rune_lock(a).is_empty()
		var lb := not _rune_lock(b2).is_empty()
		if la != lb:
			return lb
		var ca := cats.find(str(CardBuild.content().runes[a]["category"]))
		var cb := cats.find(str(CardBuild.content().runes[b2]["category"]))
		return ca < cb or (ca == cb and str(a) < str(b2)))
	_fill_picker(ids, "runes")


func close_picker() -> void:
	picker_kind = ""
	if _picker != null:
		_picker.visible = false


func _skill_lock(id: String) -> Dictionary:
	var replacing := picker_slot if picker_slot < (build["skills"] as Array).size() else -1
	return CardBuild.skill_problem(build, card, weapon, id, replacing)


func _rune_lock(id: String) -> Dictionary:
	var runes: Array = build["skills"][picker_slot]["runes"]
	var replacing := picker_socket if picker_socket < runes.size() else -1
	return CardBuild.rune_problem(build, card, level, weapon, picker_slot, id, replacing)


func _fill_picker(ids: Array, kind: String) -> void:
	while _picker_cells.size() < ids.size():
		var cell := _icon_button(Callable())
		_picker_grid.add_child(cell)
		_picker_cells.append(cell)
	for n in _picker_cells.size():
		var cell: Button = _picker_cells[n]
		cell.visible = n < ids.size()
		if n >= ids.size():
			continue
		var id := str(ids[n])
		cell.name = "Pick_" + id
		cell.set_meta("id", id)
		for cnx in cell.pressed.get_connections():
			cell.pressed.disconnect(cnx["callable"])
		cell.pressed.connect(_highlight.bind(id))
		var locked := not (_skill_lock(id) if kind == "skills" else _rune_lock(id)).is_empty()
		cell.tooltip_text = str((CardBuild.content().skills if kind == "skills" else CardBuild.content().runes)[id]["name"])
		_cell_look(cell, icon(kind, id), id == picker_choice, locked)
		cell.custom_minimum_size = Vector2.ONE * maxf(CardTokens.BUILD_PICK_CELL * _s, CardTokens.BUILD_TAP * _s * 0.9)
	if picker_choice == "" and not ids.is_empty():
		picker_choice = str(ids[0])  # the first (usable) entry is shown in the info pane at once
	for cell in _picker_cells:
		if (cell as Button).visible:
			var cid := str(cell.get_meta("id", ""))
			_cell_look(cell, icon(kind, cid), cid == picker_choice, not (_skill_lock(cid) if kind == "skills" else _rune_lock(cid)).is_empty())
	_picker.visible = true
	_layout_picker()
	_show_pick_info()
	_picker_scroll.scroll_vertical = 0


func _highlight(id: String) -> void:
	if picker_choice == id and (_skill_lock(id) if picker_kind == "skill" else _rune_lock(id)).is_empty():
		_choose_picked()  # a second tap on the highlighted entry chooses it
		return
	picker_choice = id
	for cell in _picker_cells:
		if (cell as Button).visible:
			var cid := str(cell.get_meta("id", ""))
			var locked := not (_skill_lock(cid) if picker_kind == "skill" else _rune_lock(cid)).is_empty()
			_cell_look(cell, icon("skills" if picker_kind == "skill" else "runes", cid), cid == picker_choice, locked)
	_show_pick_info()


func _show_pick_info() -> void:
	var c = CardBuild.content()
	if picker_choice == "":
		_picker_note_raw = ""
		_picker_info.text = CardTokens.t("build_skills_hint")
		_picker_choose.disabled = true
		_picker_preview.disabled = true
		_layout_pick_info()
		return
	var lines: Array = []
	var why := {}
	if picker_kind == "skill":
		var d: Dictionary = c.skills[picker_choice]
		var tx: Dictionary = _text.get("skills", {}).get(picker_choice, {})
		lines.append(str(d["name"]))
		lines.append(CardTokens.t("build_skill_line") % [_num(float(d.get("cd", 0))), _requires_text(str(d.get("requires", "none")))])
		if not tx.is_empty():
			lines.append(CardTokens.desc(tx, "delivery"))
			lines.append(CardTokens.desc(tx, "text"))
		why = _skill_lock(picker_choice)
	else:
		var rd: Dictionary = c.runes[picker_choice]
		var rt: Dictionary = _text.get("runes", {}).get(picker_choice, {})
		var tier := CardBuild.best_tier(build["nodes"], level, picker_choice)
		lines.append(str(rd["name"]))
		lines.append(CardTokens.t("build_rune_line") % [CardTokens.t("build_cat_" + str(rd["category"])), int(rd.get("ink", 1)), CardTokens.BUILD_ROMAN[tier]])
		if not rt.is_empty():
			lines.append(CardTokens.desc(rt, "text"))
			if str(rt.get("price", "")) != "":
				lines.append("- " + CardTokens.desc(rt, "price"))
		var attr := CardTokens.t("build_attr_" + str(rd.get("attr", "")))
		if bool(rd.get("legend", false)):
			lines.append(CardTokens.t("build_rune_legend_need") % [attr, CardTokens.t("build_attr_" + str(rd.get("attr2", "")))])
		else:
			lines.append(CardTokens.t("build_rune_tier_need") % [attr, attr])
		why = _rune_lock(picker_choice)
	var head: String = lines.pop_front()
	_picker_note_raw = head + ("\n" + _lock_text(why) if not why.is_empty() else "")
	_picker_note_good = why.is_empty()
	_picker_info.text = "\n".join(lines)
	_picker_choose.disabled = not why.is_empty()
	_picker_preview.disabled = false  # (a locked entry can still be watched)
	_layout_pick_info()


## The picker's info column: the entry name + lock reason (fitted, coloured and worded), the description scrolls under it.
func _layout_pick_info() -> void:
	if _picker_info_rect.size.x <= 1.0:
		return
	var r := _picker_info_rect
	var h := _fit_into(_picker_note, _picker_note_raw, _px(CardTokens.FONT_BUILD_READ_HEAD, CardTokens.FONT_BUILD_READ_HEAD_FLOOR), r.size.x, CardTokens.BUILD_DETAIL_NOTE_LINES,
		"medium", CardTokens.BUILD_GOOD if _picker_note_good else CardTokens.BUILD_BAD)
	_picker_note.visible = h > 0.0
	_picker_note.position = r.position
	_picker_note.size = Vector2(r.size.x, h)
	var y := h + 6.0 * _s
	_picker_info_scroll.position = r.position + Vector2(0.0, y)
	_picker_info_scroll.size = Vector2(r.size.x, maxf(r.size.y - y, 10.0))
	_picker_info.custom_minimum_size = Vector2(r.size.x - 10.0 * _s, 0.0)
	CardTokens.hub_text(_picker_info, CardTokens.FONT_MIN, CardTokens.HUB_INK, 1.0, 0, "medium")
	CardTokens.set_font_px(_picker_info, _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR))
	_picker_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for b in [_picker_choose, _picker_preview]:
		CardTokens.readable_disabled(b, CardTokens.HUB_TAB_IDLE)


func _lock_text(why: Dictionary) -> String:
	var key := str(why.get("key", ""))
	var args: Array = why.get("args", [])
	match key:
		"weapon": return CardTokens.t("build_needs_weapon") % args[0]
		"attr": return CardTokens.t("build_needs_attr") % [CardTokens.t("build_attr_" + str(args[0])), args[1], args[2]]
		"chosen": return CardTokens.t("build_skill_chosen") if picker_kind == "skill" else CardTokens.t("build_rune_chosen")
		"full": return CardTokens.t("build_skill_full") % args[0]
		"category": return CardTokens.t("build_rune_category") % CardTokens.t("build_cat_" + str(args[0]))
		"sockets": return CardTokens.t("build_rune_sockets") % args[0]
		"kit": return CardTokens.t("build_rune_kit") % args[0]
		"tags": return CardTokens.t("build_rune_tags") % args[0]
		"legend": return CardTokens.t("build_rune_legend") % [CardTokens.t("build_attr_" + str(args[0])), args[1]]
		"ink": return CardTokens.t("build_rune_ink") % [args[0], args[1]]
	return CardTokens.error_text("invalid_build")


## Puts the highlighted entry into the slot / socket (refused entries never get here: Choose is off).
func pick(id: String) -> void:
	picker_choice = id
	_choose_picked()


func _choose_picked() -> void:
	if picker_choice == "" or picker_kind == "":
		return
	var b := build.duplicate(true)
	if picker_kind == "skill":
		if not _skill_lock(picker_choice).is_empty():
			return
		var entry := {"id": picker_choice, "runes": []}
		if picker_slot < (b["skills"] as Array).size():
			entry["runes"] = b["skills"][picker_slot]["runes"]
			b["skills"][picker_slot] = entry
		else:
			(b["skills"] as Array).append(entry)
		b = CardBuild.trimmed(b, card, level, weapon)  # runes that do not fit the new skill come off
		sel_skill = mini(picker_slot, (b["skills"] as Array).size() - 1)
	else:
		if not _rune_lock(picker_choice).is_empty():
			return
		var runes: Array = b["skills"][picker_slot]["runes"]
		var entry := {"id": picker_choice, "tier": CardBuild.best_tier(b["nodes"], level, picker_choice)}
		if picker_socket < runes.size():
			runes[picker_socket] = entry
		else:
			runes.append(entry)
	close_picker()
	await _send(b)


## Removes the rune in socket `socket` of skill `slot`.
func remove_rune(slot: int, socket: int) -> void:
	var b := build.duplicate(true)
	(b["skills"][slot]["runes"] as Array).remove_at(socket)
	await _send(b)


# ================================================================== preview
## The skill+rune VFX preview over the screen: the 16:9 stage, the summary under it, a row of skill chips (every equipped
## skill, plus the picker's entry when opened from a picker) that switch the stage in place, and Close. Left / Right
## (keys, gamepad) step through the chips.
## Opens on skill row `slot`.
func open_preview(slot: int) -> void:
	if slot < 0 or slot >= (build["skills"] as Array).size():
		return
	_open_preview_list(_equipped_previews(), slot)


## Opens / switches to skill `id` with `runes` (picker entries: a skill not equipped yet, or a slot's skill + a new rune).
func preview_skill(id: String, runes: Array, slot: int = -1) -> void:
	var list := _equipped_previews()
	var entry := {"id": id, "runes": runes.duplicate(), "slot": slot}
	var at := -1
	for i in list.size():
		if int(list[i]["slot"]) == slot and slot >= 0:
			list[i] = entry  # (the slot's skill with the rune being tried)
			at = i
		elif slot < 0 and str(list[i]["id"]) == id:
			at = i
	if at < 0:
		list.append(entry)
		at = list.size() - 1
	_open_preview_list(list, at)


## The picker's Preview: the highlighted skill (bare), or the slot's skill with the highlighted rune in the socket.
func preview_picked() -> void:
	if picker_choice == "" or picker_kind == "":
		return
	if picker_kind == "skill":
		preview_skill(picker_choice, [])
		return
	var runes: Array = (build["skills"][picker_slot]["runes"] as Array).map(func(r): return str(r["id"]))
	if picker_socket < runes.size():
		runes[picker_socket] = picker_choice
	elif not runes.has(picker_choice):
		runes.append(picker_choice)
	preview_skill(str(build["skills"][picker_slot]["id"]), runes, picker_slot)


func _equipped_previews() -> Array:
	var out: Array = []
	var skills: Array = build.get("skills", [])
	for i in skills.size():
		out.append({"id": str(skills[i]["id"]), "runes": (skills[i]["runes"] as Array).map(func(r): return str(r["id"])), "slot": i})
	return out


func _open_preview_list(list: Array, index: int) -> void:
	if preview == null:
		_build_preview()
	preview_list = list
	var bar: Control = preview.get_node("Board/Chips")
	for c in bar.get_children():
		bar.remove_child(c)
		c.queue_free()
	for i in list.size():
		var chip := _icon_button(show_preview_index.bind(i))
		chip.name = "PreviewChip%d" % i
		chip.tooltip_text = _skill_name(str(list[i]["id"]))
		bar.add_child(chip)
	preview_index = -1
	show_preview_index(index)
	_layout_preview()
	(bar.get_child(clampi(index, 0, bar.get_child_count() - 1)) as Control).grab_focus.call_deferred()


## Shows entry `i` of the preview list on the open stage (the stage drops the previous skill's effects at once).
func show_preview_index(i: int) -> void:
	if preview == null or preview_list.is_empty():
		return
	i = posmod(i, preview_list.size())
	var e: Dictionary = preview_list[i]
	preview_index = i
	preview_view.show_skill(str(e["id"]), e["runes"])
	var bar: Control = preview.get_node("Board/Chips")
	for k in bar.get_child_count():
		var chip: Button = bar.get_child(k)
		_cell_look(chip, icon("skills", str(preview_list[k]["id"])), k == i, false)
	_layout_preview()


func _skill_name(id: String) -> String:
	return str(CardBuild.content().skills.get(id, {}).get("name", id))


func _build_preview() -> void:
	preview = Control.new()
	preview.name = "PreviewPopup"
	preview.top_level = true  # over the whole screen (a phone needs every pixel for the 16:9 window)
	preview.mouse_filter = Control.MOUSE_FILTER_STOP
	var pop := preview
	pop.draw.connect(func() -> void: pop.draw_rect(Rect2(Vector2.ZERO, pop.size), CardTokens.BUILD_SHADE))
	add_child(preview)
	var board := Control.new()
	board.name = "Board"
	board.mouse_filter = Control.MOUSE_FILTER_STOP
	preview.add_child(board)
	var title := CardTokens.label("", CardTokens.FONT_BUILD_READ_TITLE, CardTokens.HUB_INK, _s, 0, "display")
	title.name = "Title"
	board.add_child(title)
	preview_view = VfxPreview.new()
	preview_view.name = "Vfx"
	board.add_child(preview_view)
	var summary := CardTokens.label("", CardTokens.FONT_BUILD_READ, CardTokens.HUB_INK, _s, 0, "medium")
	summary.name = "Summary"
	summary.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	board.add_child(summary)
	var chips := Control.new()
	chips.name = "Chips"
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(chips)
	var close := Button.new()
	close.name = "PreviewClose"
	close.text = CardTokens.t("build_close")
	close.focus_mode = Control.FOCUS_ALL
	close.pressed.connect(close_preview)
	board.add_child(close)
	preview_view.composed.connect(func(_text: String) -> void: _layout_preview.call_deferred())


func close_preview() -> void:
	if preview != null:
		preview.queue_free()
		preview = null
		preview_view = null
		preview_list = []
		preview_index = -1


func _layout_preview() -> void:
	if preview == null:
		return
	var s := _s
	var gap := CardTokens.BUILD_GAP * s
	var tap := CardTokens.BUILD_TAP * s
	var screen := get_viewport_rect().size
	preview.position = Vector2.ZERO
	preview.size = screen
	var board: Control = preview.get_node("Board")
	var frame := CarvedLook.board_frame(s) + gap * 0.5
	var title_px := _px(CardTokens.FONT_BUILD_READ_TITLE, CardTokens.FONT_BUILD_READ_TITLE_FLOOR)
	var read_px := _px(CardTokens.FONT_BUILD_READ, CardTokens.FONT_BUILD_READ_FLOOR)
	var title_h := title_px * CardTokens.FIT_LINE_HEIGHT * 1.15
	var summary_h := read_px * CardTokens.FIT_LINE_HEIGHT * CardTokens.FIT_MAX_LINES + gap * 0.3
	# the 16:9 window as big as fits under the title and over the summary + the chips / Close row
	var room := screen - Vector2(frame * 2.0 + 32.0 * s, frame * 2.0 + title_h + summary_h + tap + gap * 2.0)
	var view_w := minf(room.x, room.y * 16.0 / 9.0)
	view_w = minf(view_w, CardTokens.BUILD_PREVIEW.x * s * 1.4)
	var view_h := view_w * 9.0 / 16.0
	var chips: Control = board.get_node("Chips")
	var n := chips.get_child_count()
	var close: Button = board.get_node("PreviewClose")
	var close_w := minf(300.0 * s, 260.0)
	var row_w := n * tap + maxi(n - 1, 0) * gap * 0.5 + gap * 1.5 + close_w
	var bw := maxf(maxf(view_w + frame * 2.0, row_w + frame * 2.8), minf(screen.x, 600.0 * s))
	bw = minf(bw, screen.x)
	var bh := view_h + frame * 2.0 + title_h + summary_h + tap + gap * 2.0
	board.size = Vector2(bw, bh)
	board.position = (screen - board.size) * 0.5
	CarvedLook.board(board, s)
	var inner_w := bw - frame * 2.8
	var title: Label = board.get_node("Title")
	var e: Dictionary = preview_list[preview_index] if preview_index >= 0 and preview_index < preview_list.size() else {}
	var head := _skill_name(str(e.get("id", preview_view.recipe)))
	if preview_list.size() > 1:
		head = "%s   %d / %d" % [head, preview_index + 1, preview_list.size()]
	title.position = Vector2(frame * 1.4, frame * 0.7)
	title.size = Vector2(inner_w, title_h)
	_fit_into(title, head, title_px, inner_w, 1, "display", CardTokens.HUB_INK)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var vfx: Control = board.get_node("Vfx")
	vfx.custom_minimum_size = Vector2.ZERO
	vfx.position = Vector2((bw - view_w) * 0.5, frame * 0.7 + title_h)
	vfx.size = Vector2(view_w, view_h)
	var summary: Label = board.get_node("Summary")
	summary.position = Vector2(frame * 1.4, vfx.position.y + view_h + gap * 0.3)
	summary.size = Vector2(inner_w, summary_h)
	_fit_into(summary, str(preview_view.summary), read_px, inner_w, CardTokens.FIT_MAX_LINES, "medium", CardTokens.HUB_INK)
	var row_y := bh - frame * 0.7 - tap
	var x := (bw - row_w) * 0.5
	for k in n:
		var chip: Button = chips.get_child(k)
		chip.position = Vector2(x, row_y)
		chip.size = Vector2(tap, tap)
		x += tap + gap * 0.5
	close.size = Vector2(close_w, tap)
	close.position = Vector2((bw + row_w) * 0.5 - close_w, row_y)
	CarvedLook.plate_button(close, s)
	CardTokens.hub_fit(close, close.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(close.size), CardTokens.HUB_INK, s)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if preview != null and preview_list.size() > 1 and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		show_preview_index(preview_index + (1 if event.is_action_pressed("ui_right") else -1))
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and (preview != null or picker_kind != "" or (_element != null and _element.visible)):
		if preview != null:
			close_preview()
		elif _element != null and _element.visible:
			close_element_picker()
		else:
			close_picker()
		get_viewport().set_input_as_handled()
