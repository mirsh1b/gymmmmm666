shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
varying vec3 eye_direction;
uniform vec4 iris_color : source_color=vec4(0.34,0.21,0.11,1.0);
void vertex() {
	eye_direction = normalize(VERTEX);
}
void fragment() {
	vec3 d = normalize(eye_direction);
	float facing = max(0.0,-d.z);
	float r = length(d.xy);
	float a = atan(d.y,d.x);
	float iris = (1.0-smoothstep(0.43,0.48,r))*step(0.0,-d.z);
	float pupil = (1.0-smoothstep(0.135,0.17,r))*step(0.0,-d.z);
	float ring = smoothstep(0.385,0.468,r);
	float fibers = 0.5+0.5*sin(a*37.0+sin(a*17.0)*2.1+r*18.0);
	vec3 brown = iris_color.rgb*mix(0.42,1.35,fibers);
	brown = mix(brown,vec3(0.045,0.032,0.024),ring*0.72);
	// Linear reflectance, not white display values. Warm corners and the
	// shallow upper-lid shadow make the eye sit inside the face.
	vec3 sclera = mix(vec3(0.245,0.17,0.145),vec3(0.39,0.335,0.29),smoothstep(0.10,0.75,facing));
	float lid=0.36*smoothstep(-0.15,0.62,d.y)*smoothstep(0.20,0.70,facing);
	sclera*=1.0-lid;
	vec3 c = mix(sclera,brown,iris);
	c = mix(c,vec3(0.012,0.009,0.007),pupil);
	ALBEDO = c;
	ROUGHNESS = 0.31;
	SPECULAR = 0.32;
}
