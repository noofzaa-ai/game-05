shader_type canvas_item;
// Short shockwave ripple of an impact frame (client/vfx/impact_frame.gd, technique 5): a ring that runs out from the
// blow and bends the picture under it. Drawn only in a box round the blow (not full screen), ~0.2 s, desktop only
// (the low-end tier and reduced motion skip it). GL Compatibility safe: one screen read, no loops.
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float progress = 0.0;  // 0..1 over the ripple's life
uniform float strength = 0.018;  // screen UV offset at the ring's crest

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float front = mix(0.05, 1.0, progress);
	float width = mix(0.12, 0.3, progress);
	float band = 1.0 - smoothstep(0.0, width, abs(r - front));
	float fade = (1.0 - progress) * (1.0 - smoothstep(0.85, 1.0, r));
	vec2 dir = r > 0.0001 ? p / r : vec2(0.0);
	vec2 offset = dir * band * fade * strength;
	vec3 col = texture(screen_tex, SCREEN_UV - offset).rgb;
	float a = band * fade;
	if (a <= 0.004) {
		discard;
	}
	COLOR = vec4(col * (1.0 - band * fade * 0.12), 1.0);  // the crest darkens a hair, like a damp brush ring
}
