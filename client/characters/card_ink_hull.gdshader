shader_type spatial;
// Technical Artist, zorx. Card-only ink line (hub ink-wash look, 2026-11-14): the mesh drawn again, pushed out
// along its normals and showing only its back faces, in a dark-brown ink. Unlike the Studio hull
// (studio05_ink.gdshader, a fixed grow in GLB units) the width is a fraction of the card render's height, so
// the line reads the same on a phone card and a desktop card. A slow wobble along the body gives it a brush
// feel. Used by card portraits and, since 2026-11-15, battle heroes (studio05_character_model.gd card_ink with
// ink_line_world: a width in metres kept between min_pixels and max_pixels, like the monsters' brush line).
// The Studio parity look never uses it.
// Battle (2026-12-09, Boss: outlines too dark, "abnormally black" when zooming): ink_tint mixes a darkened copy of
// the piece's own colour into the ink (soft brush ink, not a black wire), and when the camera is so far out that
// the metre width is under min_pixels the line keeps its min_pixels geometry but loses strength (coverage: a
// 0.4 px line is drawn 1 px wide at ~40% ink), so a tiny far-away body is not wrapped in a thick dark ring.
// The defaults (ink_tint 0, fade_floor 1) are the card look, unchanged.
// Target: Compatibility renderer (the web build ignores a written POSITION, so the push is in 3D).
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;

uniform float line_fraction = 0.0042; // line width as a fraction of the viewport height
uniform float wobble = 0.22; // 0 = even line, 0.22 = width varies +-22% along the body (brush pressure)
uniform float min_pixels = 1.8; // never thinner than this (thin blades and bow strings keep a solid line)
uniform float line_world = 0.0; // battle: width in metres (0 = use line_fraction, the card render)
uniform float max_pixels = 1000.0; // battle: never thicker than this when the camera zooms in
uniform vec3 ink_linear = vec3(0.010, 0.0045, 0.0025); // near-black brown (#1c120c), not black
uniform float ink_tint = 0.0; // battle: 0 = pure ink, 1 = the piece's colour darkened by ink_shade
uniform float ink_shade = 0.22; // how dark the piece's colour is in the tinted ink
uniform float fade_floor = 1.0; // weakest line strength when the width is under min_pixels (1 = never fades)
uniform bool is_hair = false; // hair: the ink takes a little of the hair colour
uniform bool eye_cut = false; // head: no line inside the eye sockets (recessed eye geometry)
uniform bool has_rest = false; // head/hair A-F: bind-pose positions baked into UV/UV2 (see the model)
uniform bool rest_in_custom = false; // a textured head: bind-pose position in CUSTOM0 (see the model)
uniform vec3 base_color_linear = vec3(0.43, 0.39, 0.52); // the piece's colour (hair colour, skin, gear; _apply_colors)
uniform bool use_vertex_color = false;
uniform bool use_albedo_tex = false; // battle tint: the piece's texture (only pieces with real UVs)
uniform sampler2D albedo_tex : filter_linear_mipmap, repeat_enable;

varying vec3 rest_pos;
varying vec4 vertex_color;
varying float strength;

void vertex() {
	rest_pos = rest_in_custom ? CUSTOM0.xyz : (has_rest ? vec3(UV.x, UV.y, UV2.x) : VERTEX);
	vertex_color = COLOR;
	vec3 direction = normalize(NORMAL);
	float units_to_view = max(length(mat3(MODELVIEW_MATRIX) * direction), 0.000001);
	float depth = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.0001);
	// One viewport-height fraction in view units at this depth (perspective; orthographic has no depth term).
	float view_units = 2.0 * line_fraction / abs(PROJECTION_MATRIX[1][1]);
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		view_units *= depth;
	}
	vec3 q = VERTEX * 9.0;
	float brush = sin(q.x * 1.7 + q.y * 2.3) * sin(q.y * 1.3 - q.z * 2.9 + 1.1);
	float pixel_units = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * max(VIEWPORT_SIZE.y, 1.0));
	if (PROJECTION_MATRIX[3][3] < 0.5) {
		pixel_units *= depth;
	}
	if (line_world > 0.0) {
		view_units = line_world; // view units are metres (the camera is not scaled)
	}
	float swell = 1.0 + wobble * brush;
	if (line_world > 0.0) {
		// battle: the swell inside the clamp (max_pixels is a real cap), and the strength fades under min_pixels
		float raw = view_units * swell;
		strength = clamp(raw / max(min_pixels * pixel_units, 0.000001), fade_floor, 1.0);
		view_units = clamp(raw, min_pixels * pixel_units, max_pixels * pixel_units);
	} else {
		strength = 1.0;
		view_units = clamp(view_units, min_pixels * pixel_units, max_pixels * pixel_units) * swell;
	}
	VERTEX += direction * view_units / units_to_view;
}

vec3 linear_to_srgb(vec3 v) {
	vec3 low = 12.92 * v;
	vec3 high = 1.055 * pow(max(v, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055;
	return mix(low, high, step(vec3(0.0031308), v));
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((max(c, vec3(0.0)) + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	if (eye_cut) {
		// Same socket cut as studio05_ink.gdshader (the hull would show through the liner).
		vec2 socket = (vec2(abs(rest_pos.x), rest_pos.y) - vec2(0.043, 0.359)) / vec2(0.036, 0.030);
		if (rest_pos.z > 0.023 && dot(socket, socket) < 1.0) {
			discard;
		}
	}
	vec3 c = ink_linear;
	if (ink_tint > 0.0) {
		vec3 surface = base_color_linear * (use_vertex_color ? vertex_color.rgb : vec3(1.0));
		if (use_albedo_tex && !has_rest && !rest_in_custom) {
			surface *= srgb_to_linear(texture(albedo_tex, UV).rgb);
		}
		c = mix(ink_linear, surface * ink_shade, ink_tint);
		c = mix(surface * 0.55, c, strength); // a weak (far) line fades toward a shade of the piece (still darker than it)
	} else if (is_hair) {
		vec3 hair = base_color_linear * (use_vertex_color ? vertex_color.rgb : vec3(1.0));
		c = mix(ink_linear, hair * 0.15, 0.12);
	}
	ALBEDO = OUTPUT_IS_SRGB ? linear_to_srgb(c) : c;
}
