extends Node3D
## Draws combat effects from data/combat/vfx.json (read by client/vfx/vfx_library.gd): brush-stroke
## trails, impact sprites, ground marks and particle bursts, all with the shaders in client/vfx/, plus
## screen shake, zoom punches and screen flashes. The stage says WHICH action happened and where;
## the data says what it looks like. No art files, few draw calls (a burst is one mesh).
## Nodes are pooled and every changing value is a shader uniform, so nothing compiles mid-fight
## once `prewarm` has drawn every action (the web build has no shader cache).
## EXTENDING: a new look is a data edit in vfx.json; a new layer type is a builder here.

signal screen_flash(color: Color, seconds: float)

const VfxLibrary := preload("res://client/vfx/vfx_library.gd")
const TRAIL_SHADER := preload("res://client/vfx/vfx_trail.gdshader")
const SPRITE_SHADER := preload("res://client/vfx/vfx_sprite.gdshader")
const GROUND_SHADER := preload("res://client/vfx/vfx_ground.gdshader")
const BURST_SHADER := preload("res://client/vfx/vfx_burst.gdshader")
## Additive twins (same uniforms) for layers with "glow": true: the white-hot cores, rays and embers of the violent skill
## looks (Boss 2026-11-19). They are never inked: the ink look stays on everything else.
const SPRITE_ADD_SHADER := preload("res://client/vfx/vfx_sprite_add.gdshader")
const BURST_ADD_SHADER := preload("res://client/vfx/vfx_burst_add.gdshader")
const InkVfx := preload("res://client/vfx/ink_vfx.gd")
const Violence := preload("res://client/vfx/violence.gd")
const CHEST_HEIGHT := 1.1
const GROUND_LIFT := 0.04  ## ground marks sit this far above the feet so they do not flicker with the floor
const POOL_LIMIT := 48  ## spare nodes kept per layer type
## Sprites and bursts at a body (the hit point, the chest) are drawn this many meters toward the
## camera so the body they burst from does not hide them. Ground-level ones (anchor feet) are not.
const CAMERA_PULL := 0.8
const ImpactFrame := preload("res://client/vfx/impact_frame.gd")
## The ink VFX language (vfx-artist 2026-12-05, docs/design/vfx/style_bible.md): recipes composed from data/vfx/ink_recipes.json
## by client/vfx/ink_recipe.gd and drawn with ONE brush shader + two shared 256 px atlases. A key listed in its "plays"
## draws the composed recipe instead of its vfx.json layers (remove the play line to roll that effect back).
const InkRecipe := preload("res://client/vfx/ink_recipe.gd")
const BRUSH_SHADER := preload("res://client/vfx/ink_brush.gdshader")
const PILOT_SHADER := preload("res://client/vfx/ink_pilot.gdshader")
const GESTURE_ATLAS := preload("res://art/vfx/ink/books/gesture_atlas.png")
const SHARED_STAMP := preload("res://art/vfx/ink/books/wide_reap_stamp.png")
const PILOT_BOOKS := {
	"wide_reap_gesture": preload("res://art/vfx/ink/books/wide_reap_gesture.png"),
	"wide_reap_stamp": SHARED_STAMP,
	"thunder_seal_gesture": preload("res://art/vfx/ink/books/thunder_seal_gesture.png"),
	"thunder_seal_stamp": preload("res://art/vfx/ink/books/thunder_seal_stamp.png"),
	"crater_drop_gesture": preload("res://art/vfx/ink/books/crater_drop_gesture.png"),
	"crater_drop_stamp": preload("res://art/vfx/ink/books/crater_drop_stamp.png"),
	"cut_gesture": GESTURE_ATLAS,
	"cut_stamp": SHARED_STAMP,
	"flurry_gesture": GESTURE_ATLAS,
	"flurry_stamp": SHARED_STAMP,
	"rise_gesture": GESTURE_ATLAS,
	"rise_stamp": SHARED_STAMP,
	"line_gesture": GESTURE_ATLAS,
	"line_stamp": SHARED_STAMP,
	"bolt_gesture": GESTURE_ATLAS,
	"bolt_stamp": SHARED_STAMP,
	"fan_gesture": GESTURE_ATLAS,
	"fan_stamp": SHARED_STAMP,
	"nova_gesture": GESTURE_ATLAS,
	"nova_stamp": SHARED_STAMP,
	"well_gesture": GESTURE_ATLAS,
	"well_stamp": SHARED_STAMP,
	"bloom_gesture": GESTURE_ATLAS,
	"bloom_stamp": SHARED_STAMP,
	"orb_gesture": GESTURE_ATLAS,
	"orb_stamp": SHARED_STAMP,
	"spin_gesture": GESTURE_ATLAS,
	"spin_stamp": SHARED_STAMP,
	"ward_gesture": GESTURE_ATLAS,
	"ward_stamp": SHARED_STAMP,
	"mend_gesture": GESTURE_ATLAS,
	"mend_stamp": SHARED_STAMP,
	"cry_gesture": GESTURE_ATLAS,
	"cry_stamp": SHARED_STAMP,
	"trap_gesture": GESTURE_ATLAS,
	"trap_stamp": SHARED_STAMP,
	"fork_gesture": GESTURE_ATLAS,
	"fork_stamp": SHARED_STAMP,
	"charge_gesture": GESTURE_ATLAS,
	"charge_stamp": SHARED_STAMP,
}
const INK_ATLAS := preload("res://art/vfx/ink/ink_atlas.png")
const GLYPH_ATLAS := preload("res://art/vfx/ink/glyphs.png")
const BRUSH_LIFT := 0.05  ## ground brushes float this far above the feet

