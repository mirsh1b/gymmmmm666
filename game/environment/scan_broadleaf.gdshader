shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D pigment:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D relief:hint_normal,filter_linear_mipmap_anisotropic,repeat_disable;
uniform bool leaves=false;uniform int kind=0;
uniform float detail=1.;uniform float wetness=-1.;uniform float weather=0.;uniform float night=0.;
#include "res://environment/wind_field.gdshaderinc"
varying float height_scan;
void vertex(){
	height_scan=VERTEX.y;
	vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float tip=smoothstep(1.05,4.52,VERTEX.y);
	VERTEX+=world_bend_to_local(MODEL_MATRIX,garden_wind(wp.xz,TIME)*tip*.10*detail);
}
void fragment(){
	vec4 pigment_sample=texture(pigment,UV);
	float wet=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
	vec3 col=pigment_sample.rgb*mix(1.,.79,wet);
	if(leaves)col*=.91;
	if(abs(weather-2.)<.5&&leaves)col=mix(col,vec3(.58,.65,.66),.42*smoothstep(2.1,4.2,height_scan));
	ALBEDO=col;ROUGHNESS=leaves?mix(.74,.53,wet):mix(.87,.64,wet);
	SPECULAR=leaves?.3:.25;NORMAL_MAP=texture(relief,UV).rgb;NORMAL_MAP_DEPTH=leaves?.49:.66;
	if(leaves){ALPHA=pigment_sample.a;ALPHA_SCISSOR_THRESHOLD=.23;BACKLIGHT=col*.18;}
	else{ALPHA=1.;ALPHA_SCISSOR_THRESHOLD=.23;}
}
