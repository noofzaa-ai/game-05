extends Node
## The home screen (Boss 2026-12-15): the walkable Sky Island hub (client/hub_sky/hub_sky_scene.tscn) with a light
## on-screen layer over it. Display + input only; every rule stays where it was.
##  - The island: the Summoner spawns at the airship dock on first boot, and comes back to the exact spot (position and
##    facing) they left from (GameState.hub_spot, client session only); a tap on the ground walks (hub_sky_view.gd), a tap
##    on a building walks to its door; standing near a door shows an "Enter <building>" plate. A building never opens by
##    itself: only the plate (or E / Enter), the dock or My Cards open a screen (Boss 2026-12-15).
##  - Buildings are shortcuts to the screens the card hub already had (CardTokens.HUB_HOME_BUILDINGS): the panels are
##    the card deck screen's own (client/card_deck_screen.gd, embedded below in "panel mode"), opened as they are.
##  - On screen, no walking needed: the currencies (gold, gacha coins placeholder) and Settings on top, the building
##    dock bottom left, the floating My Cards button and FIGHT bottom right.
##  - My Cards = the whole card deck screen over the island, with an Island button back.
## The island is the first screen for everyone (Boss 2026-12-15). The new-player tutorial lives on My Cards: it starts
## when the player first opens My Cards (its driver is attached then), and until it is done My Cards pulses with a
## "Tap My Cards to begin" line. While it runs the Island button stays hidden; FIGHT before the tutorial's fight step
## opens My Cards (the tutorial's FIGHT is spotlit there).
## Sizes, words and art names come from client/card_tokens.gd (HUB_HOME_*), like the rest of the hub.

const CardTokens := preload("res://client/card_tokens.gd")
const CarvedStrip := preload("res://client/carved_strip.gd")
const CarvedLook := preload("res://client/carved_look.gd")
const HubQuestTracker := preload("res://client/hub_quest_tracker.gd")
const SummonerLook := preload("res://logic/summoner_look.gd")
const SummonerCreator := preload("res://client/hub_summoner_creator.gd")
const HUB_SCENE := preload("res://client/hub_sky/hub_sky_scene.tscn")
const DECK_SCENE := preload("res://scenes/card_deck_screen.tscn")
const MAP_FILE := "res://data/maps/hub_sky.json"

signal opened(what: String)  ## a building / button opened `what`: a service id, "cards", "fight" or "map"

var world: Node3D  ## the island (client/hub_sky/hub_sky_view.gd)
var cards: Control  ## client/card_deck_screen.gd: My Cards, and the host of every panel
var view := "island"  ## island | cards
var target := ""  ## the building the Summoner walks to (selected: its Enter plate shows; never opens by itself)
var near := ""  ## the building whose door the Summoner stands at ("" none)
var reduced_motion := false
var sites := {}  ## building id -> {"door": Vector3, "centre": Vector3, "radius": float, "height": float}
var _creator: Control  ## first island step for a new profile; null once they confirm (or never needed)

var _ui_layer: CanvasLayer
var _ui: Control
var _s := 1.0
var _phone := false
var _gold_pill: Panel
var _gold_icon: TextureRect
var _gold_label: Label
var _gacha_pill: Panel
var _gacha_icon: TextureRect
var _gacha_label: Label
var _settings: Button
var _dock := {}  ## service id -> DockButton
var _cards_button: DockButton
var _cards_glow: Panel
var _cards_hint: Control
var _cards_hint_label: Label
var _fight: Button
var _fight_art: TextureRect
var _fight_label: Label
var _stage_strip: Control
var _stage_label: Label
var _map_button: Button
var _prompt: Button
var _prompt_for := ""
var _toast: Control
var _toast_label: Label
var _toast_left := 0.0
var _time := 0.0
var _target_frames := 0
var _shown_gold := -1
var _shown_coins := -1
var _shown_fight := ""
var _banner_offered := false
var skip_banner := false  ## a shot tool sets this before the home enters the tree
var _banner_popup: Control
var _banner_box: Panel
var _banner_title: Label
var _banner_body: Label
var _banner_go: Button
var _banner_close: Button


