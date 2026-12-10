extends SubViewportContainer
## Live skill preview (vfx-artist 2026-12-05, style bible 9; Boss: PoE2-style). A small SubViewport with a hero, 3-5
## training dummies and the skill's composed ink effect cast on a loop; set_runes() recomposes it at once and `summary`
## says what the runes changed. Rendered only while open (UPDATE_DISABLED when hidden / closed), its own pooled effects
## node, the same data/vfx/ink_recipes.json the fight uses (the web Game Studio mirrors that file).
##   var p := VfxPreview.new(); add_child(p); p.show_skill("frost_lance", ["fork"])
## EXTENDING: new dummy layouts / cameras are constants here; new looks are recipe data.

signal composed(summary: String)

const Effects := preload("res://client/effects.gd")
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const BRUSH_SHADER := preload("res://client/vfx/ink_brush.gdshader")
const INK_ATLAS := preload("res://art/vfx/ink/ink_atlas.png")
const GLYPH_ATLAS := preload("res://art/vfx/ink/glyphs.png")
const HERO_MODEL := "res://art/characters/character.glb"
const DUMMY_MODEL := "res://art/monsters/sapling/sapling.glb"
const DUMMIES := [Vector3(5.0, 0.0, 0.0), Vector3(5.6, 0.0, -2.2), Vector3(5.6, 0.0, 2.2), Vector3(7.4, 0.0, -1.0), Vector3(7.4, 0.0, 1.2)]
const LOOP_GAP := 0.8  ## seconds between the end of one cast and the next
const FLIGHT_SPEED := 11.0
const MAX_SHOTS := 5

var recipe := ""
var runes: Array = []
var summary := ""
var dummy_count := 3
var size_px := Vector2i(640, 360)

var _ink
var _viewport: SubViewport
var _world: Node3D
var _effects: Effects
var _hero: Node3D
var _dummies: Array[Node3D] = []
var _shots: Array[MeshInstance3D] = []  ## pooled comets
var _glyphs: Array[MeshInstance3D] = []  ## pooled markers (one per dummy)
var _composed_hit: Dictionary = {}
var _composed_cast: Dictionary = {}
var _clock := 0.0
var _phase := "idle"
var _flights: Array = []  ## [{node, from, to, t, target}]
var _glyph_age := 0.0
var _comet_size := Vector2(0.55, 1.6)  ## width, length (recipe flight x weight size)
var _hero_home := Vector3.ZERO
var _gen := 0  ## bumped by a skill switch: a landing scheduled for the previous skill never fires


func _ready() -> void:
	_ink = InkRecipe.shared()
	stretch = true
	custom_minimum_size = Vector2(size_px)
	_viewport = SubViewport.new()
	_viewport.size = size_px
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_world = Node3D.new()
	_viewport.add_child(_world)
	_build_stage()
	_effects = Effects.new()
	_effects.recipes = _ink
	_world.add_child(_effects)
	_effects.prewarm(Vector3(0.0, -6.0, 0.0))
	for i in MAX_SHOTS:
		var comet := _brush_quad(5, 3)
		comet.visible = false
		_world.add_child(comet)
		_shots.append(comet)
	for d in _dummies:
		var g := _brush_quad(4, 1)
		g.visible = false
		g.scale = Vector3(0.6, 0.6, 1.0)
		_world.add_child(g)
		_glyphs.append(g)
	visibility_changed.connect(func() -> void:
		_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED)


## Shows `recipe_name` with `rune_ids` (max 3, fixed order) on a loop. Switching to another skill starts clean: the
## previous skill's effects still playing and its pending landings are dropped (the Build tab switches skills in place).
func show_skill(recipe_name: String, rune_ids: Array = []) -> void:
	if recipe != "" and _effects != null and _world != null:
		_gen += 1
		_effects.queue_free()  # (its pooled nodes go with it; a fresh pool fills on the next cast)
		_effects = Effects.new()
		_effects.recipes = _ink
		_world.add_child(_effects)
	recipe = recipe_name
	set_runes(rune_ids)


