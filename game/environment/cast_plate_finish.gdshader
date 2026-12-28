shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 coating : source_color = vec4(.49,.27,.12,1.);
uniform vec4 bright_insert : source_color = vec4(.77,.79,.79,1.);
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 casting_m;
void vertex(){casting_m=VERTEX;}
void fragment(){
	// Real local metres: grains travel WITH the disc on a bar, belt or peg.
	// Rubber compound is not metallic; only the separately machined steel
	// centre should reflect. Existing raised/inset surfaces remain unchanged.
	float steel=UV.x,edge=UV.y;
	vec2 uv=casting_m.xz*5.3+casting_m.y*vec2(4.1,7.3);
	vec4 grain=texture(micro,uv);
	float radial=length(casting_m.xz);
	float mm=radial*1000.;
	// A muted lathe mark on the hub and a wider mould parting texture on the
	// black edge. Never force sub-pixel machined rings at distant cameras.
	float period=mix(2.4,.51,steel);
	float band=sin(mm*6.2831853/period)*(1.-smoothstep(.20,.70,fwidth(mm)/period));
	float pebble=grain.a-.5;
	float worn_edge=edge*(.10+.18*grain.b);
	vec3 rubber=coating.rgb*(1.+.25*pebble)*(1.-edge*.37);
	rubber=mix(rubber,vec3(dot(rubber,vec3(.2126,.7152,.0722))),worn_edge);
	ALBEDO=mix(rubber,bright_insert.rgb*(1.+.025*band),steel);
	METALLIC=mix(.005,.88,steel);
	ROUGHNESS=mix(clamp(.76+.13*pebble-edge*.075+.02*band,.55,.88),.275+.035*band,steel);
	SPECULAR=mix(.37,.52,steel);
}
