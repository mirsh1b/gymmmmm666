shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// A closed pane is a 28 mm BoxMesh. Draw only the visible side from either
// interior or exterior; otherwise both faces add a broad, milk-like veil.
// A single effective Fresnel term represents the two air/glass interfaces.
// The result is a raster approximation, not ray-traced refraction/Lambert fog.
uniform float detail = 1.0;
uniform float weather = 0.0;
uniform float wetness : hint_range(-1.,1.) = -1.;
uniform float night = 0.0;
uniform float face_reflectance : hint_range(.02,.15) = .076;
uniform float grazing_reflectance : hint_range(.20,.80) = .58;
varying vec3 world_pos;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 float cosine=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
 float fresnel=pow(1.-cosine,5.);
 float damp=wetness<0.?float(abs(weather-1.)<.5):clamp(wetness,0.,1.);
 float streak=0.;
 if(damp>0. && detail>.4){
  streak=.016*damp*smoothstep(.94,1.,sin((world_pos.x+world_pos.z)*29.+sin(world_pos.y*1.6)));
 }
 // Clear neutral glass at normal incidence. The broad highlight appears at
 // grazing angles and in specular light, not as a painted turquoise surface.
 ALBEDO=mix(vec3(.145,.169,.162),vec3(.27,.29,.28),fresnel*.42);
 ROUGHNESS=mix(.135,.095,damp);METALLIC=0.;SPECULAR=.50;
 float reflection=mix(face_reflectance,grazing_reflectance,fresnel);
 ALPHA=clamp(reflection+streak+night*.008,.03,.64);
}
