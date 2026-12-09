extends CanvasLayer
## The squad's info in an auto-battle fight: one HUD unit PER CARD (Boss 2026-12-09) in the approved hub look. A unit
## is built around the card's circle (the class emblem medallion cut from the class card frame art); its plate on the
## right holds the order number and class name on parchment, the health bar with "hp / max" and a thin stamina strip
## (Fighter.energy / max_energy(); blinks red under SQUAD_HUD_STA_LOW, Boss 2026-11-19). Around the circle's upper left
## sit small skill frames, one per equipped build skill (client/squad_skill_orbit.gd: ready / cooling with a clock wipe
## and seconds / trigger charge / just used / locked), read from Fighter.skill_view["build"]. Two cards sit in the two
## bottom corners so the fight's centre stays clear; more (online rooms) form a centred row. Nobody steers: a card (tap,
## click or key 1-3) picks which fighter the camera follows (cream ring); the same card again = automatic camera. A
## skill cast pops its name on a leather pill above the caster's plate. Display only.
## Sizes are the stage's logical pixels (1280x720 base, scaled to the window), from card_tokens.gd.

const CardTokens := preload("res://client/card_tokens.gd")
const HubLook := preload("res://client/hub_look.gd")
const CarvedLook := preload("res://client/carved_look.gd")  ## carved ink-wash plates (Boss 2026-11-14)
const Fighter := preload("res://logic/fighter.gd")
const InkPopups := preload("res://client/ink_popups.gd")  ## pop-up look options (data/ui/popup_style.json)
const Orbit := preload("res://client/squad_skill_orbit.gd")  ## the skill frames around a card's circle
const CALLOUT_SECONDS := 1.3  ## how long a skill's name stays above its fighter's card
const CALLOUT_HEIGHT := CardTokens.SQUAD_HUD_CALLOUT_H
const CALLOUT_WHITEN := 0.55  ## how far a skill's colour is lifted toward cream (readable on the leather pill)

signal selected(id: int)  ## the player picked this fighter for the camera

var _root: Control
var _selected := -1
var _cards: Dictionary = {}  ## fighter id -> {"panel", "name", "hp_back", "hp_fill", "hp_text", "callout", "callout_label", "ring", "down", "alive"}
var _order: Array = []
var _dead_material: ShaderMaterial
var _clock := 0.0  ## seconds, drives the low-stamina blink
## Accessibility: no pop-in scale and a steady (not blinking) low-stamina strip. Set by the stage.
var reduced_motion := false


func _ready() -> void:
	layer = 6
	_root = Control.new()
	_root.name = "SquadNames"  # tutorial target (design/gdd/tutorial.md 4 battle_tip): tutorial_rect() is the plates' union
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	get_viewport().size_changed.connect(_place)


func _process(delta: float) -> void:
	_clock += delta
	for card in _cards.values():
		if card.has("sta_fill"):
			card["sta_fill"].self_modulate = stamina_tint(bool(card["sta_low"]), _clock, reduced_motion)


## The stamina fill's tint: plain when there is enough; under SQUAD_HUD_STA_LOW it blinks red (the old HUD's
## "not enough stamina" blink), or stays red with reduced motion. The fill is white-based so the tint is the colour.
static func stamina_tint(low: bool, clock: float, steady: bool) -> Color:
	if not low:
		return CardTokens.SQUAD_HUD_STA
	if steady or int(clock * CardTokens.SQUAD_HUD_STA_BLINK_HZ * 2.0) % 2 == 0:
		return CardTokens.SQUAD_HUD_STA_EMPTY
	return CardTokens.SQUAD_HUD_STA


