extends RefCounted
## The ink VFX composer (vfx-artist 2026-12-05, docs/design/vfx/style_bible.md 6-9). Reads data/vfx/ink_recipes.json
## and turns a recipe (base shape x element x weight) plus up to 3 rune modifiers into the layer list client/effects.gd
## draws ("brush" layers = client/vfx/ink_brush.gdshader, plus the existing trail / burst / shake / punch layers).
## Pure data, no nodes: the same composition runs in a fight, in the preview viewport (client/vfx/vfx_preview.gd) and is
## mirrored line for line by the web Game Studio preview (tools/game_studio/js/vfx/ink_recipe.js reads a copy of the same
## JSON). Nothing is baked per skill x rune. A change here must be made there too (the comparison sheets of
## tools/vfx/vfx_web_shots.gd + tools/game_studio/shots_vfx.py show any drift).
##   compose(recipe, part, {"runes": [...], "weight": "...", "phone": bool}) -> {"layers", "count", "fan", "markers", "summary"}
## part = swing (the trail) | windup (anticipation + telegraph) | release (anticipation) | hit (impact, payload, fade)
## | all (everything, timed from the first beat: the preview).
## EXTENDING: a new shape / modifier / recipe / play is a data edit; a new brush is a branch in ink_brush.gdshader.

const DATA_PATH := "res://data/vfx/ink_recipes.json"
const BEATS: Array[String] = ["anticipation", "telegraph", "impact", "payload", "fade"]
const BRUSHES: Array[String] = ["splash", "enso", "sigil", "wash", "glyph", "comet", "pillar", "cut", "star"]  ## index = shader brush (star is 8; do not insert before cut)
const BILLBOARDS: Array[String] = ["ground", "camera", "y", "axis"]  ## index = shader billboard
const ANCHOR_OF := {"target": "at", "feet": "feet", "caster": "chest", "hitbox": "hitbox", "end": "end", "point": "at"}
const DRAWN_TYPES: Array[String] = ["brush", "trail", "burst", "sprite", "ground", "flip"]
const RUNE_ORDER: Array[String] = ["shape", "element", "power", "tempo", "affliction", "ward", "trigger"]
const MAX_RUNES := 3
const TWIN_OF := {"fire": "frost", "frost": "storm", "storm": "blight", "blight": "fire", "neutral": "fire", "heal": "frost"}

var enabled := true
var palette: Dictionary = {}  ## name -> Color
var elements: Dictionary = {}  ## element -> {main, light, dark: Color}
var weights: Dictionary = {}
var glyphs: Array = []
var markers: Dictionary = {}
var aliases: Dictionary = {}
var shapes: Dictionary = {}
var modifiers: Dictionary = {}
var recipes: Dictionary = {}
var plays: Dictionary = {}
var projectiles: Dictionary = {}
var areas: Dictionary = {}
var mute_violent: Array = []
var status_markers := false
## Painted ink flipbooks for every build skill (art/vfx/ink/books/). On when data says enabled, unless a caller
## passes opts.pilot. Shared books; size, element tint and the measured swing keep each skill its own move.
## The web preview ignores this block.
var pilot: Dictionary = {}
var errors: Array[String] = []

static var _default = null


## The shared copy of the shipped file (loaded once per run).
static func shared():
	if _default == null:
		_default = load_default()
	return _default


static func load_default():
	if not FileAccess.file_exists(DATA_PATH):
		var missing = new()
		missing.enabled = false
		missing.errors.append("ink recipes not found: %s" % DATA_PATH)
		return missing
	return parse(FileAccess.get_file_as_string(DATA_PATH))


static func parse(text: String):
	var r = new()
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		r.enabled = false
		r.errors.append("ink recipes: invalid JSON")
		return r
	var root: Dictionary = json.data
	r.enabled = bool(root.get("enabled", true))
	r.status_markers = bool(root.get("status_markers", false))
	r.mute_violent = root.get("mute_violent", [])
	for name in root.get("palette", {}):
		r.palette[name] = _color(root["palette"][name], r.errors)
	for name in root.get("elements", {}):
		var e: Dictionary = root["elements"][name]
		r.elements[name] = {"main": _color(e.get("main"), r.errors), "light": _color(e.get("light"), r.errors), "dark": _color(e.get("dark"), r.errors)}
	r.weights = _strip(root.get("weights", {}))
	r.glyphs = root.get("glyphs", [])
	r.markers = _strip(root.get("markers", {}))
	r.aliases = _strip(root.get("aliases", {}))
	r.shapes = _strip(root.get("shapes", {}))
	r.modifiers = _strip(root.get("modifiers", {}))
	r.recipes = _strip(root.get("recipes", {}))
	r.plays = _strip(root.get("plays", {}))
	r.projectiles = _strip(root.get("projectiles", {}))
	r.areas = _strip(root.get("areas", {}))
	r.pilot = _strip(root.get("ink_pilot", {}))
	r._validate()
	return r


