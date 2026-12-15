shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying vec2 st;
varying float seed;
void vertex(){
	st=sign(UV);
	seed=dot(VERTEX.xz,vec2(0.86,0.24));
	if (COLOR.b>0.5 && COLOR.r>0.5) {
		VERTEX.x+=2.8*sin(TIME*0.046+seed);
		VERTEX.z+=1.6*cos(TIME*0.072+seed);
	}
	VERTEX+=INV_VIEW_MATRIX[0].xyz*UV.x+INV_VIEW_MATRIX[1].xyz*UV.y;
}
float puff(vec2 p,vec2 center,vec2 radius) {
	return length((p-center)/radius);
}
void fragment(){
	vec2 p=st;
	float t=TIME*1.7+seed;
	float a;
	vec3 c;
	if (COLOR.r>0.5 && COLOR.b>0.5) {
		// Five overlapping lobes with a soft lavender underside and a warm rim.
		float phase=sin(seed+TIME*0.095);
		p.y+=0.02*sin(p.x*23.0+phase)+0.013*sin(p.x*39.0+seed);
		float d=puff(p,vec2(0.0,-0.2),vec2(0.88,0.45));
		d=min(d,puff(p,vec2(-0.41,0.06),vec2(0.35,0.47+0.12*phase)));
		d=min(d,puff(p,vec2(0.02+phase*0.16,0.12),vec2(0.37,0.72)));
		d=min(d,puff(p,vec2(0.42,0.035),vec2(0.34,0.47-0.11*phase)));
		d=min(d,puff(p,vec2(0.68,-0.16),vec2(0.23,0.34)));
		float light=smoothstep(-0.51,0.39,p.y-0.12*p.x+0.18*d);
		c=mix(vec3(0.617,0.755,0.909),vec3(1.0,0.983,0.93),light);
		a=0.94*(1.0-smoothstep(0.8,1.1,d));
	} else if (COLOR.r>0.5) {
		p.x+=sin(t*3.0+p.y*6.0)*0.12;
		float d=length(p*vec2(1.28+st.y,1.0));
		c=mix(vec3(1.0,0.96,0.43),vec3(1.0,0.28,0.04),smoothstep(0.12,0.7,d));
		a=1.0-smoothstep(0.45,1.0,d);
	} else {
		p.y+=0.08*sin(p.x*6.0+t)+0.04*cos(p.x*14.0+t);
		p.x+=0.06*sin(t+st.y*5.0);
		a=1.0-smoothstep(0.12,1.0,length(p));
		c=mix(vec3(0.68,0.87,0.97),vec3(1.0,0.99,0.95),smoothstep(-0.66,0.24,st.y));
		if(COLOR.g>0.5) { c=vec3(0.82,0.79,0.75); a*=0.57; }
	}
	ALBEDO=c;
	ALPHA=a;
}
