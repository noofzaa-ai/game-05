extends Node3D
## Build-system skills on screen in a real fight (build-system step 2, Boss 2026-12-08). Reads the sim's events
## (logic/build/live_fight.gd): build_cast {player, skill, runes, shape, from, to, aim, target, radius, count, pierce,
## chain}, build_hit {attacker, target, damage, crit, source, kind}, build_state {target, state}. Plays the skill's ink
## recipe (data/vfx/ink_recipes.json via client/vfx/ink_recipe.gd compose(skill, part, {runes})) through
## client/effects.gd play_layers, staged per the shape's "place" like the preview (client/vfx/vfx_preview.gd):
##   melee / dash: the swing trail from the caster, the hit layers on each target struck
##   leap / caster: the hit layers on the ground at the caster (nova, warcry, channel, leap landing)
##   shot: comets fly caster -> target (count / fan from the runes), the hit layers where each lands
##   zone (ground, trap, area): the wind-up sigil at the aim point, the hit layers once its telegraph beat is over
## Rune hits (Fork pieces, Aftershock rings, Burst Tip ...) arrive as build_hit with kind "rune": the hit layers at that
## target. Display only: nothing here changes the fight.

const Effects := preload("res://client/effects.gd")
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const BRUSH_SHADER := preload("res://client/vfx/ink_brush.gdshader")
const INK_ATLAS := preload("res://art/vfx/ink/ink_atlas.png")
const FLIGHT_SPEED := 22.0  ## m/s of a drawn comet (display only; the sim resolved the hit already)
const MAX_SHOTS := 12

var effects  ## client/effects.gd of the stage
var bodies_of: Callable  ## () -> the session's bodies dictionary
var ink = null
var _shots: Array = []  ## comet quads
var _flights: Array = []  ## {node, from, to, t, len, color, land: Callable}
var _last_cast: Dictionary = {}  ## caster id -> {skill, runes} (rune hits reuse the composed recipe)
var played: Array = []  ## (tests / shots) the last staged casts: {skill, place, runes}


func _ready() -> void:
	if ink == null:
		ink = InkRecipe.shared()


func handle(events: Array) -> void:
	for event in events:
		match str(event.get("type", "")):
			"build_cast":
				_cast(event)
			"build_hit":
				if str(event.get("kind", "")) == "rune":
					_rune_hit(event)


func _bodies() -> Dictionary:
	return bodies_of.call() if bodies_of.is_valid() else {}


func _color_for(composed: Dictionary, skill: String) -> Color:
	var color: Color = ink.element_color(str(composed.get("element", "neutral")))
	var rec: Dictionary = ink.recipes.get(skill, {})
	if rec.get("tint") != null and str(composed.get("element", "")) == str(rec.get("element", "")):
		color = Color.html(str(rec["tint"]))
	return color