## Set by the stage so hits can shake the screen and punch the zoom.
var rig: Node
## The look of every action. Set by the stage; loaded from the default file when left empty.
var library
## The action keys `prewarm` played (tests check it covers the whole library).
var prewarmed_keys: Array[String] = []

var _live: Array[Dictionary] = []  ## effects playing now
var _pool: Dictionary = {}  ## layer type -> Array of spare MeshInstance3D
var _created := 0  ## pool misses since the last frame (client/lag_cost.gd slow-frame columns)
var _trail_meshes: Dictionary = {}  ## layer text -> ArrayMesh
var _quad: QuadMesh  ## centered unit quad
var _tall_quad: QuadMesh  ## unit quad standing on its bottom edge (beams, afterimages)
var _burst_mesh: ArrayMesh
var recipes = null  ## client/vfx/ink_recipe.gd (shared copy unless the stage / a test sets one)
var _drawn := 0.0  ## 1 = ink-wash look on every effect material (client/vfx/ink_vfx.gd, graphics setting drawn_style)


func _ready() -> void:
	if library == null:
		library = VfxLibrary.load_default()
	if recipes == null:
		recipes = InkRecipe.shared()
	_quad = QuadMesh.new()
	_tall_quad = QuadMesh.new()
	_tall_quad.center_offset = Vector3(0.0, 0.5, 0.0)
	_burst_mesh = _build_burst_mesh()
	_drawn = InkVfx.strength()
	if _drawn > 0.0:
		# The stage builds its monster wind-up warnings (attack_telegraph.gdshader) itself: each is drawn in ink too.
		var tree := get_tree()
		var watch := func(node: Node) -> void: if node is MeshInstance3D: InkVfx.mark.call_deferred(weakref(node))
		tree.node_added.connect(watch)
		tree_exiting.connect(func() -> void: tree.node_added.disconnect(watch))


## Builds the context for `play`. `at` = the action's point (where a blow lands), `feet` = the
## fighter's position on the ground, `facing` = the way the action points (x, z), `color` = what
## 'weapon' means for this action. Optional: hitbox (point), scale (hit strength), follow (a node
## the afterimages trace).
static func context(at: Vector3, feet: Vector3, facing: Vector2, color: Color, extra: Dictionary = {}) -> Dictionary:
	var ctx := {"at": at, "feet": feet, "facing": facing.normalized() if facing.length() > 0.001 else Vector2.RIGHT, "color": color, "scale": 1.0}
	ctx.merge(extra, true)
	if not ctx.has("hitbox"):
		ctx["hitbox"] = at
	if not ctx.has("end"):  # (the far end of a beam; prewarm and single-point actions get a spot 2 m ahead)
		ctx["end"] = at + Vector3(ctx["facing"].x, 0.0, ctx["facing"].y) * 2.0
	ctx["chest"] = feet + Vector3(0.0, CHEST_HEIGHT, 0.0)
	return ctx


## Plays every layer of an action key (nothing if the key is unknown). Returns true if it existed.
func play(key: String, ctx: Dictionary) -> bool:
	if not preload("res://client/graphics_options.gd").enabled("combat_vfx"): return false
	if library == null or not library.has(key):
		return false
	if recipes != null and _play_recipe(key, ctx):
		return true
	# Death splats and heavy cracks take the fighter colour ("weapon"). On a goblin that is a
	# lime slab on the dirt (the green blobs in the wide-reap still). Ink draws just those two
	# marks in pen colour. A key an ink recipe already replaced returned above.
	if _ink_pen_mark(key):
		ctx = ctx.duplicate()
		ctx["color"] = recipes.palette.get("ink", Color.html("1a1612"))
	var glow_keep := int(ctx.get("glow_keep", 99))  # (large additive layers allowed this play: client/vfx/violent_vfx.gd)
	var phone := Violence.phone()
	for layer in library.layers(key):
		if phone and not bool(layer.get("phone", true)):
			continue  # (desktop-only layer: the boss sigil plays as its single ground decal on phones)
		if is_large_glow(layer):
			if glow_keep <= 0:
				continue
			glow_keep -= 1
		_play_layer(layer, ctx, false)
	return true


## True when ink is on and this legacy key paints a body-coloured slab (death, heavy crack).
func _ink_pen_mark(key: String) -> bool:
	if recipes == null or not recipes.enabled:
		return false
	var pilot = recipes.pilot
	if typeof(pilot) != TYPE_DICTIONARY or not bool(pilot.get("enabled", false)):
		return false
	return key == "death" or key == "hit/heavy"


## Draws the ink recipe that replaces `key` ("plays" in data/vfx/ink_recipes.json). keep_camera also plays the old key's
## shake / punch / flash. False = the key is not replaced.
func _play_recipe(key: String, ctx: Dictionary) -> bool:
	var entry: Dictionary = recipes.play_of(key)
	if entry.is_empty():
		return false
	var opts := {"phone": Violence.phone(), "mirror": bool(entry.get("mirror", false)), "runes": ctx.get("runes", [])}
	for k in ["telegraph_seconds", "telegraph_size"]:  # (a wind-up's real length / reach from the stage)
		if ctx.has(k):
			opts[k] = ctx[k]
	var composed: Dictionary = recipes.compose(str(entry["recipe"]), str(entry["part"]), opts)
	if bool(entry.get("keep_camera", false)):
		for layer in library.layers(key):
			if str(layer["type"]) in ["shake", "punch", "flash"]:
				_play_layer(layer, ctx, false)
	play_layers(composed["layers"], ctx)
	return true


## Plays already-composed layers (an ink recipe: client/vfx/ink_recipe.gd compose()).
func play_layers(layers: Array, ctx: Dictionary, instant: bool = false) -> void:
	for layer in layers:
		var kind := str(layer.get("type"))
		var delay := 0.0 if instant else float(layer.get("delay", 0.0))
		if kind == "brush":
			_brush(layer, ctx, delay)
		elif kind == "flip":
			_flip(layer, ctx, delay)
		else:
			_play_layer(layer, ctx, instant)


