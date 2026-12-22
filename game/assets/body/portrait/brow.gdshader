shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D groom_field : filter_linear_mipmap,repeat_disable;
uniform vec4 brow_tint : source_color=vec4(.22,.15,.11,1.);
void fragment(){
	vec3 map=texture(groom_field,UV).rgb;
	float hair=mix(map.r,map.g,step(.5,COLOR.b));
	ALBEDO=brow_tint.rgb*(.58+.42*hair);
	ROUGHNESS=.79;SPECULAR=.17;
	ALPHA=mix(hair,sqrt(hair),.31)*.99;
}
