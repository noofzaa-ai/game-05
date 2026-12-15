extends Button
## A hub item cell (shared by the character screen and the hub service panels: Blacksmith, Storage, Shop, Tailor).
## One square of the paper-doll or of the Storage grid: the carved slot tile (dark wood, carved gold rim), the real item icon (or the slot's
## shape), tier pips (1-4 diamonds, colour + count), "+N" refine, a "!" worn mark, the slot name when empty, a
## locked look, a gold "fits" frame. A Button: focus, keyboard / gamepad accept and touch.

const CardTokens := preload("res://client/card_tokens.gd")
const ItemAssets := preload("res://client/item_assets.gd")
const ItemIcon := preload("res://client/item_icon.gd")
const CarvedLook := preload("res://client/carved_look.gd")  ## carved slot tiles (Boss 2026-11-14)
const ItemText := preload("res://client/item_text.gd")
signal activated()

var key := ""  ## paper-doll "slot:index", "" for storage cells
var slot_id := ""
var index := 0
var item = null
var icon_tex: Texture2D
var caption := ""
var locked := false
var fits := false
var selected := false
var low := false  ## worn down (stats reduced)
var boss := false  ## a boss-drop piece (Boss 2026-11-21): boss-gold frame + four corner brackets (shape, not colour only)
var card_level := -1  ## level of the card this cell is viewed for (-1: the lead card), for the details level tag warning
var card_race := ""  ## gear art key of the card this cell is viewed for ("" = the lead card's): which art icon it shows
## A faint mirror of another worn piece (Boss 2026-12-10: the off-hand cell of a card holding a two-handed weapon shows
## that weapon tinted CardTokens.HUB_GHOST). Display only: `item` stays null, so nothing can be worn or taken off here.
var ghost = null
var _ghost_tex: Texture2D
var s := 1.0
var _tile: TextureRect  ## the leather tile, its own canvas item behind the cell (not mixed with the glyph draws)

func setup() -> void:
	_tile = CardTokens.carved_rect(CarvedLook.SLOT)
	_tile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tile.show_behind_parent = true
	add_child(_tile)
	focus_mode = Control.FOCUS_ALL
	CardTokens.bare_button(self, 1.0)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	gui_input.connect(_on_input)

## Shows `piece` as a ghost in this empty cell (null = none). Call after show_item.
func show_ghost(piece, rules) -> void:
	ghost = piece if item == null else null
	_ghost_tex = ItemAssets.icon(ghost, rules.catalog, _look_race()) if ghost != null and rules != null else null
	queue_redraw()


func show_item(p_item, rules, empty_caption: String) -> void:
	item = p_item
	ghost = null
	caption = empty_caption
	icon_tex = ItemAssets.icon(item, rules.catalog, _look_race()) if item != null and rules != null else null
	low = item != null and rules != null and item.durability_ratio() < rules.durability_full_above
	boss = item != null and rules != null and ItemText.is_boss_piece(str(item.item_id), rules)
	tooltip_text = ""
	queue_redraw()

## The art key whose look class armour shows in the icon (Boss 2026-11-16): `card_race` when the owner names the viewed
## card's, else the lead card's, "" outside a game.
func _look_race() -> String:
	if not card_race.is_empty():
		return card_race
	var state := get_node_or_null("/root/GameState")
	if state == null or state.get("profile") == null:
		return ""
	return preload("res://logic/card_deck.gd").gear_art(str(state.profile.lead_card()))


## The viewed card's level: set by the owner, else the lead card's, -1 outside a game.
func viewed_card_level() -> int:
	if card_level >= 0:
		return card_level
	var state := get_node_or_null("/root/GameState")
	if state == null or state.get("profile") == null:
		return -1
	return preload("res://logic/card_progress.gd").level_of(state.profile.card_deck, str(state.profile.lead_card()))


