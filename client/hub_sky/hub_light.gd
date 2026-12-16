extends RefCounted
## Sky Island lighting, sky and haze (tech-artist 2026-12-15, Boss: "get the lighting, sky, shadows and atmosphere
## right first"). A sunny storybook morning: warm golden sun from the upper left of the north-up hub view (north-west,
## ~48 degrees up), soft slightly warm fill so shade sides read as colour, never black, soft readable cast shadows and a
## warm depth haze that fades the distant islands into the sky. GL Compatibility only (web/phone): one shadowed
## directional light, colour ambient, depth fog, a texture-noise sky shader. Hub only: nothing here touches fights.
const SKY := preload("res://client/hub_sky/clouds.gdshader")
const Batch := preload("res://client/hub_sky/block_mesh.gd")

const SUN_COLOR := Color("ffe3bc")  ## golden morning
## GL Compatibility draws a shadowed sun in an additive pass whose sum is taken in sRGB (measured: ambient-only
## plaza 162, sun-only 0.1 adds ~85; 0.62 + 0.42 clipped to 255,255). So the sun energy is small on paper: 0.15 lifts
## the plaza from ~155 (shade) to ~250 (sun), a readable ~1.6x light/shade ratio without clipping.
const SUN_ENERGY := 0.15
const AMBIENT_COLOR := Color("e6e1dc")  ## soft, slightly warm fill (shade sides keep their hue)
const AMBIENT_ENERGY := 0.5
const HAZE_COLOR := Color("f3ebe1")  ## warm haze toward the horizon (matches the sky shader's low band)
const HAZE_BEGIN := 42.0  ## metres: the whole 50 m island stays crisp from the hub cameras
const HAZE_END := 230.0
const HAZE_MAX := 0.6
const SHADOW_DISTANCE := 58.0  ## the follow camera sees ~35-45 m; one orthogonal map covers it at ~2 cm/texel
const SHADOW_BLUR := 0.85
const SHADOW_BIAS := 0.02
const SHADOW_NORMAL_BIAS := 0.9
const NOISE_SIZE := 256
## Hub ink (ink round 2, Boss-approved 2026-12-15): a warm brown-black pen (cat-game's #2a1c16 family) that thins and
## melts toward the haze with distance: full ink up to INK_FADE_RANGE.x m, the whole fade from .y m, never gone (at most
## INK_FADE_BLEND of the haze, never under 1 px). Only these hub pen instances turn far_fade on; the stages keep theirs.
## INK_COLOR is the uniform, not the screen colour: the hub frame draws the hull darker than authored (measured with
## tools/maps/hub_sky/ink_check.gd: uniform 1a1412 -> screen 0f0805, 2a1c16 -> 24120a; about 1.29 x - 18 per channel),
## so 2f241f is what lands on #2a1c16 (42,28,22) on screen in the near views.
const INK_COLOR := Color("2f241f")
const INK_FADE_RANGE := Vector2(18.0, 50.0)
const INK_FADE_BLEND := 0.3
const INK_FADE_WIDTH := 0.6
const INK_FADE_MIN_PX := 1.0
const BRUSH := preload("res://client/draw_style/ink_outline_brush.gdshader")

static var _restore_quality := -1


static func build(root: Node3D) -> DirectionalLight3D:
	var env := Environment.new()
	var sky := ShaderMaterial.new()
	sky.shader = SKY
	sky.set_shader_parameter("sun_dir", Batch.SUN.normalized())
	sky.set_shader_parameter("noise", cloud_noise())
	sky.set_shader_parameter("haze", Vector3(HAZE_COLOR.r, HAZE_COLOR.g, HAZE_COLOR.b))
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT_COLOR
	env.ambient_light_energy = AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = HAZE_COLOR
	env.fog_light_energy = 1.0
	env.fog_density = HAZE_MAX
	env.fog_depth_begin = HAZE_BEGIN
	env.fog_depth_end = HAZE_END
	env.fog_depth_curve = 1.6
	env.fog_sun_scatter = 0.05
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.05
	var world := WorldEnvironment.new()
	world.name = "HubEnvironment"
	world.environment = env
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "DirectionalLight3D"
	sun.light_color = SUN_COLOR
	sun.light_energy = SUN_ENERGY
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = SHADOW_DISTANCE
	sun.directional_shadow_fade_start = 0.86
	sun.shadow_blur = SHADOW_BLUR
	sun.shadow_bias = SHADOW_BIAS
	sun.shadow_normal_bias = SHADOW_NORMAL_BIAS
	# Back faces cast (atmosphere.gd precedent): open floors never shadow themselves (no acne), closed casters
	# keep their contact so nothing floats (no peter-panning from a large bias).
	sun.shadow_reverse_cull_face = true
	root.add_child(sun)
	sun.look_at(-Batch.SUN)
	return sun


## A hub brush-ink pen (the stages' brush shader, hub colour, far fade on). width in metres, pixel clamps as the stages.
static func ink_pen(width: float, min_pixels: float, max_pixels: float) -> ShaderMaterial:
	var pen := ShaderMaterial.new()
	pen.shader = BRUSH
	pen.set_shader_parameter("width", width)
	pen.set_shader_parameter("min_pixels", min_pixels)
	pen.set_shader_parameter("max_pixels", max_pixels)
	pen.set_shader_parameter("ink_color", INK_COLOR)
	pen.set_shader_parameter("far_fade", 1.0)
	pen.set_shader_parameter("far_fade_range", INK_FADE_RANGE)
	pen.set_shader_parameter("far_fade_color", HAZE_COLOR)
	pen.set_shader_parameter("far_fade_blend", INK_FADE_BLEND)
	pen.set_shader_parameter("far_fade_width", INK_FADE_WIDTH)
	pen.set_shader_parameter("far_fade_min_px", INK_FADE_MIN_PX)
	return pen


## 13-tap soft shadow edge for the hub only (the 5-tap kernel at this blur read as dithered steps); restored on exit.
static func enter() -> void:
	if _restore_quality < 0:
		_restore_quality = int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2))
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)


static func leave() -> void:
	if _restore_quality >= 0:
		RenderingServer.directional_soft_shadow_filter_set_quality(_restore_quality)
		_restore_quality = -1


## Tileable billow noise for the sky and cloud shaders (one 256 px greyscale texture, built once on load: ~10 ms).
static func cloud_noise() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.seed = 1215
	var image := noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE, false, false, 0.1, true)
	image.convert(Image.FORMAT_L8)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
