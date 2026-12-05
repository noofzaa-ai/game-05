extends Node3D
## Draws the simulation's projectiles and ground areas (logic/projectiles.gd) and plays their effects:
##   arrow       a wooden arrow turned along its flight, with a pale streak behind it
##   bolt        a glowing orb with a short tail of fading glows (magic)
##   hex_circle  a warning circle on the ground that fills up until it bursts (area_telegraph.gdshader)
## Releases, wall hits, bursts and blinks are effect keys in data/combat/vfx.json ("shot/<look>",
## "shot_end/<look>", "area_burst/<look>", "blink"), so they are prewarmed with every other effect.
## It only shows what the simulation says (positions come from the sim every physics tick).
## EXTENDING: a new projectile look is an entry in LOOKS plus a builder in _build_shot().

const Effects := preload("res://client/effects.gd")
const AREA_SHADER := preload("res://client/vfx/area_telegraph.gdshader")
const InkVfx := preload("res://client/vfx/ink_vfx.gd")
## Ink VFX prototypes (vfx-artist 2026-12-05): a look listed in data/vfx/ink_recipes.json "projectiles" / "areas" flies as
## ONE comet brush quad (instead of a sphere + glow + 6 trail glows) and winds up as an ink sigil, tinted by projectile /
## area id prefix; its impact / burst plays in the same colour (ctx colour of the recipe).
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const BRUSH_SHADER := preload("res://client/vfx/ink_brush.gdshader")
const INK_ATLAS := preload("res://art/vfx/ink/ink_atlas.png")
const GLYPH_ATLAS := preload("res://art/vfx/ink/glyphs.png")

## Client-side look of each kind (the rules only name the look).
const LOOKS := {
	"jade_arrow": {"color": Color("63d9b7")},
	"arrow": {"color": Color(0.95, 0.9, 0.75), "length": 0.8, "model": "res://art/monsters/goblin_archer/arrow.glb", "model_scale": 1.25},
	"bolt": {"color": Color(0.72, 0.4, 1.0), "size": 0.15},
	"gold_bolt": {"color": Color(1.0, 0.76, 0.22), "core": Color(1.0, 0.95, 0.72), "size": 0.2},  ## Mummy High Wizard's bolt (Boss 2026-11-18: gold, pharaoh theme)
	"hex_circle": {"color": Color(0.78, 0.36, 1.0)},
	"curse_mark": {"color": Color(0.66, 0.22, 1.0)},  ## Mummy High Wizard's curse circle (+ art/vfx/monster/hw_curse)
	"star_mark": {"color": Color(1.0, 0.78, 0.25)},  ## Mummy High Wizard's starfall marks (+ art/vfx/monster/hw_starfall)
}
const TRAIL_GLOWS := 6  ## fading glows behind a magic bolt
const AREA_LIFT := 0.05  ## the circle floats this much above the ground (no flicker with the floor)

var effects: Effects  ## set by the stage: where the releases, impacts and bursts play

var _shots: Dictionary = {}  ## projectile id -> Node3D
var _areas: Dictionary = {}  ## area id -> MeshInstance3D
var _clock := 0.0
var _arrow_mesh: ArrayMesh  ## the code-built arrow, used only if the arrow model is missing
var _arrow_model_mesh: Mesh
var _arrow_model_material: Material
var _streak_mesh: ArrayMesh
var _arrow_material: StandardMaterial3D
var _streak_material: StandardMaterial3D
var _glow_material: Material  ## additive glow, or its ink-wash version (client/vfx/ink_vfx.gd) when the drawn style is on
var _core_material: StandardMaterial3D
var _gold_glow_material: Material  ## the gold bolt's own glow (same recipe as _glow_material)
var _gold_core_material: StandardMaterial3D
var _gold_sphere: SphereMesh
var _quad: QuadMesh
var _sphere: SphereMesh
var _ink = null  ## client/vfx/ink_recipe.gd
var _brush_mats: Dictionary = {}  ## [kind, colour html] -> ShaderMaterial (shared: one per tint)


func _ready() -> void:
	_ink = InkRecipe.shared()
	_build_resources()