## `classes`: fighter id -> class id (data/classes), for the card titles and emblems.
var classes: Dictionary = {}
## Online squad rooms (design/gdd/online-squads.md chunk 5): fighter id -> owner player slot, slot -> name, my slot.
## Empty `owners` = solo (every card is mine). My cards come first at full size; friends' cards follow smaller,
## tinted, with the owner's name on the card.
var owners: Dictionary = {}
var owner_names: Dictionary = {}
var local_slot := -1
const FRIEND_SCALE := 0.72  ## a friend's card size against mine
const FRIEND_TINT := CardTokens.SKY_TOP * 0.25 + CardTokens.HUB_WHITE * 0.75  ## a cool tint on friends' cards (shape + name also tell them apart)


func is_mine(id: int) -> bool:
	return owners.is_empty() or int(owners.get(id, local_slot)) == local_slot


## Mine first (card order), then friends by owner slot.
func ordered(ids: Array) -> Array:
	var out := ids.duplicate()
	out.sort_custom(func(a, b):
		var ka := [0 if is_mine(a) else 1, int(owners.get(a, 0)), a]
		var kb := [0 if is_mine(b) else 1, int(owners.get(b, 0)), b]
		return ka < kb)
	return out


func update_from(fighters: Dictionary, local_id: int, combat_data) -> void:
	var ids: Array = []
	var team := ""
	if fighters.has(local_id):
		team = str(fighters[local_id].team)
	for id in fighters:
		if str(fighters[id].team) == team:
			ids.append(id)
	ids = ordered(ids)
	if ids != _order:
		_order = ids
		_rebuild()
	for id in _order:
		var fighter: Fighter = fighters[id]
		var card: Dictionary = _cards[id]
		var ratio := clampf(fighter.hp / maxf(fighter.max_hp(), 1.0), 0.0, 1.0)
		card["hp_ratio"] = ratio
		card["hp_fill"].size.x = card["bar_width"] * ratio
		card["hp_fill"].visible = ratio > 0.0
		card["hp_text"].text = hp_text(fighter.hp, fighter.max_hp())
		var alive := fighter.is_alive()
		_show_stamina(card, fighter, alive)
		if alive != card["alive"]:
			card["alive"] = alive
			card["plate"].modulate = CardTokens.HUB_WHITE if alive else CardTokens.SQUAD_HUD_DEAD
			card["disc"].modulate = card["plate"].modulate
			card["emblem"].modulate = card["plate"].modulate
			card["emblem"].material = null if alive else CardTokens.grey_material()
			card["down"].visible = not alive
		card["orbit"].reduced_motion = reduced_motion
		card["orbit"].show_view(skill_slots(fighter), alive)
		card["ring"].visible = id == _selected
		card["medal_ring"].visible = id == _selected


## The fighter's build skill slots this tick (logic/build/live_fight.gd _publish), [] when it has no build view
## (online rooms and legacy fights: the unit then shows no frames).
static func skill_slots(fighter: Fighter) -> Array:
	var view = fighter.skill_view.get("build", {})
	return (view.get("slots", []) as Array) if view is Dictionary else []


## The skill frames of fighter `id` (client/squad_skill_orbit.gd), or null (tests, shots).
func orbit_of(id: int):
	return _cards[id]["orbit"] if _cards.has(id) and _cards[id].has("orbit") else null


## "hp / max" as whole numbers that never show more than the maximum (both fractional in the rules).
static func hp_text(hp: float, max_hp: float) -> String:
	var top := maxi(roundi(max_hp), 1)
	var now := clampi(ceili(maxf(hp, 0.0)), 0, top)
	return "%d / %d" % [now, top]


## The stamina strip under the HP bar (Boss 2026-11-19): fill = Fighter.energy / max_energy(), always shown while the
## fighter stands; hidden on a fallen card. Display only: the rules spend and refill energy (logic/combat.gd).
func _show_stamina(card: Dictionary, fighter: Fighter, alive: bool) -> void:
	card["sta_back"].visible = alive
	var ratio := clampf(fighter.energy / maxf(fighter.max_energy(), 1.0), 0.0, 1.0)
	card["sta_ratio"] = ratio
	card["sta_fill"].size.x = card["bar_width"] * ratio
	card["sta_fill"].visible = ratio > 0.0
	var low: bool = alive and ratio < CardTokens.SQUAD_HUD_STA_LOW
	if low != card["sta_low"]:
		card["sta_low"] = low
		var back: Color = CardTokens.SQUAD_HUD_STA_EMPTY_BACK if low else CardTokens.SQUAD_HUD_STA_BACK
		CardTokens.panel(card["sta_back"], CardTokens.flat(back, CardTokens.HUB_LEATHER_EDGE, 1.0, CardTokens.SQUAD_HUD_STA_H * 0.5, 1.0))
	card["sta_fill"].self_modulate = stamina_tint(card["sta_low"], _clock, reduced_motion)


