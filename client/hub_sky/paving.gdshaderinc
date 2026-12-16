// Rounded radial setts, a double inlay and eight spokes outside the Boss's reserve.
uniform float paved_radius;
uniform float plain_radius;
vec3 cobbles(vec2 p, vec3 c) {
	float radius = length(p);
	// Soft skylight under a passing cloud, strongest along the verge.
	float shade = smoothstep(0.42,0.73,value_noise(p*0.102+vec2(TIME*0.036,0.27)));
	c *= mix(vec3(1.0),vec3(0.81,0.865,0.955),shade);
	c *= 1.0 - 0.14*smoothstep(paved_radius-1.8,paved_radius+0.6,radius);
	if (radius > paved_radius) return c;
	float angle = atan(p.y, p.x + 0.00001) / 6.2831853;
	float row = floor(radius * 2.0);
	float n = max(6.0, floor((row+0.5)*3.85));
	vec2 grid = vec2(angle*n + fract(row*0.618), radius*2.0);
	vec2 d = abs(fract(grid)-0.5);
	float edge = length(max(d-vec2(0.36,0.30),vec2(0.0))*vec2(1.57,1));
	float aa = min(0.23, fwidth(radius)*1.7 + 0.018);
	float light = 0.92 + 0.14*hash(floor(grid));
	float grout = 0.25*smoothstep(0.18-aa,0.2+aa,edge);
	float spoke = abs(sin(angle*25.13274))*radius;
	if (radius>plain_radius && radius<paved_radius-5.0) {
		light -= 0.1*(1.0-smoothstep(0.32,0.46,spoke));
		light -= 0.13*(1.0-smoothstep(0.05,0.14,abs(radius-plain_radius-1.5)));
	}
	return c*mix(0.94,light-grout,1.0-smoothstep(0.22,0.68,fwidth(radius)));
}
