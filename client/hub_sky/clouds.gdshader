shader_type sky;
// High blue vault, a sunlit horizon and a sea of clouds below the cliffs.
float hash(vec2 p) {
	vec3 q = fract(p.xyx*0.1031);
	q += dot(q, q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float cloud_noise(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.0),f.x),f.y);
}
void sky() {
	vec3 d=EYEDIR;
	float toward=max(0.0,dot(d,normalize(vec3(0.56,0.87,-0.38))));
	float sky_height=smoothstep(0.0,0.88,abs(d.y));
	vec3 horizon=mix(vec3(0.91,0.947,0.985),vec3(1.0,0.911,0.757),toward*toward);
	vec3 blue=mix(vec3(0.28,0.698,0.92),vec3(0.105,0.445,0.815),sky_height);
	vec3 sky=mix(horizon,blue,smoothstep(0.0,0.30,abs(d.y)));
	vec2 p=d.xz*6.4/(0.22+abs(d.y));
	p.y*=1.36;
	float broad=cloud_noise(p*0.55);
	float billow=0.49*broad+0.30*cloud_noise(p*1.41)+0.15*cloud_noise(p*3.0)+0.06*cloud_noise(p*6.8);
	float low=1.0-smoothstep(-0.18,0.13,d.y);
	float mask=smoothstep(0.53-0.16*low,0.61-0.14*low,billow);
	float sunward=cloud_noise(p*0.55+vec2(0.13,-0.06));
	float shade=clamp((billow-0.37)*3.2+(broad-sunward)*1.95,0.0,1.0);
	vec3 lit=mix(vec3(0.646,0.781,0.93),vec3(1.0,0.983,0.921),shade);
	sky=mix(sky,lit,mask*smoothstep(0.025,0.17,abs(d.y)));
	sky+=vec3(1.0,0.82,0.53)*(0.34*pow(toward,14.0)+0.58*pow(toward,260.0));
	COLOR=sky;
}
