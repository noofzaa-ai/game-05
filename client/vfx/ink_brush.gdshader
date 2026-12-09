shader_type spatial;
// The zorx ink brush (vfx-artist 2026-12-05, docs/design/vfx/style_bible.md): ONE shader for the ink VFX language, every
// shape is a `brush` uniform reading the shared 256 px atlases (art/vfx/ink/ink_atlas.png R grain, G dry-brush stroke,
// B splash, A enso; art/vfx/ink/glyphs.png status glyphs). A shape is a DENSITY map that is thresholded: it grows / draws
// on by lowering the threshold, and it ends by an ink-dry dissolve (the threshold rises past the thin parts first, broken
// by paper grain). The threshold band is drawn as a dark pen rim in the shape's own hue, so every effect reads on light
// paper, green grass and dark stone. blend_mix only: glow is an accent (`accent` highlight), never additive light.
//   brush 0 splash   ink splash (B), grows outward, droplets last          billboard camera / ground
//   brush 1 enso     brush ring (A), drawn on round the circle, expands    ground / camera (shock ring)
//   brush 2 sigil    telegraph: enso rim drawn on + ticks + wash creeping to the rim by progress 1 (release)   ground
//   brush 3 wash     held ground zone: flowing wash + enso rim + inner ring (2-phase flow, TIME)              ground
//   brush 4 glyph    status glyph from the glyph atlas (`glyph` index), pop-in with overshoot                  camera
//   brush 5 comet    projectile: loaded brush head + dry tail along local -Y (UV.y 0 = head)                 axis
//   brush 6 pillar   vertical brush stroke rising from the ground (loot, beams)                                y
//   brush 7 cut      straight brush slash drawn across (hit mark), angle from seed                             camera
//   brush 8 star     spiky brush burst behind a crit number (vermilion wash, dark rim, a few flecks)      camera
// NaN-safe: every pow/div is guarded. No loops over pixels, 2-3 texture reads per pixel.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;

uniform sampler2D ink_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D glyph_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform int brush = 0;
uniform int billboard = 1;  // 0 as placed, 1 camera, 2 y axis, 3 own long (local y) axis
uniform vec4 color : source_color = vec4(0.43, 0.4, 0.36, 1.0);   // the element's main colour
uniform vec4 accent : source_color = vec4(0.96, 0.92, 0.84, 1.0);  // highlight (paper-white or the element's light tone)
uniform vec4 ink_color : source_color = vec4(0.10, 0.08, 0.07, 1.0);
uniform float ink = 0.6;        // 0 = no pen rim, 1 = a heavy dark rim
uniform float progress = 0.0;   // 0..1 over the effect's life
uniform float seed = 0.0;
uniform float opacity = 1.0;
uniform float dissolve = 0.0;   // ink-dry 0..1 from the CPU (layer "dry"); the shader also dries every shape at its end
uniform float dissolve_edge = 0.08;
uniform float spin = 0.0;
uniform float pull = 0.0;       // metres toward the camera (a mark on a body is not hidden inside it)
uniform float glyph = 0.0;      // glyph atlas index (4 x 4)
uniform float hold = 0.0;       // 1 = a looping marker / held zone: no end-of-life drying, progress only fades in
uniform float clock = -1.0;     // >= 0: the shader's time (the skill preview steps its own clock so a moment replays exactly,
                                // in Godot and in the web Game Studio); < 0 = TIME (the game)
uniform float drawn = 1.0;      // (kept for the shared pooled-material setup in client/effects.gd; the brush is always ink)
uniform float edge_amount = 0.0; // 0 = charcoal pen rim; >0 mixes `accent` into that rim (a rune edge, still mix-blended)
uniform float brushy = 0.0; // 0 = the shared shapes; 1 = ragged dry-brush (the four epic-ink skills)
uniform float jag = 0.0;    // storm rings only: cracks the enso circumference. 0 leaves every other ring unchanged.

varying float v_len;