## A round carved medallion button with an icon and a name pill under it (the dock, My Cards).
class DockButton extends Button:
	var id := ""
	var locked := false
	var _medal: TextureRect
	var _icon: TextureRect
	var _pill: Control
	var _label: Label

	func build(p_id: String, icon: String, caption: String) -> void:
		id = p_id
		name = "Dock_" + p_id
		focus_mode = Control.FOCUS_ALL
		tooltip_text = caption
		_medal = CardTokens.carved_rect(CardTokens.CARVED_MEDALLION, true)
		add_child(_medal)
		_icon = CardTokens.carved_rect(CardTokens.CARVED_ICON_PREFIX + icon, true)
		add_child(_icon)
		_pill = CarvedStrip.new(CardTokens.CARVED_PILL, CardTokens.CARVED_PILL_CAP)
		add_child(_pill)
		_label = CardTokens.hub_label(caption, CardTokens.FONT_HUB_HOME_DOCK, CardTokens.HUB_CREAM, 1.0, 0, "medium")
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_pill.add_child(_label)
		for sig in [mouse_entered, mouse_exited, focus_entered, focus_exited, button_down, button_up]:
			sig.connect(_tint)

	## (x of the medallion inside the button, medallion side)
	func medal_rect() -> Vector2:
		return Vector2(_medal.position.x, _medal.size.x)

	func set_icon(icon: String) -> void:
		_icon.texture = CardTokens.carved(CardTokens.CARVED_ICON_PREFIX + icon)

	## `medal` = the medallion side, `label_h` = the name pill height (screen px); the button covers both.
	func place(at: Vector2, medal: float, label_h: float, label_w: float, s: float, font: int = CardTokens.FONT_HUB_HOME_DOCK) -> void:
		var w := maxf(medal, label_w)
		position = at - Vector2((w - medal) * 0.5, 0.0)
		size = Vector2(w, medal + label_h * 0.8)
		CardTokens.bare_button(self, s, medal * 0.5)
		_medal.size = Vector2(medal, medal)
		_medal.position = Vector2((w - medal) * 0.5, 0.0)
		_medal.pivot_offset = _medal.size * 0.5
		var icon := medal * 0.6
		_icon.size = Vector2(icon, icon)
		_icon.position = _medal.position + Vector2(medal - icon, medal - icon) * 0.5
		_icon.pivot_offset = _icon.size * 0.5
		_pill.size = Vector2(label_w, label_h)
		_pill.position = Vector2((w - label_w) * 0.5, medal - label_h * 0.2)
		_label.position = Vector2(label_h * 0.12, 0.0)
		_label.size = Vector2(label_w - label_h * 0.24, label_h)
		CardTokens.hub_fit(_label, _label.text, font, _label.size.x, CardTokens.HUB_CREAM, s, 0, "medium")
		_medal.material = CardTokens.grey_material() if locked else null

	## The last dock name ("Banner Press") is wider than the shared pill. Grow to the right, into the gap before My Cards.
	func grow_label_right(extra: float, font: int, s: float) -> void:
		size.x += extra
		_pill.size.x += extra
		_label.size.x += extra
		CardTokens.hub_fit(_label, _label.text, font, _label.size.x, CardTokens.HUB_CREAM, s, 0, "medium")
		_icon.material = _medal.material
		_tint()

	func _tint() -> void:
		if _medal == null:
			return
		var hot := is_hovered() or has_focus()
		var down := is_hovered() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var tint: Color = CardTokens.HUB_LOCKED if locked else (CardTokens.HUB_PRESSED if down else (CardTokens.HUB_HOVER if hot else CardTokens.HUB_WHITE))
		_medal.modulate = tint
		_icon.modulate = tint
		_icon.scale = Vector2.ONE * (CardTokens.HUB_MENU_PRESS_ICON if down else 1.0)
		_medal.scale = _icon.scale


## E / Enter presses the Enter plate. Taps on the island come through the island's own gesture (hub_sky_view.gd: a
## short press walks, a drag turns the camera) and reach pick_tap first: a tap on a building selects it and walks there;
## a tap on the ground clears the selection and lets the island walk.
class Picker extends Node:
	var home

	func _unhandled_input(event: InputEvent) -> void:
		if home.view != "island" or home.cards.visible:
			return
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_E, KEY_ENTER, KEY_KP_ENTER]:
			if home.press_prompt():
				get_viewport().set_input_as_handled()


## The island's tap hook: true when the tap picked a building (the island then does not walk to the tapped ground).
func pick_tap(at: Vector2) -> bool:
	if view != "island" or cards.visible:
		return true
	var id: String = building_at(at)
	if id.is_empty():
		target = ""
		return false
	select_building(id)
	return true


func _ready() -> void:
	world = HUB_SCENE.instantiate()
	add_child(world)
	var town := preload("res://client/online/hub_town.gd").new()
	town.name = "HubTown"
	town.world = world
	add_child(town)
	_read_sites()
	_build_ui()
	var cards_layer := CanvasLayer.new()
	cards_layer.name = "CardsLayer"
	cards_layer.layer = 10
	add_child(cards_layer)
	cards = DECK_SCENE.instantiate()
	cards.home_button = true
	cards.defer_tutorial = true  # the tutorial starts when My Cards opens (show_cards)
	cards_layer.add_child(cards)
	cards.home_pressed.connect(func() -> void:
		if tutorial_done():
			show_island())
	var picker := Picker.new()
	picker.name = "Picker"
	picker.home = self
	add_child(picker)
	world.tap_hook = pick_tap
	get_viewport().size_changed.connect(_layout)
	_layout()
	_restore_spot()
	show_island()
	_open_creator()


# ------------------------------------------------------------------ where the Summoner stands (session only)
## Remembers the Summoner's spot (position, facing, camera zoom + yaw) in GameState for this run, every frame they stand on the
## island (a scene change frees the island before this node could read it): leaving for a fight or an online room
## and coming home puts them back there. Only a spot on the walkable island is kept.
func save_spot() -> void:
	if world == null or not world.ready_to_walk or not world.is_inside_tree() or _spot_pending:
		return
	var at: Vector3 = world.player.position
	var spot: Dictionary = GameState.hub_spot
	if spot.get("position") == at and spot.get("facing") == world.facing and spot.get("zoom") == world.zoom and spot.get("yaw") == world.yaw:
		return
	if not on_navmesh(at):
		return
	GameState.hub_spot = {"position": at, "facing": world.facing, "zoom": world.zoom, "yaw": world.yaw}


func on_navmesh(at: Vector3, tolerance: float = CardTokens.HUB_HOME_SPOT_SNAP) -> bool:
	var map := world.get_world_3d().navigation_map
	return NavigationServer3D.map_get_closest_point(map, at).distance_to(Vector3(at.x, 0.0, at.z)) <= tolerance


## Back home: the saved spot (checked on the navmesh once it is ready, see _check_spot), else the dock spawn.
func _restore_spot() -> void:
	var spot: Dictionary = GameState.hub_spot
	if not (spot.get("position") is Vector3):
		return
	var at: Vector3 = spot.position
	world.player.position = Vector3(at.x, 0.0, at.z)
	if spot.get("facing") is Vector2 and (spot.facing as Vector2).length() > 0.01:
		world.facing = (spot.facing as Vector2).normalized()
	if spot.get("zoom") is float:
		world.zoom = clampf(spot.zoom, 0.0, 1.0)
	if spot.get("yaw") is float:
		world.yaw = spot.yaw
	if "departure" in world:
		world.departure = 1.0  # a returning player gets the settled camera, not the dock establishing shot
	world._pose(0.0, 0.0)
	world._follow(0.0)
	_spot_pending = true


var _spot_pending := false