## Recomposes at once (the next cast uses it; the one in flight finishes).
func set_runes(rune_ids: Array) -> void:
	runes = _ink.order_runes(rune_ids)
	_composed_cast = _ink.compose(recipe, "windup", {"runes": runes})
	_composed_hit = _ink.compose(recipe, "hit", {"runes": runes})
	summary = str(_composed_hit["summary"])
	_layout()
	composed.emit(summary)
	for g in _glyphs:
		g.visible = false
	for shot in _shots:
		shot.visible = false
	_flights.clear()
	_clock = 0.0
	_phase = "idle"


func set_dummies(n: int) -> void:
	dummy_count = clampi(n, 1, DUMMIES.size())
	for i in _dummies.size():
		_dummies[i].visible = i < dummy_count


func _process(delta: float) -> void:
	if recipe.is_empty() or not is_visible_in_tree():
		return
	_clock += delta
	match _phase:
		"idle":
			if _clock >= LOOP_GAP:
				_cast()
		"flying":
			_fly(delta)
		"landed":
			var pulses: Array = _composed_hit.get("pulses", [1, 0.0])
			if _clock >= _telegraph_seconds() + float(_composed_hit.get("seconds", 1.0)) + 0.4 + float(int(pulses[0]) - 1) * float(pulses[1]):
				_clock = 0.0
				_phase = "idle"
	_glyph_age += delta
	for g in _glyphs:
		if g.visible:
			(g.material_override as ShaderMaterial).set_shader_parameter("progress", minf(1.0, _glyph_age / 0.9))


func _body_color() -> Color:
	if _composed_hit.get("body") is Color:
		return _composed_hit["body"]
	return _ink.element_color(str(_composed_hit.get("element", "neutral")))


func _edge_color(body: Color) -> Color:
	if _composed_hit.get("edge") is Color:
		return _composed_hit["edge"]
	return InkRecipe.light_of(body)


## A piercing shot lines the dummies up along the aim. Every other skill keeps the arc of stands.
func _layout() -> void:
	if recipe.is_empty() or _dummies.is_empty():
		return
	var shape_name := str(_ink.recipes.get(recipe, {}).get("shape", ""))
	var line := bool(_ink.shapes.get(shape_name, {}).get("line", false))
	var spots: Array = [Vector3(3.2, 0.0, 0.0), Vector3(5.5, 0.0, 0.0), Vector3(7.6, 0.0, 0.0), Vector3(6.4, 0.0, -1.2), Vector3(6.4, 0.0, 1.2)] if line else DUMMIES
	for i in _dummies.size():
		_dummies[i].position = spots[i]
		_dummies[i].visible = i < dummy_count


func _cast() -> void:
	_clock = 0.0
	_layout()
	var place := str(_composed_hit.get("place", "zone"))
	var facing := Vector2.RIGHT
	var color := _body_color()
	var edge := _edge_color(color)
	_hero.position = _hero_home
	var tgt := _dummies[0].position
	match place:
		"melee", "dash":
			# the hero ends next to the first dummy (a dash starts 3 m back: the trail runs behind it)
			_hero.position = tgt - Vector3(1.6, 0.0, 0.0)
			_play_cast(color, _hero.position)
			var swing: Dictionary = _ink.compose(recipe, "swing", {"runes": runes})
			_effects.play_layers(swing["layers"], Effects.context(tgt + Vector3.UP, _hero.position, facing, color, {"hitbox": tgt}))
			for i in (dummy_count if _wide() else 1):
				_land(i, color)
		"leap":
			_hero.position = tgt - Vector3(1.0, 0.0, 0.0)
			_play_cast(color, _hero.position)
			_land_at(_hero.position + Vector3(0.6, 0.0, 0.0), color)
			for i in dummy_count:
				_mark(i)
		"caster":
			# a nova / warcry / channel: centred on the hero standing among the dummies
			_hero.position = tgt - Vector3(1.3, 0.0, 0.0)
			_play_cast(color, _hero.position)
			var pulses: Array = _composed_hit.get("pulses", [1, 0.0])
			for k in int(pulses[0]):
				_later(float(k) * float(pulses[1]), func() -> void: _land_at(_hero.position, color))
			for i in dummy_count:
				_mark(i)
		"ally":
			_play_cast(color, _hero.position)
			_land_at(_hero.position, color, _hero.position + Vector3(0.0, 1.1, 0.0))
		"shot":
			_play_cast(color, _hero.position)
			_shoot(color, edge)
			return
		_:
			# a ground zone / trap: the sigil draws itself over the wind-up, then the zone lands
			_play_cast(color, tgt)
			var tele := _telegraph_seconds()
			_later(tele, func() -> void:
				for i in dummy_count:
					_land(i, color))
	_phase = "landed"