## A large additive (glow) sprite layer: the stacked-overdraw kind (a big light that adds on top of the others).
static func is_large_glow(layer: Dictionary) -> bool:
	if str(layer.get("type")) != "sprite" or not bool(layer.get("glow", false)):
		return false
	var raw = layer.get("size", 1.0)
	var big := float(raw[1]) if raw is Array and (raw as Array).size() > 1 else float(raw)
	return big >= 2.0 or float(layer.get("height", 0.0)) >= 2.0


## Plays every action once at `hidden` (a spot under the floor) so the renderer compiles the effect
## shaders and builds every trail mesh while the stage loads. Call before `rig` is set and before
## anything listens to `screen_flash`.
func prewarm(hidden: Vector3) -> void:
	prewarmed_keys.clear()
	if library == null:
		return
	var ctx := context(hidden, hidden, Vector2.RIGHT, Color.WHITE, {"follow": null})
	for key in library.actions:
		if not prewarm_wanted(str(key)):
			continue
		for layer in library.layers(key):
			_play_layer(layer, ctx, true)
		prewarmed_keys.append(key)
	if recipes != null and recipes.enabled:  # (the brush shader: every recipe once, so every brush / billboard compiles now)
		for name in recipes.recipes:
			play_layers(recipes.compose(str(name), "all")["layers"], ctx, true)
		for extra in ["glyph", "comet", "wash"]:  # (drawn by status_vfx / projectile_view / Lingering Ink: same shader, warmed here too)
			_brush({"brush": extra, "billboard": "camera", "size": [0.5, 0.5], "seconds": 0.3}, ctx, 0.0)
		_flip({"book": "wide_reap_gesture", "frames": 8, "cols": 8, "rows": 1, "size": [0.4, 0.4], "seconds": 0.2, "anchor": "at"}, ctx, 0.0)


## Prewarm draws every entry except the violent skill looks of the levels / device variant this battle cannot play
## (client/vfx/violence.gd: one level is active; "current" plays none of them).
static func prewarm_wanted(key: String) -> bool:
	if not key.begins_with(VfxLibrary.VIOLENT_PREFIX):
		return true
	var lvl := Violence.level()
	if lvl == "current":
		return false
	var tail := key.get_slice("/", 2)
	return tail == lvl + ("_phone" if Violence.phone() else "")


## How many effect nodes are playing now (tests, the performance overlay).
func live_count() -> int:
	return _live.size()


func _process(delta: float) -> void:
	preload("res://client/lag_cost.gd").note_vfx(_live.size(), _created)
	_created = 0
	if not preload("res://client/graphics_options.gd").enabled("combat_vfx"):
		for fx in _live: _release(fx)
		_live.clear()
		return
	var held := ImpactFrame.held()  # (an impact frame: every effect holds its pose 2-3 frames, client/vfx/impact_frame.gd)
	var i := _live.size() - 1
	while i >= 0:
		var fx: Dictionary = _live[i]
		fx["age"] += 0.0 if held else delta
		if fx["age"] >= 0.0:
			if not fx["shown"]:
				_start(fx)
			var p := clampf(float(fx["age"]) / float(fx["seconds"]), 0.0, 1.0)
			_animate(fx, p)
			if p >= 1.0:
				_release(fx)
				_live.remove_at(i)
		i -= 1


# --- layers --------------------------------------------------------------------------------------

func _play_layer(layer: Dictionary, ctx: Dictionary, instant: bool) -> void:
	var delay := 0.0 if instant else float(layer.get("delay", 0.0))
	var strength := float(ctx.get("scale", 1.0)) if bool(layer.get("scale", false)) else 1.0
	# Violent looks respect reduced motion: no shake, no zoom punch, a third of the screen flash.
	var calm := bool(ctx.get("violent", false)) and not instant and Violence.reduced_motion()
	if calm and str(layer["type"]) in ["shake", "punch"]:
		return
	if not instant and str(layer.get("style", "")) in ctx.get("drop", []):
		return  # (the on-screen particle budget is full for this kind: client/vfx/violent_vfx.gd)
	if str(layer["type"]) == "flash" and not instant and not bool(ctx.get("flash", true)):
		return  # (violent blows close together: one soft flash, never a flicker, client/vfx/violent_vfx.gd FLASH_GAP)
	match str(layer["type"]):
		"trail":
			_trail(layer, ctx, delay)
		"sprite":
			_sprite(layer, ctx, delay, strength)
		"ground":
			_ground(layer, ctx, delay, strength)
		"burst":
			_burst(layer, ctx, delay, strength)
		"ghosts":
			_ghosts(layer, ctx, delay, instant)
		"shake":
			_later(delay, func() -> void:
				if rig != null:
					rig.shake(float(layer.get("strength", 0.02)) * strength, float(layer.get("seconds", 0.1))))
		"punch":
			_later(delay, func() -> void:
				if rig != null:
					rig.punch(float(layer.get("degrees", 3.0)) * minf(strength, 1.5)))
		"flash":
			var color: Color = library.color_of(layer.get("color", [1, 1, 1, 0.4]), ctx["color"])
			if calm:
				color.a *= 0.33
			_later(delay, func() -> void: screen_flash.emit(color, float(layer.get("seconds", 0.2))))
		"paper":
			if not instant:
				_later(delay, func() -> void: _pilot_paper(layer))