## Once the navmesh is up: a restored spot off the walkable island goes back to the dock spawn.
func _check_spot() -> void:
	if not _spot_pending or not world.ready_to_walk:
		return
	_spot_pending = false
	var at: Vector3 = world.player.position
	if not on_navmesh(at):
		world.player.position = world.get_node("Markers/hub_spawn").position
		world._follow(0.0)


## The tutorial (design/gdd/tutorial.md) is built on the My Cards screen; it runs there until done.
func tutorial_done() -> bool:
	return HubQuestTracker.tutorial_done(GameState.profile)


# ------------------------------------------------------------------ what GameState / Online read from the home scene
## Online refresh (GameState._refresh_account): redraw from the fresh profile.
func _sync_from_profile_if_wired() -> void:
	if cards != null:
		cards._sync_from_profile_if_wired()
	_shown_gold = -1


## The tutorial driver of the embedded card screen (GameState re-reads its step after an online refresh).
var tutorial: Node:
	get:
		return cards.tutorial if cards != null else null

## Online pill (online_account.gd _hub_overlay_open): hidden while a panel or My Cards covers the top bar.
var _panels: Dictionary:
	get:
		return cards._panels if cards != null and cards.visible else {}

var _character: Control:
	get:
		return cards._character if cards != null else null


# ------------------------------------------------------------------ views
## My Cards: the whole card deck screen over the island (the island stops drawing under it).
func _creating() -> bool:
	return _creator != null and is_instance_valid(_creator) and _creator.visible


## New profile: hair, colour, eyes and skin before "Tap My Cards". Confirm writes the appearance command.
func _open_creator() -> void:
	if _creator != null or not SummonerLook.needs_creation(GameState.profile):
		return
	var layer := CanvasLayer.new()
	layer.name = "CreateLayer"
	layer.layer = 8
	add_child(layer)
	_creator = SummonerCreator.new()
	_creator.confirmed.connect(func() -> void:
		if world != null and world.has_method("apply_summoner_look"):
			world.apply_summoner_look())
	layer.add_child(_creator)


func show_cards() -> void:
	if _creating():
		return
	view = "cards"
	target = ""
	save_spot()
	cards.set_panel_mode(false)
	cards.start_tutorial()
	cards.set_home_button(tutorial_done())
	cards.visible = true
	_ui.visible = false
	_set_world_active(false)
	cards._sync_from_profile_if_wired()
	opened.emit("cards")


## The island with its buttons; the card screen stays loaded (hidden) as the host of the panels.
func show_island() -> void:
	if world != null and world.has_method("apply_summoner_look"):
		world.apply_summoner_look()
	view = "island"
	cards.set_panel_mode(true)
	cards.visible = cards.overlay_open()
	_ui.visible = true
	_set_world_active(not cards.visible)
	_shown_gold = -1
	_shown_fight = ""
	_offer_banner()


func _set_world_active(on: bool) -> void:
	world.visible = on or view == "island"
	world.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## Opens what a building / button stands for: a service of the card hub, "cards", "fight" or "map".
func open_target(what: String) -> void:
	if _creating():
		return
	target = ""
	_hide_banner()
	match what:
		"cards":
			show_cards()
			return
		"fight":
			if not tutorial_done() and not cards.tutorial_past("fight"):
				show_cards()  # the tutorial's first fight starts from My Cards (its FIGHT step)
				return
			cards.visible = true
			if not cards.press_fight():
				toast(CardTokens.t("fight_need"))
		"map":
			cards.visible = true
			cards.open_world_map()
		_:
			cards.visible = true
			if not cards.press_service(what):
				toast(CardTokens.t("svc_locked_line"))
	cards.visible = cards.overlay_open()
	_set_world_active(not cards.visible)
	opened.emit(what)


## Settings (the card hub's own settings panel).
func open_settings() -> void:
	cards.visible = true
	cards.open_settings()
	_set_world_active(false)
	opened.emit("settings")


# ------------------------------------------------------------------ buildings
func _read_sites() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(MAP_FILE))
	if not (data is Dictionary):
		return
	var markers := world.get_node("Markers")
	for site in data.get("sites", []):
		var id := str(site.get("id", ""))
		var door := markers.get_node_or_null("hub_" + id) as Node3D
		if not CardTokens.HUB_HOME_BUILDINGS.has(id) or door == null:
			continue
		# the same placement as hub_layout.gd _radial(bearing, distance)
		var basis := Basis(Vector3.UP, -deg_to_rad(float(site.bearing)))
		var size: Array = site.size
		sites[id] = {"door": door.position, "centre": -basis.z * float(site.distance),
			"radius": maxf(maxf(float(size[0]), float(size[2])) * 0.5, 1.6), "height": maxf(float(size[1]), 2.5)}
	var gate := markers.get_node_or_null("hub_gate") as Node3D
	if gate != null:  # the airship beside the pier end (hub_layout.gd _pier)
		sites["gate"] = {"door": gate.position, "centre": Vector3(8.3, 0.0, -float(data.get("pier_end", 34.0)) + 4.0),
			"radius": 4.6, "height": 7.0}


## The building under screen point `pixel` ("" none): the nearest one whose footprint drum the camera ray enters.
func building_at(pixel: Vector2) -> String:
	var camera: Camera3D = world.camera
	var origin := camera.project_ray_origin(pixel)
	var dir := camera.project_ray_normal(pixel)
	var best := ""
	var best_t := INF
	for id in sites:
		var site: Dictionary = sites[id]
		var c: Vector3 = site.centre
		var h: float = site.height
		var r: float = site.radius
		var t0 := 0.0
		var t1 := 400.0
		if absf(dir.y) > 0.0001:  # the stretch of the ray between the ground and the roof
			var a := (0.0 - origin.y) / dir.y
			var b := (h - origin.y) / dir.y
			t0 = maxf(0.0, minf(a, b))
			t1 = maxf(a, b)
		elif origin.y < 0.0 or origin.y > h:
			continue
		if t1 < t0:
			continue
		var o := Vector2(origin.x - c.x, origin.z - c.z)
		var d := Vector2(dir.x, dir.z)
		var t := t0
		if d.length_squared() > 0.000001:
			t = clampf(-o.dot(d) / d.length_squared(), t0, t1)
		if (o + d * t).length() <= r and t < best_t:
			best_t = t
			best = id
	return best


