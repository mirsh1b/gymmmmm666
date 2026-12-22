shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D groom_field : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint_gain=vec3(1.);
varying vec3 scalp;
void vertex(){scalp=VERTEX-vec3(0.,1.694,-.048);}
void fragment(){
	// Strand directions turn around the crown; a tile of nonperiodic
	// varying-length hairs replaces the earlier constant-width ridges.
	float u=scalp.x+.32*scalp.z+.010*sin(scalp.y*41.+scalp.z*22.)+.0036*sin(scalp.z*58.-scalp.x*12.);
	float v=scalp.y*.65-scalp.z*.79+.12*scalp.x;
	float primary=texture(groom_field,vec2(u*13.8,v*10.0)).b;
	float flyaway=texture(groom_field,vec2((u+.13*v)*21.,v*9.1)+vec2(.31,.17)).b;
	float fiber=.75*primary+.25*flyaway;
	vec3 baked=pow(max(COLOR.rgb,vec3(.001)),vec3(2.2));
	vec3 pigment=baked*tint_gain;
	ALBEDO=pigment*(.47+fiber*1.12)+vec3(.002,.0016,.0011)*fiber;
	ROUGHNESS=.71+(fiber-.50)*.18;SPECULAR=.18;
}
