extends Node3D
## Two golden cards orbiting the Summoner (Boss 2026-12-15: "make golden cards spin around our character"; the
## Summoner summons cards; corrected the same day to exactly 2 cards). Presentation only: no rules, no input.
## Reusable: add it as a child of a character root (here the hub Summoner's CharacterBody3D) - never inside the
## Studio rig, so bones, weights and morphs are untouched.
##
## Look: small thin gold cards (0.25 x 0.35 m at the 1.3 m character scale) with a bright gold frame, an amber back
## with an unlettered lozenge, an ink edge line and a soft paper-gold sheen that slides across a card as it turns.
## Ink VFX rule: no bloom, no emission, every channel stays at or under 1.0 (nothing reaches the glow threshold).
##
## Motion: a calm orbit at waist/chest height that trails the walker a little, a slight bob, each card tilted and
## spinning on its own axis. Reduced motion (Violence.reduced_motion(), or set `reduced_motion`): a still fan of cards
## behind the shoulder, no spin, no bob.
##
## Cost (web/phone): one MultiMeshInstance3D, one unshaded material, no shadow casting: 1 draw call and
## 12 triangles per card (front, back, 4 ink edges), 2 cards = 24 triangles. CPU: 2 transforms per frame.

const Violence := preload("res://client/vfx/violence.gd")
const Batch := preload("res://client/hub_sky/block_mesh.gd")

const CARD_SIZE := Vector2(0.25, 0.35)  ## metres (1.3 m Summoner)
const CARD_THICKNESS := 0.008
const INK := Color("2f241f")  ## the hub pen (hub_light.gd INK_COLOR)

@export var count := 2  ## Boss 2026-12-15 correction: exactly 2 cards
@export var radius := 0.8  ## metres from the Summoner's axis
@export var height := 0.82  ## metres: the card centres, waist to chest on the 1.3 m Summoner
@export var orbit_seconds := 9.0  ## one lap
@export var spin_seconds := 4.6  ## one turn of a card on its own axis
@export var bob := 0.05  ## metres up and down
@export var bob_seconds := 2.8
@export var tilt_degrees := 14.0  ## each card leans off vertical (alternating sides)
@export var lean_back_degrees := 28.0  ## faces tip up toward the high hub cameras (edge-on cards read as slivers)
@export var follow_rate := 5.0  ## 1/s: how fast the orbit centre catches the walker (lower = more trail)
var reduced_motion := false  ## the still fan; defaults to Violence.reduced_motion() at _ready

var _cards: MultiMeshInstance3D
var _centre := Vector3.ZERO
var _time := 0.0
var _anchor: Node3D


func _ready() -> void:
	reduced_motion = Violence.reduced_motion()
	_anchor = get_parent() as Node3D
	top_level = true  # the orbit lags the walker instead of being bolted to it
	_centre = _anchor.global_position if _anchor != null else global_position
	global_transform = Transform3D(Basis.IDENTITY, _centre)
	_cards = MultiMeshInstance3D.new()
	_cards.name = "Cards"
	_cards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = card_mesh()
	multimesh.instance_count = count
	for i in count:
		multimesh.set_instance_custom_data(i, Color(float(i) / maxf(1.0, count), 0, 0, 0))
	_cards.multimesh = multimesh
	_cards.material_override = card_material()
	# A loose box around the orbit so frustum culling never drops a card that swings out.
	_cards.custom_aabb = AABB(Vector3(-radius - 0.4, -0.2, -radius - 0.4), Vector3(radius * 2 + 0.8, height + 0.8, radius * 2 + 0.8))
	add_child(_cards)
	_place(0.0)


func _process(delta: float) -> void:
	_place(delta)


