extends Node3D
## The Summoner's cast at the start of a fight (Boss 2026-12-16): the player's own Summoner (saved look, else the
## summoner.json defaults) stands a few metres behind the squad, lifts the floating book and casts; golden cards (the
## hub orbit's cards, client/hub_sky/summoner_card_orbit.gd) circle them, then fly out in arcs, one to each hero's spot.
## Where a card lands an ink enso and splash stamp the ground and the hero appears; the Summoner then washes out in ink
## (paper tint, sinks and shrinks into an ink wash) and is freed. Then the fight runs as before with the card heroes.
##
## Presentation only: no rules. The stage (client/stage_view.gd) asks `holding()`: a local fight does not step its sim
## until every hero is revealed; an online room keeps its existing scene gate closed (the stage sends "scene ready"
## only when this lets go), so the server clock never runs while the heroes are hidden and nothing desyncs.
## A tap, click or key skips: every hero shows at once and the Summoner is gone. Reduced motion: a 0.9 s still version
## (no orbit, no flight, no pop). Plays once per run: the first fight stage of a journey (not later stages, not the
## rest camp, not the lobby; the 12 goblin waves are one stage, so later waves never replay it) and once per room
## scene (a reconnect into the same scene does not replay it).
##
## Ink VFX rules: no glow, no bloom, no screen flash; the cards are the hub's unshaded gold (every channel <= 1.0);
## the rings and the wash use the stage's prewarmed ink brush (client/effects.gd play_layers), never a new shader.
## Cost (web/phone): the Summoner (the hero body + outfit + book: the same toon/ink materials the heroes already
## compiled; built while the loading overlay is still up), one MultiMeshInstance3D for every card (1 draw, 12 tris a
## card), 2-3 pooled brush quads per landing. Nothing is built after the first frame.

const CharacterModel := preload("res://client/characters/studio05_character_model.gd")
const SummonerLook := preload("res://logic/summoner_look.gd")
const CardOrbit := preload("res://client/hub_sky/summoner_card_orbit.gd")
const DrawStyle := preload("res://client/draw_style/draw_style.gd")
const Violence := preload("res://client/vfx/violence.gd")
const Effects := preload("res://client/effects.gd")

signal finished

# --- timing (seconds from begin()) -------------------------------------------------------------------------------
const PRE_ROLL := 0.15  ## the fight-loading overlay fades this long (CardTokens.FADE_SECONDS) before the cast starts
const APPEAR := 0.3  ## the Summoner springs up out of an ink stamp
const CAST_AT := 0.15  ## the cast clip starts
const CAST_CLIP := "mg_spell_2h_cast_spell_01"  ## Magic class, empty hands: both hands lift and call (2.18 s clip)
const CAST_FROM := 0.25  ## clip seconds skipped (its slow start)
const CAST_SPEED := 1.15
const CAST_BLEND := 0.18  ## the cast fades in / out over this long
const GATHER := 0.3  ## the orbiting cards gather over the open book before launch
const LAUNCH := 0.85  ## the first card leaves the book
const STAGGER := 0.09  ## each further card leaves this much later
const FLIGHT := 0.6  ## one card's arc
const SETTLE := 0.08  ## after the last hero appears the fight may start
const FADE_AFTER := 0.12  ## after the last landing the Summoner starts to wash out
const FADE := 0.6
const HOLD_CAP := 4.5  ## safety: never hold a fight longer than this (seconds since begin), whatever happens
const UNBEGUN_CAP := 20.0  ## safety: a stage that never shows its first frames still lets the heroes out
const MAX_STEP := 0.1  ## seconds: one frame never advances the cast further than this
const REDUCED_REVEAL := 0.3  ## reduced motion: heroes appear (no flight)
const REDUCED_FADE := 0.25
const REDUCED_END := 0.9

