shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 paint : source_color=vec4(.19,.21,.23,1.);
uniform float bare_steel=0.;
varying vec3 local_m;
float hash31(vec3 p){p=fract(p*.1031);p+=dot(p,p.yzx+33.33);return fract((p.x+p.y)*p.z);}
float grit(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(mix(hash31(i),hash31(i+vec3(1,0,0)),f.x),mix(hash31(i+vec3(0,1,0)),hash31(i+vec3(1,1,0)),f.x),f.y),mix(mix(hash31(i+vec3(0,0,1)),hash31(i+vec3(1,0,1)),f.x),mix(hash31(i+vec3(0,1,1)),hash31(i+vec3(1,1,1)),f.x),f.y),f.z);}
void vertex(){local_m=VERTEX;}
void fragment(){
 vec3 p=local_m*1760.;
 float visible=1.-smoothstep(.45,2.,max(length(dFdx(p)),length(dFdy(p))));
 float grain=mix(.5,grit(p),visible);
 // The small powder-coat grain fades to a uniform finish at a distance.
 // Matte paint is dielectric; machined edges and fasteners are steel.
 ALBEDO=paint.rgb*COLOR.r*(.94+.12*grain);
 METALLIC=mix(.08,.86,bare_steel);
 ROUGHNESS=mix(.55,.34,bare_steel)+.08*(grain-.5);
 SPECULAR=.45;
}
