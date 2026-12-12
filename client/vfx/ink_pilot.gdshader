shader_type spatial;
// Pilot flipbook (2026-12-12). One camera-facing quad, one atlas cell per frame.
// blend_mix only: the paper flash is a separate full-screen rect, not an additive quad.
// Frame index is a uniform. effects.gd sets it from the effect's age.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;

uniform sampler2D atlas : filter_linear, repeat_disable;
uniform float frame = 0.0;
uniform float cols = 8.0;
uniform float rows = 1.0;
uniform float opacity = 1.0;
uniform float pull = 0.0;
uniform float spin = 0.0;
uniform float mirror = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float tint_on = 0.0;
uniform vec2 atlas_pos = vec2(0.0);   // book rect inside a shared atlas; (0, 0) + (1, 1) is the whole texture
uniform vec2 atlas_size = vec2(1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX[3].z += pull;
}

void fragment() {
	float columns = max(cols, 1.0);
	float row_count = max(rows, 1.0);
	float cell_count = max(columns * row_count, 1.0);
	float index = clamp(floor(frame + 0.001), 0.0, cell_count - 1.0);
	float col = mod(index, columns);
	float row = floor(index / columns);
	vec2 uv = UV - vec2(0.5);
	uv.x *= mirror;
	float cs = cos(spin);
	float sn = sin(spin);
	uv = vec2(uv.x * cs - uv.y * sn, uv.x * sn + uv.y * cs) + vec2(0.5);
	uv = clamp(uv, vec2(0.001), vec2(0.999));
	uv = (uv + vec2(col, row)) / vec2(columns, row_count);
	uv = atlas_pos + uv * atlas_size;
	vec4 tex = texture(atlas, uv);
	if (tex.a < 0.04) {
		discard;
	}
	// Grey books take the skill's element. Near-white pixels stay the paper core.
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float paper = smoothstep(0.75, 0.93, min(tex.r, min(tex.g, tex.b)));
	float ink_l = max(dot(tint, vec3(0.299, 0.587, 0.114)), 0.12);
	vec3 dyed = tint * clamp(luma / ink_l, 0.0, 1.35);
	ALBEDO = mix(mix(tex.rgb, dyed, clamp(tint_on, 0.0, 1.0)), tex.rgb, paper);
	ALPHA = tex.a * clamp(opacity, 0.0, 1.0);
}