# --- look --------------------------------------------------------------------------------------------------------
const BACK_DISTANCE := 2.4  ## metres behind the squad's middle (away from the enemies)
const CARD_SCALE := 2.8  ## the hub cards are 0.25 x 0.35 m for a close hub camera; the fight camera is far
const ORBIT_RADIUS := 0.95
const ORBIT_HEIGHT := 0.95
const ORBIT_SECONDS := 1.6  ## one lap while it plays (the hub's 9 s lap is too slow for a 1 s beat)
const ARC_LIFT := 2.8  ## metres the arc peaks above the straight line (plus a little per metre of distance)
const LAND_HEIGHT := 0.15  ## the card dives to just above the floor
const INK := Color("1a1612")  ## data/vfx/ink_recipes.json palette ink
const PAPER := Color("f2e6d0")
const GOLD := Color(0.93, 0.72, 0.30)  ## the card frame gold (summoner_card_orbit.gd CARD_SHADER frame_gold)
const MIN_CARDS := 3  ## the squad is 1-2 cards today (SQUAD_MAX 2): the spare cards stay in the Summoner's orbit
const MAX_CARDS := 6

static var enabled := true  ## tools / comparisons can turn the cast off (the fight then starts as before)
static var _played := {}  ## "session id:scene epoch" -> true: a room scene plays it once (reconnects do not replay)

var reduced_motion := false
var effects: Node3D  ## client/effects.gd of the stage (ink rings / wash); null = no rings (tests may leave it)
var summoner: Node3D  ## client/characters/studio05_character_model.gd
var heroes: Array = []  ## [{id, view, spot (Vector3), revealed, land_at}] in card order
var origin := Vector3.ZERO  ## where the Summoner stands
var facing := Vector2(0.0, 1.0)  ## the Summoner looks this way (toward the squad)
var time := 0.0  ## seconds since the cast started (negative during the pre-roll)
var _begun := false
var skipped := false
var _cards: MultiMeshInstance3D
var _released := false
var _book: Node3D
var _fade_started := false
var _appeared := false
var _summoner_gone := false
var _ended := false
var _age := 0.0  ## seconds since the node entered the tree (the safety cap also covers a stage that never begins it)


## Whether a fight start should play the cast. `journey` = the stage's journey (null: a single stage), `camp`,
## `lobby`: the stage's modes; `key` = a once-only key for an online scene ("" for a local fight).
static func wanted(journey, camp: bool, lobby: bool, key: String = "") -> bool:
	if not enabled or camp or lobby:
		return false
	if journey != null and "completed" in journey and int(journey.completed) > 0:
		return false  # a later stage of the same run: the heroes are already out
	if not key.is_empty() and _played.has(key):
		return false
	return true


## Builds the intro for a stage that has just built its fighter views. `views` = fighter id -> view (heroes are the
## ones on team "player"), `spot_of` = Callable(id) -> Vector3 (feet), `enemy_spots` = where the enemies stand (to
## put the Summoner behind the squad), `limits` = the board's walkable x/z rectangle (Rect2(): none). Returns the node
## (already added under `parent`) or null when there is no hero.
static func start(parent: Node3D, hero_views: Dictionary, spot_of: Callable, enemy_spots: Array, effects_node: Node3D, look_profile, key: String = "", limits: Rect2 = Rect2()):
	if hero_views.is_empty():
		return null
	var intro = load("res://client/summon_intro.gd").new()
	intro.name = "SummonIntro"
	intro.effects = effects_node
	var ids: Array = hero_views.keys()
	ids.sort()
	for id in ids.slice(0, MAX_CARDS):
		intro.heroes.append({"id": id, "view": hero_views[id], "spot": spot_of.call(id), "revealed": false, "land_at": 0.0})
	intro._place(enemy_spots, limits)
	parent.add_child(intro)
	intro._build(look_profile)
	if not key.is_empty():
		_played[key] = true
	return intro


## Forget the played rooms (tests).
static func reset_played() -> void:
	_played.clear()


func _ready() -> void:
	if not reduced_motion:
		reduced_motion = Violence.reduced_motion()


## Puts the Summoner BACK_DISTANCE behind the squad's middle, on the side away from the enemies (no enemies yet:
## away from the board's middle), facing the squad; kept inside `limits` when given.
func _place(enemy_spots: Array, limits: Rect2 = Rect2()) -> void:
	var middle := Vector3.ZERO
	for hero in heroes:
		middle += hero["spot"]
	middle /= maxf(1.0, heroes.size())
	var ahead := Vector3.ZERO
	if not enemy_spots.is_empty():
		var foe := Vector3.ZERO
		for spot in enemy_spots:
			foe += spot
		ahead = foe / float(enemy_spots.size()) - middle
	else:
		ahead = -middle
	ahead.y = 0.0
	if ahead.length() < 0.1:
		ahead = Vector3(1.0, 0.0, 0.0)
	ahead = ahead.normalized()
	origin = middle - ahead * BACK_DISTANCE
	if limits.has_area():
		origin.x = clampf(origin.x, limits.position.x, limits.end.x)
		origin.z = clampf(origin.z, limits.position.y, limits.end.y)
	facing = Vector2(ahead.x, ahead.z)


