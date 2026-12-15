shader_type sky;
// Sky Island sky (tech-artist 2026-12-15): a bright blue gradient with soft cumulus above and a sunlit cloud sea
// below the island, fading into a warm haze at the horizon. Clouds come from one tileable 256 px noise texture
// (4 octaves, plus a 2-octave probe toward the sun for self-shadow), so edges stay crisp at any resolution
// (the earlier ALU value noise read as smeared, low-res blobs). ~6 texture reads per sky pixel.
// GL Compatibility (WebGL2 / phones).
uniform vec3 sun_dir = vec3(-0.55, 0.72, -0.42);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith = vec3(0.15, 0.43, 0.84);
uniform vec3 upper = vec3(0.34, 0.63, 0.93);
uniform vec3 horizon = vec3(0.70, 0.84, 0.97);
uniform vec3 haze = vec3(0.96, 0.93, 0.89);
uniform vec3 glow = vec3(1.0, 0.84, 0.58);
uniform vec3 cloud_lit = vec3(1.0, 0.975, 0.93);
uniform vec3 cloud_shade = vec3(0.70, 0.75, 0.88);
uniform vec3 sea_gap = vec3(0.50, 0.68, 0.92);

float fbm4(vec2 p) {
	float s = texture(noise, p).r * 0.5;
	s += texture(noise, p * 2.07 + vec2(0.31, 0.17)).r * 0.25;
	s += texture(noise, p * 4.13 + vec2(0.67, 0.41)).r * 0.15;
	s += texture(noise, p * 8.31 + vec2(0.13, 0.79)).r * 0.10;
	return s;
}

float fbm2(vec2 p) {
	return texture(noise, p).r * 0.62 + texture(noise, p * 2.07 + vec2(0.31, 0.17)).r * 0.38;
}

// Coverage in 0..1 plus a lit factor from a probe toward the sun (denser toward the sun = shaded side).
vec2 cloud(vec2 p, vec2 toward_sun, float cover, float sharp) {
	float n = fbm4(p);
	float d = smoothstep(cover, cover + sharp, n);
	float ahead = fbm2(p + toward_sun * 0.035);
	float lit = clamp(0.74 + (n - ahead) * 5.5 + (n - cover) * 1.2, 0.0, 1.0);
	return vec2(d, lit);
}

void sky() {
	vec3 d = EYEDIR;
	vec3 s = normalize(sun_dir);
	float mu = max(dot(d, s), 0.0);
	float h = d.y;
	vec3 col = mix(horizon, upper, smoothstep(0.0, 0.22, h));
	col = mix(col, zenith, smoothstep(0.22, 0.95, h));
	vec2 toward = normalize(s.xz + vec2(1e-4));
	if (h > 0.0) {
		vec2 p = d.xz / (h + 0.10) * 0.11 + vec2(TIME * 0.0016, TIME * 0.0006);
		vec2 c = cloud(p, toward, 0.555, 0.09);
		vec3 tint = mix(cloud_shade, cloud_lit, c.y) + glow * 0.22 * pow(mu, 4.0);
		float fade = smoothstep(0.03, 0.26, h);
		col = mix(col, tint, c.x * fade * 0.96);
	} else {
		// The cloud sea far below: dense, sunlit tops, cool blue gaps, all fading into warm haze at the horizon.
		float down = -h;
		vec2 p = d.xz / (down + 0.06) * 0.075 + vec2(TIME * 0.0012, -TIME * 0.0005);
		vec2 c = cloud(p, toward, 0.40, 0.13);
		vec3 sea = mix(sea_gap, mix(cloud_shade, cloud_lit, c.y), c.x);
		col = mix(haze, sea, smoothstep(0.0, 0.22, down));
	}
	// Warm haze band at the horizon and a soft sun glare.
	col = mix(col, haze, exp(-abs(h) * 24.0) * 0.32);
	col += glow * (0.09 * pow(mu, 16.0) + 0.5 * pow(mu, 220.0));
	COLOR = col;
}