func _process(delta: float) -> void:
	_clock += delta
	for id in _areas:
		var material: ShaderMaterial = _areas[id].material_override
		material.set_shader_parameter("time", _clock)


## Matches the drawn projectiles and areas to the simulation's lists (call after each sim tick).
func show_state(sim) -> void:
	var seen := {}
	for shot in sim.projectiles:
		var id: int = shot["id"]
		seen[id] = true
		var node: Node3D = _shots.get(id)
		if node == null:
			node = _build_shot(str(sim.combat.projectiles[shot["def"]]["look"]), str(shot["def"]))
			_shots[id] = node
		_place_shot(node, shot["pos"], shot["vel"])
	for id in _shots.keys():
		if not seen.has(id):
			_shots[id].queue_free()
			_shots.erase(id)
	var marked := {}
	for area in sim.areas:
		var id: int = area["id"]
		marked[id] = true
		var circle: MeshInstance3D = _areas.get(id)
		if circle == null:
			circle = _build_area(str(sim.combat.areas[area["def"]]["look"]), float(area["radius"]), str(area["def"]))
			circle.position = Vector3(area["pos"]) + Vector3(0.0, AREA_LIFT, 0.0)
			_areas[id] = circle
		var progress := clampf(float(area["age"]) / maxf(1.0, float(area["delay"])), 0.0, 1.0)
		circle.material_override.set_shader_parameter("progress", progress)
	for id in _areas.keys():
		if not marked.has(id):
			_areas[id].queue_free()
			_areas.erase(id)


## The effects of this tick's ranged events: the release, an impact where a shot stops, the burst
## of an area, a blink's puff at both ends.
func handle_events(events: Array, color_of: Callable) -> void:
	if effects == null:
		return
	for event in events:
		match str(event["type"]):
			"projectile_fired":
				var at: Vector3 = event["pos"]
				var fired_tint = _ink.tint_of(_ink.projectiles, str(event["look"]), str(event.get("projectile", ""))) if _ink != null else null
				effects.play("shot/" + ("arrow" if str(event["look"])=="jade_arrow" else str(event["look"])), Effects.context(at, Vector3(at.x, at.y - 0.6, at.z), event["dir"], fired_tint if fired_tint != null else color_of.call(int(event["player"]))))
			"projectile_ended":
				if str(event["reason"]) in ["blocked", "spent", "gone"]:
					continue  # (the block effect shows a block; a shot that just runs out of range fades, no ring in mid-air)
				var end: Vector3 = event["pos"]
				var look: String = _look_of_shot(event)
				var end_tint = _ink.tint_of(_ink.projectiles, look, str(event.get("projectile", ""))) if _ink != null else null
				effects.play("shot_end/" + ("arrow" if look=="jade_arrow" else look), Effects.context(end, Vector3(end.x, maxf(0.0, end.y - 0.6), end.z), Vector2.RIGHT, end_tint if end_tint != null else LOOKS.get(look, {}).get("color", Color.WHITE)))
			"area_detonated":
				var center: Vector3 = event["pos"]
				var area_tint = _ink.tint_of(_ink.areas, str(event["look"]), str(event.get("kind", ""))) if _ink != null else null
				effects.play("area_burst/" + str(event["look"]), Effects.context(center + Vector3(0.0, 0.6, 0.0), center, Vector2.RIGHT, area_tint if area_tint != null else LOOKS.get(str(event["look"]), {}).get("color", Color.WHITE), {"scale": float(event["radius"]) / 1.6}))
			"blinked":
				for spot in [event["from"], event["pos"]]:
					effects.play("blink", Effects.context(Vector3(spot) + Vector3(0.0, 0.6, 0.0), spot, Vector2.RIGHT, color_of.call(int(event["player"]))))


