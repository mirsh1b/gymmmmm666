shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D skin_colour : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D soft_colour : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D norm_map : hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap,repeat_enable;
uniform sampler2D veins : filter_linear_mipmap,repeat_enable;
uniform sampler2D region_relief : filter_linear_mipmap,repeat_enable;
uniform float abdominal_detail = 0.65;
uniform vec3 tone=vec3(1.0);
uniform int detail_level=2;
uniform float local_detail = 0.6;
uniform float vascularity = 0.30;
void fragment() {
 float reduction=max(clamp(UV2.x,0.,1.)*(1.-local_detail),texture(region_relief,UV).r*(1.-abdominal_detail));
 vec3 a=mix(texture(skin_colour,UV).rgb,texture(soft_colour,UV).rgb,reduction);
 ALBEDO=a*tone*mix(vec3(1.),vec3(.94,.52,.52),clamp(UV2.y,0.,.36))*mix(vec3(1.),vec3(.68,.89,.83),texture(veins,UV).r*vascularity*.28);
 vec3 orm=texture(orm_map,UV).rgb;
 ROUGHNESS=clamp(orm.g,.37,.87);
 AO=orm.r; METALLIC=0.;
 vec3 n=detail_level>0 ? texture(norm_map,UV).xyz*2.-1. : vec3(0.,0.,1.);
 float du=1./1024.;
 vec2 slope=vec2(texture(veins,UV-vec2(du,0)).r-texture(veins,UV+vec2(du,0)).r,texture(veins,UV-vec2(0,du)).r-texture(veins,UV+vec2(0,du)).r);
 n.xy=n.xy*(1.-reduction)+slope*(detail_level>=2?.72:0.)*vascularity;
 NORMAL_MAP=normalize(n)*.5+.5;
}