## Points the fight camera's auto framing should keep in view while the cast plays (the Summoner and the hero spots).
func framing_points() -> Array[Vector3]:
	var points: Array[Vector3] = [origin]
	for hero in heroes:
		points.append(hero["spot"])
	return points


func _build(look_profile) -> void:
	summoner = CharacterModel.new()
	summoner.name = "Summoner"
	if DrawStyle.hero_ink():
		DrawStyle.dress_hero(summoner)  # the heroes' ink look (client/stage_view.gd view.hero_ink)
	add_child(summoner)
	var look: Dictionary = SummonerLook.look_of(look_profile)
	if not summoner.load_summoner(str(look["hair"]), int(look["iris"]), str(look["hair_color"]), str(look["outfit"]), look["skin"]):
		if not summoner.load_summoner():  # (a broken saved look: the default Summoner)
			push_warning("summon_intro: the Summoner could not be loaded; the heroes appear without the cast")
			summoner.queue_free()
			summoner = null
	if summoner != null:
		summoner.position = origin
		_book = summoner.find_child("SummonerBook", true, false) as Node3D
	_cards = MultiMeshInstance3D.new()
	_cards.name = "SummonCards"
	_cards.top_level = true
	_cards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = CardOrbit.card_mesh()
	multimesh.instance_count = card_count()
	for i in card_count():
		multimesh.set_instance_custom_data(i, Color(float(i) / float(card_count()), 0, 0, 0))
	_cards.multimesh = multimesh
	_cards.material_override = CardOrbit.card_material()
	add_child(_cards)
	_cards.global_transform = Transform3D.IDENTITY
	for hero in heroes:
		var view: Node3D = hero["view"]
		if is_instance_valid(view):
			view.visible = false  # revealed when its card lands
	_land_times()
	_pose_at(0.0, 0.0)  # (drawn in the stage's first frames, under the loading overlay: every shader compiles then)


## Cards on show: one per hero (each flies to its hero), at least MIN_CARDS: the spare ones keep circling the Summoner
## like the island's orbit and wash out with them.
func card_count() -> int:
	return clampi(maxi(MIN_CARDS, heroes.size()), 1, MAX_CARDS)


## The stage calls this when its first frames are on screen: the clock starts.
func begin() -> void:
	if not _begun:
		_begun = true
		time = -PRE_ROLL
		_land_times()


func _land_times() -> void:
	for i in heroes.size():
		heroes[i]["land_at"] = REDUCED_REVEAL if reduced_motion else LAUNCH + STAGGER * i + FLIGHT


## True while the fight must not start: a hero is still hidden (capped at HOLD_CAP).
func holding() -> bool:
	if _released or _ended:
		return false
	if _begun and time >= HOLD_CAP:
		_release()
		return false
	return true


## The intro's full length in seconds (after the pre-roll).
func length() -> float:
	if reduced_motion:
		return REDUCED_END
	return _last_land() + FADE_AFTER + FADE


func _last_land() -> float:
	var last := 0.0
	for hero in heroes:
		last = maxf(last, float(hero["land_at"]))
	return last


func _process(delta: float) -> void:
	step(delta)


## Advances the intro `delta` seconds (the frame loop; tests call it directly).
func step(delta: float) -> void:
	if _ended:
		return
	delta = minf(delta, MAX_STEP)  # (a long first frame on a slow phone must not jump over the whole cast)
	_age += delta
	if not _begun:  # (the stage has not shown its first frames yet: hold the first pose)
		_pose_at(0.0, delta)
		if _age >= UNBEGUN_CAP:
			skip()
		return
	time += delta
	if time < 0.0:  # (pre-roll: the loading overlay fades)
		_pose_at(0.0, delta)
		return
	if not _appeared:
		_appeared = true
		if summoner != null:
			_stamp(origin, 0.8)  # the Summoner springs up out of an ink mark
	if reduced_motion:
		_step_reduced(delta)
	else:
		_step_full(delta)