## Draws one of each look once under the floor while the stage loads, so their materials and the
## circle shader compile then and not at the first shot (the web build has no shader cache).
func prewarm(hidden: Vector3) -> void:
	var nodes: Array[Node3D] = []
	for look in ["arrow", "bolt", "gold_bolt"]:
		var shot := _build_shot(look)
		_place_shot(shot, hidden, Vector3(5.0, 0.0, 0.0))
		nodes.append(shot)
	if _ink != null and _ink.enabled:  # (every ink tint's comet + sigil material, built now: none mid-fight)
		for look in _ink.projectiles:
			for pair in _ink.projectiles[look].get("tints", []):
				var shot := _build_shot(str(look), str(pair[0]) + "prewarm")
				_place_shot(shot, hidden, Vector3(5.0, 0.0, 0.0))
				nodes.append(shot)
		for look in _ink.areas:
			for pair in _ink.areas[look].get("tints", []):
				var area := _build_area(str(look), 1.0, str(pair[0]) + "prewarm")
				area.position = hidden
				nodes.append(area)
	nodes.append(_build_area("hex_circle", 1.0))
	nodes[-1].position = hidden
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		for node in nodes:
			if is_instance_valid(node):
				node.queue_free())


func live_count() -> int:
	return _shots.size() + _areas.size()


# --- building -------------------------------------------------------------------------------------

func _look_of_shot(event: Dictionary) -> String:
	var node: Node3D = _shots.get(int(event["shot"]))
	return str(node.get_meta("look")) if node != null else ("gold_bolt" if str(event["projectile"]).begins_with("hw_") else ("bolt" if "bolt" in str(event["projectile"]) else "arrow"))


func _build_shot(look: String, def_id: String = "") -> Node3D:
	var root := Node3D.new()
	root.set_meta("look", look)
	add_child(root)
	var tint = _ink.tint_of(_ink.projectiles, look, def_id) if _ink != null and InkVfx.enabled() else null
	if tint != null:
		# One comet brush quad: loaded head at the shot, dry tail behind it (ink_brush.gdshader brush 5, axis billboard).
		var flight: Dictionary = _ink.shapes.get("projectile", {}).get("flight", {})
		var length := float(flight.get("length", 1.6))
		var comet := MeshInstance3D.new()
		comet.mesh = _quad
		comet.material_override = _brush_material("comet", tint)
		comet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		comet.rotation = Vector3(-PI * 0.5, 0.0, 0.0)  # (local +Y, the head, points along the flight, -Z)
		comet.scale = Vector3(float(flight.get("width", 0.55)), length, 1.0)
		comet.position = Vector3(0.0, 0.0, length * 0.5 - 0.15)
		comet.extra_cull_margin = 2.0
		root.add_child(comet)
		return root
	if look == "jade_arrow":
		var arrow:=preload("res://client/characters/bow_visual.gd").make_arrow()
		arrow.rotation.y=PI
		root.add_child(arrow)
	elif look == "bolt" or look == "gold_bolt":
		var gold: bool = look == "gold_bolt"
		var core := MeshInstance3D.new()
		core.mesh = _gold_sphere if gold else _sphere
		core.material_override = _gold_core_material if gold else _core_material
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(core)
		var glow := MeshInstance3D.new()
		glow.mesh = _quad
		glow.material_override = _gold_glow_material if gold else _glow_material
		glow.scale = Vector3.ONE * 0.75
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(glow)
		var tail: Array = []
		for i in TRAIL_GLOWS:
			var mote := MeshInstance3D.new()
			mote.mesh = _quad
			mote.material_override = _gold_glow_material if gold else _glow_material
			mote.top_level = true
			mote.scale = Vector3.ONE * lerpf(0.55, 0.12, float(i) / float(TRAIL_GLOWS))
			mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mote.visible = false
			root.add_child(mote)
			tail.append(mote)
		root.set_meta("tail", tail)
		root.set_meta("history", [])
	else:
		var arrow := MeshInstance3D.new()
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _arrow_model_mesh != null:
			# The artist's arrow (+Z forward, origin in the middle): turned to face -Z like the shot.
			arrow.mesh = _arrow_model_mesh
			# No material_override: the model's own surface material is the same one, and the override made the renderer log "Parameter material is null".
			arrow.rotation.y = PI
			arrow.scale = Vector3.ONE * float(LOOKS["arrow"]["model_scale"])
		else:
			arrow.mesh = _arrow_mesh
			arrow.material_override = _arrow_material
		root.add_child(arrow)
		var streak := MeshInstance3D.new()
		streak.mesh = _streak_mesh
		streak.material_override = _streak_material
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(streak)
	return root