func _cast(e: Dictionary) -> void:
	if ink == null or not ink.enabled or effects == null:
		return
	var skill := str(e["skill"])
	if not ink.recipes.has(skill):
		return
	var runes: Array = ink.order_runes((e.get("runes", []) as Array).filter(func(r): return ink.modifiers.has(str(r))))
	var hit: Dictionary = ink.compose(skill, "hit", {"runes": runes})
	var wind: Dictionary = ink.compose(skill, "windup", {"runes": runes})
	var color := _color_for(hit, skill)
	var place := str(hit.get("place", "zone"))
	_last_cast[int(e["player"])] = {"skill": skill, "runes": runes, "hit": hit, "color": color}
	played.append({"skill": skill, "place": place, "runes": runes})
	if played.size() > 32:
		played.pop_front()
	var bodies := _bodies()
	var caster: Vector3 = (e["to"] as Vector3)
	if bodies.has(int(e["player"])):
		caster = bodies[int(e["player"])].position
	var aim: Vector3 = e["aim"]
	var target := int(e.get("target", -1))
	var tpos: Vector3 = bodies[target].position if bodies.has(target) else aim
	var facing := Vector2(aim.x - caster.x, aim.z - caster.z)
	match place:
		"melee", "dash":
			var swing: Dictionary = ink.compose(skill, "swing", {"runes": runes})
			effects.play_layers(swing["layers"], Effects.context(tpos + Vector3.UP, caster, facing, color, {"hitbox": tpos}))
			effects.play_layers(hit["layers"], Effects.context(tpos + Vector3(0, 1.0, 0), tpos, facing, color, {"hitbox": tpos}))
		"leap", "caster", "ally":
			effects.play_layers(wind["layers"], Effects.context(caster + Vector3.UP, caster, facing, color, {"hitbox": caster, "chest": caster + Vector3.UP}))
			var pulses: Array = hit.get("pulses", [1, 0.0])
			for k in int(pulses[0]):
				_later(float(k) * float(pulses[1]), func() -> void:
					effects.play_layers(hit["layers"], Effects.context(caster + Vector3.UP, caster, facing, color, {"hitbox": caster, "chest": caster + Vector3.UP})))
		"shot":
			effects.play_layers(wind["layers"], Effects.context(tpos + Vector3.UP, tpos, facing, color, {"hitbox": tpos, "chest": caster + Vector3.UP}))
			var count := mini(maxi(int(hit.get("count", 1)), int(e.get("count", 1))), MAX_SHOTS)
			var fan := float(hit.get("fan", 0.0))
			var from := caster + Vector3(0, 1.1, 0)
			for i in count:
				var spread := deg_to_rad((float(i) - float(count - 1) * 0.5) * maxf(fan, 8.0 if count > 1 else 0.0))
				var dir := (tpos - caster)
				dir.y = 0.0
				var to := caster + dir.rotated(Vector3.UP, spread) + Vector3(0, 1.0, 0)
				_launch(from, to, color, hit)
		_:
			# ground zone / trap / area: the sigil at the aim point, then the zone lands after its telegraph beat
			effects.play_layers(wind["layers"], Effects.context(aim + Vector3.UP, aim, facing, color, {"hitbox": aim, "chest": caster + Vector3.UP}))
			var tele := float(ink.shapes.get(str(ink.recipes[skill].get("shape", "")), {}).get("beats", {}).get("telegraph", 0.0))
			_later(tele, func() -> void:
				effects.play_layers(hit["layers"], Effects.context(aim + Vector3(0, 0.2, 0), aim, facing, color, {"hitbox": aim})))


func _rune_hit(e: Dictionary) -> void:
	var last: Dictionary = _last_cast.get(int(e["attacker"]), {})
	var bodies := _bodies()
	if last.is_empty() or not bodies.has(int(e["target"])):
		return
	var at: Vector3 = bodies[int(e["target"])].position
	effects.play_layers(last["hit"]["layers"], Effects.context(at + Vector3(0, 1.0, 0), at, Vector2.RIGHT, last["color"], {"hitbox": at}))


func _later(seconds: float, f: Callable) -> void:
	if seconds <= 0.0 or not is_inside_tree():
		f.call()
	else:
		get_tree().create_timer(seconds).timeout.connect(f)


func _launch(from: Vector3, to: Vector3, color: Color, hit: Dictionary) -> void:
	var node := _shot()
	if node == null:
		return
	var mat := node.material_override as ShaderMaterial
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("accent", InkRecipe.light_of(color))
	node.visible = true
	_flights.append({"node": node, "from": from, "to": to, "t": 0.0, "len": maxf(0.5, from.distance_to(to)), "color": color, "hit": hit})


func _shot() -> MeshInstance3D:
	for s in _shots:
		if not s.visible:
			return s
	if _shots.size() >= MAX_SHOTS:
		return null
	var q := QuadMesh.new()
	var node := MeshInstance3D.new()
	node.mesh = q
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = BRUSH_SHADER
	mat.set_shader_parameter("brush", 5.0)  # comet
	mat.set_shader_parameter("billboard", 3.0)  # axis
	mat.set_shader_parameter("progress", 0.5)
	if INK_ATLAS != null:
		mat.set_shader_parameter("atlas", INK_ATLAS)
	node.material_override = mat
	node.visible = false
	add_child(node)
	_shots.append(node)
	return node


func _process(delta: float) -> void:
	var keep: Array = []
	for f in _flights:
		f["t"] = float(f["t"]) + delta * FLIGHT_SPEED / float(f["len"])
		var t := minf(1.0, float(f["t"]))
		var node: MeshInstance3D = f["node"]
		var pos: Vector3 = (f["from"] as Vector3).lerp(f["to"], t)
		var dir: Vector3 = (f["to"] as Vector3) - (f["from"] as Vector3)
		node.position = pos
		if dir.length() > 0.001:
			node.basis = Basis(Quaternion(Vector3.UP, dir.normalized())).scaled_local(Vector3(0.55, 1.6, 1.0))
		if t >= 1.0:
			node.visible = false
			var at: Vector3 = f["to"]
			var feet := Vector3(at.x, 0.0, at.z)
			effects.play_layers(f["hit"]["layers"], Effects.context(at, feet, Vector2.RIGHT, f["color"], {"hitbox": feet}))
		else:
			keep.append(f)
	_flights = keep
