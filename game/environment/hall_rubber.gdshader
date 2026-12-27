shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D compound_pack : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 rubber_base : source_color=vec4(.290,.295,.286,1.);
uniform vec4 fleck_color : source_color=vec4(.474,.467,.431,1.);
#include "res://environment/hall_rubber.gdshaderinc"
varying vec2 world_floor_m;
varying float top_face;
void vertex() {
	world_floor_m=(MODEL_MATRIX*vec4(VERTEX,1.)).xz+vec2(9.,20.);
	top_face=max(NORMAL.y,0.);
}
void fragment() {
	vec3 base;float rough;vec2 slope;
	hall_finish(world_floor_m,dFdx(world_floor_m),dFdy(world_floor_m),rubber_base.rgb,fleck_color.rgb,compound_pack,base,rough,slope);
	ALBEDO=mix(rubber_base.rgb*.83,base,top_face);
	ROUGHNESS=mix(.89,rough,top_face);
	SPECULAR=.40;METALLIC=0.;
	// The horizontal sheet is opaque, matte and lives entirely under the roof.
	vec3 world_n=normalize(vec3(-slope.x,1.,-slope.y));
	NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(world_n,0.)).xyz,top_face));
}
