shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 coating : source_color = vec4(.49,.27,.12,1.);
uniform vec4 bright_insert : source_color = vec4(.77,.79,.79,1.);
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D maker_mark:repeat_disable,filter_linear_mipmap_anisotropic;
uniform float radius_m=.225;
uniform float nominal_kg=0.;
uniform bool bumper_style=false;
uniform vec2 maker_fit=vec2(.5,1.);
uniform bool pendant_axis=false;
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
	float heavy=smoothstep(5.,30.,nominal_kg);
	float worn_edge=edge*(.10+.18*grain.b);
	vec3 rubber=coating.rgb*(1.+.25*pebble)*(1.-edge*.37);
	rubber=mix(rubber,vec3(dot(rubber,vec3(.2126,.7152,.0722))),worn_edge);
	// Own factory enamel stamp sits on the unused opposite land from the
	// physical kilogram letters, upright from either side (also on the belt).
	float face=sign(casting_m.y);
	vec2 projected=(pendant_axis?vec2(face*casting_m.x,casting_m.z):vec2(face*casting_m.z,-casting_m.x))/radius_m;
	vec2 mark_uv=(projected-vec2(0.,maker_fit.x))/(vec2(.72,.15)*maker_fit.y)+vec2(.5);
	float printed=texture(maker_mark,mark_uv).a*(1.-steel)*(1.-edge);
	// A pressed annular witness line on the outer face appears only near
	// the otherwise unmarked side shoulders. Preserve the genuine bevel.
	float rr=radial/radius_m;
	float f=max(.0005,fwidth(rr));
	float rails=(1.-smoothstep(.006,.006+f,abs(rr-.881)))*smoothstep(.64,.83,abs(projected.x));
	vec3 ink=mix(vec3(.58,.58,.52),vec3(.023,.026,.023),smoothstep(.17,.37,dot(coating.rgb,vec3(.2126,.7152,.0722))));
	vec3 molded=mix(rubber,ink,.68*printed+.22*rails);
	// Enamel-covered iron remains matte in the recessed face. The raised,
	// heavy rim reads as cast metal through controlled edge sheen, not plastic.
	float rim=heavy*(1.-steel)*smoothstep(.76,.88,rr)*(bumper_style?0.:1.);
	// Full-size training bumpers keep their thick outer rubber wall matte.
	float rubber_edge=bumper_style?smoothstep(.90,.995,rr):0.;
	molded=mix(molded,molded*.54,rubber_edge*.65);
	vec3 iron_rim=mix(molded*.67,vec3(.30,.32,.32),.34+.16*grain.b);
	ALBEDO=mix(mix(molded,iron_rim,rim*.6),bright_insert.rgb*(1.+.025*band),steel);
	METALLIC=mix(.015+.28*rim,.88,steel);
	ROUGHNESS=mix(clamp(.76+.13*pebble-edge*.075+.02*band-.14*rim,.45,.88),.275+.035*band,steel);
	SPECULAR=mix(.37+.10*rim,.52,steel);
}