## Seconds of the shape's telegraph beat (0 = lands at once).
func _telegraph_seconds() -> float:
	return float(_ink.shapes[str(_ink.recipes[recipe]["shape"])].get("beats", {}).get("telegraph", 0.0))


## The wind-up layers (telegraph sigil / anticipation strokes) at `feet`.
func _play_cast(color: Color, feet: Vector3) -> void:
	if not (_composed_cast["layers"] as Array).is_empty():
		var tgt := _dummies[0].position
		_effects.play_layers(_composed_cast["layers"], Effects.context(tgt + Vector3.UP, tgt, Vector2.RIGHT, color, {"hitbox": tgt, "chest": feet + Vector3(0.0, 1.0, 0.0)}))


func _shoot(color: Color, edge: Color) -> void:
	var spec: Dictionary = _ink.flight_of(recipe, _composed_hit)
	_comet_size = Vector2(float(spec["width"]), float(spec["length"]))
	_flights.clear()
	var count := mini(int(_composed_hit["count"]), MAX_SHOTS)
	var fan := float(_composed_hit["fan"])
	var from := _hero.position + Vector3(0.6, 1.1, 0.0)
	var focus: Vector3 = _dummies[0].position + Vector3(0.0, 1.0, 0.0)
	var base := focus - from
	base.y = 0.0
	if base.length() < 0.05:
		base = Vector3.RIGHT
	var reach := float(spec["reach"]) if float(spec["reach"]) > 0.0 else base.length()
	var step := fan if count <= 1 or fan > 0.0 else 8.0
	for i in count:
		var spread := deg_to_rad((float(i) - float(count - 1) * 0.5) * step)
		var dir := base.normalized().rotated(Vector3.UP, spread)
		var to := from + dir * reach
		to.y = focus.y
		var hops := int(_composed_hit.get("hops", 0)) if i == 0 else 0
		var back := bool(_composed_hit.get("back", false)) if i == 0 else false
		_launch(i, from, to, 0 if count == 1 else -1, Vector3.ZERO, color, edge, spec, hops, back)
	_phase = "flying"


## A rune tints the needle's rim. A bare shot stays 0 so the element's pale tone is not painted down the shaft.
func _flight_edge(hit: Dictionary) -> float:
	for l in hit.get("layers", []):
		if float(l.get("edge_amount", 0.0)) > 0.5:
			return 0.8
	return 0.0


func _launch(i: int, from: Vector3, to: Vector3, target: int, aim: Vector3, color: Color, edge: Color, spec: Dictionary, hops: int, back: bool) -> void:
	var shot := _shots[i % MAX_SHOTS]
	var mat := shot.material_override as ShaderMaterial
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("accent", edge)
	mat.set_shader_parameter("ink", 0.9)
	mat.set_shader_parameter("hold", 1.0)
	mat.set_shader_parameter("edge_amount", _flight_edge(_composed_hit))
	mat.set_shader_parameter("brushy", float(spec.get("brushy", 0.0)))
	mat.set_shader_parameter("progress", 0.4)
	shot.visible = true
	var linger := float(spec.get("linger", 0.0))
	_flights.append({
		"node": shot, "from": from, "to": to, "t": 0.0, "len": from.distance_to(to), "target": target, "aim": aim,
		"hops": hops, "back": back, "color": color, "linger": linger, "linger_full": linger, "landed": false,
	})