## An ink brush quad (client/vfx/ink_brush.gdshader): splash, enso, sigil, wash, glyph, comet, pillar or cut.
func _brush(layer: Dictionary, ctx: Dictionary, delay: float) -> void:
	var node := _take("brush", BRUSH_SHADER)
	var billboard := str(layer.get("billboard", "camera"))
	var pillar := str(layer.get("brush")) == "pillar"
	node.mesh = _tall_quad if pillar else _quad
	var spot := _point(layer, ctx, "at")
	if billboard == "ground":
		spot.y = float(ctx["feet"].y) + BRUSH_LIFT + (0.01 if bool(layer.get("telegraph", false)) else 0.0)
	elif pillar:
		spot.y = float(ctx["feet"].y)
	node.position = spot
	node.rotation = Vector3(-PI * 0.5, 0.0, 0.0) if billboard == "ground" else Vector3.ZERO
	node.scale = Vector3.ONE
	var mat: ShaderMaterial = node.material_override
	mat.set_shader_parameter("brush", InkRecipe.BRUSHES.find(str(layer.get("brush", "splash"))))
	mat.set_shader_parameter("billboard", InkRecipe.BILLBOARDS.find(billboard))
	mat.set_shader_parameter("color", _brush_color(layer.get("color", "main"), ctx))
	mat.set_shader_parameter("accent", _brush_color(layer.get("accent", "paper"), ctx))
	mat.set_shader_parameter("edge_amount", float(layer.get("edge_amount", 0.0)))
	mat.set_shader_parameter("brushy", float(layer.get("brushy", 0.0)))
	mat.set_shader_parameter("jag", float(layer.get("jag", 0.0)))
	mat.set_shader_parameter("ink_color", library.palette["ink"])
	mat.set_shader_parameter("ink", float(layer.get("ink", 0.7)))
	mat.set_shader_parameter("opacity", float(layer.get("opacity", 1.0)))
	mat.set_shader_parameter("seed", randf() * 10.0)
	mat.set_shader_parameter("spin", 0.0)
	mat.set_shader_parameter("dissolve", 0.0)
	mat.set_shader_parameter("hold", 0.0)
	mat.set_shader_parameter("glyph", float(layer.get("glyph", 0.0)))
	mat.set_shader_parameter("pull", CAMERA_PULL if bool(layer.get("pull", false)) and billboard == "camera" else 0.0)
	var raw: Array = layer.get("size", [1.0, 1.0])
	var grow := 1.0
	if str(layer.get("anchor", "at")) == "at" and not bool(layer.get("telegraph", false)):
		grow = clampf(sqrt(float(ctx.get("scale", 1.0))), 0.85, 1.35)  # (a harder hit reads a little bigger)
	_add(node, layer, delay, {"size": Vector2(float(raw[0]), float(raw[1])) * grow, "height": float(layer.get("height", 0.0)), "spin": deg_to_rad(float(layer.get("spin", 0.0)))})
	if not bool(layer.get("telegraph", false)) and not str(layer.get("brush")) in ["sigil", "wash", "glyph"]:
		# An impact lands at once: the stroke starts 10% into its life, so the first frame (and an impact-frame hold)
		# already shows ink instead of an empty threshold.
		var fx: Dictionary = _live[-1]
		fx["age"] = float(fx["age"]) + float(fx["seconds"]) * 0.1
		if float(fx["age"]) >= 0.0:
			if not fx["shown"]:
				_start(fx)
			_animate(fx, clampf(float(fx["age"]) / float(fx["seconds"]), 0.0, 1.0))


## A pilot flipbook quad (client/vfx/ink_pilot.gdshader). One pooled camera-facing card, frame index from age.
func _flip(layer: Dictionary, ctx: Dictionary, delay: float) -> void:
	var book := str(layer.get("book", ""))
	if not PILOT_BOOKS.has(book):
		return
	var node := _take("flip", PILOT_SHADER)
	node.mesh = _quad
	node.position = _point(layer, ctx, "chest")
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE
	node.sorting_offset = 2.0
	var mat: ShaderMaterial = node.material_override
	mat.set_shader_parameter("atlas", PILOT_BOOKS[book])
	var atlas_pos: Array = layer.get("atlas_pos", [0.0, 0.0])
	var atlas_size: Array = layer.get("atlas_size", [1.0, 1.0])
	mat.set_shader_parameter("atlas_pos", Vector2(float(atlas_pos[0]), float(atlas_pos[1])))
	mat.set_shader_parameter("atlas_size", Vector2(float(atlas_size[0]), float(atlas_size[1])))
	mat.set_shader_parameter("frame", 0.0)
	mat.set_shader_parameter("cols", float(layer.get("cols", 8)))
	mat.set_shader_parameter("rows", float(layer.get("rows", 1)))
	mat.set_shader_parameter("opacity", 1.0)
	mat.set_shader_parameter("spin", float(layer.get("spin", 0.0)))
	mat.set_shader_parameter("mirror", float(layer.get("mirror", 1.0)))
	var tint := Color.WHITE
	var raw_tint = layer.get("tint", Color.WHITE)
	if raw_tint is Color:
		tint = raw_tint
	elif raw_tint is Array and (raw_tint as Array).size() >= 3:
		tint = Color(float(raw_tint[0]), float(raw_tint[1]), float(raw_tint[2]))
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	mat.set_shader_parameter("tint_on", float(layer.get("tint_on", 0.0)))
	mat.set_shader_parameter("pull", float(layer.get("pull", 1.2)))
	var raw: Array = layer.get("size", [2.0, 2.0])
	_add(node, layer, delay, {"flip_size": Vector2(float(raw[0]), float(raw[1])), "frames": int(layer.get("frames", 1))})


