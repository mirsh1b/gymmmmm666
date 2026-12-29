shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://environment/wind_field.gdshaderinc"
uniform float weather=0.0;
uniform float wetness : hint_range(-1.,1.) = -1.;
varying float blade_height;
void vertex() {
	blade_height=UV.y;
	vec3 center=(MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
	vec2 force=garden_wind(center.xz,TIME);
	VERTEX+=world_bend_to_local(MODEL_MATRIX,force*0.092*blade_height*blade_height);
}
void fragment() {
	vec3 blade=COLOR.rgb;
	// MultiMesh COLOR contains authored sRGB tints. Interpret them
	// correctly in the linear Forward+ renderer (no bright plastic grass).
	if(!OUTPUT_IS_SRGB)blade=mix(blade/12.92,pow((blade+vec3(.055))/1.055,vec3(2.4)),step(vec3(.04045),blade));
	vec3 base=blade*mix(0.48,1.18,smoothstep(0.0,1.0,blade_height));
	float damp=wetness<0.?float(abs(weather-1.)<.5):wetness;
	base*=mix(1.,.77,damp);
	if (abs(weather-2.0)<0.5) base=mix(base,vec3(0.77,0.84,0.89),0.53+0.31*blade_height);
	ALBEDO=base;
	ROUGHNESS=mix(.91,.65,damp);
	SPECULAR=0.24;
	BACKLIGHT=base*0.18;
}