func _later(seconds: float, f: Callable) -> void:
	if seconds <= 0.0:
		f.call()
	else:
		var gen := _gen
		get_tree().create_timer(seconds).timeout.connect(func() -> void:
			if gen == _gen and is_inside_tree():
				f.call())


## The hit layers at one spot on the floor (a nova / leap / aura), not on a dummy.
func _land_at(feet: Vector3, color: Color, at = null) -> void:
	var point: Vector3 = at if at != null else feet + Vector3(0.0, 1.0, 0.0)
	_effects.play_layers(_composed_hit["layers"], Effects.context(point, feet, Vector2.RIGHT, color, {"hitbox": feet, "chest": feet + Vector3(0.0, 1.0, 0.0)}))


func _fly(delta: float) -> void:
	var done := true
	for f in _flights:
		var node: MeshInstance3D = f["node"]
		if not node.visible:
			continue
		f["t"] = float(f["t"]) + delta * FLIGHT_SPEED / maxf(0.5, float(f["len"]))
		var t := minf(1.0, float(f["t"]))
		var from: Vector3 = f["from"]
		var to: Vector3 = f["to"]
		var bend: Vector3 = (f["aim"] as Vector3) * float(f["len"]) * t
		var straight: Vector3 = from.lerp(to, t)
		var pos: Vector3 = (from + bend).lerp(straight, t)
		var along := to - from
		if along.length() > 0.001:
			node.basis = Basis(Quaternion(Vector3.UP, along.normalized())).scaled_local(Vector3(_comet_size.x, _comet_size.y, 1.0))
			node.position = pos - along.normalized() * _comet_size.y * 0.4  # (the quad centre sits behind the loaded head)
		else:
			node.position = pos
		var mat := node.material_override as ShaderMaterial
		mat.set_shader_parameter("progress", lerpf(0.4, 0.85, t))
		mat.set_shader_parameter("hold", 1.0)
		if t >= 1.0:
			if not bool(f.get("landed", false)):
				f["landed"] = true
				_arrive(f)
			if bool(f.get("landed", false)):
				f["linger"] = float(f.get("linger", 0.0)) - delta
				if float(f["linger"]) > 0.0:
					done = false
				else:
					node.visible = false
			else:
				done = false
		else:
			done = false
	if done:
		_phase = "landed"
		_clock = 0.0


## The needle stays planted for `linger` seconds. A chain or a return flight leaves again instead of drying here.
func _arrive(f: Dictionary) -> void:
	var at: Vector3 = f["to"]
	var feet := Vector3(at.x, 0.0, at.z)
	var along: Vector3 = at - (f["from"] as Vector3)
	var facing := Vector2(along.x, along.z)
	if facing.length() < 0.01:
		facing = Vector2.RIGHT
	_effects.play_layers(_composed_hit["layers"], Effects.context(at, feet, facing.normalized(), f["color"], {"hitbox": feet}))
	var tg := int(f["target"])
	if tg >= 0:
		_mark(tg)
	var next := (tg + 1) % dummy_count
	if int(f["hops"]) > 0 and dummy_count > 1 and tg >= 0:
		f["hops"] = int(f["hops"]) - 1
		f["landed"] = false
		f["linger"] = float(f.get("linger_full", 0.0))
		_restart(f, at, _dummies[next].position + Vector3(0.0, 1.0, 0.0), next)
	elif bool(f["back"]):
		f["back"] = false
		f["landed"] = false
		f["linger"] = float(f.get("linger_full", 0.0))
		_restart(f, at, _hero.position + Vector3(0.6, 1.1, 0.0), -1)


func _restart(f: Dictionary, from: Vector3, to: Vector3, target: int) -> void:
	f["from"] = from
	f["to"] = to
	f["t"] = 0.0
	f["len"] = from.distance_to(to)
	f["target"] = target
	f["aim"] = (to - from).normalized()
	(f["node"] as Node3D).visible = true


func _land(i: int, color: Color) -> void:
	var d := _dummies[i]
	_effects.play_layers(_composed_hit["layers"], Effects.context(d.position + Vector3(-0.3, 1.1, 0.0), d.position, Vector2.RIGHT, color, {"hitbox": d.position}))
	_mark(i)