## A tap on a building: select it and walk to its door; its Enter plate shows (it never opens by itself).
func select_building(id: String) -> void:
	if _creating() or not sites.has(id):
		return
	if near == id:
		target = ""  # already at the door: the plate is up
		return
	target = id
	_target_frames = 0
	world.walk_to(sites[id].door)


func open_building(id: String) -> void:
	open_target(str(CardTokens.HUB_HOME_BUILDINGS.get(id, "")))


## The Enter plate (also E / Enter): opens the building it shows. False when none shows.
func press_prompt() -> bool:
	if _creating() or _prompt_for.is_empty() or not _prompt.visible:
		return false
	open_building(_prompt_for)
	return true


func _player_at() -> Vector3:
	return world.player.position


## The building whose door is nearest within HUB_HOME_NEAR ("" none).
func nearest_door(radius: float = CardTokens.HUB_HOME_NEAR) -> String:
	var at := _player_at()
	var best := ""
	var best_d := radius
	for id in sites:
		var d := Vector2(at.x, at.z).distance_to(Vector2(sites[id].door.x, sites[id].door.z))
		if d <= best_d:
			best_d = d
			best = id
	return best


func _process(delta: float) -> void:
	_time += delta
	if view == "island":
		var over: bool = cards.overlay_open()
		if cards.visible != over:
			cards.visible = over
			_set_world_active(not over)
			_shown_gold = -1
			_shown_fight = ""
		if not over:
			_check_spot()
			save_spot()
			_walk_and_prompt()
		_refresh_bar()
	elif view == "cards":
		cards.set_home_button(tutorial_done())  # the Island button comes back as the tutorial ends
	if _toast != null and _toast.visible:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left / 0.3, 0.0, 1.0)
		if _toast_left <= 0.0:
			_toast.visible = false
	if _cards_button != null and not reduced_motion and _ui.visible:
		_cards_button.position.y = _cards_y + sin(_time * 1.6) * CardTokens.HUB_HOME_CARDS_BOB * _s
	_pulse_cards()


## Until the tutorial is done: My Cards glows (a pulse, steady with reduced motion) and a line says to tap it.
func _pulse_cards() -> void:
	if _cards_glow == null:
		return
	var on := view == "island" and _ui.visible and not tutorial_done() and not _creating()
	_cards_glow.visible = on
	_cards_hint.visible = on
	if not on:
		return
	var k := 0.5 + 0.5 * sin(_time * CardTokens.HUB_HOME_PULSE_SPEED) if not reduced_motion else 1.0
	_cards_glow.modulate.a = lerpf(CardTokens.HUB_HOME_PULSE_ALPHA.x, CardTokens.HUB_HOME_PULSE_ALPHA.y, k)
	var grow := 1.0 + CardTokens.HUB_HOME_PULSE_GROW * k
	_cards_glow.scale = Vector2(grow, grow)
	var medal: Vector2 = _cards_button.medal_rect()
	_cards_glow.size = Vector2(medal.y, medal.y)
	_cards_glow.pivot_offset = _cards_glow.size * 0.5
	_cards_glow.position = _cards_button.position + Vector2(medal.x, 0.0)
	var screen_w := _ui.get_viewport_rect().size.x
	var hint_x := _cards_button.position.x + medal.x + medal.y * 0.5 - _cards_hint.size.x * 0.5
	var hint_y := _cards_button.position.y - _cards_hint.size.y - 10.0 * _s
	var right := screen_w - 8.0
	if hint_y + _cards_hint.size.y > _stage_strip.position.y and hint_y < _stage_strip.position.y + _stage_strip.size.y:
		right = minf(right, _stage_strip.position.x - 8.0 * _s)  # never over the zone strip above FIGHT
	_cards_hint.position = Vector2(clampf(hint_x, 8.0, maxf(8.0, right - _cards_hint.size.x)), hint_y)


func _walk_and_prompt() -> void:
	if not world.ready_to_walk:
		return
	for key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		if Input.is_physical_key_pressed(key):
			target = ""
	near = nearest_door()
	if not target.is_empty():
		_target_frames += 1
		var door: Vector3 = sites[target].door
		var at := _player_at()
		var gap := Vector2(at.x, at.z).distance_to(Vector2(door.x, door.z))
		var stopped: bool = _target_frames > 3 and world.cursor >= world.path.size()
		if gap <= CardTokens.HUB_HOME_ARRIVE or (stopped and near == target):
			target = ""  # arrived: the Enter plate of the door shows (near)
		elif stopped:
			target = ""  # the door could not be reached: keep the selection off
	var show := target if not target.is_empty() else near
	_place_prompt(show)


