extends RefCounted
## Battle-screen buttons and name text in the popup look (data/ui/popup_style.json battle_ui; Boss 2026-11-30 on
## staging 0df47c06ef45: the Lag Report button, the squad room's "Next card" button and the name tags over heroes did not
## fit the ink look). Only when a popup_style option with a battle_ui block is live (option A); otherwise every caller
## keeps its old look. Display only.
##  - button(b, quiet): a dry ink stroke behind cream text in the readable face; never under 44 px tall (phone taps).
##    quiet = the Lag Report: smaller words, dimmer until hovered/pressed, but always shown.
##  - plate(control): a dry ink stroke behind a label (the squad room's synergy line).
##  - name_tag(): the Label3D over a hero (client/ink_name_tag.gd), readable face on a small stroke.

const CardTokens := preload("res://client/card_tokens.gd")
const InkPopups := preload("res://client/ink_popups.gd")
const MIN_TAP := 44.0  ## px: the smallest touch target (Apple HIG / Material: 44-48)


static func on() -> bool:
	return InkPopups.on() and not cfg().is_empty()


static func cfg() -> Dictionary:
	return InkPopups.section("battle_ui")


static func _stroke(flip: bool) -> TextureRect:
	var r := TextureRect.new()
	r.name = "InkStroke"
	r.texture = InkPopups.tex("bar_brush")
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.flip_h = flip
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.show_behind_parent = true
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


## Restyles `b` as an ink-stroke button. quiet: the Lag Report (smaller, dimmer at rest). Returns false when off.
static func button(b: Button, quiet: bool = false) -> bool:
	if not on():
		return false
	var c := cfg()
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 22.0
	empty.content_margin_right = 26.0
	for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(state, empty)
	var px := int(c.get("quiet_px" if quiet else "button_px", 16 if quiet else 20))
	CardTokens.style_text(b, px, InkPopups.hex(c.get("text"), CardTokens.HUB_CREAM), 1.0, CardTokens.OUTLINE_HUB, "medium", CardTokens.HUB_OUTLINE)
	b.add_theme_color_override("font_disabled_color", Color(InkPopups.hex(c.get("text"), CardTokens.HUB_CREAM), 0.55))
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, MIN_TAP)
	if b.get_node_or_null("InkStroke") == null:
		b.add_child(_stroke(bool(c.get("flip", false))))
	var stroke: TextureRect = b.get_node("InkStroke")
	var ink := InkPopups.col("ink")
	var rest := float(c.get("quiet_alpha" if quiet else "ink_alpha", 0.62 if quiet else 0.86))
	stroke.self_modulate = Color(ink, rest)
	if not b.has_meta("ink_styled"):
		b.set_meta("ink_styled", true)
		var lift := func() -> void:  # hover / press: the stroke darkens (the state is shape + tone, not colour alone)
			var hot := b.is_hovered() or b.button_pressed or b.has_focus()
			stroke.self_modulate = Color(ink, minf(1.0, rest + (0.22 if hot else 0.0)))
			b.self_modulate.a = 1.0 if hot or not quiet else float(c.get("quiet_text_alpha", 0.82))
		b.mouse_entered.connect(lift)
		b.mouse_exited.connect(lift)
		b.focus_entered.connect(lift)
		b.focus_exited.connect(lift)
		b.button_down.connect(lift)
		b.button_up.connect(lift)
		lift.call()
	return true


## A dry ink stroke behind `control` (a label line); its old carved skin is hidden. Returns false when off.
static func plate(control: Control) -> bool:
	if not on():
		return false
	for child in control.get_children():
		if child is Control and child.show_behind_parent and child.name != "InkStroke":
			(child as Control).visible = false  # (the carved dark pill)
	if control.get_node_or_null("InkStroke") == null:
		control.add_child(_stroke(false))
	(control.get_node("InkStroke") as TextureRect).self_modulate = Color(InkPopups.col("ink"), float(cfg().get("ink_alpha", 0.86)))
	if control is Label:
		CardTokens.style_text(control, int(cfg().get("line_px", 20)), InkPopups.hex(cfg().get("text"), CardTokens.HUB_CREAM), 1.0, CardTokens.OUTLINE_HUB, "medium", CardTokens.HUB_OUTLINE)
	return true


## The hero name tag Label3D (online rooms: "Name  hp / max" over each hero): the ink look when on, else null.
static func name_tag() -> Label3D:
	if not on():
		return null
	return preload("res://client/ink_name_tag.gd").new()
