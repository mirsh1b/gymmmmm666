shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float nominal_kg=2.;
uniform float radius_m=.1;
uniform float width_m=.10;
varying vec3 casting_m;
void vertex(){casting_m=VERTEX;}
void fragment(){
 float heavy=smoothstep(8.,40.,nominal_kg);
 vec4 grain=texture(micro,casting_m.xz*6.0+casting_m.y*vec2(4.,7.));
 float rough=grain.a-.5;
 float r=length(casting_m.xz)/max(radius_m,.001);
 float shoulder=smoothstep(.72,.93,r);
 float end=smoothstep(.40,.47,abs(casting_m.y)/max(width_m,.001));
 float witness=1.-smoothstep(.009,.025+fwidth(r),abs(r-.82));
 vec3 base=COLOR.rgb*(1.+rough*.32);
 vec3 edge=mix(base,vec3(.18,.20,.21),.34);
 ALBEDO=mix(base,edge,heavy*shoulder*.5)+vec3(.035)*heavy*end*witness;
 METALLIC=.03+.24*heavy*shoulder;
 ROUGHNESS=clamp(.65+.16*rough-.09*heavy*shoulder,.42,.86);
 SPECULAR=.42+.06*heavy;
}