## The ratio the stamina strip shows for fighter `id` (tests and screenshots); -1 when the strip is hidden.
func stamina_shown(id: int) -> float:
	if not _cards.has(id) or not _cards[id].has("sta_back") or not _cards[id]["sta_back"].visible:
		return -1.0
	return _cards[id]["sta_fill"].size.x / maxf(_cards[id]["bar_width"], 1.0) if _cards[id]["sta_fill"].visible else 0.0


## A skill was cast by fighter `id`: its name pops up above that fighter's card (each card has its own
## callout, so casts on the same tick never pile up on one banner; a newer cast replaces the text).
func callout(id: int, text: String, color: Color) -> void:
	if not _cards.has(id) or not _cards[id].has("callout"):
		return
	var pill: Control = _cards[id]["callout"]
	var label: Label = _cards[id]["callout_label"]
	label.text = text
	CardTokens.hub_fit(label, text, CardTokens.FONT_SQUAD_HUD_CALLOUT, pill.size.x - 16.0, color.lerp(CardTokens.HUB_CREAM, CALLOUT_WHITEN), 1.0, CardTokens.OUTLINE_HUB)
	pill.visible = true
	pill.modulate.a = 1.0
	pill.scale = Vector2(1.2, 1.2)
	var old = _cards[id].get("callout_tween")
	if old is Tween and old.is_valid():
		old.kill()
	var tween := pill.create_tween()
	tween.tween_property(pill, "scale", Vector2.ONE, 0.12).set_ease(Tween.EASE_OUT)
	tween.tween_interval(CALLOUT_SECONDS - 0.42)
	tween.tween_property(pill, "modulate:a", 0.0, 0.3)
	tween.tween_callback(pill.hide)
	_cards[id]["callout_tween"] = tween


## Fighter `id`'s name/HP plate on screen (for its status icon row, client/fight_overlay.gd), or null.
func card_rect(id: int):
	if not _cards.has(id) or not _cards[id].has("plate"):
		return null
	return (_cards[id]["plate"] as Control).get_global_rect()


## Fighter `id`'s whole unit on screen (circle, skill frames and plate), or null.
func unit_rect(id: int):
	if not _cards.has(id) or not _cards[id].has("panel"):
		return null
	return (_cards[id]["panel"] as Control).get_global_rect()


## The squad units and their callouts, in viewport pixels (combat pop-ups keep off them; taps there never pin).
func keep_out_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for card in _cards.values():
		if not card.has("panel"):
			continue
		var rect: Rect2 = (card["panel"] as Control).get_global_rect()
		if card.has("callout"):
			rect = rect.merge((card["callout"] as Control).get_global_rect())
		rects.append(rect.grow(6.0))
	return rects


## Picks card `id` for the camera (cream ring). Picking the picked card again goes back to the automatic camera
## (emits -1). A card that is not on the panel is ignored.
func select(id: int, toggle: bool = true) -> void:
	if not _cards.has(id):
		return
	_selected = -1 if toggle and id == _selected else id
	selected.emit(_selected)


## Card pin badge (client/card_pin.gd): gold tab with a blue edge, "PIN", on a pinned card.
const PIN_BADGE := Vector2(46.0, 22.0)
const PIN_BADGE_FILL := Color("FFD36A")
const PIN_BADGE_EDGE := Color("2F6FB8")
func set_pinned(id: int, on: bool) -> void:
	if _cards.has(id) and _cards[id].has("pin_badge"):
		_cards[id]["pin_badge"].visible = on


