shader_type spatial;
// A brush stroke that follows a swing: the bright head travels along the stroke (UV.x 0 -> 1) and the
// tail thins out behind it like a dry brush, with a dark ink rim around a colored core.
// One material per pooled node; everything that changes is a uniform, so this compiles once.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;

#include "res://client/vfx/vfx_common.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform vec4 ink_color : source_color = vec4(0.06, 0.05, 0.08, 1.0);
uniform vec4 accent : source_color = vec4(0.95, 0.91, 0.82, 1.0); // rune wash; ignored while edge_amount is 0
uniform float ink = 0.6;  // 0 = pure color, 1 = a dark ink rim around a thin colored core
uniform float progress = 0.0;  // 0..1 over the effect's life
uniform float sweep = 0.5;  // part of the life the head needs to travel the whole stroke
uniform float tail = 0.7;  // how long the visible tail is (fraction of the stroke)
uniform float seed = 0.0;
uniform float opacity = 1.0;
uniform float drawn = 0.0;  // 1 = ink-wash look (client/vfx/ink_vfx.gd, graphics setting drawn_style)
uniform float edge_amount = 0.0; // 0 = no rune tint; >0 mixes `accent` into the belly wash
uniform float brushy = 0.0; // 0 = the old hard ribbon (every other skill); 1 = wet head, dry broken tail

void fragment() {
	// Droplet cards share this draw. UV.y 2..3, UV.x 0..1. The ribbon stays on UV.y 0..1.
	if (brushy > 0.5 && UV.y > 1.5) {
		vec2 q = vec2(UV.x, UV.y - 2.0) * 2.0 - 1.0;
		float blob = step(length(q), 0.46);
		if (blob <= 0.0) {
			discard;
		}
		float show = step(max(sweep, 0.001) * 0.55, progress);
		float fade = 1.0 - smoothstep(0.7, 1.0, progress);
		vec3 rgb = mix(ink_color.rgb, color.rgb, 0.22);
		rgb = mix(rgb, accent.rgb, clamp(edge_amount, 0.0, 1.0) * 0.35);
		ALBEDO = rgb;
		ALPHA = blob * show * fade * opacity;
	} else if (brushy > 0.5) {
		float along = clamp(UV.x, 0.0, 1.0);
		float head = clamp(progress / max(sweep, 0.001), 0.0, 1.0);
		float behind = head - along;
		if (behind < 0.0) {
			discard;
		}
		float across = 1.0 - abs(UV.y * 2.0 - 1.0);
		float n = vfx_noise(vec2(along * 7.0 + seed * 2.7, UV.y * 11.0 + seed));
		float tooth = vfx_noise(vec2(along * 2.4 + seed, UV.y * 6.0));
		float gap = vfx_noise(vec2(along * 18.0 + seed * 8.0, UV.y * 2.2 + 4.0));
		// Charcoal rim, element wash in the belly, bitten edge. Holes show the ground; nothing is painted white.
		float edge = 0.06 + max(n - 0.45, 0.0) * 0.9 + smoothstep(0.4, 1.0, along) * 0.5;
		float body = smoothstep(edge, edge + 0.04, across);
		float holes = smoothstep(0.2, 0.72, along) * smoothstep(0.22, 0.48, gap);
		float chew = smoothstep(0.5, 0.78, tooth) * smoothstep(0.12, 0.5, along);
		body *= (1.0 - holes) * (1.0 - chew);
		float bristle = smoothstep(0.78, 0.93, gap) * smoothstep(0.35, 0.8, along) * smoothstep(0.15, 0.55, across);
		if (body <= 0.02 && bristle < 0.35) {
			discard;
		}
		float belly = smoothstep(0.58, 0.86, across) * (1.0 - smoothstep(0.38, 0.82, along));
		vec3 rgb = mix(ink_color.rgb, color.rgb, belly);
		rgb = mix(rgb, accent.rgb, clamp(edge_amount, 0.0, 1.0) * belly);
		float fade = 1.0 - smoothstep(0.58, 1.0, progress);
		ALBEDO = rgb;
		ALPHA = max(body, bristle * 0.65) * opacity * color.a * fade;
	} else {
		float head = clamp(progress / max(sweep, 0.001), 0.0, 1.0);
		float behind = head - UV.x;
		if (behind < 0.0) {
			discard;
		}
		float life = 1.0 - clamp(behind / max(tail, 0.001), 0.0, 1.0);
		float fade = 1.0 - smoothstep(sweep, 1.0, progress);
		float across = 1.0 - abs(UV.y * 2.0 - 1.0);
		float n = vfx_noise(vec2(UV.x * 9.0 + seed * 13.1, UV.y * 2.5 + seed));
		float bristle = vfx_noise(vec2(UV.x * 1.5 + seed * 3.0, UV.y * 18.0));
		float edge = (1.0 - life * fade) * 0.85 + n * 0.28 - 0.08;
		float body = smoothstep(edge, edge + 0.08, across);
		if (body <= 0.01) {
			discard;
		}
		float core = smoothstep(edge + 0.15, edge + 0.42, across);
		vec3 rgb = mix(ink_color.rgb, color.rgb, mix(1.0, core, ink));
		rgb = mix(rgb, vec3(1.0, 0.98, 0.9), smoothstep(0.08, 0.0, behind) * 0.65 * core);
		float a_out = body * opacity * color.a * (0.72 + 0.28 * bristle) * clamp(fade * 1.6, 0.0, 1.0);
		if (drawn > 0.5) {
			vec4 o = vfx_ink(rgb, a_out, UV, vec2(UV.x * 14.0, UV.y * 3.0) + seed, ink_color.rgb);
			rgb = o.rgb;
			a_out = o.a;
		}
		ALBEDO = rgb;
		ALPHA = a_out;
	}
}