## Puts a projectile at `pos`, its front (-Z) along its flight; a bolt's tail follows its path.
func _place_shot(node: Node3D, pos: Vector3, velocity: Vector3) -> void:
	node.position = pos
	if velocity.length() > 0.01:
		var up := Vector3.UP if absf(velocity.normalized().y) < 0.95 else Vector3.FORWARD
		node.basis = Basis.looking_at(velocity.normalized(), up)
	if node.has_meta("tail"):
		var history: Array = node.get_meta("history")
		history.push_front(pos)
		if history.size() > TRAIL_GLOWS + 1:
			history.resize(TRAIL_GLOWS + 1)
		var tail: Array = node.get_meta("tail")
		for i in tail.size():
			tail[i].visible = i + 1 < history.size()
			if tail[i].visible:
				tail[i].global_position = history[i + 1]


func _build_area(look: String, radius: float, def_id: String = "") -> MeshInstance3D:
	var circle := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	circle.mesh = plane
	var tint = _ink.tint_of(_ink.areas, look, def_id) if _ink != null and InkVfx.enabled() else null
	if tint != null:  # the ink sigil: enso drawn on, ticks, a wash creeping to the rim at the burst
		circle.material_override = _brush_material("sigil", tint).duplicate()  # (own progress; the shader is already compiled)
		circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(circle)
		return circle
	var material := ShaderMaterial.new()
	material.shader = AREA_SHADER
	material.set_shader_parameter("color", LOOKS.get(look, {}).get("color", Color(0.78, 0.36, 1.0)))
	material.set_shader_parameter("progress", 0.0)
	material.set_shader_parameter("drawn", InkVfx.strength())
	circle.material_override = material
	circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(circle)
	return circle


## A shared ink brush material of `kind` (comet | sigil) in colour `tint`.
func _brush_material(kind: String, tint: Color) -> ShaderMaterial:
	var key := kind + tint.to_html(false)
	if _brush_mats.has(key):
		return _brush_mats[key]
	var mat := ShaderMaterial.new()
	mat.shader = BRUSH_SHADER
	mat.set_shader_parameter("ink_tex", INK_ATLAS)
	mat.set_shader_parameter("glyph_tex", GLYPH_ATLAS)
	mat.set_shader_parameter("brush", InkRecipe.BRUSHES.find(kind))
	mat.set_shader_parameter("billboard", 3 if kind == "comet" else 0)
	mat.set_shader_parameter("color", tint)
	mat.set_shader_parameter("accent", InkRecipe.light_of(tint))
	mat.set_shader_parameter("ink", 0.8)
	mat.set_shader_parameter("hold", 1.0)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("seed", float(_brush_mats.size()) * 1.7)
	_brush_mats[key] = mat
	return mat