func _animate_flip(fx: Dictionary, node: MeshInstance3D, mat: ShaderMaterial, p: float) -> void:
	var frames_n := int(fx.get("frames", 1))
	mat.set_shader_parameter("frame", float(InkRecipe.flip_frame(p, frames_n)))
	var fade_from := 0.72
	var op := 1.0 if p <= fade_from else clampf((1.0 - p) / maxf(0.001, 1.0 - fade_from), 0.0, 1.0)
	mat.set_shader_parameter("opacity", op)
	var sz: Vector2 = fx["flip_size"]
	node.scale = Vector3(sz.x, sz.y, 1.0)


## Paper flash + pose hold for a pilot impact. Phones included. No shockwave. Skipped when nothing has built the frame.
func _pilot_paper(layer: Dictionary) -> void:
	# The hold freezes every effect until an impact frame steps it. With no frame in the
	# tree nothing would ever step it, so a cast in a test would freeze the pool.
	var node = _impact_node()
	if node == null:
		return
	var calm := Violence.reduced_motion()
	var hold := 0 if calm else int(layer.get("hold", 2))
	if hold > 0:
		ImpactFrame.pose(hold)
	var strength := float(layer.get("strength", 0.7)) * (0.33 if calm else 1.0)
	var color := Color.html(str(layer.get("color", "#f7f1e4"))) if Color.html_is_valid(str(layer.get("color", ""))) else Color(0.97, 0.945, 0.89)
	node.paper(int(layer.get("frames", 2)), strength, float(layer.get("fade", 0.0)), color)


func _impact_node():
	var tree := get_tree()
	if tree == null:
		return null
	return _find_impact(tree.root)


func _find_impact(n: Node):
	if n.get_script() == ImpactFrame:
		return n
	for child in n.get_children():
		var found = _find_impact(child)
		if found != null:
			return found
	return null


## A brush colour: a Color, "weapon" (+ _light / _dark: the caller's colour and its tones), a palette name or #hex.
func _brush_color(value, ctx: Dictionary) -> Color:
	if value is Color:
		return value
	var name := str(value)
	var weapon: Color = ctx.get("color", Color.WHITE)
	if name == "weapon":
		return weapon
	if name == "weapon_light":
		return InkRecipe.light_of(weapon)
	if name == "weapon_dark":
		return InkRecipe.dark_of(weapon)
	if recipes != null and recipes.palette.has(name):
		return recipes.palette[name]
	return library.color_of(name, weapon)


func _trail(layer: Dictionary, ctx: Dictionary, delay: float) -> void:
	var node := _take("trail", TRAIL_SHADER)
	node.mesh = _trail_mesh(layer)
	var origin := _point(layer, ctx, "feet")
	node.position = Vector3(origin.x, ctx["feet"].y + (origin.y - _anchor(layer, ctx, "feet").y), origin.z)
	node.rotation = Vector3(0.0, _yaw(ctx["facing"]) + deg_to_rad(float(layer.get("yaw", 0.0))), 0.0)
	node.scale = Vector3.ONE
	var mat: ShaderMaterial = node.material_override
	_common_uniforms(mat, layer, ctx, 0.6)
	mat.set_shader_parameter("sweep", float(layer.get("sweep", 0.5)))
	mat.set_shader_parameter("tail", float(layer.get("tail", 0.7)))
	mat.set_shader_parameter("accent", _brush_color(layer.get("accent", "paper"), ctx))
	mat.set_shader_parameter("edge_amount", float(layer.get("edge_amount", 0.0)))
	mat.set_shader_parameter("brushy", float(layer.get("brushy", 0.0)))
	_add(node, layer, delay, {})


func _sprite(layer: Dictionary, ctx: Dictionary, delay: float, strength: float) -> void:
	var node := _take("sprite_add", SPRITE_ADD_SHADER) if bool(layer.get("glow", false)) else _take("sprite", SPRITE_SHADER)
	var mode := str(layer["mode"])
	var link := bool(layer.get("link", false))  # stretched from the action's point to ctx "end" (a lightning arc)
	var tall := not link and (layer.has("height") or mode in ["beam", "ghost"])
	node.mesh = _tall_quad if tall else _quad
	var billboard := "axis" if link else str(layer.get("billboard", "y" if tall else "camera"))
	node.position = _point(layer, ctx, "at")
	node.rotation = Vector3(-PI * 0.5, 0.0, 0.0) if billboard == "ground" else Vector3.ZERO
	var link_length := 0.0
	if link:
		var from := node.position
		var to: Vector3 = ctx["end"]
		link_length = maxf(from.distance_to(to), 0.05)
		node.position = (from + to) * 0.5
		var along := (to - from) / link_length if from.distance_to(to) > 0.001 else Vector3.UP
		node.quaternion = Quaternion(Vector3.UP, along) if along.dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	var mat: ShaderMaterial = node.material_override
	_common_uniforms(mat, layer, ctx, 0.0)
	mat.set_shader_parameter("mode", VfxLibrary.SPRITE_MODES.find(mode))
	mat.set_shader_parameter("billboard", VfxLibrary.BILLBOARDS.find(billboard))
	mat.set_shader_parameter("spikes", float(layer.get("spikes", 10.0)))
	mat.set_shader_parameter("pull", CAMERA_PULL if billboard == "camera" and _at_body(layer, "at") else 0.0)
	var size := _size(layer, strength)
	var height := link_length if link else float(layer.get("height", 0.0)) * (strength if bool(layer.get("scale", false)) else 1.0)
	_add(node, layer, delay, {"size": size, "height": height, "spin": deg_to_rad(float(layer.get("spin", 0.0)))})