# ------------------------------------------------------------------ on-screen layer
func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "HomeLayer"
	_ui_layer.layer = 5
	add_child(_ui_layer)
	_ui = Control.new()
	_ui.name = "Home"
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_ui)
	# top bar: gold and gacha coins (left), Settings (right)
	var pills := []
	for art in [CardTokens.CARVED_COIN, CardTokens.CARVED_ICON_PREFIX + CardTokens.HUB_GACHA_ICON]:
		var pill := Panel.new()
		pill.mouse_filter = Control.MOUSE_FILTER_STOP  # tooltip only
		_ui.add_child(pill)
		var strip := CarvedStrip.new(CardTokens.CARVED_PILL, CardTokens.CARVED_PILL_CAP)
		strip.set_anchors_preset(Control.PRESET_FULL_RECT)
		pill.add_child(strip)
		var icon := CardTokens.carved_rect(art, true)
		pill.add_child(icon)
		var label := CardTokens.hub_label("0", CardTokens.FONT_HUB_GOLD, CardTokens.HUB_CREAM, 1.0, 0, "medium")
		pill.add_child(label)
		pills.append([pill, icon, label])
	_gold_pill = pills[0][0]; _gold_icon = pills[0][1]; _gold_label = pills[0][2]
	_gold_pill.name = "GoldPill"
	_gold_pill.tooltip_text = CardTokens.t("gold")
	_gacha_pill = pills[1][0]; _gacha_icon = pills[1][1]; _gacha_label = pills[1][2]
	_gacha_pill.name = "GachaPill"
	_settings = Button.new()
	_settings.name = "SettingsButton"
	_settings.focus_mode = Control.FOCUS_ALL
	_settings.tooltip_text = CardTokens.t("settings")
	var round := CardTokens.carved_rect(CardTokens.CARVED_ROUND, true)
	round.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings.add_child(round)
	var gear := CardTokens.carved_rect(CardTokens.CARVED_ICON_PREFIX + "settings", true)
	var inset := (1.0 - CardTokens.CARVED_ROUND_ICON) * 0.5
	gear.anchor_left = inset
	gear.anchor_top = inset
	gear.anchor_right = 1.0 - inset
	gear.anchor_bottom = 1.0 - inset
	round.add_child(gear)
	_settings.pressed.connect(open_settings)
	_settings.button_down.connect(func() -> void: round.modulate = CardTokens.HUB_PRESSED)
	_settings.button_up.connect(func() -> void: round.modulate = CardTokens.HUB_WHITE)
	_ui.add_child(_settings)
	# the building dock (bottom left)
	for entry in CardTokens.HUB_HOME_DOCK:
		var service := str(entry["id"])
		var b := DockButton.new()
		b.build(service, str(entry["icon"]), CardTokens.t("svc_" + service))
		b.pressed.connect(open_target.bind(service))
		_ui.add_child(b)
		_dock[service] = b
	# My Cards (floating, bottom right beside FIGHT)
	_cards_button = DockButton.new()
	_cards_button.build("cards", "sword_shield", CardTokens.t("hub_cards"))
	_cards_button.name = "CardsButton"
	_cards_button.pressed.connect(open_target.bind("cards"))
	_cards_glow = Panel.new()  # the new-player pulse behind My Cards
	_cards_glow.name = "CardsPulse"
	_cards_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards_glow.visible = false
	_ui.add_child(_cards_glow)
	_ui.add_child(_cards_button)
	_cards_hint = Control.new()
	_cards_hint.name = "CardsHint"
	_cards_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards_hint.visible = false
	_ui.add_child(_cards_hint)
	var hint_strip := CarvedStrip.new(CardTokens.CARVED_HINT, CardTokens.CARVED_RIBBON_CAP)
	hint_strip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cards_hint.add_child(hint_strip)
	_cards_hint_label = CardTokens.hub_label(CardTokens.t("hub_start_cards"), CardTokens.FONT_HUB_HINT, CardTokens.HUB_INK, 1.0, 0, "medium")
	_cards_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cards_hint.add_child(_cards_hint_label)
	# FIGHT (the card hub's carved plaque) and the zone strip over it (opens the world map)
	_fight = Button.new()
	_fight.name = "FightButton"
	_fight.focus_mode = Control.FOCUS_ALL
	_fight.tooltip_text = CardTokens.t("fight")
	_fight.pressed.connect(open_target.bind("fight"))
	_ui.add_child(_fight)
	_fight_art = CardTokens.carved_rect(CardTokens.CARVED_FIGHT)
	_fight.add_child(_fight_art)
	_fight.button_down.connect(func() -> void: _fight_art.modulate = CardTokens.HUB_PRESSED)
	_fight.button_up.connect(func() -> void: _fight_art.modulate = CardTokens.HUB_WHITE)
	_fight_label = CardTokens.hub_label(CardTokens.t("fight"), CardTokens.FONT_HUB_FIGHT, CardTokens.HUB_INK, 1.0)
	_fight.add_child(_fight_label)
	_stage_strip = CarvedStrip.new(CardTokens.CARVED_STAGE, CardTokens.CARVED_STAGE_CAP)
	_ui.add_child(_stage_strip)
	_stage_label = CardTokens.hub_label("", CardTokens.FONT_HUB_STAGE, CardTokens.HUB_CREAM, 1.0, 0, "medium")
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_strip.add_child(_stage_label)
	_map_button = Button.new()
	_map_button.name = "MapButton"
	_map_button.flat = true
	_map_button.focus_mode = Control.FOCUS_ALL
	_map_button.tooltip_text = CardTokens.t("map_pick_tip")
	_map_button.pressed.connect(open_target.bind("map"))
	_ui.add_child(_map_button)
	# the Enter plate over a building
	_prompt = Button.new()
	_prompt.name = "EnterPrompt"
	_prompt.focus_mode = Control.FOCUS_NONE
	_prompt.visible = false
	_prompt.pressed.connect(press_prompt)
	_ui.add_child(_prompt)
	# toast (refusals: locked service, no squad)
	_toast = Control.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_ui.add_child(_toast)
	var ribbon := CarvedStrip.new(CardTokens.CARVED_HINT, CardTokens.CARVED_RIBBON_CAP)
	ribbon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_toast.add_child(ribbon)
	_toast_label = CardTokens.hub_label("", CardTokens.FONT_HUB_HINT, CardTokens.HUB_INK, 1.0, 0, "medium")
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_child(_toast_label)


var _cards_y := 0.0


