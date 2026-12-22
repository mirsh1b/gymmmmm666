shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float wind=0.26;
uniform float weather=0.0;
uniform float wetness : hint_range(-1.,1.) = -1.;
varying float blade_height;
void vertex() {
	blade_height=UV.y;
	vec3 center=(MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
	float phase=dot(center.xz,vec2(0.57,0.39));
	float bend=(sin(TIME*1.6+phase)*0.63+sin(TIME*2.7+phase*1.9)*0.37)*wind;
	VERTEX.x+=bend*0.037*blade_height*blade_height;
	VERTEX.z+=bend*0.021*blade_height*blade_height;
}
void fragment() {
	vec3 base=COLOR.rgb*mix(0.48,1.18,smoothstep(0.0,1.0,blade_height));
	float damp=wetness<0.?float(abs(weather-1.)<.5):wetness;
	base*=mix(1.,.77,damp);
	if (abs(weather-2.0)<0.5) base=mix(base,vec3(0.77,0.84,0.89),0.53+0.31*blade_height);
	ALBEDO=base;
	ROUGHNESS=mix(.91,.65,damp);
	SPECULAR=0.24;
	BACKLIGHT=base*0.18;
}
