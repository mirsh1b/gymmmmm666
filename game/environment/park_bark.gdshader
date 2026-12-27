shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D pigment : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform int kind=12;uniform float detail=1.;uniform float wetness=-1.;uniform float weather=0.;uniform float night=0.;
varying vec2 tile;varying float world_y;
void vertex(){
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float arc=length(MODEL_MATRIX[0].xyz)*3.14159;
	tile=vec2(UV.x*max(.55,arc/.83),VERTEX.y*length(MODEL_MATRIX[1].xyz)/.83)+vec2(dot(MODEL_MATRIX[3].xz,vec2(.31,.13)),0.);
	world_y=p.y;
}
void fragment(){
	vec3 col=texture(pigment,tile).rgb;
	vec3 pack=texture(micro,tile).rgb;
	float damp=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
	float base_contact=1.-smoothstep(.0,.49,world_y);
	ALBEDO=col*mix(1.,.72,damp)*mix(1.,.75,base_contact);
	ROUGHNESS=mix(max(.67,pack.b),.57,damp*.64);
	NORMAL_MAP=vec3(pack.rg,1.);NORMAL_MAP_DEPTH=detail*.78;
	METALLIC=0.;SPECULAR=.31;
}