func pinned_shown(id: int) -> bool:
	return _cards.has(id) and _cards[id].has("pin_badge") and _cards[id]["pin_badge"].visible


## The picked card (-1: the automatic camera).
func selected_id() -> int:
	return _selected


## The battle tip's cut-out (design/gdd/tutorial.md 4): the union of the card plates, in global coordinates.
func tutorial_rect() -> Rect2:
	var out := Rect2()
	for card in _cards.values():
		var r: Rect2 = (card["panel"] as Control).get_global_rect()
		out = r if out.size == Vector2.ZERO else out.merge(r)
	return out


## Drops the pick without a signal (the stage does this when the picked fighter falls).
func clear_selection() -> void:
	_selected = -1


const TAP_REPEAT_MS := 250  ## one finger tap may arrive as a touch and an emulated click: count it once
var _last_tap_ms := -TAP_REPEAT_MS


## A tap (touch) or a left click on a card. Both may arrive for one tap (touch -> emulated mouse): counted once.
func _on_card_input(event: InputEvent, id: int) -> void:
	var tapped := false
	if event is InputEventMouseButton:
		tapped = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		tapped = event.pressed
	if not tapped:
		return
	get_viewport().set_input_as_handled()
	var now := Time.get_ticks_msec()
	if now - _last_tap_ms < TAP_REPEAT_MS:
		return
	_last_tap_ms = now
	select(id)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		var index: int = event.keycode - KEY_1
		if index < _order.size():
			select(_order[index])


func _plain(parent: Control) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p