static func _strip(d) -> Dictionary:
	var out := {}
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for k in d:
		if not str(k).begins_with("_"):
			out[k] = d[k]
	return out


static func _color(value, errs: Array) -> Color:
	if typeof(value) == TYPE_STRING and Color.html_is_valid(value):
		return Color.html(value)
	errs.append("ink recipes: '%s' is not a #rrggbb colour" % [value])
	return Color.MAGENTA


func is_valid() -> bool:
	return errors.is_empty()


func _validate() -> void:
	for m in markers:
		if not str(markers[m].get("glyph")) in glyphs:
			errors.append("marker '%s' names an unknown glyph" % m)
		if not elements.has(str(markers[m].get("element"))):
			errors.append("marker '%s' names an unknown element" % m)
	for a in aliases:
		if not markers.has(str(aliases[a])):
			errors.append("alias '%s' names an unknown marker" % a)
	for name in shapes:
		var shape: Dictionary = shapes[name]
		for beat in shape.get("beats", {}):
			if not beat in BEATS:
				errors.append("shape '%s' has an unknown beat '%s'" % [name, beat])
		for layer in shape.get("layers", []):
			_check_layer("shape " + name, layer)
	for name in modifiers:
		var m: Dictionary = modifiers[name]
		if not str(m.get("category")) in RUNE_ORDER:
			errors.append("modifier '%s' has an unknown category" % name)
		if m.has("element") and not elements.has(str(m["element"])):
			errors.append("modifier '%s' names an unknown element" % name)
		if m.has("marker") and not markers.has(str(m["marker"])):
			errors.append("modifier '%s' names an unknown marker" % name)
		for layer in m.get("add", []):
			_check_layer("modifier " + name, layer)
	for name in recipes:
		var rec: Dictionary = recipes[name]
		if not shapes.has(str(rec.get("shape"))):
			errors.append("recipe '%s' names an unknown shape" % name)
		var el := str(rec.get("element", "neutral"))
		if el != "ctx" and not elements.has(el):
			errors.append("recipe '%s' names an unknown element" % name)
		if not weights.has(str(rec.get("weight", "basic"))):
			errors.append("recipe '%s' names an unknown weight" % name)
	for key in plays:
		if not recipes.has(str(plays[key].get("recipe"))):
			errors.append("play '%s' names an unknown recipe" % key)
		if not str(plays[key].get("part")) in ["swing", "windup", "release", "hit"]:
			errors.append("play '%s' has an unknown part" % key)


func _check_layer(where: String, layer: Dictionary) -> void:
	if not BEATS.has(str(layer.get("beat", "impact"))):
		errors.append("%s: unknown beat %s" % [where, layer.get("beat")])
	if layer.has("brush"):
		if not str(layer["brush"]) in BRUSHES:
			errors.append("%s: unknown brush %s" % [where, layer["brush"]])
		if not str(layer.get("billboard", "camera")) in BILLBOARDS:
			errors.append("%s: unknown billboard %s" % [where, layer.get("billboard")])
	elif not str(layer.get("type", "")) in ["trail", "burst", "shake", "punch", "ground"]:
		errors.append("%s: a layer needs a brush or a type" % where)


## The play entry replacing an effects.gd action key ({} = not replaced).
func play_of(key: String) -> Dictionary:
	if not enabled:
		return {}
	return plays.get(key, {})


## True when the stage's red wind-up box is not drawn for this move (its ink sigil is the warning).
func hides_warning(move_id: String) -> bool:
	if not enabled or move_id.is_empty():
		return false
	for key in ["windup/" + move_id]:
		var p: Dictionary = plays.get(key, {})
		if not p.is_empty() and bool(recipes.get(str(p["recipe"]), {}).get("hide_warning", false)):
			return true
	return false


