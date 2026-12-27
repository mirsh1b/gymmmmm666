shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Each far deciduous tree has four separate, physically spaced foliage/wood
// slices. The 16 captured azimuths are real projections of the same CC0 scan.
uniform sampler2D pigment:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D object_normals:filter_linear_mipmap_anisotropic,repeat_disable;
uniform int kind=1;uniform float detail=1.;uniform float wetness=-1.;uniform float weather=0.;uniform float night=0.;
#include "res://environment/wind_field.gdshaderinc"
varying vec2 tile_origin;
varying float height_scan;
varying mat3 local_to_view;
void vertex(){
	vec3 camera_delta=MAIN_CAM_INV_VIEW_MATRIX[3].xyz-MODEL_MATRIX[3].xyz;
	vec2 aim=vec2(dot(camera_delta,normalize(MODEL_MATRIX[0].xyz)),dot(camera_delta,normalize(MODEL_MATRIX[2].xyz)));
	float view_index=mod(floor(atan(aim.x,aim.y)*(16.0/TAU)+0.5)+16.,16.);
	float angle=view_index*(TAU/16.);float c=cos(angle),s=sin(angle);
	float tile=view_index*4.+floor(UV2.x+.5);
	tile_origin=vec2(mod(tile,8.),floor(tile/8.))/8.;
	VERTEX.xz=vec2(c*VERTEX.x+s*VERTEX.z,-s*VERTEX.x+c*VERTEX.z);
	height_scan=VERTEX.y;
	vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	VERTEX+=world_bend_to_local(MODEL_MATRIX,garden_wind(wp.xz,TIME)*smoothstep(1.05,4.52,VERTEX.y)*.10*detail);
	local_to_view=mat3(VIEW_MATRIX)*MODEL_NORMAL_MATRIX;
}
void fragment(){
	vec2 uv=tile_origin+clamp(UV,vec2(.5/224.),vec2(1.-.5/224.))/8.;
	vec4 rgba=texture(pigment,uv);
	vec3 normal=texture(object_normals,uv).rgb*2.-1.;
	float wet=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
	vec3 col=rgba.rgb*mix(1.,.79,wet);
	if(abs(weather-2.)<.5)col=mix(col,vec3(.58,.65,.66),.42*smoothstep(2.1,4.2,height_scan));
	// The baked NORMAL is object-space, not a second sRGB color and not a flat card normal.
	NORMAL=normalize(local_to_view*normal);
	ALBEDO=col;ROUGHNESS=mix(.78,.56,wet);SPECULAR=.25;BACKLIGHT=col*.21;
	ALPHA=rgba.a;ALPHA_SCISSOR_THRESHOLD=.23;
}