## One unit per squad card (Boss 2026-12-09): `panel` = the whole unit (input off; holds the pieces), `medal` = the
## card's circle (class emblem), `plate` = name / HP / stamina (its left end tucked under the circle), `orbit` = the
## small skill frames around the circle (client/squad_skill_orbit.gd). The circle and the plate take taps.
func _rebuild() -> void:
	for card in _cards.values():
		if card.has("panel"):
			card["panel"].queue_free()
	_cards.clear()
	var index := 0
	for id in _order:
		index += 1
		var class_id := str(classes.get(id, "sword_shield"))
		var panel := Control.new()
		panel.name = "SquadUnit%d" % index
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(panel)
		var plate := Panel.new()
		plate.mouse_filter = Control.MOUSE_FILTER_STOP
		plate.gui_input.connect(_on_card_input.bind(id))
		CarvedLook.wood_plate(plate)  # the dark carved wood board of the hub tray
		panel.add_child(plate)
		var orbit := Orbit.new()
		orbit.reduced_motion = reduced_motion
		panel.add_child(orbit)
		var disc := _plain(panel)  # dark leather disc under the emblem (the emblem art has a soft edge)
		disc.mouse_filter = Control.MOUSE_FILTER_STOP
		disc.gui_input.connect(_on_card_input.bind(id))
		var emblem := TextureRect.new()
		emblem.texture = HubLook.class_emblem(class_id)
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(emblem)
		var paper := _plain(plate)
		CarvedLook.inset(paper, CarvedLook.HUD_INSET_K)  # parchment inset; two texture draws per plate
		var title := "%d  %s" % [index, CardTokens.class_name_of(class_id)]
		if not is_mine(id):
			title = "%s · %s" % [str(owner_names.get(int(owners.get(id, 0)), "P%d" % int(owners.get(id, 0)))), CardTokens.class_name_of(class_id)]
			plate.self_modulate = FRIEND_TINT
		var name_label := CardTokens.label(title, CardTokens.FONT_SQUAD_HUD_NAME, CardTokens.HUB_INK, 1.0)
		paper.add_child(name_label)
		var hp_back := _plain(paper)
		CardTokens.panel(hp_back, CardTokens.flat(CardTokens.HUD_HP_BACK, CardTokens.HUB_LEATHER_EDGE, 1.0, 5.0, 1.0))
		var hp_fill := _plain(hp_back)
		CardTokens.panel(hp_fill, CardTokens.flat(CardTokens.HUD_HP, CardTokens.HUD_HP, 0.0, 5.0, 1.0))
		var hp_label := CardTokens.label("", CardTokens.FONT_SQUAD_HUD_HP, CardTokens.HUB_CREAM, 1.0, CardTokens.OUTLINE_HUB, "medium", CardTokens.HUB_OUTLINE)
		hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_back.add_child(hp_label)
		var sta_back := _plain(paper)
		CardTokens.panel(sta_back, CardTokens.flat(CardTokens.SQUAD_HUD_STA_BACK, CardTokens.HUB_LEATHER_EDGE, 1.0, CardTokens.SQUAD_HUD_STA_H * 0.5, 1.0))
		var sta_fill := _plain(sta_back)
		CardTokens.panel(sta_fill, CardTokens.flat(CardTokens.HUB_WHITE, CardTokens.HUB_WHITE, 0.0, CardTokens.SQUAD_HUD_STA_H * 0.5, 1.0))  # tinted by self_modulate
		sta_fill.self_modulate = CardTokens.SQUAD_HUD_STA
		var down := CardTokens.label(HubLook.t("squad_down"), CardTokens.FONT_SQUAD_HUD_NAME, CardTokens.HUB_CREAM, 1.0, CardTokens.OUTLINE_HUB, "display", CardTokens.HUB_OUTLINE)
		down.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		down.visible = false
		panel.add_child(down)
		var ring := _plain(plate)
		ring.visible = false
		var medal_ring := _plain(panel)  # the picked card: its circle gets the cream ring too
		medal_ring.visible = false
		var pin_badge := _plain(plate)  # "PIN" tab on the plate's top-right corner (client/card_pin.gd)
		CardTokens.panel(pin_badge, CardTokens.flat(PIN_BADGE_FILL, PIN_BADGE_EDGE, 2.0, 6.0, 1.0))
		var pin_label := CardTokens.label(CardTokens.t("pin_badge"), CardTokens.FONT_SQUAD_HUD_PIN, CardTokens.HUB_INK, 1.0)
		pin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pin_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pin_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pin_badge.add_child(pin_label)
		pin_badge.visible = false
		var pill := _plain(panel)
		CarvedLook.dark_pill(pill, 1.0)  # the hub's dark ink pill
		pill.visible = false
		var callout := CardTokens.label("", CardTokens.FONT_SQUAD_HUD_CALLOUT, CardTokens.HUB_CREAM, 1.0, CardTokens.OUTLINE_HUB, "display", CardTokens.HUB_OUTLINE)
		callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		callout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pill.add_child(callout)
		_cards[id] = {"panel": panel, "plate": plate, "disc": disc, "emblem": emblem, "orbit": orbit, "paper": paper, "name": name_label,
			"hp_back": hp_back, "hp_fill": hp_fill, "hp_text": hp_label, "sta_back": sta_back, "sta_fill": sta_fill, "sta_low": false, "sta_ratio": 1.0,
			"ring": ring, "medal_ring": medal_ring, "pin_badge": pin_badge, "pin_label": pin_label, "down": down, "callout": pill, "callout_label": callout,
			"bar_width": 100.0, "alive": true}
	_place()


## Unit scale for this screen: 1 on a desktop; bigger on a small window so a skill frame stays >= SQUAD_SKILL_MIN_PX
## real pixels (the stage stretches 1280x720 logical px; a 844x390 phone shows them at 0.54).
func unit_scale() -> float:
	var vp := get_viewport()
	var logical := vp.get_visible_rect().size.y
	var real := 1.0
	if vp is Window and logical > 0.0:  # the stage stretches its logical px into the window
		real = float((vp as Window).size.y) / logical
	elif vp is SubViewport and logical > 0.0:
		real = float((vp as SubViewport).size.y) / logical
	return clampf(CardTokens.SQUAD_SKILL_MIN_PX / (CardTokens.SQUAD_SKILL_FRAME * real), 1.0, CardTokens.SQUAD_UNIT_K_MAX)