## The tint of a projectile / area id by its look's prefix table (Color; null = this look is not inked).
func tint_of(table: Dictionary, look: String, id: String):
	if not enabled or not table.has(look):
		return null
	for pair in table[look].get("tints", []):
		if id.begins_with(str(pair[0])):
			return element_color(str(pair[1]), "main")
	return null


## A colour by element name ("fire") or #hex, tone = main | light | dark.
func element_color(name: String, tone: String = "main") -> Color:
	if elements.has(name):
		return elements[name][tone]
	if Color.html_is_valid(name):
		var c := Color.html(name)
		return c if tone == "main" else (light_of(c) if tone == "light" else dark_of(c))
	return Color.MAGENTA


static func light_of(c: Color) -> Color:
	return c.lerp(Color(0.95, 0.91, 0.82), 0.55)


static func dark_of(c: Color) -> Color:
	return c.darkened(0.68)


## The state marker shown for an effect id (data/combat/effects.json) or a build-system state ("" = none).
func marker_of(effect_id: String) -> String:
	if markers.has(effect_id):
		return effect_id
	return str(aliases.get(effect_id, ""))


## Up to 2 markers for a set of effect ids: {"head": marker or "", "chest": marker or ""} (lower rank first).
func pick_markers(effect_ids: Array) -> Dictionary:
	var best := {"head": "", "chest": ""}
	for id in effect_ids:
		var m := marker_of(str(id))
		if m.is_empty():
			continue
		var slot := "head" if str(markers[m]["slot"]) == "head" else "chest"
		if best[slot] == "" or int(markers[m]["rank"]) < int(markers[best[slot]]["rank"]):
			best[slot] = m
	return best


## Sorts rune ids into the fixed order Shape -> Element -> Power/Tempo -> Affliction -> Ward -> Trigger, max 3, unknown dropped.
func order_runes(runes: Array) -> Array:
	var known := runes.filter(func(r): return modifiers.has(str(r)))
	known.sort_custom(func(a, b): return RUNE_ORDER.find(str(modifiers[a]["category"])) < RUNE_ORDER.find(str(modifiers[b]["category"])))
	return known.slice(0, MAX_RUNES)


