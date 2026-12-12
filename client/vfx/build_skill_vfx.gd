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
const InkSwing := preload("res://client/vfx/ink_swing.gd")
const BuildSkillMotion := preload("res://client/skills/build_skill_motion.gd")
const BRUSH_SHADER := preload("res://client/vfx/ink_brush.gdshader")
const INK_ATLAS := preload("res://art/vfx/ink/ink_atlas.png")
const FLIGHT_SPEED := 22.0  ## m/s of a drawn comet (display only; the sim resolved the hit already)
const MAX_SHOTS := 12

var effects  ## client/effects.gd of the stage
var bodies_of: Callable  ## () -> the session's bodies dictionary
var fighters_of: Callable  ## () -> the session's fighters dictionary (weapon set for the pilot swing)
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


func _fighters() -> Dictionary:
	return fighters_of.call() if fighters_of.is_valid() else {}


## Facing and clip set of the caster. The set is empty when the fight did not pass its fighters: the layers stay as composed.
func _swing_of(e: Dictionary, facing: Vector2) -> Dictionary:
	var fighters := _fighters()
	var id := int(e.get("player", -1))
	if not fighters.has(id):
		return {"facing": facing, "set": ""}
	var fighter = fighters[id]
	var direction := Vector2(fighter.direction)
	if direction.length() > 0.01:
		facing = direction
	return {"facing": facing, "set": BuildSkillMotion.set_for(str(fighter.style), "")}


func _context(at: Vector3, feet: Vector3, facing: Vector2, color: Color, set_id: String, extra: Dictionary = {}) -> Dictionary:
	if not set_id.is_empty():
		extra["swing_set"] = set_id
	return Effects.context(at, feet, facing, color, extra)


func _play(layers: Array, ctx: Dictionary, skill: String) -> void:
	var set_id := str(ctx.get("swing_set", ""))
	if not set_id.is_empty():
		InkSwing.dress(layers, skill, set_id, ctx["facing"])
	effects.play_layers(layers, ctx)


func _has_flip(layers: Array) -> bool:
	for layer in layers:
		if str(layer.get("type")) == "flip":
			return true
	return false


func _color_for(composed: Dictionary, _skill: String) -> Color:
	if composed.get("body") is Color:
		return composed["body"]
	return ink.element_color(str(composed.get("element", "neutral")))


func _edge_for(composed: Dictionary, body: Color) -> Color:
	if composed.get("edge") is Color:
		return composed["edge"]
	return InkRecipe.light_of(body)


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
	var swing_who := _swing_of(e, facing)
	facing = swing_who["facing"]
	var set_id := str(swing_who["set"])
	match place:
		"melee", "dash":
			var swing: Dictionary = ink.compose(skill, "swing", {"runes": runes})
			_play(swing["layers"], _context(tpos + Vector3.UP, caster, facing, color, set_id, {"hitbox": tpos}), skill)
			_play(hit["layers"], _context(tpos + Vector3(0, 1.0, 0), tpos, facing, color, set_id, {"hitbox": tpos}), skill)
		"leap", "caster", "ally":
			_play(wind["layers"], _context(caster + Vector3.UP, caster, facing, color, set_id, {"hitbox": caster, "chest": caster + Vector3.UP}), skill)
			var pulses: Array = hit.get("pulses", [1, 0.0])
			for k in int(pulses[0]):
				_later(float(k) * float(pulses[1]), func() -> void:
					_play(hit["layers"], _context(caster + Vector3.UP, caster, facing, color, set_id, {"hitbox": caster, "chest": caster + Vector3.UP}), skill))
		"shot":
			var shot_swing: Dictionary = ink.compose(skill, "swing", {"runes": runes})
			if _has_flip(shot_swing["layers"]):
				_play(shot_swing["layers"], _context(caster + Vector3.UP, caster, facing, color, set_id, {"hitbox": caster}), skill)
			var count := mini(maxi(int(hit.get("count", 1)), int(e.get("count", 1))), MAX_SHOTS)
			var fan := float(hit.get("fan", 0.0))
			var spec: Dictionary = ink.flight_of(skill, hit)
			var rel := 0.0
			var from := caster + Vector3(0.0, 1.1, 0.0)
			if not set_id.is_empty():
				rel = InkSwing.release_time(skill, set_id)
				from = caster + InkSwing.release_offset(skill, set_id, facing)
			var base := tpos - caster
			base.y = 0.0
			if base.length() < 0.05:
				base = Vector3(facing.x, 0.0, facing.y)
			var reach := float(spec["reach"]) if float(spec["reach"]) > 0.0 else base.length()
			var edge := _edge_for(hit, color)
			for i in count:
				var step := fan if count <= 1 or fan > 0.0 else 8.0
				var spread := deg_to_rad((float(i) - float(count - 1) * 0.5) * step)
				var dir := base.normalized().rotated(Vector3.UP, spread)
				var to := caster + dir * reach + Vector3(0.0, 1.0, 0.0)
				_later(rel, _launch.bind(from, to, color, edge, hit, spec, skill, set_id, facing))
		_:
			# ground zone / trap / area: the sigil at the aim point, then the zone lands after its telegraph beat.
			# A pilot mark that belongs to the swing (Thunder Seal) plays on the caster at the cast, with the weapon.
			var cast_swing: Dictionary = ink.compose(skill, "swing", {"runes": runes})
			if _has_flip(cast_swing["layers"]):
				_play(cast_swing["layers"], _context(caster + Vector3.UP, caster, facing, color, set_id, {"hitbox": caster}), skill)
			_play(wind["layers"], _context(aim + Vector3.UP, aim, facing, color, set_id, {"hitbox": aim, "chest": caster + Vector3.UP}), skill)
			var tele := float(ink.shapes.get(str(ink.recipes[skill].get("shape", "")), {}).get("beats", {}).get("telegraph", 0.0))
			_later(tele, _zone_land.bind(hit, aim, facing, color, set_id, skill, tele))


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