void vertex() {
	v_len = length(MODEL_MATRIX[1].xyz);
	if (billboard == 1) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX[3].z += pull;
	} else if (billboard == 2) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	} else if (billboard == 3) {
		vec3 axis = MODEL_MATRIX[1].xyz;
		float len = max(length(axis), 0.0001);
		vec3 up = axis / len;
		vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
		vec3 side = cross(up, to_cam);
		side = length(side) > 0.0001 ? normalize(side) : normalize(cross(up, vec3(0.0, 0.0, 1.0) + up.yzx * 0.01));
		vec3 facing = cross(side, up);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side * length(MODEL_MATRIX[0].xyz), 0.0), vec4(axis, 0.0), vec4(facing, 0.0), MODEL_MATRIX[3]);
	}
}

float ease_out(float x) {
	float c = clamp(x, 0.0, 1.0);
	return 1.0 - (1.0 - c) * (1.0 - c) * (1.0 - c);
}

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Paint a density field: cover where d > t, a dark rim along the threshold band, grain-varied wash inside.
// Returns (rgb, alpha) in .rgb / .a.
vec4 paint(float d, float t, float g, vec3 body, float hi) {
	float band = 0.05 + 0.14 * clamp(edge_amount, 0.0, 1.0);
	float cover = smoothstep(t, t + 0.035, d);
	if (cover <= 0.0) {
		return vec4(0.0);
	}
	float rim = cover * (1.0 - smoothstep(t + 0.035, t + 0.035 + band * 2.2, d));
	vec3 pen = mix(body * 0.3, ink_color.rgb, 0.6);
	pen = mix(pen, accent.rgb, clamp(edge_amount, 0.0, 1.0));
	vec3 col = body * (0.86 + 0.26 * g);                    // wash: pigment pools unevenly on the paper
	col = mix(col, accent.rgb, clamp(hi, 0.0, 1.0));         // the loaded / hot part
	col = mix(col, pen, rim * ink);
	float a = cover * mix(0.9, 1.0, rim);
	return vec4(col, a);
}