## Composes a recipe. opts: runes (Array of modifier ids), weight (override), phone (cap layers), element (override).
func compose(recipe_name: String, part: String, opts: Dictionary = {}) -> Dictionary:
	var out := {"layers": [], "count": 1, "fan": 0.0, "markers": [], "summary": "", "element": "neutral", "weight": "basic", "seconds": 0.0, "starts": {},
		"hops": 0, "back": false, "place": "zone", "pulses": [1, 0.0]}
	if not recipes.has(recipe_name):
		return out
	var rec: Dictionary = recipes[recipe_name]
	var shape: Dictionary = shapes.get(str(rec["shape"]), {})
	var base_element := str(rec.get("element", "neutral"))
	var element := str(opts.get("element", base_element))
	var weight := str(opts.get("weight", rec.get("weight", "basic")))
	var scale := float(rec.get("scale", 1.0))
	out["count"] = int(rec.get("count", 1))
	out["fan"] = float(rec.get("fan", 0.0))
	out["hops"] = int(rec.get("hops", 0))
	out["place"] = str(shape.get("place", "zone"))
	out["pulses"] = shape.get("pulses", [1, 0.0])
	for mk in rec.get("markers", []):
		out["markers"].append(str(mk))  # (the skill's own states; a rune's are added after)
	var extra: Array = []
	var ring2 := {}
	var echo := {}
	var trigger := false
	var runes := order_runes(opts.get("runes", []))
	for rune in runes:
		var m: Dictionary = modifiers[rune]
		if m.has("element"):
			element = str(m["element"])
		if m.has("marker") and not str(m["marker"]) in out["markers"]:
			out["markers"].append(str(m["marker"]))
		scale *= float(m.get("scale", 1.0))
		if m.has("count"):
			out["count"] = maxi(int(out["count"]), int(m["count"]))
			out["fan"] = float(m.get("fan", 0.0))
		extra.append_array(m.get("add", []))
		if m.has("ring2"):
			ring2 = m["ring2"]
		if m.has("echo"):
			echo = m["echo"]
		out["hops"] = maxi(int(out["hops"]), int(m.get("hops", 0)))
		if bool(m.get("back", false)):
			out["back"] = true
		if bool(m.get("trigger", false)):
			trigger = true
		if bool(m.get("weight_up", false)):
			var order := weights.keys()
			weight = str(order[mini(order.find(weight) + 1, order.size() - 1)])
	out["element"] = element
	out["weight"] = weight
	var w: Dictionary = weights.get(weight, {"size": 1.0, "ink": 0.6, "shake": 0.0, "punch": 0.0, "hold": 0, "max_layers": 6, "phone_max_layers": 4})
	var beats: Dictionary = shape.get("beats", {})
	var tint = rec.get("tint")
	# The skill keeps its own pigment. An element rune only edges the stroke (accent), it does not repaint the shape.
	var colors := _tones(base_element, tint)
	if element != base_element and element != "ctx" and elements.has(element):
		colors["light"] = elements[element]["main"]
		colors["edged"] = true
	colors["twin"] = element_color(TWIN_OF.get(element, "fire"))  # (Twin Hue: the next element round the wheel)
	out["body"] = colors["main"]
	out["edge"] = colors["light"]
	# Beat start times (seconds) from the first beat; the impact holds longer on heavier tiers.
	var starts := {}
	var t := 0.0
	var hold := 1.0 + 0.5 * float(w.get("hold", 0))
	for beat in BEATS:
		starts[beat] = t
		t += float(beats.get(beat, 0.0)) * (hold if beat == "impact" else 1.0)
	out["seconds"] = t
	out["starts"] = starts  # (beat start seconds from the first beat: the preview's beat steps)
	var origin := 0.0
	match part:
		"hit":
			origin = float(starts["impact"])
		"swing":
			origin = float(starts["impact"])
		_:
			origin = 0.0
	var layers: Array = []
	# Telegraph: the shape's sigil over the telegraph beat (windup / all).
	if part in ["windup", "all"] and shape.has("telegraph") and float(beats.get("telegraph", 0.0)) > 0.0:
		var tel: Dictionary = shape["telegraph"]
		var tcol = tel.get("color", "main")
		var size := float(opts.get("telegraph_size", rec.get("telegraph_size", 3.2)))
		var tsec := float(opts.get("telegraph_seconds", float(beats.get("anticipation", 0.0)) + float(beats["telegraph"])))
		tsec += float(beats.get("impact", 0.05)) * 2.0  # (the sigil is still on the ground when the blow lands, then dries)
		layers.append({"type": "brush", "brush": str(tel.get("brush", "sigil")), "billboard": "ground", "anchor": "hitbox",
			"size": [size, size], "seconds": tsec, "delay": 0.0,
			"color": _resolve(tcol, colors), "accent": colors["light"], "ink": float(w["ink"]), "telegraph": true})
	var source: Array = []
	for layer in shape.get("layers", []):
		source.append(layer)
	for layer in extra:
		source.append(layer)
	for layer in source:
		var is_trail := str(layer.get("type", "")) == "trail"
		var beat := str(layer.get("beat", "impact"))
		var land_line := is_trail and bool(layer.get("hit", false))
		if part == "swing" and (not is_trail or land_line):
			continue
		if part == "hit" and is_trail and not land_line:
			continue
		if part == "hit" and not beat in ["impact", "payload", "fade"]:
			continue
		if part in ["windup", "release"] and beat != "anticipation":
			continue
		var l := _layer(layer, colors, w, scale, float(starts[beat]) - origin)
		if l.is_empty():
			continue
		if bool(opts.get("mirror", false)) and is_trail:
			l["from"] = -float(l.get("from", 75.0))
			l["to"] = -float(l.get("to", -75.0))
			var rise: Array = l.get("rise", [1.0, 1.0])
			l["rise"] = [rise[1], rise[0]]
			l["tilt"] = -float(l.get("tilt", 0.0))
		layers.append(l)
	if part in ["hit", "all"]:
		if not ring2.is_empty():
			for l in layers.duplicate():
				if str(l.get("brush", "")) == "enso" and str(l.get("billboard", "")) == "ground":
					var r2: Dictionary = l.duplicate(true)
					r2["delay"] = float(r2["delay"]) + float(ring2.get("delay", 0.5))
					r2["size"] = [float(l["size"][0]) * float(ring2.get("scale", 1.5)), float(l["size"][1]) * float(ring2.get("scale", 1.5))]
					layers.append(r2)
					break
		if not echo.is_empty():
			var echoed: Array = []
			for l in layers:
				if str(l.get("type")) == "brush":
					var e: Dictionary = l.duplicate(true)
					e["delay"] = float(e["delay"]) + float(echo.get("delay", 0.4))
					e["opacity"] = float(e.get("opacity", 1.0)) * float(echo.get("opacity", 0.6))
					echoed.append(e)
			# The cap keeps the front of the list and drops the tail. Sit the replay
			# ahead of payload bursts so a full skill still echoes and sheds chunks first.
			var at := layers.size()
			for i in layers.size():
				if str(layers[i].get("type")) == "burst":
					at = i
					break
			for e in echoed:
				layers.insert(at, e)
				at += 1
		if trigger and shapes.has("trigger_flash"):
			for layer in shapes["trigger_flash"].get("layers", []):
				var l := _layer(layer, colors, w, 1.0, 0.0)
				l["delay"] = 0.0
				layers.append(l)
		# Weight camera: shake / punch of the tier (boss / ult) when the shape has none of its own.
		if not layers.any(func(l): return str(l.get("type")) == "shake") and float(w.get("shake", 0.0)) > 0.02:
			layers.append({"type": "shake", "strength": float(w["shake"]), "seconds": 0.18, "delay": 0.0, "from_weight": true})
	_append_pilot(layers, recipe_name, part, opts)
	# Phone: the tier's layer cap, payload (bursts, late layers) dropped first.
	var cap := int(w.get("phone_max_layers" if bool(opts.get("phone", false)) else "max_layers", 99))
	var drawn := 0
	var kept: Array = []
	for l in layers:
		if str(l.get("type")) in DRAWN_TYPES:
			if drawn >= cap and not bool(l.get("telegraph", false)):
				continue
			drawn += 1
		kept.append(l)
	out["layers"] = kept
	out["summary"] = summary(recipe_name, runes, out)
	return out