## The state glyph over dummy i (the first marker the composed hit carries).
func _mark(i: int) -> void:
	var d := _dummies[i]
	var markers: Array = _composed_hit["markers"]
	var g := _glyphs[i]
	g.visible = not markers.is_empty()
	if g.visible:
		var spec: Dictionary = _ink.markers[str(markers[-1])]  # (a rune's state shows over the skill's own)
		var mc: Color = Color.html(str(spec["tint"])) if spec.has("tint") else _ink.element_color(str(spec["element"]))
		var mat := g.material_override as ShaderMaterial
		mat.set_shader_parameter("glyph", float(_ink.glyphs.find(str(spec["glyph"]))))
		mat.set_shader_parameter("color", mc)
		mat.set_shader_parameter("accent", InkRecipe.light_of(mc))
		g.position = d.position + Vector3(0.0, 2.1, 0.0)
		_glyph_age = 0.0


func _brush_quad(brush: int, billboard: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = QuadMesh.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 2.0
	var mat := ShaderMaterial.new()
	mat.shader = BRUSH_SHADER
	mat.set_shader_parameter("ink_tex", INK_ATLAS)
	mat.set_shader_parameter("glyph_tex", GLYPH_ATLAS)
	mat.set_shader_parameter("brush", brush)
	mat.set_shader_parameter("billboard", billboard)
	mat.set_shader_parameter("hold", 1.0)
	mat.set_shader_parameter("ink", 0.8)
	mat.set_shader_parameter("pull", 0.5 if brush == 4 else 0.0)
	node.material_override = mat
	return node


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.89, 0.84, 0.73)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.8, 0.72)
	e.ambient_light_energy = 0.7
	env.environment = e
	_world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	sun.light_energy = 1.1
	_world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(16.0, 10.0)
	floor_mesh.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.78, 0.72, 0.6)
	fm.roughness = 1.0
	floor_mesh.material_override = fm
	floor_mesh.position = Vector3(4.0, 0.0, 0.0)
	_world.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.fov = 40.0
	_world.add_child(cam)
	cam.look_at_from_position(Vector3(3.6, 10.5, 8.5), Vector3(3.8, 0.6, 0.0))
	_hero = _stand_in(Color(0.43, 0.4, 0.36), 1.35)
	_hero.position = Vector3(0.0, 0.0, 0.0)
	_hero_home = _hero.position
	for i in DUMMIES.size():
		var d := _stand_in(Color(0.72, 0.66, 0.53), 1.4)
		d.position = DUMMIES[i]
		d.visible = i < dummy_count
		_dummies.append(d)


## True when a rune makes the stroke wider (scale > 1): the cut reaches every dummy.
func _wide() -> bool:
	for r in runes:
		if float(_ink.modifiers[r].get("scale", 1.0)) > 1.0:
			return true
	return false


## A capsule stand-in with a dark ink rim (the web preview's stand-ins).
func _stand_in(c: Color, h: float) -> Node3D:
	var holder := Node3D.new()
	_world.add_child(holder)
	for k in 2:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.36 if k == 0 else 0.32
		cap.height = h + (0.08 if k == 0 else 0.0)
		mi.mesh = cap
		mi.position.y = h * 0.5
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.1, 0.09, 0.07) if k == 0 else c
		if k == 0:
			m.cull_mode = BaseMaterial3D.CULL_FRONT
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
	return holder


func _model(path: String, height: float) -> Node3D:
	var holder := Node3D.new()
	_world.add_child(holder)
	if ResourceLoader.exists(path):
		var inst := (load(path) as PackedScene).instantiate() as Node3D
		holder.add_child(inst)
		var box := AABB()
		var first := true
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
		if not first and box.size.y > 0.01:
			inst.scale = Vector3.ONE * (1.5 * height / box.size.y)
	else:
		var capsule := MeshInstance3D.new()
		capsule.mesh = CapsuleMesh.new()
		capsule.position.y = 0.9
		holder.add_child(capsule)
	return holder
