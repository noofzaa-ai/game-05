shader_type spatial;
// Draw-style prototype (tech-artist 2026-11-13): the ink outline (client/ink_outline.gdshader) as a brush
// stroke: thicker, and its width swells and thins along the model (world-position noise), so the line looks
// hand-inked instead of an even technical pen. Same inverted-hull method, same cost per draw.
// Monsters (2026-12-09, Boss: outlines too dark, "abnormally black" when zooming): ink_tint mixes a darkened copy of
// the monster's own texture colour (sampled at the hull's UV, the same mesh) into the ink, and a line whose metre
// width is under min_pixels keeps the min_pixels geometry but loses strength (fades toward the surface colour), so a
// far-away goblin is not ringed in solid black. Defaults (ink_tint 0, fade_floor 1) = the scenery pen, unchanged.
// Far-distance ink fade (2026-12-15, Boss-approved for the Sky Island hub; idea from cat-game's look_outline far lines):
// far_fade > 0 thins the line and blends it toward far_fade_color (the hub haze) with camera depth, full ink up to
// far_fade_range.x metres, the full effect from far_fade_range.y. Width drops to far_fade_width of itself but never
// under far_fade_min_px (or the line's own size if that is thinner); colour reaches at most far_fade_blend of the haze,
// so a far silhouette keeps a faint line. Default far_fade 0 = off: the battle stages draw exactly as before.
render_mode cull_front, unshaded, shadows_disabled;

uniform vec4 ink_color : source_color = vec4(0.10, 0.08, 0.07, 1.0);
uniform float width = 0.005;
uniform float min_pixels = 0.0;
uniform float max_pixels = 3.6;
uniform float wobble = 0.55;      // 0 = even line, 1 = width goes 0..2x
uniform float wobble_scale = 2.2; // swellings per metre
uniform float ink_tint = 0.0;     // 0 = pure ink_color, 1 = the surface colour darkened by ink_shade
uniform float ink_shade = 0.22;
uniform float fade_floor = 1.0;   // weakest strength of a line thinner than min_pixels (1 = never fades)
uniform vec4 surface_color : source_color = vec4(1.0, 1.0, 1.0, 1.0); // the mesh material's albedo colour
uniform bool use_surface_tex = false;
uniform sampler2D surface_tex : filter_linear_mipmap, repeat_enable; // the mesh's albedo texture (sRGB values)
uniform float far_fade = 0.0;            // 0 = off (stages), 1 = on (hub pens)
uniform vec2 far_fade_range = vec2(18.0, 50.0);  // metres from the camera: full ink until x, full fade from y
uniform vec4 far_fade_color : source_color = vec4(0.953, 0.922, 0.882, 1.0);  // the haze colour the line melts toward
uniform float far_fade_blend = 0.55;     // share of far_fade_color at full fade (< 1: a faint line stays)
uniform float far_fade_width = 0.6;      // width multiplier at full fade
uniform float far_fade_min_px = 1.0;     // ... but never thinner than this many pixels (unbroken far silhouette)

varying float strength;
varying float far_t;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), u.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), u.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}

void vertex() {
	vec3 direction = normalize(NORMAL);
	float units_to_view = max(length(mat3(MODELVIEW_MATRIX) * direction), 0.000001);
	float depth = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.0001);
	float pixel_size = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * max(VIEWPORT_SIZE.y, 1.0));
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		pixel_size *= depth;
	}
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float swell = 1.0 + wobble * (value_noise(world * wobble_scale) * 2.0 - 1.0);
	// swell inside the clamp: max_pixels is a true cap at every zoom (mirrors DrawStyle.outline_pixels)
	float raw = width * units_to_view / pixel_size * swell;
	strength = clamp(raw / max(min_pixels, 0.0001), fade_floor, 1.0);
	float pixels = clamp(raw, min_pixels, max_pixels);
	far_t = far_fade * smoothstep(far_fade_range.x, far_fade_range.y, depth);
	pixels = max(pixels * mix(1.0, far_fade_width, far_t), min(pixels, far_fade_min_px));
	VERTEX += direction * pixels * pixel_size / units_to_view;
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((max(c, vec3(0.0)) + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 to_srgb(vec3 v) {
	return mix(12.92 * v, 1.055 * pow(max(v, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), v));
}

void fragment() {
	vec3 c = ink_color.rgb;
	if (ink_tint > 0.0) {
		// Compatibility hands source_color values and textures over as authored (sRGB, measured 2026-12-09): the mix
		// is done in linear like the heroes' card_ink_hull.gdshader, so ink_shade darkens the same on both.
		vec3 authored = surface_color.rgb * (use_surface_tex ? texture(surface_tex, UV).rgb : vec3(1.0));
		vec3 surface = OUTPUT_IS_SRGB ? to_linear(authored) : authored;
		vec3 ink = mix(OUTPUT_IS_SRGB ? to_linear(ink_color.rgb) : ink_color.rgb, surface * ink_shade, ink_tint);
		ink = mix(surface * 0.55, ink, strength); // a weak (far) line fades toward a shade of the monster (still darker than it)
		c = OUTPUT_IS_SRGB ? to_srgb(ink) : ink;
	}
	if (far_fade > 0.0) {
		c = mix(c, far_fade_color.rgb, far_t * far_fade_blend);
	}
	ALBEDO = c;
}