## Which atlas cell is showing. progress 0 is the first cell; progress 1 stays on the last.
static func flip_frame(progress: float, frames: int) -> int:
	var n := maxi(frames, 1)
	var p := clampf(progress, 0.0, 1.0)
	if p >= 1.0:
		return n - 1
	return mini(n - 1, int(floor(p * float(n))))


func _pilot_on(opts: Dictionary) -> bool:
	if opts.has("pilot"):
		return bool(opts["pilot"])
	return bool(pilot.get("enabled", false))


## Gesture, stamp, paper flash, hold and the small shake. Flips go in first so a phone cap keeps the gesture.
## A shape that already shakes (Crater Drop) keeps that shake. Thunder's ring stays on the swing.
func _append_pilot(layers: Array, recipe_name: String, part: String, opts: Dictionary) -> void:
	if not _pilot_on(opts):
		return
	var skills = pilot.get("skills", {})
	if typeof(skills) != TYPE_DICTIONARY or not (skills as Dictionary).has(recipe_name):
		return
	var spec: Dictionary = skills[recipe_name]
	var books = pilot.get("books", {})
	if typeof(books) != TYPE_DICTIONARY:
		return
	var book: Dictionary = (books as Dictionary).get(str(spec.get("book", "")), {})
	if book.is_empty():
		return
	var gesture_part := str(spec.get("gesture_part", "swing"))
	var stamp_part := str(spec.get("stamp_part", "hit"))
	var tint_on := 0.0 if not bool(book.get("tint", true)) else 1.0
	var element := str(recipes.get(recipe_name, {}).get("element", "neutral"))
	var main: Color = elements.get(element, {}).get("main", Color(0.431, 0.4, 0.361))
	var at := 0
	if part == "all" or part == gesture_part:
		layers.insert(at, _pilot_flip(str(book.get("gesture", "")), 8, spec.get("gesture", [3.0, 3.0]), 0.5, 1.4, main, tint_on, book))
		at += 1
	# Thunder's ring is drawn with the staff at the cast. The zone still detonates on its telegraph.
	if recipe_name == "thunder_seal" and part == "hit":
		return
	if part != "all" and part != stamp_part:
		return
	layers.insert(at, _pilot_flip(str(book.get("stamp", "")), 4, spec.get("stamp", [2.0, 2.0]), 0.28, 1.5, main, tint_on))
	layers.append({
		"type": "paper",
		"frames": int(opts.get("flash_frames", pilot.get("flash_frames", 2))),
		"strength": float(opts.get("flash_strength", pilot.get("flash_strength", 0.7))),
		"fade": float(opts.get("flash_fade", pilot.get("flash_fade", 0.0))),
		"color": str(pilot.get("flash_color", "#f7f1e4")),
		"hold": int(pilot.get("hold_frames", 2)),
		"delay": 0.0,
	})
	if int(spec.get("streaks", 0)) > 0:
		layers.append({
			"type": "burst", "style": "streak", "count": mini(8, int(spec["streaks"])),
			"speed": 6.5, "spread": 48.0, "dir": "up", "gravity": 8.0, "drag": 1.3,
			"size": 0.07, "streak": 0.12, "seconds": 0.34, "color": "#ece2cc",
			"anchor": "chest", "delay": 0.0,
		})
	var shaped := false
	for l in layers:
		if str(l.get("type")) == "shake" and not bool(l.get("from_weight", false)):
			shaped = true
	if shaped:
		return
	var i := layers.size() - 1
	while i >= 0:
		if str(layers[i].get("type")) == "shake" and bool(layers[i].get("from_weight", false)):
			layers.remove_at(i)
		i -= 1
	layers.append({
		"type": "shake",
		"strength": float(pilot.get("shake_strength", 0.05)),
		"seconds": float(pilot.get("shake_seconds", 0.14)),
		"delay": 0.0,
	})


