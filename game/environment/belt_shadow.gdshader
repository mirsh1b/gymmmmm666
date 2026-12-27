shader_type spatial;
render_mode unshaded,cull_disabled,shadows_disabled;
#include "res://environment/wind_field.gdshaderinc"
void vertex(){
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	VERTEX+=world_bend_to_local(MODEL_MATRIX,garden_wind(p.xz,TIME)*smoothstep(1.05,4.52,VERTEX.y)*.10);
}
void fragment(){ALBEDO=vec3(.2);}