func _layout() -> void:
	if _ui == null:
		return
	var screen := _ui.get_viewport_rect().size
	_s = CardTokens.scale_for(screen)
	_phone = CardTokens.is_phone(screen)
	var s := _s
	var side := maxf(cards._device_safe_x() if cards != null and cards.is_inside_tree() else 0.0, CardTokens.HUB_DECK_PHONE_SAFE_X * s)
	var edge := CardTokens.HUB_HOME_EDGE * s
	var tap := CardTokens.HUB_HOME_DOCK_MEDAL_PHONE if _phone else CardTokens.HUB_HOME_DOCK_MEDAL
	# top bar
	var sys := maxf(CardTokens.CARVED_SYS_SIZE, tap) * s
	_settings.size = Vector2(sys, sys)
	_settings.position = Vector2(screen.x - side - CardTokens.CARVED_SYS_X * s - sys, CardTokens.CARVED_SYS_Y * s)
	CardTokens.bare_button(_settings, s, sys * 0.5)
	var pill := CardTokens.CARVED_GOLD_SIZE * s
	var x := side + CardTokens.CARVED_TITLE_X * s
	var pill_y := CardTokens.CARVED_SYS_Y * s + (sys - pill.y) * 0.5
	for row in [[_gold_pill, _gold_icon, _gold_label], [_gacha_pill, _gacha_icon, _gacha_label]]:
		var p: Panel = row[0]
		p.position = Vector2(x, pill_y)
		p.size = pill
		CardTokens.panel(p, CardTokens.clear_style())
		var coin := CardTokens.CARVED_COIN_SIZE * s
		row[1].size = Vector2(coin, coin)
		row[1].position = Vector2(pill.y * 0.08, (pill.y - coin) * 0.5)
		row[2].position = Vector2(coin * 1.05, 0.0)
		row[2].size = Vector2(pill.x - coin * 1.05 - pill.y * 0.35, pill.y)
		CardTokens.hub_text(row[2], CardTokens.FONT_HUB_GOLD, CardTokens.HUB_CREAM, s)
		x += pill.x + CardTokens.CARVED_SYS_GAP * s
	# the dock, bottom left
	var medal := tap * s
	var font := CardTokens.FONT_HUB_HOME_DOCK_PHONE if _phone else CardTokens.FONT_HUB_HOME_DOCK
	var label_h := CardTokens.HUB_HOME_DOCK_LABEL * s * float(font) / float(CardTokens.FONT_HUB_HOME_DOCK)
	var step := CardTokens.HUB_HOME_DOCK_STEP * s * (1.2 if _phone else 1.0)
	var label_w := medal + step * 0.96
	var dock_y := screen.y - edge.y - label_h * 0.8 - medal
	x = side + edge.x + (label_w - medal) * 0.5
	for entry in CardTokens.HUB_HOME_DOCK:
		var b: DockButton = _dock[str(entry["id"])]
		b.locked = cards != null and cards.locked_services.has(b.id)
		b.place(Vector2(x, dock_y), medal, label_h, label_w, s, font)
		x += medal + step
	(_dock["gacha"] as DockButton).grow_label_right(56.0 * s, font, s)
	var dock_right := x - step + (label_w - medal) * 0.5
	# FIGHT, bottom right: a compact plaque as tall as a dock button with its name pill, on the dock's bottom line
	# (Boss 2026-12-15: My Cards and FIGHT balance the dock); the zone strip is tucked above it
	var dock_h := medal + label_h * 0.8
	var fight_right := screen.x - side - edge.x
	var fight_h := dock_h * CardTokens.HUB_HOME_FIGHT_H
	var fight_w := fight_h / CardTokens.carved_aspect(CardTokens.CARVED_FIGHT, 0.52)
	_fight.size = Vector2(fight_w, fight_h)
	_fight.position = Vector2(fight_right - fight_w, screen.y - edge.y - fight_h)
	CardTokens.bare_button(_fight, s, CardTokens.HUB_RADIUS)
	_fight_art.size = _fight.size
	var text_w := fight_w * CardTokens.HUB_FIGHT_TEXT_W
	_fight_label.size = Vector2(text_w, fight_h * 0.42)
	_fight_label.position = Vector2(fight_w * CardTokens.HUB_FIGHT_TEXT.x - text_w * 0.5, fight_h * CardTokens.HUB_FIGHT_TEXT.y - _fight_label.size.y * 0.5)
	var stage_h := CardTokens.CARVED_STAGE_H * s * CardTokens.HUB_HOME_STAGE_SCALE * float(font) / float(CardTokens.FONT_HUB_HOME_DOCK)
	var stage_w := fight_w * CardTokens.HUB_HOME_STAGE_W
	var stage_lift := stage_h * 0.75
	if _phone:
		# "Goblin Base · 9 Waves" is 259px at the phone size. The banner caps eat the side insets, so the
		# strip is wider than the plaque and sits fully above it, clear of My Cards.
		var stage_px := maxi(int(round(float(_stage_font()) * s)), CardTokens.PHONE_TEXT_FLOOR)
		stage_w = maxf(stage_w, float(stage_px) * 14.0)
		stage_lift = stage_h * 1.15
	_stage_strip.size = Vector2(stage_w, stage_h)
	# centred over the plaque, but never past the right margin (it may be wider than the compact plaque)
	_stage_strip.position = Vector2(minf(_fight.position.x + (fight_w - stage_w) * 0.5, fight_right - stage_w), _fight.position.y - stage_lift)
	_stage_label.position = Vector2(stage_w * 0.07, 0.0)
	_stage_label.size = Vector2(stage_w * 0.86, stage_h)
	var map_h := maxf(stage_h, (CardTokens.tap(0.0, _phone) * 0.5) * s)
	_map_button.size = Vector2(stage_w, map_h)
	_map_button.position = _stage_strip.position - Vector2(0.0, (map_h - stage_h) * 0.5)
	# My Cards: left of FIGHT, the dock's medallion size (x HUB_HOME_CARDS_SCALE), on the same bottom line
	var cards_medal := medal * CardTokens.HUB_HOME_CARDS_SCALE
	var cards_label := label_h
	var cards_label_w := maxf(label_w, cards_medal + step * 0.96)
	_cards_y = screen.y - edge.y - cards_label * 0.8 - cards_medal
	var cards_w := maxf(cards_medal, cards_label_w)
	_cards_button.place(Vector2(_fight.position.x - step - cards_w + (cards_w - cards_medal) * 0.5, _cards_y), cards_medal, cards_label, cards_label_w, s, font)
	# the new-player pulse and its line (placed each frame in _pulse_cards)
	CardTokens.panel(_cards_glow, CardTokens.hub_glow(CardTokens.HUB_GLOW, CardTokens.HUB_HOME_PULSE_SPREAD, cards_medal * 0.5 / maxf(s, 0.01), s))
	var hint_font := CardTokens.FONT_HUB_HOME_DOCK_PHONE if _phone else CardTokens.FONT_HUB_HINT
	var hint_h := CardTokens.CARVED_HINT_H * s * float(hint_font) / float(CardTokens.FONT_HUB_HINT)
	var hint_w := minf(CardTokens.HUB_HOME_HINT_W * s * float(hint_font) / float(CardTokens.FONT_HUB_HINT), screen.x * 0.5)
	_cards_hint.size = Vector2(hint_w, hint_h)
	_cards_hint_label.position = Vector2(CardTokens.CARVED_HINT_PAD * s * 0.6, 0.0)
	_cards_hint_label.size = Vector2(hint_w - CardTokens.CARVED_HINT_PAD * s * 1.2, hint_h)
	CardTokens.hub_fit(_cards_hint_label, _cards_hint_label.text, hint_font, _cards_hint_label.size.x, CardTokens.HUB_INK, s, 0, "medium")
	# prompt and toast sizes (placed when shown)
	var prompt := CardTokens.HUB_HOME_PROMPT * s * (1.35 if _phone else 1.0)
	_prompt.size = prompt
	CarvedLook.plate_button(_prompt, s)
	var toast_h := CardTokens.CARVED_HINT_H * s
	var toast_w := minf(CardTokens.CARVED_HINT_W * s, screen.x - 2.0 * (side + edge.x))
	_toast.size = Vector2(toast_w, toast_h)
	_toast.position = Vector2((screen.x - toast_w) * 0.5, dock_y - step - toast_h)
	_toast_label.position = Vector2(CardTokens.CARVED_HINT_PAD * s, 0.0)
	_toast_label.size = Vector2(toast_w - CardTokens.CARVED_HINT_PAD * 2.0 * s, toast_h)
	_shown_gold = -1
	_shown_fight = ""
	_prompt_for = ""
	_refresh_bar()
	_layout_banner()