func _pilot_flip(book_name: String, frames: int, size: Array, seconds: float, pull: float, tint: Color, tint_on: float, rect: Dictionary = {}) -> Dictionary:
	# A shared atlas stores several books. cols is the cells in that book, not the animation length.
	var cols := int(rect.get("cols", frames))
	var pos: Array = rect.get("atlas_pos", [0.0, 0.0])
	var span: Array = rect.get("atlas_size", [1.0, 1.0])
	return {
		"type": "flip",
		"book": book_name,
		"frames": frames,
		"cols": cols,
		"rows": 1,
		"size": [float(size[0]), float(size[1])],
		"seconds": seconds,
		"anchor": "chest",
		"pull": pull,
		"delay": 0.0,
		"tint": tint,
		"tint_on": tint_on,
		"atlas_pos": [float(pos[0]), float(pos[1])],
		"atlas_size": [float(span[0]), float(span[1])],
	}


## Visual flight of a shot: width and length in metres (weight already applied), linger seconds, reach metres (0 = fly to the target).
func flight_of(recipe_name: String, composed: Dictionary) -> Dictionary:
	var rec: Dictionary = recipes.get(recipe_name, {})
	var shape: Dictionary = shapes.get(str(rec.get("shape", "")), {})
	var flight: Dictionary = shape.get("flight", {})
	var wsize := float(weights.get(str(composed.get("weight", rec.get("weight", "basic"))), {}).get("size", 1.0))
	return {
		"width": float(flight.get("width", 0.55)) * wsize,
		"length": float(flight.get("length", 1.6)) * wsize,
		"linger": float(flight.get("linger", 0.0)),
		"reach": float(flight.get("reach", 0.0)),
		"line": bool(shape.get("line", false)),
		"brushy": float(flight.get("brushy", 0.0)),
	}


func _tones(element: String, tint) -> Dictionary:
	if element == "ctx":
		return {"main": "weapon", "light": "weapon_light", "dark": "weapon_dark", "ctx": true}
	var base: Dictionary = elements.get(element, elements.get("neutral", {"main": Color.GRAY, "light": Color.WHITE, "dark": Color.BLACK}))
	var main: Color = base["main"]
	if tint != null and Color.html_is_valid(str(tint)):
		main = Color.html(str(tint))
		return {"main": main, "light": light_of(main), "dark": dark_of(main)}
	return {"main": main, "light": base["light"], "dark": base["dark"]}


func _resolve(name, colors: Dictionary):
	var n := str(name)
	if colors.has(n) and n != "ctx":
		return colors[n]
	if palette.has(n):
		return palette[n]
	if elements.has(n):
		return elements[n]["main"]
	if Color.html_is_valid(n):
		return Color.html(n)
	return colors["main"]