func _ground(layer: Dictionary, ctx: Dictionary, delay: float, strength: float) -> void:
	var node := _take("ground", GROUND_SHADER)
	node.mesh = _quad
	var spot := _point(layer, ctx, "at")
	node.position = Vector3(spot.x, ctx["feet"].y + GROUND_LIFT, spot.z)
	node.rotation = Vector3(-PI * 0.5, randf() * TAU, 0.0)
	var mat: ShaderMaterial = node.material_override
	_common_uniforms(mat, layer, ctx, 0.5)
	mat.set_shader_parameter("mode", VfxLibrary.GROUND_MODES.find(str(layer["mode"])))
	_add(node, layer, delay, {"size": _size(layer, strength), "spin": deg_to_rad(float(layer.get("spin", 0.0)))})


func _burst(layer: Dictionary, ctx: Dictionary, delay: float, strength: float) -> void:
	var node := _take("burst_add", BURST_ADD_SHADER) if bool(layer.get("glow", false)) else _take("burst", BURST_SHADER)
	node.mesh = _burst_mesh
	node.position = _point(layer, ctx, "at")
	node.rotation = Vector3.ZERO
	node.scale = Vector3.ONE
	var mat: ShaderMaterial = node.material_override
	_common_uniforms(mat, layer, ctx, 0.0)
	var dir_name := str(layer.get("dir", "up"))
	var facing: Vector2 = ctx["facing"]
	var lift := deg_to_rad(float(layer.get("lift", 0.0)))
	var direction := Vector3.UP
	match dir_name:
		"down":
			direction = Vector3.DOWN
		"forward":
			direction = Vector3(facing.x * cos(lift), sin(lift), facing.y * cos(lift))
		"back":
			direction = Vector3(-facing.x * cos(lift), sin(lift), -facing.y * cos(lift))
	var spread := PI if dir_name == "none" else deg_to_rad(float(layer.get("spread", 45.0)))
	mat.set_shader_parameter("style", VfxLibrary.BURST_STYLES.find(str(layer["style"])))
	mat.set_shader_parameter("direction", direction)
	mat.set_shader_parameter("spread", spread)
	mat.set_shader_parameter("speed", float(layer.get("speed", 4.0)) * sqrt(strength))
	mat.set_shader_parameter("gravity", float(layer.get("gravity", 9.0)))
	mat.set_shader_parameter("drag", float(layer.get("drag", 2.0)))
	mat.set_shader_parameter("size", float(layer.get("size", 0.12)) * sqrt(strength))
	mat.set_shader_parameter("count", float(mini(VfxLibrary.MAX_BURST, int(round(float(layer.get("count", 12)) * strength)))))
	mat.set_shader_parameter("streak", float(layer.get("streak", 0.05)))
	mat.set_shader_parameter("seconds", float(layer["seconds"]))
	mat.set_shader_parameter("pull", CAMERA_PULL if _at_body(layer, "at") else 0.0)
	# (debris lands on the fighters' floor; ring = a skirt leaving sideways along the ground)
	mat.set_shader_parameter("floor_y", float(ctx["feet"].y) - node.position.y)
	mat.set_shader_parameter("ring", 1.0 if dir_name == "ring" else 0.0)
	mat.set_shader_parameter("lift", lift)
	_add(node, layer, delay, {})


## Afterimages left along a moving fighter: each appears where the fighter is at its moment.
func _ghosts(layer: Dictionary, ctx: Dictionary, delay: float, instant: bool) -> void:
	var count := int(layer.get("count", 4))
	var interval := float(layer.get("interval", 0.05))
	for i in count:
		var node := _take("sprite", SPRITE_SHADER)
		node.mesh = _tall_quad
		node.position = ctx["feet"]
		node.rotation = Vector3.ZERO
		var mat: ShaderMaterial = node.material_override
		_common_uniforms(mat, layer, ctx, 0.5)
		mat.set_shader_parameter("mode", VfxLibrary.SPRITE_MODES.find("ghost"))
		mat.set_shader_parameter("billboard", 2)
		mat.set_shader_parameter("pull", 0.0)
		mat.set_shader_parameter("opacity", float(layer.get("opacity", 1.0)) * lerpf(0.9, 0.45, float(i) / maxf(1.0, float(count - 1))))
		var width := float(layer.get("size", 1.0))
		_add(node, layer, delay + (0.0 if instant else interval * float(i)), {"size": Vector2(width, width), "height": float(layer.get("height", 1.9)), "follow": ctx.get("follow")})


# --- playing -------------------------------------------------------------------------------------

func _add(node: MeshInstance3D, layer: Dictionary, delay: float, extra: Dictionary) -> void:
	var fx := {"node": node, "type": node.get_meta("vfx_type"), "age": -delay, "seconds": maxf(float(layer.get("seconds", 0.3)), 0.01), "shown": false}
	fx.merge(extra)
	var dry := dry_of(layer)
	if dry.x < 1.0:
		fx["dry"] = dry
	node.visible = false
	(node.material_override as ShaderMaterial).set_shader_parameter("progress", 0.0)
	_live.append(fx)
	if delay <= 0.0:
		_start(fx)
		_animate(fx, 0.0)


func _start(fx: Dictionary) -> void:
	fx["shown"] = true
	var follow = fx.get("follow")
	if follow != null and is_instance_valid(follow):
		fx["node"].global_position = (follow as Node3D).global_position
	fx["node"].visible = true


func _animate(fx: Dictionary, p: float) -> void:
	var node: MeshInstance3D = fx["node"]
	var mat: ShaderMaterial = node.material_override
	mat.set_shader_parameter("progress", p)
	if fx["type"] == "flip":
		_animate_flip(fx, node, mat, p)
		return
	if fx.has("dry"):
		var dry: Vector2 = fx["dry"]
		mat.set_shader_parameter("dissolve", dissolve_at(p, dry.x))
	if fx.has("size"):
		var size: Vector2 = fx["size"]
		var s := lerpf(size.x, size.y, 1.0 - pow(1.0 - p, 3.0))
		var height := float(fx.get("height", 0.0))
		node.scale = Vector3(s, height if height > 0.0 else s, 1.0)
	if float(fx.get("spin", 0.0)) != 0.0:
		mat.set_shader_parameter("spin", float(fx["spin"]) * p * float(fx["seconds"]))