func _step_full(delta: float) -> void:
	_pose_at(time, delta)
	for i in heroes.size():
		if not heroes[i]["revealed"] and time >= float(heroes[i]["land_at"]):
			_reveal(i, true)
	if not _released and time >= _last_land() + SETTLE:
		_release()
	if not _fade_started and time >= _last_land() + FADE_AFTER:
		_start_fade()
	if time >= length():
		_end()


func _step_reduced(delta: float) -> void:
	_pose_at(time, delta)
	if time >= REDUCED_REVEAL:
		for i in heroes.size():
			if not heroes[i]["revealed"]:
				_reveal(i, false)
		_release()
	if not _fade_started and time >= REDUCED_REVEAL + 0.15:
		_start_fade()
	if time >= REDUCED_END:
		_end()


# --- skip ------------------------------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _ended or not _begun:
		return
	var pressed := false
	if event is InputEventMouseButton:
		pressed = event.pressed
	elif event is InputEventScreenTouch:
		pressed = event.pressed
	elif event is InputEventKey:
		pressed = event.pressed and not event.echo
	if pressed:
		skip()
		get_viewport().set_input_as_handled()


## Ends at once: every hero shows where it stands, the cards and the Summoner are gone, the fight may start.
func skip() -> void:
	if _ended:
		return
	skipped = true
	for i in heroes.size():
		if not heroes[i]["revealed"]:
			_reveal(i, false, true)
	_end()


# --- the pieces ------------------------------------------------------------------------------------------------------

func _release() -> void:
	if not _released:
		_released = true
		for i in heroes.size():  # (the cap or a stage without a clock: nobody stays hidden into the fight)
			if not heroes[i]["revealed"]:
				_reveal(i, false, true)


func _end() -> void:
	if _ended:
		return
	_ended = true
	_release()
	_remove_summoner()
	if _cards != null:
		_cards.visible = false
	finished.emit()
	queue_free()