static func _hex(c) -> String:
	return "#" + (c as Color).to_html(false) if c is Color else str(c)


## One recipe layer -> an effects.gd layer (sizes by weight x runes, colours resolved, delay from its beat).
func _layer(src: Dictionary, colors: Dictionary, w: Dictionary, scale: float, delay: float) -> Dictionary:
	var l: Dictionary = src.duplicate(true)
	l.erase("beat")
	l["delay"] = maxf(0.0, delay + float(src.get("after", 0.0)))
	l.erase("after")
	var anchor := str(src.get("at", "target"))
	l.erase("at")
	l["anchor"] = ANCHOR_OF.get(anchor, "at")
	var size_k := float(w.get("size", 1.0)) * scale
	if src.has("brush"):
		l["type"] = "brush"
		l["color"] = _resolve(src.get("color", "main"), colors)
		l["accent"] = colors["light"] if not colors.has("ctx") else "weapon_light"
		if bool(colors.get("edged", false)):
			l["edge_amount"] = 0.85
		l["ink"] = float(src.get("ink", 0.7)) * lerpf(0.85, 1.15, clampf(float(w.get("ink", 0.6)), 0.0, 1.0))
		var s: Array = src.get("size", [1.0, 1.0])
		l["size"] = [float(s[0]) * size_k, float(s[1]) * size_k]
		if src.has("height"):
			l["height"] = float(src["height"]) * sqrt(size_k)
		return l
	var type := str(src.get("type", ""))
	if type in ["shake", "punch"]:
		return l
	if type == "trail" and not src.has("at"):
		l.erase("anchor")  # (a swing trail is laid out from the fighter's feet)
	var c = _resolve(src.get("color", "main"), colors)
	l["color"] = c if c is String else _hex(c)
	if type == "trail":
		l["radius"] = float(src.get("radius", 1.5)) * sqrt(size_k)
		l["width"] = float(src.get("width", 0.5)) * sqrt(size_k)
		l["accent"] = colors["light"] if not colors.has("ctx") else "weapon_light"
		if bool(colors.get("edged", false)):
			l["edge_amount"] = 0.85
	elif type == "burst":
		l["size"] = float(src.get("size", 0.12)) * sqrt(size_k)
		l["speed"] = float(src.get("speed", 4.0)) * sqrt(size_k)
	return l


## The preview's text line: what the composed effect shows and why.
func summary(recipe_name: String, runes: Array, out: Dictionary) -> String:
	var rec: Dictionary = recipes.get(recipe_name, {})
	var parts: Array[String] = []
	parts.append("%s %s (%s)" % [str(out["element"]), str(rec.get("shape", "?")).replace("_", " "), str(out["weight"])])
	if int(out["count"]) > 1:
		parts.append("%d copies, %d deg fan" % [int(out["count"]), int(out["fan"])])
	if int(out["hops"]) > 0:
		parts.append("jumps on to %d more" % int(out["hops"]))
	for rune in runes:
		var m: Dictionary = modifiers[rune]
		var bits: Array[String] = []
		if m.has("element"): bits.append("edges %s" % m["element"])
		if m.has("marker"): bits.append("marks %s" % m["marker"])
		if m.has("add"): bits.append("+%d stroke" % (m["add"] as Array).size())
		if m.has("ring2"): bits.append("second ring")
		if m.has("hops"): bits.append("jumps %d" % int(m["hops"]))
		if bool(m.get("back", false)): bits.append("flies back")
		if m.has("count"): bits.append("%d copies" % int(m["count"]))
		if m.has("echo"): bits.append("echo %.1fs" % float(m["echo"].get("delay", 0.4)))
		if float(m.get("scale", 1.0)) != 1.0: bits.append("size x%.2f" % float(m["scale"]))
		if bool(m.get("trigger", false)): bits.append("indigo seal on proc")
		if bool(m.get("weight_up", false)): bits.append("heavier tier")
		parts.append("%s: %s" % [rune, ", ".join(bits) if not bits.is_empty() else "count"])
	if not (out["markers"] as Array).is_empty():
		parts.append("glyphs on hit: " + ", ".join(out["markers"]))
	return " | ".join(parts)