## Moves the cards for `delta` seconds (0 = just re-place). Public so review tools can step it.
func _place(delta: float) -> void:
	_time += delta
	if _anchor != null:
		var goal := _anchor.global_position
		_centre = goal if delta <= 0.0 else _centre.lerp(goal, 1.0 - exp(-follow_rate * delta))
		# never trail far enough to leave the Summoner outside the ring
		if _centre.distance_to(goal) > radius * 0.6:
			_centre = goal + (_centre - goal).normalized() * radius * 0.6
	global_transform = Transform3D(Basis.IDENTITY, _centre)
	var mm := _cards.multimesh
	for i in count:
		mm.set_instance_transform(i, fan_transform(i) if reduced_motion else orbit_transform(i, _time))
	if _cards.material_override is ShaderMaterial:
		(_cards.material_override as ShaderMaterial).set_shader_parameter("still", 1.0 if reduced_motion else 0.0)


## Card `i` on the orbit at `time` (local to the orbit centre). The card's face looks out from the Summoner, then
## tips back `lean_back_degrees`, leans `tilt_degrees` (alternating) and spins on its own leaning axis.
func orbit_transform(i: int, time: float) -> Transform3D:
	var lap := TAU / orbit_seconds
	var angle := time * lap + TAU * i / count
	var y := height + bob * sin(time * TAU / bob_seconds + i * 1.7)
	var at := Vector3(sin(angle) * radius, y, cos(angle) * radius)
	var lean := deg_to_rad(tilt_degrees) * (1.0 if i % 2 == 0 else -1.0)
	var spin := time * TAU / spin_seconds + i * 1.3
	var back := -deg_to_rad(lean_back_degrees)
	var basis := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, back + lean * 0.5) * Basis(Vector3.BACK, lean) * Basis(Vector3.UP, spin)
	return Transform3D(basis, at)


## Card `i` in the still fan (reduced motion): an arc behind the shoulder, facing out, no motion.
func fan_transform(i: int) -> Transform3D:
	var facing := Vector2.DOWN
	if _anchor != null and _anchor.get_parent() != null and "facing" in _anchor.get_parent():
		facing = _anchor.get_parent().facing
	var behind := atan2(-facing.x, -facing.y)  # world yaw of the Summoner's back
	var spread := deg_to_rad(88.0 / maxf(2.0, count))  # 2 cards: 44 degrees apart, either side of the back
	var angle := behind + (i - (count - 1) * 0.5) * spread
	var at := Vector3(sin(angle) * radius * 0.7, height + 0.18 + 0.04 * absf(i - (count - 1) * 0.5), cos(angle) * radius * 0.7)
	var fan := deg_to_rad(12.0) * (i - (count - 1) * 0.5)
	return Transform3D(Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, -deg_to_rad(lean_back_degrees)) * Basis(Vector3.BACK, -fan), at)