func _reveal(i: int, pop: bool, quiet: bool = false) -> void:
	var hero: Dictionary = heroes[i]
	hero["revealed"] = true
	var view = hero["view"]
	if _cards != null:
		_cards.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.0001), hero["spot"]))
	if not quiet:
		_stamp(hero["spot"], 1.0 if pop else 0.8)
	if view == null or not is_instance_valid(view):
		return
	view.visible = true
	if pop and is_inside_tree():
		view.scale = Vector3(0.55, 1.25, 0.55)  # ink springs up into the hero: a short stretch that settles
		var tween: Tween = view.create_tween()
		tween.tween_property(view, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		view.scale = Vector3.ONE


## A brush-ink landing mark at `feet`: an ink enso on the ground, a small splash and a few ink motes (no glow).
func _stamp(feet: Vector3, size: float) -> void:
	if effects == null or not is_instance_valid(effects) or not effects.has_method("play_layers"):
		return
	var ctx := Effects.context(feet + Vector3.UP * 0.9, feet, facing, INK)
	var layers := [
		{"type": "brush", "brush": "enso", "billboard": "ground", "anchor": "feet", "size": [0.7 * size, 2.3 * size], "seconds": 0.55, "color": INK, "accent": GOLD, "ink": 0.95, "delay": 0.0},
		{"type": "brush", "brush": "splash", "billboard": "ground", "anchor": "feet", "size": [1.3 * size, 1.3 * size], "seconds": 0.45, "color": INK, "accent": PAPER, "ink": 0.9, "opacity": 0.85, "delay": 0.0},
	]
	if not reduced_motion:
		layers.append({"type": "burst", "style": "mote", "anchor": "feet", "count": 6, "speed": 1.6, "spread": 25, "dir": "up", "gravity": 2.5, "drag": 2.0, "size": 0.05, "seconds": 0.45, "color": "#1a1612", "delay": 0.0})
	effects.play_layers(layers, ctx)


func _start_fade() -> void:
	_fade_started = true
	if summoner == null:
		return
	if effects != null and is_instance_valid(effects) and effects.has_method("play_layers"):
		var ctx := Effects.context(origin + Vector3.UP * 0.9, origin, facing, INK)
		effects.play_layers([
			{"type": "brush", "brush": "wash", "billboard": "ground", "anchor": "feet", "size": [1.8, 1.8], "seconds": (REDUCED_FADE if reduced_motion else FADE) + 0.35, "color": INK, "accent": PAPER, "ink": 0.8, "opacity": 0.8, "delay": 0.0},
			{"type": "brush", "brush": "enso", "billboard": "ground", "anchor": "feet", "size": [0.6, 1.9], "seconds": 0.5, "color": INK, "accent": GOLD, "ink": 0.9, "delay": 0.0},
		], ctx)


func _remove_summoner() -> void:
	if _summoner_gone:
		return
	_summoner_gone = true
	if summoner != null and is_instance_valid(summoner):
		summoner.queue_free()
	summoner = null


## 0..1 of the Summoner's ink-wash fade at `t` (0 before it starts).
func fade_amount(t: float) -> float:
	var from := _last_land() + FADE_AFTER if not reduced_motion else REDUCED_REVEAL + 0.15
	var span := FADE if not reduced_motion else REDUCED_FADE
	return clampf((t - from) / span, 0.0, 1.0)


## Poses the Summoner, the book and the cards for intro time `t`.
func _pose_at(t: float, delta: float) -> void:
	if summoner != null and is_instance_valid(summoner):
		_pose_summoner(t, delta)
	if _cards != null:
		for i in card_count():
			if i >= heroes.size() or not heroes[i]["revealed"]:
				_cards.multimesh.set_instance_transform(i, card_transform(i, t))


func _pose_summoner(t: float, delta: float) -> void:
	summoner.set_pose("idle", 0.0, 0.0, true, facing, false)
	if not reduced_motion and t >= CAST_AT:
		var weight := clampf((t - CAST_AT) / CAST_BLEND, 0.0, 1.0)
		var out_at := _last_land()
		weight = minf(weight, clampf(1.0 - (t - out_at) / CAST_BLEND, 0.0, 1.0)) if t > out_at else weight
		var clip_time := minf(CAST_FROM + (t - CAST_AT) * CAST_SPEED, summoner.clip_length(CAST_CLIP))
		summoner.show_build_motion({"clip": CAST_CLIP, "time": clip_time}, weight)
	else:
		summoner.clear_build_motion()
	summoner.apply_pose(delta)
	# Springs up out of the ink (full) / just stands (reduced); washes out at the end.
	var grow := 1.0 if reduced_motion else ease(clampf(t / APPEAR, 0.0, 1.0), 0.4)
	var fade := fade_amount(t)
	var height := lerpf(0.75, 1.0, grow) * lerpf(1.0, 0.35, fade)
	var width := lerpf(1.12, 1.0, grow) * lerpf(1.0, 0.55, fade)
	summoner.scale = Vector3(width, height, width)
	summoner.position = origin + Vector3(0.0, -0.45 * fade, 0.0)
	var wash := maxf(1.0 - grow, fade) * 0.85
	summoner.tint(Color(PAPER.r, PAPER.g, PAPER.b, wash))
	if fade >= 1.0:
		summoner.visible = false
	_pose_book(t)


## The book: by the hand as on the island, then it lifts to the chest and tips its open face toward the squad while
## the cards gather over it, then sinks back to the hand.
func _pose_book(t: float) -> void:
	if _book == null or not is_instance_valid(_book) or reduced_motion:
		return
	var up := smoothstep(CAST_AT, LAUNCH - 0.15, t) * (1.0 - smoothstep(_last_land() - 0.1, _last_land() + 0.2, t))
	if up <= 0.0:
		return
	var hand: Transform3D = _book.global_transform
	var forward := Vector3(facing.x, 0.0, facing.y)
	var open_at := summoner.global_position + forward * 0.32 + Vector3.UP * 0.98
	var face := Basis.looking_at(-forward, Vector3.UP).rotated(forward.cross(Vector3.UP).normalized(), deg_to_rad(-50.0))
	var lifted := Transform3D(face.scaled(hand.basis.get_scale() * 1.25), open_at)
	_book.global_transform = hand.interpolate_with(lifted, up)


## Card `i` at intro time `t` (world): the hub orbit around the Summoner, then a gather over the book, then an arc
## to the hero's spot that ends diving into the ground (scale 0 at the landing). A spare card (i >= heroes) stays on the
## orbit and shrinks away with the Summoner's wash.
func card_transform(i: int, t: float) -> Transform3D:
	var n := card_count()
	var scale := CARD_SCALE
	if reduced_motion:
		var spread := deg_to_rad(70.0 / maxf(2.0, n))
		var yaw := atan2(-facing.x, -facing.y) + (i - (n - 1) * 0.5) * spread
		var at := origin + Vector3(sin(yaw) * ORBIT_RADIUS * 0.7, ORBIT_HEIGHT + 0.2, cos(yaw) * ORBIT_RADIUS * 0.7)
		var shown := 1.0 - smoothstep(REDUCED_REVEAL - 0.1, REDUCED_REVEAL, t)
		return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale * maxf(shown, 0.0001)), at)
	var appear := ease(clampf(t / APPEAR, 0.0, 1.0), 0.5)
	var orbit := _orbit_point(i, t, n)
	if i >= heroes.size():
		var left := maxf(appear * (1.0 - fade_amount(t)), 0.0001)
		return Transform3D(orbit.basis.scaled(Vector3.ONE * scale * left), orbit.origin + Vector3.DOWN * 0.45 * fade_amount(t))
	var launch := LAUNCH + STAGGER * i
	var gather_at := _gather_point(i, heroes.size())
	if t < launch:
		var g := smoothstep(launch - GATHER, launch, t)
		var at := orbit.origin.lerp(gather_at, g)
		var basis := orbit.basis.slerp(_card_face(gather_at, i, t), g)
		return Transform3D(basis.scaled(Vector3.ONE * scale * maxf(appear, 0.0001)), at)
	var p := clampf((t - launch) / FLIGHT, 0.0, 1.0)
	var target: Vector3 = heroes[i]["spot"] + Vector3.UP * LAND_HEIGHT
	var lift := ARC_LIFT + 0.12 * gather_at.distance_to(target)
	var control := (gather_at + target) * 0.5 + Vector3.UP * lift
	var e := p * p * (3.0 - 2.0 * p) * 0.35 + p * 0.65  # a little slow-in, still fast at the landing
	var at := gather_at.lerp(control, e).lerp(control.lerp(target, e), e)
	var ahead := gather_at.lerp(control, minf(e + 0.02, 1.0)).lerp(control.lerp(target, minf(e + 0.02, 1.0)), minf(e + 0.02, 1.0)) - at
	var spin := t * TAU * 2.2 + i
	var dir := ahead.normalized() if ahead.length() > 0.0001 else Vector3.DOWN
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	var basis := Basis.looking_at(dir, side.cross(dir).normalized()).rotated(dir, spin)
	var shrink := 1.0 - smoothstep(0.82, 1.0, p)
	return Transform3D(basis.scaled(Vector3.ONE * scale * maxf(shrink, 0.0001)), at)


