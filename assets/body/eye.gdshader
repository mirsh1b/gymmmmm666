shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
varying vec3 eye_direction;
uniform vec4 iris_tint : source_color = vec4(0.467,0.314,0.176,1.0);
uniform bool npc_iris = false;
void vertex() {
	eye_direction = normalize(VERTEX);
}
void fragment() {
	vec3 d = normalize(eye_direction);
	float facing = max(0.0,-d.z);
	float r = length(d.xy);
	float a = atan(d.y,d.x);
	float iris = (1.0-smoothstep(0.345,0.385,r))*step(0.0,-d.z);
	float pupil = (1.0-smoothstep(0.135,0.165,r))*step(0.0,-d.z);
	float ring = smoothstep(0.29,0.365,r);
	float fibers = 0.5+0.5*sin(a*37.0+sin(a*17.0)*2.1+r*18.0);
	vec3 brown = mix(vec3(0.105,0.052,0.023),vec3(0.36,0.22,0.105),fibers);
	if (npc_iris) brown = iris_tint.rgb * mix(0.40,1.32,fibers);
	brown = mix(brown,vec3(0.045,0.032,0.024),ring*0.72);
	vec3 sclera = mix(vec3(0.66,0.57,0.51),vec3(0.84,0.81,0.75),smoothstep(0.10,0.75,facing));
	vec3 c = mix(sclera,brown,iris);
	c = mix(c,vec3(0.012,0.009,0.007),pupil);
	ALBEDO = c;
	ROUGHNESS = 0.20;
	SPECULAR = 0.48;
}
