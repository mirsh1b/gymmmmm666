shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D spray : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int kind=1;
uniform float detail=1.0;
uniform float wetness=-1.0;
uniform float weather=0.0;
uniform float night=0.0;
#include "res://environment/wind_field.gdshaderinc"
varying float crown_y;
void vertex(){
	crown_y=VERTEX.y;
	vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float tip=pow(1.-UV.y,1.7);
	VERTEX+=world_bend_to_local(MODEL_MATRIX,garden_wind(wp.xz,TIME)*(.032+.053*tip)*detail);
}
void fragment(){
	vec4 leaf=texture(spray,UV);
	ALPHA=leaf.a; ALPHA_SCISSOR_THRESHOLD=.32;
	float wet=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
	float up=smoothstep(-.45,.42,crown_y);
	vec3 pigment=leaf.rgb*mix(.81,1.07,up)*(vec3(.86)+.24*COLOR.rgb);
	pigment*=mix(1.,.83,wet);
	if(abs(weather-2.)<.5){pigment=mix(pigment,vec3(.55,.63,.66),.48*up);}
	ALBEDO=pigment;ROUGHNESS=mix(.77,.53,wet);SPECULAR=.30;
	BACKLIGHT=pigment*.22;METALLIC=0.;
}