## Gold, gacha coins, the squad leader's emblem on My Cards and FIGHT's state (redrawn only when they change).
func _refresh_bar() -> void:
	var p = GameState.profile
	var gold := int(p.stash.gold) if p != null else 0
	var coins := int(p.gacha.get("coins", 0)) if p != null and "gacha" in p and p.gacha is Dictionary else 0
	if gold != _shown_gold or coins != _shown_coins:
		_shown_coins = coins
		_shown_gold = gold
		_gold_label.text = str(gold)
		CardTokens.hub_fit(_gold_label, _gold_label.text, CardTokens.FONT_HUB_GOLD, _gold_label.size.x, CardTokens.HUB_CREAM, _s, 0, "medium")
		# gacha coins: the profile's gacha block (logic/gacha.gd, Boss 2026-12-15) once it exists; a dash until then
		var has_coins: bool = p != null and "gacha" in p and p.gacha is Dictionary and p.gacha.has("coins")
		_gacha_label.text = str(int(p.gacha["coins"])) if has_coins else "-"
		_gacha_pill.tooltip_text = CardTokens.t("gacha_coins") if has_coins else CardTokens.t("gacha_coins_soon")
		CardTokens.hub_fit(_gacha_label, _gacha_label.text, CardTokens.FONT_HUB_GOLD, _gacha_label.size.x, CardTokens.HUB_CREAM, _s, 0, "medium")
	if cards == null:
		return
	var squad: Array = (cards._deck.get("squad", []) as Array) if cards._deck is Dictionary else []
	var leader := str(squad[0]) if not squad.is_empty() else "sword_shield"
	var key := "%s|%s|%s" % [cards.fight_disabled(), cards.stage_text(), leader]
	if key == _shown_fight:
		return
	_shown_fight = key
	_cards_button.set_icon(leader)
	var off: bool = cards.fight_disabled()
	_fight_art.material = CardTokens.grey_material() if off else null
	CardTokens.hub_fit(_fight_label, _fight_label.text, CardTokens.FONT_HUB_FIGHT, _fight_label.size.x, CardTokens.HUB_INK if not off else CardTokens.HUB_SLOT_TEXT, _s)
	var stage_words: String = CardTokens.t("fight_need") if off else cards.stage_text()
	_stage_label.text = stage_words
	CardTokens.hub_fit(_stage_label, stage_words, _stage_font(), _stage_label.size.x, CardTokens.HUB_CREAM, _s, 0, "display", _phone)


func _stage_font() -> int:
	return CardTokens.FONT_HUB_HOME_STAGE_PHONE if _phone else CardTokens.FONT_HUB_HOME_STAGE


## The Enter plate over building `id` ("" hides it), kept on screen and above the dock.
func _place_prompt(id: String) -> void:
	if id.is_empty() or not sites.has(id):
		_prompt.visible = false
		_prompt_for = ""
		return
	var camera: Camera3D = world.camera
	var anchor: Vector3 = sites[id].door + Vector3.UP * CardTokens.HUB_HOME_PROMPT_LIFT
	if camera.is_position_behind(anchor):
		_prompt.visible = false
		return
	if id != _prompt_for:
		_prompt_for = id
		var service := str(CardTokens.HUB_HOME_BUILDINGS.get(id, ""))
		_prompt.text = CardTokens.t("hub_board") if service == "fight" else CardTokens.t("hub_enter") % CardTokens.t("svc_" + service)
		CardTokens.hub_fit(_prompt, _prompt.text, CardTokens.FONT_HUB_HOME_PROMPT_PHONE if _phone else CardTokens.FONT_HUB_HOME_PROMPT, CarvedLook.plate_room(_prompt.size), CardTokens.HUB_INK, _s)
	var screen := _ui.get_viewport_rect().size
	var at := camera.unproject_position(anchor) - Vector2(_prompt.size.x * 0.5, _prompt.size.y)
	var top := _gold_pill.position.y + _gold_pill.size.y + 8.0 * _s
	var bottom: float = (_dock.values()[0] as Control).position.y - _prompt.size.y - 8.0 * _s
	_prompt.position = Vector2(clampf(at.x, 8.0, screen.x - _prompt.size.x - 8.0), clampf(at.y, top, maxf(top, bottom)))
	_prompt.visible = true