func _on_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	if button.button_index == MOUSE_BUTTON_RIGHT or (button.button_index == MOUSE_BUTTON_LEFT and button.double_click):
		activated.emit()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	_tile.texture = CarvedLook.tex(CarvedLook.SLOT_SELECTED if selected else CarvedLook.SLOT)
	_tile.modulate = CardTokens.HUB_LOCKED if locked else CardTokens.HUB_WHITE
	var font := CardTokens.medium_font()
	if item != null:
		var bounds := rect.grow(-size.x * 0.19)
		var shown: int = CardTokens.HUB_TIER.size() - 1 if boss else int(item.tier)  # boss-drop pieces show the top tier (Boss 2026-11-21)
		if icon_tex != null:
			var picture := icon_tex.get_size()
			var fit := minf(bounds.size.x / picture.x, bounds.size.y / picture.y)
			var fitted := picture * fit
			draw_texture_rect(icon_tex, Rect2(bounds.get_center() - fitted * 0.5 - Vector2(0.0, size.y * 0.03), fitted), false)
		else:
			ItemIcon.draw_icon(self, bounds, ItemIcon.shape_for(item.slot, item.weapon_type), _tier_color(shown))
		var count: int = clampi(shown + 1, 1, CardTokens.HUB_TIER.size())
		var r := size.x * 0.045
		for i in count:
			var c := Vector2(size.x * 0.5 + (float(i) - float(count - 1) * 0.5) * r * CardTokens.CHAR_PIP_SPACING, size.y * 0.86)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r - 1.0), c + Vector2(r + 1.0, 0), c + Vector2(0, r + 1.0), c + Vector2(-r - 1.0, 0)]), CardTokens.HUB_OUTLINE)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), _tier_color(shown))
		if item.refine_level > 0:
			var px := maxi(int(round(size.x * 0.2)), CardTokens.FONT_MIN)
			var words := "+%d" % item.refine_level
			var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var at := Vector2(size.x * 0.9 - w, size.y * 0.1 + px * 0.8)
			draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(2, int(px * 0.15)), CardTokens.HUB_OUTLINE)
			draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, CardTokens.HUB_REFINE)
		if boss:  # boss-drop piece: a boss-gold frame and an L bracket in each corner (the painted icon keeps its own colours)
			draw_boss_frame(self, rect, s)
		if low:  # worn down: a red disc with "!" top left (shape + colour)
			var rr := size.x * 0.1
			var cc := Vector2(size.x * 0.17, size.y * 0.17)
			draw_circle(cc, rr + 1.5, CardTokens.HUB_OUTLINE)
			draw_circle(cc, rr, CardTokens.HUB_BAR_LOW)
			var mp := maxi(int(rr * 1.7), 8)
			var mw := font.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, mp).x
			draw_string(font, cc + Vector2(-mw * 0.5, mp * 0.36), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, mp, CardTokens.HUB_BADGE_TEXT)
	elif ghost != null:  # the two-handed weapon's mirror: its icon, faint, no tier pips / refine / wear marks (not an item here)
		var bounds := rect.grow(-size.x * 0.19)
		var faint := CardTokens.HUB_GHOST
		if _ghost_tex != null:
			var picture := _ghost_tex.get_size()
			var fit := minf(bounds.size.x / picture.x, bounds.size.y / picture.y)
			var fitted := picture * fit
			var top_left := bounds.get_center() - fitted * 0.5 - Vector2(0.0, size.y * 0.03)
			draw_set_transform(Vector2(size.x, 0.0), 0.0, Vector2(-1.0, 1.0))  # mirrored left-right about the cell
			draw_texture_rect(_ghost_tex, Rect2(Vector2(size.x - top_left.x - fitted.x, top_left.y), fitted), false, faint)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			ItemIcon.draw_icon(self, bounds, ItemIcon.shape_for(ghost.slot, ghost.weapon_type), CardTokens.HUB_SLOT_TEXT * CardTokens.HUB_GHOST)
	elif not caption.is_empty():
		var on_phone := CardTokens.is_phone(get_viewport_rect().size)
		var design := CardTokens.panel_font(CardTokens.FONT_CHAR_SLOT, on_phone)
		var floor := CardTokens.PHONE_TEXT_FLOOR if on_phone else CardTokens.FONT_MIN
		var px := maxi(int(round(float(design) * s)), floor)
		var shown := caption
		while shown.length() > 3 and font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > size.x * 0.86:
			shown = shown.substr(0, shown.length() - 1)
		var w := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_string(font, Vector2((size.x - w) * 0.5, size.y * 0.5 + px * 0.35), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, px, CardTokens.HUB_CREAM if locked else CardTokens.HUB_SLOT_TEXT)
	if fits:  # fits the selected slot: gold frame + a corner notch (not colour only)
		var inner := rect.grow(-size.x * 0.06)
		draw_rect(inner, CardTokens.HUB_FIT_MARK, false, maxf(2.0, 3.0 * s))
		var k := size.x * 0.22
		draw_colored_polygon(PackedVector2Array([inner.position, inner.position + Vector2(k, 0.0), inner.position + Vector2(0.0, k)]), CardTokens.HUB_FIT_MARK)
	if has_focus():
		draw_style_box(CardTokens.hub_focus(s, 12.0), rect)

## The boss-gold frame of a boss-drop piece on `canvas` over `rect` (also used by other item cells).
static func draw_boss_frame(canvas: CanvasItem, rect: Rect2, p_s: float) -> void:
	var inner := rect.grow(-rect.size.x * 0.07)
	var w := maxf(2.0, 3.0 * p_s)
	canvas.draw_rect(inner.grow(w * 0.5), CardTokens.HUB_OUTLINE, false, w + 2.0)
	canvas.draw_rect(inner, CardTokens.HUB_BOSS_GOLD, false, w)
	var k := rect.size.x * 0.2
	var t := w * 1.8
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at: Vector2 = inner.position + inner.size * corner
		var sx := 1.0 if corner.x == 0 else -1.0
		var sy := 1.0 if corner.y == 0 else -1.0
		canvas.draw_rect(Rect2(at + Vector2(0 if sx > 0 else -k, 0 if sy > 0 else -t), Vector2(k, t)), CardTokens.HUB_BOSS_GOLD)
		canvas.draw_rect(Rect2(at + Vector2(0 if sx > 0 else -t, 0 if sy > 0 else -k), Vector2(t, k)), CardTokens.HUB_BOSS_GOLD)


static func _tier_color(tier: int) -> Color:
	return CardTokens.HUB_TIER[clampi(tier, 0, CardTokens.HUB_TIER.size() - 1)]
