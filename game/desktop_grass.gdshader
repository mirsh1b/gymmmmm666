shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://environment/wind_field.gdshaderinc"
uniform float weather=0.0;
varying float blade_height;
void vertex() {
	blade_height=UV.y;
	vec3 center=(MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
	vec2 force=garden_wind(center.xz,TIME);
	VERTEX+=world_bend_to_local(MODEL_MATRIX,force*0.092*blade_height*blade_height);
}
void fragment() {
	vec3 base=COLOR.rgb*mix(0.48,1.18,smoothstep(0.0,1.0,blade_height));
	if (weather>0.5 && weather<1.5) base*=0.77;
	if (weather>1.5) base=mix(base,vec3(0.77,0.84,0.89),0.53+0.31*blade_height);
	ALBEDO=base;
	ROUGHNESS=weather>0.5 && weather<1.5?0.65:0.91;
	SPECULAR=0.24;
	BACKLIGHT=base*0.18;
}
