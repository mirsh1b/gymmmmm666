shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 paint : source_color=vec4(0.3,0.4,0.5,1.0);
uniform bool grip_surface=false;
uniform float detail=1.0;
uniform float weather=0.0;
varying vec3 local_point;
varying vec3 world_point;
float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	local_point=VERTEX;
	world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 q=vec2(atan(local_point.z,local_point.x),local_point.y);
	float patch=noise2(q*vec2(8.0,13.0)+world_point.xz*0.11);
	float scratches=0.0;
	if (detail>0.0) { scratches=smoothstep(0.82,0.98,noise2(q*vec2(88.0,3.5)))*detail; }
	float chips=smoothstep(0.68,0.88,patch)*detail;
	float worn=grip_surface?clamp(0.30+chips*0.65+scratches*0.35,0.0,1.0):clamp(chips*0.43+scratches*0.17,0.0,1.0);
	vec3 steel=vec3(0.49,0.51,0.52);
	vec3 base=mix(paint.rgb*(0.90+0.18*patch),steel,worn);
	base=mix(base,vec3(0.28,0.15,0.07),chips*(1.0-worn)*0.42);
	ALBEDO=base;
	METALLIC=mix(0.12,0.78,worn);
	ROUGHNESS=mix(0.73,0.31,worn);
	if (weather>0.5 && weather<1.5) { ROUGHNESS*=0.65; ALBEDO*=0.86; }
	SPECULAR=0.42;
}