## One card: front and back quads (UV 0..1 across the face, back mirrored) and four thin edge strips (COLOR.r = 1,
## drawn as ink). 12 triangles, normals +Z front / -Z back.
static func card_mesh() -> ArrayMesh:
	var hx := CARD_SIZE.x * 0.5
	var hy := CARD_SIZE.y * 0.5
	var hz := CARD_THICKNESS * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector2(-hx, -hy), Vector2(hx, -hy), Vector2(hx, hy), Vector2(-hx, hy)]
	for side in [1.0, -1.0]:
		var n := Vector3(0, 0, side)
		var quad := []
		for c in corners:
			var u: float = (c.x / CARD_SIZE.x + 0.5) if side > 0 else (0.5 - c.x / CARD_SIZE.x)
			quad.append([Vector3(c.x, c.y, hz * side), Vector2(u, 0.5 - c.y / CARD_SIZE.y)])
		var order := [0, 1, 2, 0, 2, 3] if side > 0 else [0, 2, 1, 0, 3, 2]
		for k in order:
			st.set_color(Color(0, 0, 0))
			st.set_normal(n)
			st.set_uv(quad[k][1])
			st.add_vertex(quad[k][0])
	for e in 4:
		var a: Vector2 = corners[e]
		var b: Vector2 = corners[(e + 1) % 4]
		var n2 := Vector3((a + b).x, (a + b).y, 0).normalized()
		var verts := [Vector3(a.x, a.y, hz), Vector3(b.x, b.y, hz), Vector3(b.x, b.y, -hz), Vector3(a.x, a.y, -hz)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_color(Color(1, 0, 0))
			st.set_normal(n2)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(verts[k])
	return st.commit()


static var _material: ShaderMaterial


static func card_material() -> ShaderMaterial:
	if _material != null:
		return _material
	var shader := Shader.new()
	shader.code = CARD_SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("sun_dir", Batch.SUN.normalized())
	_material.set_shader_parameter("ink", INK)
	return _material


const CARD_SHADER := """
shader_type spatial;
// Gold summoner card (client/hub_sky/summoner_card_orbit.gd). Unshaded on purpose: a fixed soft sun term keeps it
// readable in any hub light and every channel <= 1.0 (ink VFX rule: no bloom, no glow). No text.
render_mode unshaded, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
uniform vec3 sun_dir = vec3(-0.5, 0.75, -0.4);
uniform vec4 ink : source_color = vec4(0.184, 0.141, 0.122, 1.0);
uniform float still = 0.0;
varying float edge;
varying float phase;
varying vec3 world_normal;

void vertex() {
	edge = COLOR.r;
	phase = INSTANCE_CUSTOM.r;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float box_dist(vec2 p, vec2 half_size) {
	vec2 d = abs(p) - half_size;
	return max(d.x, d.y);
}

void fragment() {
	vec3 n = normalize(world_normal) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 view_n = normalize(NORMAL);
	float facing = abs(dot(view_n, normalize(VIEW)));
	float light = 0.74 + 0.26 * max(dot(n, normalize(sun_dir)), 0.0);
	vec3 frame_gold = vec3(0.93, 0.72, 0.30);
	vec3 panel_gold = vec3(0.78, 0.53, 0.20);
	vec3 pale_gold = vec3(0.99, 0.88, 0.58);
	vec2 p = (UV - 0.5) * vec2(0.25, 0.35);  // metres across the face
	float outer = box_dist(p, vec2(0.125, 0.175));
	vec3 colour = frame_gold;
	// bevelled frame: lighter toward the inner rim
	float rim = clamp((-outer) / 0.026, 0.0, 1.0);
	colour = mix(frame_gold * 0.86, pale_gold, rim * 0.55);
	float inner = box_dist(p, vec2(0.096, 0.146));
	if (inner < 0.0) {
		// amber panel with a lozenge lattice and a central lozenge (no letters)
		vec2 q = p / vec2(0.096, 0.146);
		float lattice = abs(fract((q.x + q.y) * 3.0) - 0.5) + abs(fract((q.x - q.y) * 3.0) - 0.5);
		colour = panel_gold * (0.92 + 0.1 * smoothstep(0.45, 0.6, lattice));
		float lozenge = abs(q.x) / 0.55 + abs(q.y) / 0.45;
		colour = mix(colour, pale_gold * 0.95, 1.0 - smoothstep(0.96, 1.0, lozenge));
		colour = mix(colour, frame_gold * 0.8, 1.0 - smoothstep(0.55, 0.6, lozenge));
		colour = mix(colour, ink.rgb, (1.0 - smoothstep(0.0, 0.03, abs(lozenge - 1.0))) * 0.75);
	}
	// ink lines: the card's outer edge and the panel's rim
	float ink_line = 1.0 - smoothstep(0.004, 0.007, abs(outer + 0.003));
	ink_line = max(ink_line, (1.0 - smoothstep(0.0015, 0.0035, abs(inner))) * 0.8);
	colour *= light;
	// soft paper-gold sheen: a diagonal band sliding across as the card turns (held still in reduced motion)
	float sweep = fract(phase + (1.0 - still) * (TIME * 0.18 + facing * 0.6) + (UV.x + UV.y) * 0.35);
	float band = smoothstep(0.0, 0.08, sweep) * (1.0 - smoothstep(0.08, 0.2, sweep));
	colour += vec3(0.17, 0.14, 0.08) * band;
	colour = mix(colour, ink.rgb, ink_line);
	colour = mix(colour, ink.rgb, edge);
	ALBEDO = clamp(colour, 0.0, 1.0);
}
"""