## Unit geometry at scale `k` (unit-local px): the circle's centre and radius, the frames' orbit, the plate rect and
## the unit's size (frames included).
static func unit_geometry(k: float) -> Dictionary:
	var r := CardTokens.SQUAD_UNIT_MEDAL * 0.5 * k
	var frame := CardTokens.SQUAD_SKILL_FRAME * k
	var orbit := r + CardTokens.SQUAD_SKILL_ORBIT_GAP * k + frame * 0.5
	var reach := orbit + frame * 0.5 + 2.0 * k  # the frames' outer edge (upper left of the circle)
	var c := Vector2(reach, reach)
	var plate_size := CardTokens.SQUAD_UNIT_PLATE * k
	var plate := Rect2(Vector2(c.x, c.y + CardTokens.SQUAD_UNIT_PLATE_DROP * k - plate_size.y * 0.5), plate_size)
	var bottom := maxf(plate.end.y, c.y + r)
	return {"center": c, "radius": r, "frame": frame, "orbit": orbit, "plate": plate, "size": Vector2(plate.end.x, bottom)}


func _place() -> void:
	if _root == null or _order.is_empty():
		return
	var area := get_viewport().get_visible_rect().size
	var count := _order.size()
	var margin := CardTokens.SQUAD_HUD_MARGIN
	var gap := CardTokens.SQUAD_UNIT_GAP
	var k := unit_scale()
	var factors: Array = _order.map(func(id): return 1.0 if is_mine(id) else FRIEND_SCALE)
	var span := 0.0
	for f in factors: span += float(unit_geometry(k * float(f))["size"].x)
	span += gap * float(count - 1)
	if span > area.x - margin * 2.0:  # many cards (online rooms): shrink the row to fit
		k *= (area.x - margin * 2.0 - gap * float(count - 1)) / (span - gap * float(count - 1))
	# Two cards (the squad, SQUAD_MAX 2): one in each bottom corner so the fight's centre stays clear;
	# otherwise a centred row.
	var corners := count == 2
	var x := margin
	if not corners:
		span = gap * float(count - 1)
		for f in factors: span += float(unit_geometry(k * float(f))["size"].x)
		x = (area.x - span) * 0.5
	for i in count:
		var id = _order[i]
		var g := unit_geometry(k * float(factors[i]))
		var unit_size: Vector2 = g["size"]
		var card: Dictionary = _cards[id]
		var panel: Control = card["panel"]
		panel.size = unit_size
		var px := x
		if corners and i == 1:
			px = area.x - margin - unit_size.x
		panel.position = Vector2(px, area.y - margin - unit_size.y)
		x += unit_size.x + gap
		_place_unit(card, g, k * float(factors[i]))


