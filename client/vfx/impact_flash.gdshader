shader_type canvas_item;
// One-frame ink flash of an impact frame (client/vfx/impact_frame.gd, technique 5). Multiply blend, no screen copy:
// the picture is pressed toward a sepia ink tone for a single frame (darks go ink, lights go paper), cheap on phones.
render_mode unshaded, blend_mul;

uniform vec4 ink_color : source_color = vec4(0.063, 0.051, 0.086, 1.0);
uniform vec4 paper_color : source_color = vec4(0.95, 0.9, 0.82, 1.0);
uniform float strength = 0.0;  // 0 = no change, 1 = full ink tone

void fragment() {
	// a soft vignette: the middle keeps more paper, the rim goes ink (a brush-pressed frame)
	vec2 p = UV * 2.0 - 1.0;
	float edge = clamp(dot(p, p) * 0.5, 0.0, 1.0);
	vec3 tone = mix(paper_color.rgb, ink_color.rgb * 2.5, edge);
	COLOR = vec4(mix(vec3(1.0), clamp(tone, 0.0, 1.0), clamp(strength, 0.0, 1.0)), 1.0);
}