func _build_resources() -> void:
	_arrow_material = StandardMaterial3D.new()
	_arrow_material.vertex_color_use_as_albedo = true
	_arrow_material.roughness = 0.85
	_arrow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_streak_material = StandardMaterial3D.new()
	_streak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_streak_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak_material.vertex_color_use_as_albedo = true
	_streak_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_streak_material.no_depth_test = false
	_core_material = StandardMaterial3D.new()
	_core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_core_material.albedo_color = Color(0.97, 0.88, 1.0)
	_glow_material = StandardMaterial3D.new()
	_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glow_material.billboard_keep_scale = true
	_glow_material.albedo_color = LOOKS["bolt"]["color"]
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	gradient.add_point(0.35, Color(1.0, 1.0, 1.0, 0.55))
	var radial := GradientTexture2D.new()
	radial.gradient = gradient
	radial.fill = GradientTexture2D.FILL_RADIAL
	radial.fill_from = Vector2(0.5, 0.5)
	radial.fill_to = Vector2(1.0, 0.5)
	radial.width = 64
	radial.height = 64
	_glow_material.albedo_texture = radial
	var gold_glow := _glow_material.duplicate() as StandardMaterial3D  # same recipe, gold tint (still the plain material here)
	gold_glow.albedo_color = LOOKS["gold_bolt"]["color"]
	_gold_glow_material = gold_glow
	if InkVfx.enabled():
		_glow_material = InkVfx.material_for(_glow_material)  # mix-blended ink blot instead of additive light
		_gold_glow_material = InkVfx.material_for(gold_glow)
		_streak_material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_gold_core_material = StandardMaterial3D.new()
	_gold_core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_gold_core_material.albedo_color = LOOKS["gold_bolt"]["core"]
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	_sphere = SphereMesh.new()
	_sphere.radius = LOOKS["bolt"]["size"]
	_sphere.height = LOOKS["bolt"]["size"] * 2.0
	_sphere.radial_segments = 12
	_sphere.rings = 6
	_gold_sphere = SphereMesh.new()
	_gold_sphere.radius = LOOKS["gold_bolt"]["size"]
	_gold_sphere.height = LOOKS["gold_bolt"]["size"] * 2.0
	_gold_sphere.radial_segments = 12
	_gold_sphere.rings = 6
	_arrow_mesh = _make_arrow(float(LOOKS["arrow"]["length"]))
	var arrow_path: String = LOOKS["arrow"]["model"]
	if ResourceLoader.exists(arrow_path):
		var scene: Node = (load(arrow_path) as PackedScene).instantiate()
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		if not found.is_empty():
			_arrow_model_mesh = found[0].mesh
			_arrow_model_material = found[0].get_active_material(0)
		scene.free()
	_streak_mesh = _make_streak(float(LOOKS["arrow"]["length"]) * 1.6, LOOKS["arrow"]["color"])


## A low-poly arrow along -Z (its tip at -length/2): a dark shaft, a steel head and pale fletching.
static func _make_arrow(length: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := length * 0.5
	_box(tool, Vector3(0.0, 0.0, 0.05), Vector3(0.05, 0.05, length - 0.1), Color(0.36, 0.22, 0.12))
	# The head: a flat diamond, seen well from above.
	var tip := Vector3(0.0, 0.0, -half)
	var back := Vector3(0.0, 0.0, -half + 0.13)
	var steel := Color(0.78, 0.8, 0.84)
	for wing in [Vector3(0.075, 0.0, 0.0), Vector3(0.0, 0.04, 0.0)]:
		_tri(tool, tip, back + wing, back - wing, steel)
		_tri(tool, back + wing, back + wing * 0.4 + Vector3(0.0, 0.0, 0.03), back - wing, steel)
	# Fletching: two crossed vanes at the tail.
	var vane := Color(0.85, 0.25, 0.2)
	for wing in [Vector3(0.08, 0.0, 0.0), Vector3(0.0, 0.08, 0.0)]:
		_tri(tool, Vector3(0.0, 0.0, half - 0.2), Vector3(0.0, 0.0, half) + wing, Vector3(0.0, 0.0, half) - wing, vane)
	tool.generate_normals()
	return tool.commit()


## The pale streak behind an arrow: two crossed ribbons that fade toward the back (+Z).
static func _make_streak(length: float, color: Color) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := 0.15
	for wing in [Vector3(0.045, 0.0, 0.0), Vector3(0.0, 0.045, 0.0)]:
		var a: Vector3 = Vector3(0.0, 0.0, start) + wing
		var b: Vector3 = Vector3(0.0, 0.0, start) - wing
		var c := Vector3(0.0, 0.0, start + length)
		tool.set_color(Color(color.r, color.g, color.b, 0.75))
		tool.add_vertex(a)
		tool.add_vertex(b)
		tool.set_color(Color(color.r, color.g, color.b, 0.0))
		tool.add_vertex(c)
	return tool.commit()


static func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	tool.set_color(color)
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)


static func _box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	var h := size * 0.5
	var c := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z), center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z), center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	for face in [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]:
		_tri(tool, c[face[0]], c[face[1]], c[face[2]], color)
		_tri(tool, c[face[0]], c[face[2]], c[face[3]], color)