## A rune tints the needle's rim. A bare shot stays 0 so the element's pale tone is not painted down the shaft.
func _flight_edge(hit: Dictionary) -> float:
	for l in hit.get("layers", []):
		if float(l.get("edge_amount", 0.0)) > 0.5:
			return 0.8
	return 0.0


func _zone_land(hit: Dictionary, aim: Vector3, facing: Vector2, color: Color, set_id: String, skill: String, tele: float) -> void:
	var layers: Array = (hit.get("layers", []) as Array).duplicate(true)
	if not set_id.is_empty():
		InkSwing.dress(layers, skill, set_id, facing)
	# The telegraph already waited. Thunder's mark is on the swing, so its detonation keeps the dressed timing.
	if tele > 0.02 and skill != "thunder_seal":
		_undelay(layers)
	effects.play_layers(layers, _context(aim + Vector3(0, 0.2, 0), aim, facing, color, set_id, {"hitbox": aim}))


func _undelay(layers: Array) -> void:
	for layer in layers:
		var kind := str(layer.get("type"))
		if kind in ["flip", "paper", "shake"]:
			layer["delay"] = 0.0
		elif kind == "burst" and str(layer.get("style", "")) == "streak":
			layer["delay"] = 0.0


func _launch(from: Vector3, to: Vector3, color: Color, edge: Color, hit: Dictionary, spec: Dictionary, skill: String = "", set_id: String = "", facing: Vector2 = Vector2.RIGHT) -> void:
	var node := _shot()
	if node == null:
		return
	var mat := node.material_override as ShaderMaterial
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("accent", edge)
	mat.set_shader_parameter("ink", 0.9)
	mat.set_shader_parameter("hold", 1.0)
	mat.set_shader_parameter("edge_amount", _flight_edge(hit))
	mat.set_shader_parameter("brushy", float(spec.get("brushy", 0.0)))
	mat.set_shader_parameter("progress", 0.4)
	node.visible = true
	var linger := float(spec.get("linger", 0.0))
	_flights.append({
		"node": node, "from": from, "to": to, "t": 0.0, "len": maxf(0.5, from.distance_to(to)),
		"color": color, "hit": hit, "width": float(spec["width"]), "length": float(spec["length"]),
		"linger": linger, "linger_full": linger, "landed": false,
		"skill": skill, "set_id": set_id, "facing": facing,
	})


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
	mat.set_shader_parameter("progress", 0.4)
	mat.set_shader_parameter("hold", 1.0)
	mat.set_shader_parameter("ink", 0.9)
	mat.set_shader_parameter("edge_amount", 0.8)
	if INK_ATLAS != null:
		mat.set_shader_parameter("ink_tex", INK_ATLAS)
	node.material_override = mat
	node.visible = false
	add_child(node)
	_shots.append(node)
	return node


func _process(delta: float) -> void:
	var keep: Array = []
	for f in _flights:
		var node: MeshInstance3D = f["node"]
		if not node.visible:
			continue
		f["t"] = float(f["t"]) + delta * FLIGHT_SPEED / float(f["len"])
		var t := minf(1.0, float(f["t"]))
		var pos: Vector3 = (f["from"] as Vector3).lerp(f["to"], t)
		var dir: Vector3 = (f["to"] as Vector3) - (f["from"] as Vector3)
		var length := float(f["length"])
		if dir.length() > 0.001:
			node.basis = Basis(Quaternion(Vector3.UP, dir.normalized())).scaled_local(Vector3(float(f["width"]), length, 1.0))
			node.position = pos - dir.normalized() * length * 0.4
		else:
			node.position = pos
		var mat := node.material_override as ShaderMaterial
		mat.set_shader_parameter("progress", lerpf(0.4, 0.85, t))
		mat.set_shader_parameter("hold", 1.0)
		if t >= 1.0:
			if not bool(f.get("landed", false)):
				f["landed"] = true
				var at: Vector3 = f["to"]
				var feet := Vector3(at.x, 0.0, at.z)
				var land_facing: Vector2 = f.get("facing", Vector2(dir.x, dir.z))
				if land_facing.length() < 0.01:
					land_facing = Vector2.RIGHT
				var layers: Array = (f["hit"]["layers"] as Array).duplicate(true)
				var sid := str(f.get("set_id", ""))
				if not sid.is_empty():
					InkSwing.dress(layers, str(f.get("skill", "")), sid, land_facing)
				_undelay(layers)
				effects.play_layers(layers, Effects.context(at, feet, land_facing.normalized(), f["color"], {"hitbox": feet}))
			f["linger"] = float(f.get("linger", 0.0)) - delta
			if float(f["linger"]) > 0.0:
				keep.append(f)
			else:
				node.visible = false
		else:
			keep.append(f)
	_flights = keep