func _orbit_point(i: int, t: float, n: int) -> Transform3D:
	var angle := t * TAU / ORBIT_SECONDS + TAU * i / n
	var at := origin + Vector3(sin(angle) * ORBIT_RADIUS, ORBIT_HEIGHT + 0.06 * sin(t * 5.0 + i * 1.7), cos(angle) * ORBIT_RADIUS)
	var lean := deg_to_rad(14.0) * (1.0 if i % 2 == 0 else -1.0)
	var basis := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, -deg_to_rad(28.0) + lean * 0.5) * Basis(Vector3.BACK, lean) * Basis(Vector3.UP, t * TAU / 1.4 + i * 1.3)
	return Transform3D(basis, at)


## Where card `i` waits over the open book before its flight: a small fan above the Summoner's hands.
func _gather_point(i: int, n: int) -> Vector3:
	var forward := Vector3(facing.x, 0.0, facing.y)
	var right := forward.cross(Vector3.UP).normalized()
	var offset := (i - (n - 1) * 0.5) * 0.42
	return origin + forward * 0.45 + right * offset + Vector3.UP * (1.55 + 0.1 * absf(offset))


func _card_face(at: Vector3, i: int, t: float) -> Basis:
	var forward := Vector3(facing.x, 0.0, facing.y)
	var basis := Basis.looking_at(-forward, Vector3.UP)  # the face (+Z) toward the squad and the fight camera
	return basis.rotated(forward.cross(Vector3.UP).normalized(), deg_to_rad(-20.0)).rotated(forward, sin(t * 6.0 + i) * 0.12)