func _take(type: String, shader: Shader) -> MeshInstance3D:
	var spare: Array = _pool.get(type, [])
	if not spare.is_empty():
		return spare.pop_back()
	_created += 1
	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("drawn", 0.0 if type.ends_with("_add") else _drawn)  # (glowing light is never inked)
	if type == "brush":
		mat.set_shader_parameter("ink_tex", INK_ATLAS)
		mat.set_shader_parameter("glyph_tex", GLYPH_ATLAS)
	node.material_override = mat
	node.set_meta("vfx_type", type)
	if type.begins_with("burst"):
		node.custom_aabb = AABB(Vector3(-12.0, -12.0, -12.0), Vector3(24.0, 24.0, 24.0))  # (the shader moves the sparks)
	elif type.begins_with("sprite") or type == "brush" or type == "flip":
		node.extra_cull_margin = 16.0 if type == "flip" else 4.0  # (billboards turn after culling; a pilot quad is several metres)
	add_child(node)
	return node


func _release(fx: Dictionary) -> void:
	var node: MeshInstance3D = fx["node"]
	node.visible = false
	var spare: Array = _pool.get(fx["type"], [])
	if spare.size() >= POOL_LIMIT:
		node.queue_free()
		return
	spare.append(node)
	_pool[fx["type"]] = spare


func _later(delay: float, action: Callable) -> void:
	if delay <= 0.0 or not is_inside_tree():
		action.call()
	else:
		get_tree().create_timer(delay).timeout.connect(action)


func _common_uniforms(mat: ShaderMaterial, layer: Dictionary, ctx: Dictionary, default_ink: float) -> void:
	# "inked": false keeps a layer out of the ink-wash pass (soft smoke: the ink rim drew it as scribbled loops);
	# additive (glow) nodes are never inked. Set on every play: pooled nodes are shared by layers.
	if mat.shader != SPRITE_ADD_SHADER and mat.shader != BURST_ADD_SHADER:
		mat.set_shader_parameter("drawn", _drawn if bool(layer.get("inked", true)) else 0.0)
	var color_name = layer.get("color", "white")
	var overrides: Dictionary = ctx.get("colors", {})  # (per-map debris / dust colours, violent looks)
	var color: Color = overrides[color_name] if typeof(color_name) == TYPE_STRING and overrides.has(color_name) else _brush_color(color_name, ctx)
	mat.set_shader_parameter("color", color)
	mat.set_shader_parameter("ink_color", library.palette["ink"])
	mat.set_shader_parameter("ink", float(layer.get("ink", default_ink)))
	mat.set_shader_parameter("opacity", float(layer.get("opacity", 1.0)))
	mat.set_shader_parameter("seed", randf() * 10.0)
	mat.set_shader_parameter("spin", 0.0)
	var dry := dry_of(layer)
	mat.set_shader_parameter("dissolve", 0.0)  # (pooled nodes are shared by layers: no dissolve unless this layer asks)
	mat.set_shader_parameter("dissolve_edge", dry.y)


## A layer's ink-dry ending (technique 3, data "dry": [from, edge]): from = the part of its life (0..1) where it starts
## to dry from the edges inward, edge = how soft the drying front is. (1, 0.08) = no dissolve (sprite / ground only).
static func dry_of(layer: Dictionary) -> Vector2:
	var raw = layer.get("dry")
	if raw is Array and (raw as Array).size() >= 1:
		return Vector2(clampf(float(raw[0]), 0.0, 1.0), float(raw[1]) if (raw as Array).size() > 1 else 0.08)
	if raw is float or raw is int:
		return Vector2(clampf(float(raw), 0.0, 1.0), 0.08)
	return Vector2(1.0, 0.08)


