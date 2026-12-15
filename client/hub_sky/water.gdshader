shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float u=atan(p.z,p.x)*26.0;
	float v=p.y+TIME*5.5;
	float streak=sin(9.0*u+0.54*sin(0.83*v+u*3.0))+0.55*sin(19.0*u+0.37*v);
	float foam=smoothstep(0.61,1.4,streak+0.3*sin(v*2.3+u));
	vec3 water=mix(vec3(0.08,0.55,0.78),vec3(0.48,0.92,0.94),streak*0.28+0.55);
	float lip=smoothstep(-1.3,0.12,p.y);
	ALBEDO=mix(water,vec3(0.92,0.99,1.0),max(foam,max(lip,smoothstep(13.0,27.0,-p.y))));
	ALPHA=(0.89+0.11*lip)*(1.0-smoothstep(18.0,29.0,-p.y+0.9*streak));
}