func _place_unit(card: Dictionary, g: Dictionary, k: float) -> void:
	var c: Vector2 = g["center"]
	var r: float = g["radius"]
	var plate_rect: Rect2 = g["plate"]
	var plate: Panel = card["plate"]
	plate.position = plate_rect.position
	plate.size = plate_rect.size
	var medal := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
	CardTokens.panel(card["disc"], CardTokens.flat(CardTokens.HUD_HP_BACK, CardTokens.HUB_GOLD_EDGE, 2.0, r, k))
	card["disc"].position = medal.position
	card["disc"].size = medal.size
	card["emblem"].position = medal.position
	card["emblem"].size = medal.size
	card["down"].position = medal.position
	card["down"].size = medal.size
	CardTokens.panel(card["medal_ring"], CardTokens.ring(CardTokens.HUB_CREAM, CardTokens.SQUAD_HUD_SELECT, r + 3.0 * k, 1.0))
	card["medal_ring"].position = medal.position - Vector2(3.0, 3.0) * k
	card["medal_ring"].size = medal.size + Vector2(6.0, 6.0) * k
	var orbit: Control = card["orbit"]
	orbit.position = Vector2.ZERO
	orbit.size = g["size"]
	orbit.center = c
	orbit.orbit = g["orbit"]
	orbit.frame = g["frame"]
	orbit.k = k
	orbit.queue_redraw()
	var rim := CardTokens.SQUAD_HUD_LEATHER * k
	var paper: Panel = card["paper"]
	paper.position = Vector2(r + rim * 1.5, rim)  # starts right of the circle
	paper.size = Vector2(plate_rect.size.x - paper.position.x - rim, plate_rect.size.y - rim * 2.0)
	var inner := 7.0 * k
	var name_label: Label = card["name"]
	name_label.position = Vector2(inner, 1.0 * k)
	var bar_h := CardTokens.SQUAD_HUD_BAR_H * k
	var sta_h := CardTokens.SQUAD_HUD_STA_H * k
	name_label.size = Vector2(paper.size.x - inner * 2.0, paper.size.y - bar_h - sta_h - (CardTokens.SQUAD_HUD_STA_GAP + CardTokens.SQUAD_HUD_STA_PAD + 2.0) * k)
	CardTokens.hub_fit(name_label, name_label.text, CardTokens.FONT_SQUAD_HUD_NAME, name_label.size.x, CardTokens.HUB_INK, k)
	InkPopups.style_name(name_label, name_label.size.x, CardTokens.FONT_SQUAD_HUD_NAME, CardTokens.HUB_INK)
	var bar_width := paper.size.x - inner * 2.0
	card["bar_width"] = bar_width
	card["sta_back"].position = Vector2(inner, paper.size.y - sta_h - CardTokens.SQUAD_HUD_STA_PAD * k)
	card["sta_back"].size = Vector2(bar_width, sta_h)
	card["sta_fill"].position = Vector2.ZERO
	card["sta_fill"].size = Vector2(bar_width * float(card["sta_ratio"]), sta_h)
	card["hp_back"].position = Vector2(inner, card["sta_back"].position.y - CardTokens.SQUAD_HUD_STA_GAP * k - bar_h)
	card["hp_back"].size = Vector2(bar_width, bar_h)
	card["hp_fill"].size = Vector2(bar_width * clampf(float(card.get("hp_ratio", 1.0)), 0.0, 1.0), bar_h)
	CardTokens.style_text(card["hp_text"], CardTokens.FONT_SQUAD_HUD_HP, CardTokens.HUB_CREAM, k, CardTokens.OUTLINE_HUB, "medium", CardTokens.HUB_OUTLINE)
	card["hp_text"].position = Vector2(0.0, -2.0 * k)  # centred on the bar; ends at the stamina strip's top
	card["hp_text"].size = Vector2(bar_width, bar_h + 4.0 * k)
	CardTokens.panel(card["ring"], CardTokens.ring(CardTokens.HUB_CREAM, CardTokens.SQUAD_HUD_SELECT, CardTokens.SQUAD_HUD_RADIUS + 2.0, 1.0))
	card["ring"].position = Vector2.ZERO
	card["ring"].size = plate_rect.size
	var badge_w := maxf(PIN_BADGE.x, (card["pin_label"] as Label).get_minimum_size().x + 12.0)
	card["pin_badge"].size = Vector2(badge_w, PIN_BADGE.y)
	card["pin_badge"].position = Vector2(plate_rect.size.x - badge_w - 6.0, -PIN_BADGE.y * 0.5)
	# the cast name pill: above the plate, right of the skill frames
	var pill_left := c.x + (g["orbit"] as float) * 0.5 + (g["frame"] as float) * 0.5 + 4.0 * k
	card["callout"].size = Vector2(plate_rect.end.x - pill_left, CALLOUT_HEIGHT * k)
	card["callout"].position = Vector2(pill_left, plate_rect.position.y - CALLOUT_HEIGHT * k - 4.0 * k)
	card["callout"].pivot_offset = card["callout"].size * 0.5