// The threshold of a shape at this point: grows with `grow` (1 = all shown down to `floor_t`), then dries at the end.
float threshold(float grow, float floor_t, float g) {
	float t = mix(1.02, floor_t, grow);
	float dry_auto = hold > 0.5 ? 0.0 : smoothstep(0.62, 1.0, progress);
	float dry = max(dissolve, dry_auto);
	return mix(t, 1.05, dry) + (g - 0.5) * 0.22 * dry;
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * 2.0 - 1.0;
	float pr = clamp(progress, 0.0, 1.0);
	float time = clock >= 0.0 ? clock : TIME;
	float g = texture(ink_tex, uv * 1.7 + vec2(seed * 0.37, seed * 0.61)).r;
	vec4 o = vec4(0.0);
	if (brush == 0) {  // splash
		vec2 q = rot(p, seed * 6.2831853 + spin) * 0.5 + 0.5;
		float d = (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0) ? 0.0 : texture(ink_tex, q).b;
		float grow = ease_out(pr / (brushy > 0.5 ? 0.62 : 0.3)); // brushy: the stain creeps out through the bleed
		if (brushy > 0.5) {
			float bite = texture(ink_tex, q * 1.7 + vec2(seed * 0.13, seed * 0.07)).r;
			d *= (0.6 + 0.4 * g) * (1.0 - smoothstep(0.76, 0.95, bite) * 0.7);
		}
		o = paint(d, threshold(grow, 0.06, g), g, color.rgb, smoothstep(0.55, 0.95, d) * (1.0 - smoothstep(0.0, 0.45, pr)));
	} else if (brush == 1) {  // enso: expanding brush ring, drawn on round the circle
		float grow = ease_out(pr / 0.45);
		vec2 q = rot(p, seed * 6.2831853 + spin) / mix(0.55, 1.0, grow);
		float crack = 1.0;
		if (jag > 0.02) {
			float tooth = texture(ink_tex, vec2(fract(atan(q.y, q.x) * 0.9 + seed * 0.17), 0.37)).r;
			q *= 1.0 + (tooth - 0.5) * jag * 0.7;
			crack = mix(0.2, 1.0, smoothstep(0.18, 0.52, tooth));
		}
		float ang = fract(atan(q.y, q.x) / 6.2831853 + 0.5);
		float on = smoothstep(0.0, 0.04, ease_out(pr / 0.25) * 1.06 - ang);
		vec2 s = q * 0.5 + 0.5;
		float d = (s.x < 0.0 || s.x > 1.0 || s.y < 0.0 || s.y > 1.0) ? 0.0 : texture(ink_tex, s).a * on;
		d *= crack;
		o = paint(d, threshold(1.0, 0.22, g), g, color.rgb, (1.0 - smoothstep(0.0, 0.3, pr)) * 0.6);
	} else if (brush == 2 || brush == 3) {  // sigil (telegraph) / wash (held zone)
		float r = length(p);
		float a = atan(p.y, p.x);
		vec2 flow1 = vec2(time * 0.06, time * 0.025);
		float ph = fract(time * 0.35);
		float w1 = abs(ph * 2.0 - 1.0);
		float flowg = mix(texture(ink_tex, uv * 1.3 + flow1 + ph * 0.15).r, texture(ink_tex, uv * 1.3 + flow1 + fract(ph + 0.5) * 0.15 + 0.37).r, w1);
		// the rim: an enso, drawn on round the circle (sigil: over the first 35% of the wind-up)
		float draw_on = brush == 2 ? ease_out(pr / 0.35) : ease_out(pr / 0.15);
		float ang = fract((a + spin) / 6.2831853 + 0.5);
		float on = smoothstep(0.0, 0.03, draw_on * 1.05 - ang);
		float rim = texture(ink_tex, uv).a * on;
		// the fill: a wash front creeping from the centre to the rim, landing at release (sigil); full and flowing (wash)
		float front = brush == 2 ? mix(0.08, 0.86, pr * pr * (3.0 - 2.0 * pr)) : 0.86;
		float fill = smoothstep(front + 0.03, front - 0.03, r + (flowg - 0.5) * 0.12) * (0.45 + 0.4 * flowg);
		// sigil: eight brush ticks between the rings (a seal), turning slowly; wash: an inner dashed ring
		float k = 8.0;
		float tick_a = abs(fract((a - spin * 0.5) / 6.2831853 * k) - 0.5) * 2.0;
		float ticks = smoothstep(0.16, 0.05, tick_a) * smoothstep(0.58, 0.62, r) * smoothstep(0.74, 0.7, r) * smoothstep(0.2, 0.45, pr);
		float inner = smoothstep(0.025, 0.008, abs(r - 0.52 - (flowg - 0.5) * 0.03)) * (brush == 3 ? step(0.35, fract(a * 2.5 + time * 0.4)) : smoothstep(0.15, 0.4, pr));
		float d = max(max(rim, ticks * 0.9), max(inner * 0.8, fill * 0.55));
		float hot = brush == 2 ? smoothstep(0.8, 1.0, pr) : 0.0;
		float dry_end = brush == 3 && hold < 0.5 ? smoothstep(0.8, 1.0, pr) : 0.0;
		float t = mix(0.18, 1.05, max(dissolve, dry_end)) + (g - 0.5) * 0.15 * max(dissolve, dry_end);
		vec3 body = mix(color.rgb, accent.rgb, hot * 0.5 + fill * 0.15);
		o = paint(d, t, flowg, body, hot * max(rim, ticks));
		o.a *= max(max(rim, ticks), max(inner, 0.35 + 0.65 * hot)) * (brush == 3 ? smoothstep(0.0, 0.08, pr) : 1.0);
	} else if (brush == 4) {  // glyph
		float pop = 1.0 + 0.35 * sin(clamp(pr / 0.22, 0.0, 1.0) * 3.14159265) * (1.0 - step(1.0, pr / 0.22));
		vec2 q = (p / max(pop * ease_out(pr / 0.12), 0.05)) * 0.5 + 0.5;
		float cell = floor(glyph + 0.5);
		vec2 gi = vec2(mod(cell, 4.0), floor(cell / 4.0));
		vec4 gs = (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0) ? vec4(0.0) : texture(glyph_tex, (q * 0.96 + 0.02 + gi) / 4.0);
		float fill = gs.r;
		float rim = gs.g;
		float d = max(fill, rim);
		float t = threshold(1.0, 0.25, g);
		float cover = smoothstep(t, t + 0.05, d);
		vec3 pen = mix(color.rgb * 0.25, ink_color.rgb, 0.7);
		vec3 col = mix(pen, color.rgb * (0.9 + 0.2 * g), smoothstep(0.35, 0.6, fill));
		col = mix(col, accent.rgb, smoothstep(0.75, 1.0, fill) * 0.25 * (1.0 - smoothstep(0.0, 0.3, pr)));
		o = vec4(col, cover);
	} else if (brush == 5) {  // comet: the shared needle. brushy only breaks the tail.
		float u = uv.y;  // 0 = head
		float v = p.x;
		float wob = (texture(ink_tex, vec2(u * 0.7 - time * 1.3, 0.3 + seed * 0.1)).r - 0.5) * 0.25 * u;
		float d = texture(ink_tex, vec2(clamp(u * 0.92 + 0.04, 0.0, 1.0), (v + wob) * 0.5 + 0.5)).g;
		float head = smoothstep(0.42, 0.18, length(vec2(v * 0.9, (u - 0.1) * 3.4 * max(v_len, 0.1) / max(length(vec2(1.0)), 0.1))));
		d = max(d, head);
		float flick = texture(ink_tex, vec2(u * 2.0 - time * 2.4, v * 0.5 + 0.5 + seed)).r;
		d *= 0.75 + 0.5 * flick * smoothstep(0.1, 0.5, u) + 0.25 * (1.0 - smoothstep(0.1, 0.5, u));
		float hi = head;
		if (brushy > 0.5) {
			float br = texture(ink_tex, vec2(u * 6.0 + seed, 0.31)).r;
			float gap = smoothstep(0.58, 0.92, u) * smoothstep(0.4, 0.66, br);
			d *= 1.0 - gap;
			hi = 0.0;
		}
		o = paint(d, 0.2 + (1.0 - hold) * smoothstep(0.85, 1.0, pr) * 0.8, flick, color.rgb, hi);
	} else if (brush == 6) {  // pillar: a vertical stroke rising from the ground
		float u = 1.0 - uv.y;  // 0 at the ground
		float rise = ease_out(pr / 0.12);
		if (brushy > 0.5) {
			float n = texture(ink_tex, vec2(u * 1.7 + seed * 0.2, p.x * 0.45 + 0.5)).r;
			float br = texture(ink_tex, vec2(u * 5.5, p.x * 2.4 + seed)).r;
			float halfw = 0.7 + (n - 0.5) * 0.7;
			float body = smoothstep(halfw, halfw - 0.16, abs(p.x));
			float stray = smoothstep(0.55, 0.82, br) * smoothstep(halfw * 0.3, halfw + 0.4, abs(p.x));
			float hole = smoothstep(0.58, 0.86, texture(ink_tex, vec2(u * 3.1 + 2.0, p.x * 1.5 + seed)).r);
			body *= 1.0 - hole * 0.9 * smoothstep(0.05, 0.35, abs(p.x));
			body *= 0.55 + 0.45 * n;
			float d = max(body, stray * 0.85) * step(u, rise);
			float center = smoothstep(0.55, 0.12, abs(p.x));
			vec3 wash = mix(color.rgb, vec3(0.93, 0.89, 0.8), 0.2);
			vec3 rgb = mix(ink_color.rgb, wash, center);
			rgb = mix(rgb, accent.rgb, clamp(edge_amount, 0.0, 1.0) * center);
			rgb = mix(rgb, vec3(0.93, 0.89, 0.8), hole * (1.0 - center) * 0.4);
			o = vec4(rgb, d * (0.75 + 0.25 * n));
		} else {
			float d = texture(ink_tex, vec2(clamp(u / max(rise, 0.05), 0.0, 1.0) * 0.95 + 0.02, p.x * 0.5 + 0.5)).g * step(u, rise);
			float glint = smoothstep(0.7, 1.0, d) * (1.0 - smoothstep(0.0, 0.5, pr));
			o = paint(d, threshold(1.0, 0.16, g), g, color.rgb, glint * 0.8 + smoothstep(0.85, 1.0, 1.0 - u) * 0.0);
		}
	} else if (brush == 8) {  // star: a spiky brush burst. Flecks live in this quad, so a crit stays two draws.
		float ang = atan(p.y, p.x);
		float spoke = abs(fract(ang * 1.59154943 + seed * 0.17) - 0.5) * 2.0;  // 10 spikes; 0 on a tip, 1 in a valley
		float rad = length(p);
		float grow = ease_out(pr / 0.16);
		float reach = mix(0.96, 0.30, spoke * spoke);
		float valley = abs(fract(ang * 1.59154943 + 0.5 + seed * 0.17) - 0.5) * 2.0;
		reach = max(reach, mix(0.58, 0.26, valley) * 0.9);
		float tooth = texture(ink_tex, vec2(fract(ang * 1.3 + seed), 0.41)).r;
		reach *= (0.86 + 0.22 * tooth) * mix(0.42, 1.0, grow);
		float d = smoothstep(reach, reach - 0.07, rad);
		d = max(d, smoothstep(0.42, 0.1, rad) * grow);
		vec2 f1 = rot(vec2(0.62, 0.16), seed * 2.1);
		vec2 f2 = rot(vec2(-0.5, 0.52), seed * 1.3 + 1.7);
		vec2 f3 = rot(vec2(0.2, -0.68), seed * 0.7 + 3.1);
		float fleck = smoothstep(0.16, 0.04, length(p - f1));
		fleck = max(fleck, smoothstep(0.13, 0.03, length(p - f2)));
		fleck = max(fleck, smoothstep(0.14, 0.035, length(p - f3)));
		d = max(d, fleck * grow * 0.85);
		float hi = smoothstep(0.22, 0.0, rad) * (1.0 - smoothstep(0.0, 0.2, pr));
		o = paint(d, threshold(1.0, 0.1, g), g, color.rgb, hi);
		float outer = smoothstep(reach - 0.22, reach - 0.02, rad) * step(0.2, d);
		o.rgb = mix(o.rgb, ink_color.rgb, outer * 0.9);
		float outside = step(reach * 0.75, rad);
		o.rgb = mix(o.rgb, ink_color.rgb, fleck * outside);
		o.a = max(o.a, fleck * outside * grow);
	} else {  // cut: a straight slash drawn across
		vec2 q = rot(p, seed * 3.14159265 * 0.5 - 0.7 + spin);
		float along = q.x * 0.5 + 0.5;
		float drawn_to = ease_out(pr / 0.18);
		float vis = step(along, drawn_to);
		float u = clamp((drawn_to - along) / max(drawn_to, 0.05), 0.0, 1.0);  // 0 at the moving head... landing at the start
		float d = texture(ink_tex, vec2(clamp(1.0 - u, 0.0, 1.0) * 0.9 + 0.05, q.y * 1.6 * 0.5 + 0.5)).g * vis;
		d *= smoothstep(1.0, 0.82, abs(q.x)) * smoothstep(0.62, 0.3, abs(q.y)) * smoothstep(1.0, 0.85, length(p));  // (no quad edges)
		o = paint(d, threshold(1.0, 0.2, g), g, color.rgb, (1.0 - smoothstep(0.0, 0.3, pr)) * smoothstep(0.5, 0.9, d));
	}
	float a_out = clamp(o.a * opacity * color.a, 0.0, 1.0);
	if (a_out <= 0.01) {
		discard;
	}
	ALBEDO = o.rgb;
	ALPHA = a_out;
}