## The dissolve uniform at life `p` for a layer that dries from `from`: 0 before, eased to 1 at the end.
static func dissolve_at(p: float, from: float) -> float:
	if p <= from or from >= 1.0:
		return 0.0
	var t := clampf((p - from) / (1.0 - from), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _size(layer: Dictionary, strength: float) -> Vector2:
	var raw = layer.get("size", [1.0, 1.0])
	var grow := sqrt(strength)  # (a hit twice as hard reads bigger without filling the screen)
	if typeof(raw) == TYPE_ARRAY:
		return Vector2(float(raw[0]), float(raw[1])) * grow
	return Vector2(float(raw), float(raw)) * grow


static func _at_body(layer: Dictionary, default_anchor: String) -> bool:
	return str(layer.get("anchor", default_anchor)) != "feet"


func _anchor(layer: Dictionary, ctx: Dictionary, default_anchor: String) -> Vector3:
	return ctx[str(layer.get("anchor", default_anchor))]


## The anchor plus `offset` = [forward, up, side] (side = the facing's right).
func _point(layer: Dictionary, ctx: Dictionary, default_anchor: String) -> Vector3:
	var base := _anchor(layer, ctx, default_anchor)
	var raw = layer.get("offset")
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() < 3:
		return base
	var facing: Vector2 = ctx["facing"]
	var forward := Vector3(facing.x, 0.0, facing.y)
	var right := Vector3(-facing.y, 0.0, facing.x)
	return base + forward * float(raw[0]) + Vector3.UP * float(raw[1]) + right * float(raw[2])


## Turn about the up axis that points local +x along `facing` (x, z).
static func _yaw(facing: Vector2) -> float:
	return atan2(-facing.y, facing.x)


# --- meshes --------------------------------------------------------------------------------------

## A brush-stroke ribbon in the fighter's space (+x = facing, heights from the feet). UV.x runs
## from the start of the stroke to its end (the shader moves the head along it), UV.y across.
func _trail_mesh(layer: Dictionary) -> ArrayMesh:
	var key := str([layer.get("shape"), layer.get("radius"), layer.get("width"), layer.get("from"), layer.get("to"), layer.get("rise"), layer.get("tilt"), layer.get("lanes"), layer.get("lane_gap"), layer.get("taper"), layer.get("drops")])
	if _trail_meshes.has(key):
		return _trail_meshes[key]
	var shape := str(layer.get("shape", "arc"))
	var radius := float(layer.get("radius", 1.5))
	var width := float(layer.get("width", 0.5))
	var from := float(layer.get("from", 75.0))
	var to := float(layer.get("to", -75.0))
	var rise: Array = layer.get("rise", [1.0, 1.0])
	var tilt := deg_to_rad(float(layer.get("tilt", 0.0)))
	var lanes := maxi(1, int(layer.get("lanes", 1)))
	var lane_gap := float(layer.get("lane_gap", 0.4))
	var lift := str(layer.get("taper", "")) == "lift"  # thick where the brush lands, thin where it lifts
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for lane in lanes:
		var side := (float(lane) - float(lanes - 1) * 0.5) * lane_gap
		var segments := 6 if shape == "thrust" else clampi(int(absf(to - from) / 7.0), 10, 52)
		var first := vertices.size()
		for i in segments + 1:
			var t := float(i) / float(segments)
			var h := lerpf(float(rise[0]), float(rise[1]), t)
			var outer: Vector3
			var inner: Vector3
			if shape == "thrust":
				var x := lerpf(from, to, t)
				var profile := lerpf(1.0, 0.22, smoothstep(0.4, 1.0, t)) if lift else (0.35 + 0.65 * t)
				var w := width * profile * 0.5
				outer = Vector3(x, h, side - w)
				inner = Vector3(x, h, side + w)
			else:
				var angle := deg_to_rad(lerpf(from, to, t))
				var belly := sin(t * PI)
				var profile := lerpf(0.55, 1.0, belly) * lerpf(1.0, 0.18, smoothstep(0.62, 1.0, t)) if lift else (0.4 + 0.6 * t)
				var w := width * profile
				outer = _tilted(Vector3(cos(angle) * radius, 0.0, -sin(angle) * radius), tilt) + Vector3(0.0, h, 0.0)
				inner = _tilted(Vector3(cos(angle) * (radius - w), 0.0, -sin(angle) * (radius - w)), tilt) + Vector3(0.0, h, 0.0)
				outer.z += side
				inner.z += side
			vertices.append(outer)
			vertices.append(inner)
			uvs.append(Vector2(t, 0.0))
			uvs.append(Vector2(t, 1.0))
		for i in segments:
			var base := first + i * 2
			indices.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
	if bool(layer.get("drops", false)):
		# Same draw as the stroke: a few ink cards where the brush lifts.
		var tip := Vector3(to, float(rise[1]), 0.0)
		var tangent := Vector3(1.0 if to >= from else -1.0, 0.0, 0.0)
		if shape != "thrust":
			var ang := deg_to_rad(to)
			tip = _tilted(Vector3(cos(ang) * radius, 0.0, -sin(ang) * radius), tilt) + Vector3(0.0, float(rise[1]), 0.0)
			var ang2 := deg_to_rad(lerpf(from, to, 0.9))
			var prev := _tilted(Vector3(cos(ang2) * radius, 0.0, -sin(ang2) * radius), tilt) + Vector3(0.0, lerpf(float(rise[0]), float(rise[1]), 0.9), 0.0)
			tangent = tip - prev
		if tangent.length() < 0.001:
			tangent = Vector3.RIGHT
		tangent = tangent.normalized()
		var side := tangent.cross(Vector3.UP)
		if side.length() < 0.001:
			side = Vector3.FORWARD
		side = side.normalized()
		for spec in [[-0.2, 0.14, 0.07], [-0.5, -0.18, 0.055], [-0.85, 0.22, 0.06], [-1.2, -0.1, 0.045], [-1.55, 0.16, 0.05], [-0.35, -0.26, 0.04]]:
			var c := tip + tangent * float(spec[0]) + side * float(spec[1])
			var s := float(spec[2])
			var u := tangent * s
			var v := side * s
			var base := vertices.size()
			vertices.append(c - u - v)
			vertices.append(c + u - v)
			vertices.append(c - u + v)
			vertices.append(c + u + v)
			uvs.append(Vector2(0.0, 2.0))
			uvs.append(Vector2(1.0, 2.0))
			uvs.append(Vector2(0.0, 3.0))
			uvs.append(Vector2(1.0, 3.0))
			indices.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_trail_meshes[key] = mesh
	return mesh


## Rolls a point of the stroke plane about the facing axis (+x) by `tilt` radians.
static func _tilted(p: Vector3, tilt: float) -> Vector3:
	return Vector3(p.x, p.y * cos(tilt) - p.z * sin(tilt), p.y * sin(tilt) + p.z * cos(tilt))


## Up to 32 quads in one mesh; each carries its index (COLOR.r) and random numbers (UV2, COLOR.gb).
static func _build_burst_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i in VfxLibrary.MAX_BURST:
		var random := Vector2(rng.randf(), rng.randf())
		var color := Color(float(i) / 255.0, rng.randf(), rng.randf(), 1.0)
		var base := vertices.size()
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			vertices.append(Vector3.ZERO)
			uvs.append(corner)
			uv2s.append(random)
			colors.append(color)
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