## Once a session, after the tutorial, a small note points at Banner Press. A new player does not see it.
## GameState.skip_banner_press (session only) or this home's skip_banner lets a shot tool skip it.
func _offer_banner() -> void:
	if _banner_offered or view != "island" or not tutorial_done() or skip_banner:
		return
	if cards != null and cards.overlay_open():
		return
	var state := get_node_or_null("/root/GameState")
	if state != null and bool(state.get("skip_banner_press")):
		return
	_banner_offered = true
	_build_banner()
	_banner_popup.visible = true
	_layout_banner()


func _hide_banner() -> void:
	if _banner_popup != null:
		_banner_popup.visible = false


func _build_banner() -> void:
	if _banner_popup != null:
		return
	_banner_popup = Control.new()
	_banner_popup.name = "BannerPopup"
	_banner_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(_banner_popup)
	var shade := Panel.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_popup.add_child(shade)
	CardTokens.panel(shade, CardTokens.hub_shade(CardTokens.HUB_DIM))
	_banner_box = Panel.new()
	_banner_popup.add_child(_banner_box)
	_banner_title = CardTokens.hub_label(CardTokens.t("svc_gacha"), CardTokens.FONT_HUB_PANEL_TITLE, CardTokens.HUB_INK, 1.0)
	_banner_box.add_child(_banner_title)
	_banner_body = CardTokens.hub_label(CardTokens.t("banner_line"), CardTokens.FONT_CHAR_LINE, CardTokens.HUB_INK, 1.0, 0, "medium")
	_banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_box.add_child(_banner_body)
	_banner_go = Button.new()
	_banner_go.name = "BannerGo"
	_banner_go.focus_mode = Control.FOCUS_ALL
	_banner_go.text = CardTokens.t("banner_go")
	_banner_go.pressed.connect(func() -> void:
		_hide_banner()
		open_building("gacha"))
	_banner_box.add_child(_banner_go)
	_banner_close = Button.new()
	_banner_close.name = "BannerClose"
	_banner_close.focus_mode = Control.FOCUS_ALL
	_banner_close.text = CardTokens.t("close")
	_banner_close.pressed.connect(_hide_banner)
	_banner_box.add_child(_banner_close)


func _layout_banner() -> void:
	if _banner_popup == null or _ui == null or _banner_box == null:
		return
	var screen := _ui.get_viewport_rect().size
	_banner_popup.position = Vector2.ZERO
	_banner_popup.size = screen
	var m := CarvedLook.board_frame(_s) + 10.0 * _s
	var gap := 10.0 * _s
	var title_h := 52.0 * _s
	var btn_h := CardTokens.tap(56.0, _phone) * _s
	# One full line, even when the phone font floor is taller than title_h * scale.
	var body_px := float(CardTokens.panel_font(CardTokens.FONT_CHAR_LINE, _phone)) * _s
	if _phone:
		body_px = maxf(body_px, float(CardTokens.PHONE_TEXT_FLOOR))
	# Two lines: the phone floor is too wide for this sentence on one line.
	var body_h := body_px * 2.8
	var box := Vector2(minf(maxf(760.0 * _s, screen.x * 0.62), screen.x - 24.0), m * 2.0 + title_h + body_h + gap * 3.0 + btn_h * 2.0)
	box.x = minf(box.x, screen.x - 24.0)
	box.y = minf(box.y, screen.y - 24.0)
	_banner_box.position = (screen - box) * 0.5
	_banner_box.size = box
	CarvedLook.board(_banner_box, _s)
	var inner_w := maxf(box.x - m * 2.0, 1.0)
	_banner_title.position = Vector2(m, m)
	_banner_title.size = Vector2(inner_w, title_h)
	CardTokens.hub_fit(_banner_title, _banner_title.text, CardTokens.FONT_HUB_PANEL_TITLE, inner_w, CardTokens.HUB_INK, _s, 0, "display", _phone)
	var body_top := m + title_h + gap * 0.4
	_banner_body.position = Vector2(m, body_top)
	_banner_body.size = Vector2(inner_w, body_h)
	_banner_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_body.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_banner_body.clip_text = true
	CardTokens.hub_fit(_banner_body, _banner_body.text, CardTokens.FONT_CHAR_LINE, inner_w, CardTokens.HUB_INK, _s, 0, "medium", _phone)
	_banner_go.position = Vector2(m, body_top + body_h + gap)
	_banner_go.size = Vector2(inner_w, btn_h)
	_banner_close.position = Vector2(m, _banner_go.position.y + btn_h + gap)
	_banner_close.size = Vector2(inner_w, btn_h)
	CarvedLook.plate_button(_banner_go, _s)
	CarvedLook.plate_button(_banner_close, _s)
	CardTokens.hub_fit(_banner_go, _banner_go.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(_banner_go.size), CardTokens.HUB_INK, _s, 0, "display", _phone)
	CardTokens.hub_fit(_banner_close, _banner_close.text, CardTokens.FONT_CHAR_BUTTON, CarvedLook.plate_room(_banner_close.size), CardTokens.HUB_INK, _s, 0, "display", _phone)


func toast(text: String) -> void:
	_toast_label.text = text
	CardTokens.hub_fit(_toast_label, text, CardTokens.FONT_HUB_HINT, _toast_label.size.x, CardTokens.HUB_INK, _s, 0, "medium")
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_left = CardTokens.HUB_HOME_TOAST_SECONDS
