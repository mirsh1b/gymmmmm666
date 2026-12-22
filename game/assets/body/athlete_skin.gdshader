shader_type spatial;
// SSS uses the high-end desktop pipeline; low presets retain opaque skin.
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
render_mode cull_back, diffuse_burley, specular_schlick_ggx, sss_mode_skin;
#else
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#endif

// Detail stays attached to the original anatomical surface during skinning.
// UV/UV2 are custom rest-space coordinates and local growth, not world space.
uniform int detail_level : hint_range(0,3) = 2;
uniform bool veins_enabled = true;
uniform float pump : hint_range(0.0,1.0) = 0.0;
uniform vec3 skin_filter = vec3(1.0);
uniform float body_fat = 14.0;
uniform vec2 core_definition = vec2(0.0); // permanently trained rectus / obliques, with adipose cover
// Surface contour only; does not change training stats or collision shapes.
uniform float relief_strength : hint_range(0.0,1.0) = 1.0;
// Production muscle relief; clay remains an optional inspection material.
uniform float muscle_scale : hint_range(0.5,2.0) = 1.55;
uniform bool clay_preview = false;
// A/B review can disable only the additional abdominal sculpt, not the physique.
uniform bool core_refinement = true;
// Additional regional definition, independently switchable for visual A/B.
uniform bool sculpt_polish = true;
uniform float sweat = 0.0;
uniform vec4 shape_traits=vec4(1.0,0.42,1.0,1.0);
uniform vec4 muscle_traits=vec4(1.0);
uniform vec4 joint_bends=vec4(0.0);
// Original seamless linear-data PBR maps. Pigment is relative reflectance;
// surface RGB = roughness, micro-AO, relative tissue thickness.
uniform sampler2D skin_pigment_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skin_normal_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skin_surface_map : filter_linear_mipmap_anisotropic, repeat_enable;
// Keep sampler hints identical across skin_sample() calls; Godot requires
// matching sampler state when a sampler2D is passed through a function.
uniform sampler2D skin_microdetail_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 muscle_0 = vec4(0.0);
uniform vec4 muscle_1 = vec4(0.0);
uniform vec4 muscle_2 = vec4(0.0);
uniform vec4 muscle_3 = vec4(0.0);
uniform vec4 activation_0 = vec4(0.0);
uniform vec4 activation_1 = vec4(0.0);
uniform vec4 activation_2 = vec4(0.0);
uniform vec4 activation_3 = vec4(0.0);
uniform vec4 tissue_l0 = vec4(0.0);
uniform vec4 tissue_r0 = vec4(0.0);
uniform vec4 tissue_l1 = vec4(0.0);
uniform vec4 tissue_r1 = vec4(0.0);
uniform vec4 tissue_l2 = vec4(0.0);
uniform vec4 tissue_r2 = vec4(0.0);
uniform vec4 tissue_l3 = vec4(0.0);
uniform vec4 tissue_r3 = vec4(0.0);
uniform vec4 tissue_l4 = vec4(0.0);
uniform vec4 tissue_r4 = vec4(0.0);
uniform vec4 tissue_l5 = vec4(0.0);
uniform vec4 tissue_r5 = vec4(0.0);
uniform vec4 tissue_l6 = vec4(0.0);
uniform vec4 tissue_r6 = vec4(0.0);
uniform vec4 face_bruise = vec4(0.0);
uniform vec4 face_blood = vec4(0.0);
uniform bool injury_blood_visible = true;
uniform int beard_style=0;
uniform vec4 beard_color : source_color=vec4(0.20,0.12,0.08,1.0);
uniform bool pants = false;
uniform int pants_pattern = 0;
uniform vec4 pants_color : source_color = vec4(0.1,0.1,0.1,1.0);
// Neutral mesh has a jagged authored shorts boundary at y=0.969..1.003.
// Skin and shorts share this material, so neither surface owns the seam.
uniform float bottom_waist = 1.005;
uniform float shorts_hem = 0.687;
uniform float pants_hem = 0.085;
uniform float bottom_half_width = 0.30;
varying vec3 rest_point;
varying float local_growth;
varying float local_tension;
varying float skin_strain;
varying float local_fat;
// Skin ownership prevents a nearby limb's analytic field from deforming torso vertices.
varying vec4 muscle_owner; // torso, arm, thigh, shin

// Original region masks inspired by superficial anatomy; no atlas geometry.
// Smooth envelopes fade before tendons, skin/clothing boundaries and joints.
float region_bell(float x,float c,float w) {
	float q=(x-c)/w;
	return exp(-q*q);
}
vec2 limb_region(vec3 p,vec3 a,vec3 b,float radius) {
	vec3 axis=b-a;
	float t=dot(p-a,axis)/max(dot(axis,axis),0.00001);
	float d=length(p-a-axis*t);
	float envelope=smoothstep(0.06,0.23,t)*(1.0-smoothstep(0.76,0.96,t));
	return vec2(envelope*(1.0-smoothstep(radius,radius+0.035,d)),t);
}
// Rest-space beard masks preserve lips, nostrils, neck and eyes.
float beard_mask(vec3 p) {
	if (beard_style==0 || p.y<1.545 || p.y>1.685) return 0.0;
	float x=abs(p.x), y=p.y;
	float front=1.0-smoothstep(-0.113,-0.071,p.z);
	float center_front=1.0-smoothstep(-0.147,-0.125,p.z);
	float lip=1.0-(1.0-smoothstep(0.022,0.033,x))*region_bell(y,1.604,0.008);
	float upper=1.0-smoothstep(0.0038,0.0085,abs(y-(1.617-0.17*x)));
	upper*=center_front*(1.0-smoothstep(0.029,0.040,x))*smoothstep(0.001,0.006,x);
	float chin=region_bell(x,0.0,0.032)*smoothstep(1.551,1.568,y)*(1.0-smoothstep(1.593,1.601,y))*front;
	float neckline=smoothstep(1.548,1.567,y);
	float cheeks=1.0-smoothstep(-0.002,0.010,y-(1.598+0.48*x+3.0*x*x));
	float jaw=front*neckline*cheeks*lip;
	float sideburn=smoothstep(0.049,0.063,x)*smoothstep(1.601,1.623,y)*(1.0-smoothstep(1.658,1.677,y))*front;
	float strap=jaw*(1.0-smoothstep(0.009,0.020,y-(1.57+0.46*x)));
	if (beard_style==1) return max(max(jaw,upper),sideburn)*0.55;
	if (beard_style==2) return upper;
	if (beard_style==3) return max(upper,max(chin,region_bell(x,0.029,0.009)*region_bell(y,1.597,0.020)*front))*lip;
	if (beard_style==4 || beard_style==5 || beard_style==9) return max(max(jaw,upper),sideburn)*lip;
	if (beard_style==6) return max(strap,sideburn)*lip;
	if (beard_style==8) return max(upper,max(chin*(1.0-smoothstep(0.019,0.032,x)),strap*(1.0-smoothstep(0.035,0.058,x))))*lip;
	return max(chin,upper)*lip;
}
// Rest-space convex muscle fields. Lengthwise envelopes and angular
// sections avoid drawing straight stripes across unrelated tissue.
// All distances are metres on the original anatomical surface.
float contour_development(float size,float growth) {
	return smoothstep(0.0018,0.018,size)*(0.65+0.35*smoothstep(0.12,1.2,growth));
}
float contour_lobe(vec2 radial,vec2 direction,float sharpness) {
	return pow(max(0.0,dot(radial,normalize(direction))),sharpness);
}
vec3 contour_limb(vec3 p,vec3 a,vec3 b,float radius) {
	vec3 axis=normalize(b-a);
	float t=dot(p-a,axis)/length(b-a);
	vec3 radial=p-a-axis*dot(p-a,axis);
	vec3 f=normalize(vec3(0.0,0.0,-1.0)-axis*dot(axis,vec3(0.0,0.0,-1.0)));
	vec3 side=normalize(cross(axis,f));
	vec2 angular=vec2(dot(radial,f),dot(radial,side))/max(length(radial),0.0001);
	float taper=smoothstep(0.06,0.23,t)*(1.0-smoothstep(0.76,0.96,t));
	taper*=smoothstep(0.012,0.028,length(radial))*(1.0-smoothstep(radius,radius+0.032,length(radial)));
	return vec3(angular,taper);
}
float contour_length(vec3 p,vec3 a,vec3 b) {
	return dot(p-a,b-a)/max(dot(b-a,b-a),0.00001);
}
// The rest waist is only 10–12 cm from the midline. Follow its taper
// instead of centering the obliques outside the actual abdominal wall.
// Both the vertex offsets and the lighting gradients use this same field.
float core_sculpt_delta(vec3 p,float growth,float ownership) {
	if (!core_refinement || p.y<=0.995 || p.y>=1.30 || ownership<=0.0 || p.z>=0.036 || body_fat>=27.0) {
		return 0.0;
	}
	float x=abs(p.x), y=p.y, z=p.z;
	float maturity=0.65+0.35*smoothstep(0.10,1.10,growth);
	float lean=1.0-smoothstep(10.0,27.0,body_fat);
	float gate=ownership*maturity*lean*smoothstep(0.995,1.045,y)*(1.0-smoothstep(1.235,1.30,y))*(1.0-smoothstep(0.145,0.19,x));
	float front=1.0-smoothstep(-0.094,-0.047,z);
	float flank=1.0-smoothstep(-0.030,0.036,z);
	// A person's rectus and external obliques progress separately. Never
	// infer definition from body mass alone, or stamp it on an untrained NPC.
	float abs_strength=core_definition.x*smoothstep(0.002,0.014,muscle_0.w*muscle_traits.w);
	float oblique_strength=core_definition.y*smoothstep(0.002,0.014,muscle_1.x*muscle_traits.w);
	float ay=1.10+(y-1.10)/max(shape_traits.x,0.7)+0.005*(smoothstep(-0.012,0.012,p.x)-0.5);
	float waist=region_bell(y,1.108,0.070);
	float half_width=0.076-0.013*waist+0.011*smoothstep(1.15,1.24,y);
	float u=x/half_width;
	float arch=ay-0.011*u*(1.7-u);
	// Three paired lobes above the navel, tapering into a softer lower
	// section. Slightly arched intersections end at the linea semilunaris.
	float rows=0.24*region_bell(arch,1.034,0.033)+0.80*region_bell(arch,1.094,0.026)+region_bell(arch,1.154,0.023)+0.86*region_bell(arch,1.208,0.022);
	float bellies=rows*region_bell(u,0.51,0.44);
	float intersections=(0.42*region_bell(arch,1.063,0.013)+region_bell(arch,1.124,0.010)+0.86*region_bell(arch,1.181,0.010))*region_bell(u,0.54,0.49);
	float center=region_bell(x,0.0,0.009);
	float outer=region_bell(u,1.02,0.21);
	float rectus=front*abs_strength*(0.0055*bellies-0.0032*intersections-0.0025*center-0.0012*outer);
	// Slips wrap from the lower ribs down and inward. Unlike a constant-X
	// stripe this stays on the flank as the front and back surfaces turn.
	float side=region_bell(x,half_width+0.025,0.028)*flank;
	float axis=y-0.91*(x-0.096)-0.30*(z+0.069);
	float slips=0.5*region_bell(axis,1.061,0.047)+region_bell(axis,1.134,0.036)+0.82*region_bell(axis,1.197,0.024);
	float grooves=0.42*region_bell(axis,1.088,0.013)+region_bell(axis,1.169,0.011)+0.68*region_bell(axis,1.225,0.012);
	float lower_v=region_bell(x,0.075+0.87*(y-1.047),0.014)*region_bell(y,1.063,0.049)*front;
	float oblique=oblique_strength*(side*(0.0025*slips-0.0014*grooves)-0.0007*lower_v);
	return clamp((rectus+oblique)*gate,-0.0065,0.009);
}

float anatomical_relief(vec3 source,float growth,float tension) {
	vec3 p=vec3(abs(source.x),source.y,source.z);
	float x=p.x,y=p.y,z=p.z;
	float front=1.0-smoothstep(-0.075,-0.012,z);
	// Give posterior skin enough influence for the scapular and latissimus planes.
	float rear=smoothstep(0.004,0.055,z);
	float trunk=(1.0-smoothstep(0.18,0.25,x))*muscle_owner.x;
	float right=smoothstep(-0.012,0.012,source.x);
	float pec=contour_development(muscle_0.x*muscle_traits.w,growth);
	float lat=contour_development(muscle_0.y*muscle_traits.w,growth);
	float trap=contour_development(muscle_0.z*muscle_traits.x,growth);
	float abs_dev=core_definition.x*contour_development(muscle_0.w*muscle_traits.w,growth);
	float oblique=core_definition.y*contour_development(muscle_1.x*muscle_traits.w,growth);
	float delt=contour_development(mix(muscle_2.y,muscle_2.z,right)*muscle_traits.x,growth);
	float bi=contour_development(mix(muscle_2.w,muscle_3.x,right)*muscle_traits.y,growth);
	float tri=contour_development(mix(muscle_3.y,muscle_3.z,right)*muscle_traits.y,growth);
	float fore=contour_development(muscle_3.w*muscle_traits.y,growth);
	float quad=contour_development(muscle_1.z*muscle_traits.z,growth);
	float ham=contour_development(muscle_1.w*muscle_traits.z,growth);
	float calf=contour_development(muscle_2.x*muscle_traits.z,growth);
	float glute=contour_development(muscle_1.y*muscle_traits.z,growth);
	float lean=1.0-0.90*smoothstep(9.0,28.0,body_fat);
	float tone=lean*(0.88+0.12*clamp(tension,0.0,1.0));
	// Chest: broad sternal belly, clavicular head, and rounded inferior
	// border. The furrow is a narrow negative displacement, not pigment.
	float chest=front*trunk*(1.0-smoothstep(0.145,0.225,x))*smoothstep(1.235,1.275,y)*(1.0-smoothstep(1.43,1.48,y));
	float px=x/max(shape_traits.z,0.75);
	float pec_lower=region_bell(px,0.101,0.076)*region_bell(y,1.305+0.15*px,0.060);
	float pec_upper=region_bell(px,0.114,0.081)*region_bell(y,1.393-0.20*px,0.036);
	float pec_edge=region_bell(y,1.250+0.25*px+0.11*px*px,0.011)*region_bell(px,0.105,0.084);
	float sternum=region_bell(x,0.0,0.013)*region_bell(y,1.335,0.082);
	float pec_clavicular=region_bell(px,0.116,0.075)*region_bell(y,1.410-0.17*px,0.034);
	float pec_sternal=region_bell(px,0.102,0.076)*region_bell(y,1.337+0.12*px,0.052);
	float pec_insertion=region_bell(px,0.187,0.024)*region_bell(y,1.300+0.16*px,0.043);
	float pec_active=clamp(activation_0.x,0.0,1.0);
	float value=pec*chest*(0.0086*pec_lower+0.0048*pec_upper+0.0022*pec_clavicular+0.0015*pec_sternal-0.0026*pec_edge-0.0027*sternum-0.0009*pec_insertion);
	value+=pec*chest*pec_active*(0.0015*pec_lower+0.0010*pec_clavicular-0.0007*pec_edge);
	// Abdomen: individualized height and mild left/right offsets.
	// Convex bellies fade toward the soft lower abdomen.
	float waist=smoothstep(0.985,1.022,y)*(1.0-smoothstep(1.214,1.256,y))*trunk;
	float ay=1.10+(y-1.10)/max(shape_traits.x,0.7)+0.004*(right-0.5);
	float abx=0.040-0.008*region_bell(y,1.108,0.070);
	float ab_radial=region_bell(x,abx,0.035);
	float ab_rows=region_bell(ay,1.041,0.024)*0.68+region_bell(ay,1.101,0.026)+region_bell(ay,1.162,0.025)+0.74*region_bell(ay,1.216,0.022);
	float ab_sep=region_bell(ay,1.071+0.08*x,0.012)+region_bell(ay,1.132+0.06*x,0.012)+0.8*region_bell(ay,1.190+0.09*x,0.013);
	float ab_lateral=region_bell(x,0.103+0.10*(y-1.10),0.010)*waist;
	value+=abs_dev*front*waist*(0.0059*ab_rows*ab_radial-0.0015*ab_sep*ab_radial-0.0020*region_bell(x,0.0,0.014)-0.0008*region_bell(x,0.112+0.13*(y-1.1),0.026)-0.0003*ab_lateral);
	value+=abs_dev*front*waist*clamp(activation_0.w,0.0,1.0)*0.0012*ab_rows*ab_radial;
	float side_wall=region_bell(x,0.139,0.044)*waist*(0.35+0.65*front);
	value+=oblique*side_wall*(0.0042*region_bell(y,1.075,0.080)-0.0015*front*region_bell(y+0.58*(x-0.11),1.145,0.017));
	float serratus=region_bell(x,0.169,0.035)*front*trunk;
	float serr_y=y+0.55*(x-0.15);
	float serr_digitations=region_bell(serr_y,1.174,0.016)+0.94*region_bell(serr_y,1.218,0.016)+0.82*region_bell(serr_y,1.260,0.015)+0.58*region_bell(serr_y,1.296,0.014);
	value+=max(oblique,lat*0.7)*serratus*0.0052*serr_digitations;
	// Back: upper/lower trapezius, scapular heads, lats and erector ridges.
	float back_gate=rear*trunk*smoothstep(0.98,1.055,y)*(1.0-smoothstep(1.46,1.51,y));
	float lat_belly=region_bell(x,0.137+0.18*(y-1.18),0.065)*region_bell(y,1.218,0.128);
	float lat_edge=region_bell(x,0.074+0.32*(y-1.08),0.014)*region_bell(y,1.23,0.115);
	float scapular=region_bell(x,0.112,0.061)*region_bell(y,1.365-0.21*x,0.047);
	float trap_belly=region_bell(x,0.066+0.23*(y-1.28),0.051)*region_bell(y,1.406,0.079);
	float erector=region_bell(x,0.038,0.027)*region_bell(y,1.127,0.138);
	float infraspinatus=region_bell(x,0.108,0.057)*region_bell(y,1.352-0.10*x,0.046);
	float teres_major=region_bell(x,0.160,0.036)*region_bell(y,1.255,0.064);
	float lower_trap=region_bell(x,0.052+0.18*(y-1.28),0.030)*region_bell(y,1.285,0.105);
	float rhomboid=region_bell(x,0.080,0.027)*region_bell(y,1.335,0.073);
	float lat_sweep=region_bell(x,0.157+0.12*(y-1.10),0.058)*region_bell(y,1.165,0.145);
	float spine_groove=region_bell(x,0.014,0.010)*region_bell(y,1.18,0.15);
	value+=back_gate*(lat*(0.0158*lat_belly+0.0032*lat_sweep-0.0038*lat_edge+0.0060*scapular+0.0038*teres_major)+trap*(0.0098*trap_belly+0.0080*erector+0.0038*infraspinatus+0.0030*lower_trap+0.0026*rhomboid-0.0040*region_bell(x,0.0,0.012)-0.0015*spine_groove));
	// Round deltoid heads wrap over the arm instead of sharing one cap.
	float cap=muscle_owner.y*region_bell(x,0.225,0.063)*region_bell(y,1.414,0.070)*(1.0-smoothstep(1.48,1.53,y));
	float delt_split=region_bell(z,-0.032,0.014)+0.8*region_bell(z,0.023,0.015);
	float delt_edge=region_bell(y,1.391-0.40*(x-0.20),0.022)*region_bell(x,0.235,0.051);
	float delt_front_head=region_bell(z,-0.064,0.030)*region_bell(y,1.421,0.050);
	float delt_side_head=region_bell(z,-0.004,0.036)*region_bell(y,1.408,0.055);
	float delt_rear_head=region_bell(z,0.054,0.032)*region_bell(y,1.389,0.054);
	float delt_active=clamp(mix(activation_2.y,activation_2.z,right),0.0,1.0);
	value+=delt*cap*(0.0095+0.0046*front+0.0039*rear+0.0020*delt_front_head+0.0023*delt_side_head+0.0020*delt_rear_head-0.0047*delt_split)-muscle_owner.y*delt*0.0025*delt_edge;
	value+=delt*cap*delt_active*(0.0011*(delt_front_head+delt_side_head+delt_rear_head)-0.0007*delt_split);
	// Bone-aligned lobes: biceps long/short, brachialis, triceps
	// long/lateral/medial and longitudinal forearm flexors/extensors.
	vec3 ua=vec3(0.1916,1.4251,-0.0218),ub=vec3(0.3618,1.2300,-0.0196),fa=vec3(0.4971,1.1013,-0.2106);
	vec3 upper=contour_limb(p,ua,ub,0.088);
	float ut=contour_length(p,ua,ub);
	float b1=contour_lobe(upper.xy,vec2(0.93,0.39),8.0)*region_bell(ut,0.48,0.32);
	float b2=contour_lobe(upper.xy,vec2(0.94,-0.34),8.0)*region_bell(ut,0.55,0.30);
	float tr1=contour_lobe(upper.xy,vec2(-0.90,0.44),5.0)*region_bell(ut,0.38,0.30);
	float tr2=contour_lobe(upper.xy,vec2(-0.76,-0.65),7.0)*region_bell(ut,0.48,0.28);
	float tr3=contour_lobe(upper.xy,vec2(-0.98,-0.12),8.0)*region_bell(ut,0.71,0.19);
	float brachialis=contour_lobe(upper.xy,vec2(0.72,0.70),7.0)*region_bell(ut,0.66,0.24);
	float biceps_groove=contour_lobe(upper.xy,vec2(0.98,0.02),18.0)*region_bell(ut,0.52,0.27);
	float triceps_groove=contour_lobe(upper.xy,vec2(-0.98,0.02),17.0)*region_bell(ut,0.49,0.29);
	float bi_active=clamp(mix(activation_2.w,activation_3.x,right),0.0,1.0);
	float tri_active=clamp(mix(activation_3.y,activation_3.z,right),0.0,1.0);
	float brachialis_belly=contour_lobe(upper.xy,vec2(0.72,0.70),7.0)*region_bell(ut,0.66,0.24);
	value+=upper.z*muscle_owner.y*(bi*(0.0127*b1+0.0107*b2+0.0052*contour_lobe(upper.xy,vec2(0.08,1.0),5.0)*region_bell(ut,0.68,0.22)+0.0034*brachialis_belly-0.0019*biceps_groove+bi_active*(0.0020*b1+0.0016*b2+0.0010*brachialis_belly-0.0010*biceps_groove))+tri*(0.0105*tr1+0.0114*tr2+0.0060*tr3-0.0018*triceps_groove+tri_active*(0.0017*tr1+0.0018*tr2+0.0010*tr3-0.0008*triceps_groove)));
	vec3 lower=contour_limb(p,ub,fa,0.067);
	float ft=contour_length(p,ub,fa);
	float brachioradialis=contour_lobe(lower.xy,vec2(0.86,0.52),7.0)*region_bell(ft,0.27,0.22);
	float flexor_belly=contour_lobe(lower.xy,vec2(0.68,-0.73),6.0)*region_bell(ft,0.42,0.27);
	float extensor_belly=contour_lobe(lower.xy,vec2(-0.70,0.70),6.0)*region_bell(ft,0.48,0.29);
	float forearm_groove=contour_lobe(lower.xy,vec2(0.02,1.0),15.0)*region_bell(ft,0.49,0.27);
	float fore_active=clamp(activation_3.w,0.0,1.0);
	value+=fore*lower.z*muscle_owner.y*(0.0074*contour_lobe(lower.xy,vec2(0.92,0.38),5.0)*region_bell(ft,0.37,0.31)+0.0058*flexor_belly+0.0054*extensor_belly+0.0062*brachioradialis-0.0022*forearm_groove+fore_active*(0.0013*flexor_belly+0.0011*extensor_belly+0.0010*brachioradialis-0.0007*forearm_groove));
	// Legs: separate vasti, rectus femoris and the two calf bellies.
	vec3 ha=vec3(0.1118,0.9503,0.0039),ka=vec3(0.1553,0.5165,-0.0313),aa=vec3(0.1999,0.0736,-0.0193);
	vec3 thigh=contour_limb(p,ha,ka,0.122);
	float qt=contour_length(p,ha,ka);
	float vastus_lateralis=contour_lobe(thigh.xy,vec2(1.0,0.0),7.0)*region_bell(qt,0.48,0.35);
	float rectus_femoris=contour_lobe(thigh.xy,vec2(0.62,0.78),6.0)*region_bell(qt,0.47,0.32);
	float vastus_medialis=contour_lobe(thigh.xy,vec2(0.65,-0.76),6.0)*region_bell(qt,0.66,0.27);
	float quad_separation=contour_lobe(thigh.xy,vec2(0.02,1.0),16.0)*region_bell(qt,0.50,0.31);
	float ham_lateral=contour_lobe(thigh.xy,vec2(-0.83,0.55),6.0)*region_bell(qt,0.43,0.32);
	float ham_medial=contour_lobe(thigh.xy,vec2(-0.83,-0.55),6.0)*region_bell(qt,0.49,0.34);
	float quad_active=clamp(activation_1.z,0.0,1.0);
	float ham_active=clamp(activation_1.w,0.0,1.0);
	value+=thigh.z*muscle_owner.z*(quad*(0.0111*vastus_lateralis+0.0103*rectus_femoris+0.0095*vastus_medialis-0.0020*quad_separation+quad_active*(0.0015*vastus_lateralis+0.0014*rectus_femoris+0.0012*vastus_medialis-0.0008*quad_separation))+ham*(0.0072*ham_lateral+0.0064*ham_medial+ham_active*(0.0011*ham_lateral+0.0010*ham_medial)));
	vec3 shin=contour_limb(p,ka,aa,0.090);
	float ct=contour_length(p,ka,aa);
	float gastro_medial=contour_lobe(shin.xy,vec2(-0.90,0.44),6.0)*region_bell(ct,0.31,0.27);
	float gastro_lateral=contour_lobe(shin.xy,vec2(-0.88,-0.47),6.0)*region_bell(ct,0.39,0.26);
	float soleus=contour_lobe(shin.xy,vec2(-0.48,0.88),5.0)*region_bell(ct,0.58,0.28);
	float calf_separation=contour_lobe(shin.xy,vec2(-1.0,0.0),16.0)*region_bell(ct,0.36,0.25);
	float calf_active=clamp(activation_2.x,0.0,1.0);
	value+=calf*shin.z*muscle_owner.w*(0.0120*gastro_medial+0.0102*gastro_lateral+0.0044*soleus-0.0019*calf_separation+calf_active*(0.0016*gastro_medial+0.0013*gastro_lateral+0.0008*soleus-0.0006*calf_separation));
	float glute_belly=region_bell(x,0.12,0.078)*region_bell(y,0.925,0.065);
	float glute_fold=region_bell(y,0.868+0.08*x,0.012)*region_bell(x,0.12,0.075);
	float glute_active=clamp(activation_1.y,0.0,1.0);
	value+=glute*rear*(0.0074*glute_belly-0.0016*glute_fold+glute_active*0.0010*glute_belly);
	// Shape contrast rather than more overall circumference. Every addition
	// uses its existing independent muscle channel, with smooth joint fades.
	if (sculpt_polish) {
		float mature=smoothstep(0.30,1.15,growth);
		float definition=1.0-smoothstep(10.0,26.0,body_fat);
		float pec_division=region_bell(y,1.365-0.15*px,0.013)*region_bell(px,0.138,0.054);
		float axilla=region_bell(px,0.176,0.018)*region_bell(y,1.338,0.046);
		float chest_detail=pec*chest*(0.0030*pec_clavicular+0.0020*pec_sternal-0.0024*pec_division-0.0022*axilla-0.0016*pec_edge);
		float back_division=region_bell(y,1.305+0.34*x,0.018)*region_bell(x,0.115,0.053);
		float back_detail=back_gate*(lat*(0.0035*teres_major+0.0030*lat_sweep-0.0032*lat_edge-0.0020*back_division)+trap*(0.0034*lower_trap+0.0028*rhomboid+0.0020*infraspinatus-0.0022*spine_groove));
		float shoulder_detail=delt*cap*(0.0030*(delt_front_head+delt_side_head+delt_rear_head)-0.0030*delt_split-0.0015);
		float arm_detail=muscle_owner.y*upper.z*(bi*(0.0025*b1+0.0024*b2+0.0020*brachialis-0.0024*biceps_groove)+tri*(0.0026*tr1+0.0027*tr2+0.0016*tr3-0.0028*triceps_groove));
		float fore_detail=fore*muscle_owner.y*lower.z*(0.0025*brachioradialis+0.0018*flexor_belly+0.0016*extensor_belly-0.0033*forearm_groove-0.0020*region_bell(ft,0.58,0.26));
		float quad_detail=muscle_owner.z*thigh.z*(quad*(0.0024*rectus_femoris+0.0026*vastus_medialis+0.0024*vastus_lateralis-0.0030*quad_separation)+ham*(0.0024*ham_lateral+0.0024*ham_medial-0.0026*contour_lobe(thigh.xy,vec2(-1.0,0.0),14.0)*region_bell(qt,0.50,0.31)));
		float tibial=contour_lobe(shin.xy,vec2(0.96,0.16),9.0)*region_bell(ct,0.52,0.29);
		float calf_detail=calf*muscle_owner.w*shin.z*(0.0025*gastro_medial+0.0023*gastro_lateral+0.0020*tibial+0.0018*soleus-0.0038*calf_separation-0.0020*region_bell(ct,0.63,0.27));
		// A trained local insertion can read even if the rest of the athlete
		// is still a beginner. This is separate from the existing abdominal
		// response: no new mark on the belly, no change to the fat envelope.
		float upper_development=max(max(pec*chest,max(lat,trap)*back_gate),max(delt*cap,max(bi,tri)*muscle_owner.y*upper.z));
		upper_development=max(upper_development,fore*muscle_owner.y*lower.z);
		float upper_lines=clamp(chest_detail+back_detail+shoulder_detail+arm_detail+fore_detail,-0.0065,0.008);
		// A developing bundle has a convex middle and recessed fascia on
		// BOTH sides. The split follows its actual insertion, never a texture
		// painted across the elbow, clavicle or insulated adipose layer.
		float pec_fold=pec*chest*(0.0030*pec_sternal-0.0039*pec_edge-0.0025*axilla);
		float dorsal=back_gate*(lat*(0.0052*teres_major-0.0034*back_division)+trap*(0.0050*rhomboid-0.0028*spine_groove));
		float cap_seam=delt*cap*(0.0031*delt_side_head-0.0040*delt_split);
		float distal_bi=region_bell(ut,0.70,0.108)*contour_lobe(upper.xy,vec2(0.82,0.56),10.0);
		float triceps_tendon=region_bell(ut,0.61,0.09)*contour_lobe(upper.xy,vec2(-1.0,0.0),9.0);
		float arm_insert=upper.z*muscle_owner.y*(bi*(0.0046*brachialis_belly-0.0026*distal_bi)+tri*(0.0036*tr2+0.0028*tr3-0.0049*triceps_tendon));
		float fore_insert=fore*lower.z*muscle_owner.y*(0.0041*brachioradialis+0.0024*extensor_belly-0.0031*forearm_groove);
		float local_gate=max(mature,upper_development)*definition;
		value+=(1.72*upper_lines+pec_fold+dorsal+cap_seam+arm_insert+fore_insert)*local_gate;
		value+=1.65*clamp(quad_detail+calf_detail,-0.006,0.007)*max(mature,max(quad*thigh.z,calf*shin.z))*definition;
	}
	float cover=1.0-smoothstep(10.0,26.0,body_fat);
	float trained_core=smoothstep(0.55,0.96,core_definition.x)*cover;
	float core=core_sculpt_delta(source,growth,muscle_owner.x)*(1.0+0.32*trained_core);
	return clamp(clamp(value*tone,-0.012,0.035)+core,-0.013,0.040);
}
// Signed rest-space garment mask. The 30 cm lateral gate includes every
// leg vertex but excludes hands (neutral hand x exceeds 0.51 m here).
float bottom_distance(vec3 p) {
	float hem = pants ? pants_hem : shorts_hem+0.010*smoothstep(0.120,0.185,abs(p.x));
	return min(min(bottom_waist-p.y,p.y-hem),bottom_half_width-abs(p.x));
}
void vertex() {
	rest_point = vec3(UV.x, UV.y, UV2.x);
	float trunk_weight=0.0;
	float arm_weight=0.0;
	float thigh_weight=0.0;
	float shin_weight=0.0;
	for (int i=0; i<4; i++) {
		uint bone=BONE_INDICES[i];
		float weight=BONE_WEIGHTS[i];
		if (bone==0u) { trunk_weight+=weight; }
		if (bone==2u || bone==3u || bone==8u || bone==9u) { arm_weight+=weight; }
		if (bone==5u || bone==11u) { thigh_weight+=weight; }
		if (bone==6u || bone==12u) { shin_weight+=weight; }
	}
	muscle_owner=vec4(smoothstep(0.35,0.85,trunk_weight),smoothstep(0.45,0.90,arm_weight),smoothstep(0.30,0.82,thigh_weight),smoothstep(0.30,0.82,shin_weight));
	local_growth = UV2.y;
	vec3 p=vec3(abs(rest_point.x),rest_point.y,rest_point.z);
	float x=p.x;
	float y=p.y;
	float z=p.z;
	float front=1.0-smoothstep(-0.06,0.015,z);
	float rear=smoothstep(-0.015,0.065,z);
	float torso=(1.0-smoothstep(0.18,0.26,x))*muscle_owner.x;
	float waist=smoothstep(0.98,1.04,y)*(1.0-smoothstep(1.19,1.25,y))*torso;
	float pec=region_bell(y,1.31,0.079)*region_bell(x,0.105*shape_traits.z,0.09*shape_traits.z)*(1.0-smoothstep(-0.075,-0.012,z))*torso*(1.0-smoothstep(0.145,0.225,x))*0.78;
	float lat=region_bell(y,1.25,0.12)*region_bell(x,0.15,0.08)*rear*torso;
	float trap=region_bell(y,1.43,0.07)*region_bell(x,0.095,0.075)*rear*muscle_owner.x;
	float abs_m=waist*region_bell(x,0.042,0.041)*front;
	float oblique=waist*region_bell(x,0.100,0.033)*(1.0-smoothstep(-0.055,0.027,z))*0.48;
	float thigh=region_bell(x,0.16,0.09)*smoothstep(0.53,0.59,y)*(1.0-smoothstep(0.72,0.80,y))*muscle_owner.z;
	float calf=region_bell(x,0.18,0.08)*region_bell(y,0.36,0.15)*smoothstep(0.13,0.23,y)*(1.0-smoothstep(0.47,0.53,y))*0.72*muscle_owner.w;
	float glute=region_bell(y,0.94,0.07)*region_bell(x,0.12,0.085)*rear*smoothstep(0.89,0.99,y);
	vec2 upper_region=limb_region(p,vec3(0.1916,1.4251,-0.0218),vec3(0.3618,1.23,-0.0196),0.085);
	float upper=upper_region.x*muscle_owner.y;
	float lower=limb_region(p,vec3(0.3618,1.23,-0.0196),vec3(0.4971,1.1013,-0.2106),0.066).x*muscle_owner.y;
	float delt=region_bell(x,0.23,0.065)*region_bell(y,1.40,0.075)*muscle_owner.y;
	float left=1.0-step(0.0,rest_point.x);
	float right=1.0-left;
	// Contraction shifts the belly toward its origin and narrows its
	// longitudinal envelope. The extra bulge compensates for shortening.
	float bi_tension=activation_2.w*left+activation_3.x*right;
	float bi_belly=upper*mix(1.0,region_bell(upper_region.y,shape_traits.y-0.045*bi_tension,0.27)*1.32,0.35+bi_tension*0.60);
	vec4 m0=vec4(pec,lat,trap,abs_m);
	vec4 m1=vec4(oblique,glute,thigh*front,thigh*rear);
	vec4 m2=vec4(calf,delt*left,delt*right,bi_belly*front*left);
	vec4 m3=vec4(bi_belly*front*right,upper*rear*left,upper*rear*right,lower);
	// Fascial transfer: muscle volumes deform the skin through fat/soft tissue.
	// Fat attenuates fine contours much more than total belly size.
	float fat_waist=waist*shape_traits.w;
	float fat_hip=glute*(2.0-shape_traits.w);
	local_fat=clamp((body_fat-9.0)/19.0*(0.62+0.38*(fat_waist+fat_hip)),0.0,1.0);
	local_tension=clamp(dot(activation_0,m0)+dot(activation_1,m1)+dot(activation_2,m2)+dot(activation_3,m3),0.0,1.0);
	float tissue_side=smoothstep(-0.022,0.022,rest_point.x);
	// Pose-space joint corrective shapes in rest-space, separately per limb.
	// Smoothly restore the outer contour and compress the crease side.
	float eb=mix(joint_bends.x,joint_bends.y,tissue_side);
	float kb=mix(joint_bends.z,joint_bends.w,tissue_side);
	float elbow=region_bell(y,1.23,0.041)*region_bell(x,0.362,0.065);
	float knee=region_bell(y,0.516,0.047)*region_bell(x,0.155,0.072);
	skin_strain=clamp(local_tension*0.65+elbow*eb*0.75+knee*kb*0.8,0.0,1.0);
	float exposed=1.0-smoothstep(1.50,1.56,y);
	// Keep muscle relief out of fabric and fade it near the true waistband.
	// Both adjacent material surfaces now deform identically at the seam.
	exposed*=smoothstep(0.0,0.035,-bottom_distance(rest_point));
	// Preserve every varying for fragment shading. Only displacement-only
	// work is skipped when its existing mask makes the final offset zero.
	if (exposed>0.0 && COLOR.a>0.0) {
		float volume=dot(muscle_0,m0)+dot(muscle_1,m1)+dot(muscle_2,m2)+dot(muscle_3,m3);
		if (sculpt_polish) {
			// The base mesh supplies circumference; keep forearm/calf relief directional.
			volume-=muscle_3.w*lower*0.34+muscle_2.x*calf*0.38;
		}
		// Independent fiber bellies: bilateral subregions blend continuously.
		// These are length/volume-driven tissue displacements, not growth stats.
		vec4 t0=mix(tissue_l0,tissue_r0,tissue_side);
		vec4 t1=mix(tissue_l1,tissue_r1,tissue_side);
		vec4 t2=mix(tissue_l2,tissue_r2,tissue_side);
		vec4 t3=mix(tissue_l3,tissue_r3,tissue_side);
		vec4 t4=mix(tissue_l4,tissue_r4,tissue_side);
		vec4 t5=mix(tissue_l5,tissue_r5,tissue_side);
		vec4 t6=mix(tissue_l6,tissue_r6,tissue_side);
		float pec_hi=smoothstep(1.28,1.38,y);
		float lat_hi=smoothstep(1.18,1.34,y);
		float trap_hi=smoothstep(1.36,1.46,y);
		float abs_hi=smoothstep(1.09,1.16,y);
		float quad_mid=region_bell(x,0.15,0.046);
		float calf_hi=smoothstep(0.28,0.42,y);
		float biceps_mid=region_bell(z,-0.045,0.035);
		float triceps_mid=region_bell(z,0.045,0.035);
		float delt_front=front*0.75;
		float delt_rear=rear*0.75;
		float serratus=region_bell(x,0.17,0.045)*region_bell(y,1.22,0.09)*front*muscle_owner.x;
		float tissue_volume=dot(t0,vec4(pec*pec_hi,pec*(1.0-pec_hi),lat*lat_hi,lat*(1.0-lat_hi)));
		tissue_volume+=dot(t1,vec4(trap*trap_hi,trap*(1.0-trap_hi),abs_m*abs_hi,abs_m*(1.0-abs_hi)));
		tissue_volume+=dot(t2,vec4(oblique,serratus,glute,thigh*front*quad_mid));
		tissue_volume+=dot(t3,vec4(thigh*front*(1.0-quad_mid),thigh*rear,calf*calf_hi,calf*(1.0-calf_hi)));
		tissue_volume+=dot(t4,vec4(delt*delt_front,delt*(1.0-delt_front-delt_rear),delt*delt_rear,bi_belly*front*biceps_mid));
		tissue_volume+=dot(t5,vec4(bi_belly*front*(1.0-biceps_mid)*0.7,upper*front*(1.0-biceps_mid)*0.3,upper*rear*triceps_mid,upper*rear*(1.0-triceps_mid)*0.65));
		tissue_volume+=dot(t6,vec4(upper*rear*(1.0-triceps_mid)*0.35,lower*front,lower*rear,0.0));
		float fascia=1.0-0.46*local_fat;
		volume+=clamp(tissue_volume,-0.012,0.024)*fascia;
		volume*=muscle_scale;
		float adipose=clamp((body_fat-14.0)/14.0,-0.36,1.0);
		float soft=adipose*(fat_waist*0.018+fat_hip*0.010+pec*0.004+thigh*0.008*(2.0-shape_traits.w));
		float shape_relief=0.0;
		if (detail_level>=2) {
			shape_relief=anatomical_relief(rest_point,local_growth,local_tension)*relief_strength*muscle_scale;
		} else {
			// True silhouette detail on the dense mesh: convex abdominal bellies,
			// distinct pec heads, deltoid cap, serratus and triceps ridge.
			float developed=smoothstep(0.10,1.15,local_growth);
			float lean=1.0-0.78*local_fat;
			float ay=1.10+(y-1.10)/shape_traits.x;
			float block=region_bell(ay,1.035,0.026)+region_bell(ay,1.096,0.025)+region_bell(ay,1.156,0.026)+region_bell(ay,1.207,0.023);
			float ab_convex=core_definition.x*block*region_bell(x,0.049,0.039)*front*waist;
			float sternum=region_bell(x,0.0,0.015)*region_bell(y,1.33,0.076)*front;
			float pec_shape=pec*(0.64+0.36*region_bell(y,1.29+0.22*x,0.052));
			float serratus_axis=y+0.55*(x-0.15);
			float serratus_ribs=serratus*(0.52*region_bell(serratus_axis,1.174,0.017)+0.60*region_bell(serratus_axis,1.218,0.017)+0.53*region_bell(serratus_axis,1.260,0.016)+0.30*region_bell(serratus_axis,1.296,0.015));
			float shoulder_heads=delt*(0.50+0.28*front+0.22*rear);
			float relief=(ab_convex*0.009+pec_shape*0.008+shoulder_heads*0.009+serratus_ribs*0.006+lat*0.006+bi_belly*front*0.007+upper*rear*0.006-sternum*0.004);
			shape_relief=(relief*developed*lean+core_sculpt_delta(rest_point,local_growth,muscle_owner.x))*muscle_scale;
		}
		// Heavyweight base geometry already contains the broad muscle bellies.
		// Avoid stacking excessive inflation on top of it while keeping flex detail.
		float heavy_shape=smoothstep(1.0,1.6,local_growth);
		volume*=mix(1.0,0.78,heavy_shape);
		// The dense desktop mesh already has an abdominal morph. Retain the
		// fine relief in the normal field rather than stacking a second
		// full-strength silhouette over it along the oblique insertions.
		float core_weight=waist*(1.0-smoothstep(-0.04,0.025,z));
		volume+=shape_relief*(1.0-0.45*core_weight);
		float correction=elbow*smoothstep(0.15,0.72,eb)*(rear*0.004-front*0.005)+knee*smoothstep(0.12,0.70,kb)*(front*0.004-rear*0.006);
		volume+=correction;
		// Extra volume on the inner arm consumes the clearance to the ribcage.
		// Keep the outer arm full while limiting inward radial displacement.
		float arm_inner=muscle_owner.y*smoothstep(0.10,0.75,-NORMAL.x*sign(rest_point.x));
		float chest_limit=pec*0.012;
		float max_volume=mix(0.060-chest_limit,0.022,arm_inner);
		// The heavyweight mesh already supplies the large form; keep the GPU
		// addition bounded by region without removing the 1.55 user setting.
		float core_zone=waist*region_bell(x,0.09,0.11);
		max_volume=mix(max_volume,0.033,clamp(pec*1.6+core_zone*0.72,0.0,1.0));
		max_volume=mix(max_volume,0.030,clamp(calf*1.25,0.0,1.0));
		if (sculpt_polish) {
			max_volume=mix(max_volume,0.026,clamp(lower*1.25,0.0,1.0));
			max_volume=mix(max_volume,0.023,clamp(calf*1.6,0.0,1.0));
		}
		// Side silhouette: a smooth rib-to-pelvis transition instead of
		// extruding each abdominal slip separately along the flank.
		float outer_flank=muscle_owner.x*smoothstep(0.055,0.104,x)*(1.0-smoothstep(0.155,0.182,x));
		outer_flank*=smoothstep(-0.094,-0.041,z)*(1.0-smoothstep(0.015,0.055,z));
		outer_flank*=smoothstep(1.015,1.060,y)*(1.0-smoothstep(1.225,1.29,y));
		float broad_volume=0.005+0.022*region_bell(y,1.158,0.065);
		float developed_core=smoothstep(0.33,1.05,local_growth);
		// Blend the deltoid and upper-arm shells through a soft limit instead
		// of clipping both full bellies onto the same narrow insertion.
		float shoulder_arm=muscle_owner.y*(1.0-smoothstep(0.315,0.400,x))*smoothstep(1.19,1.26,y);
		float chest_front=muscle_owner.x*front*(1.0-smoothstep(0.185,0.235,x))*smoothstep(1.225,1.280,y)*(1.0-smoothstep(1.40,1.49,y));
		float upper_limit=max(0.011,0.020-0.009*chest_front-0.008*arm_inner);
		float roundness=clamp(shoulder_arm+chest_front,0.0,1.0);
		// Blend back and extremity contours progressively into the shared
		// weight morph rather than adding another full muscle shell.
		float back=muscle_owner.x*rear*smoothstep(1.05,1.20,y)*(1.0-smoothstep(1.39,1.47,y));
		float forearm=muscle_owner.y*smoothstep(0.33,0.39,x)*smoothstep(1.06,1.14,y);
		float shank=muscle_owner.w*smoothstep(0.12,0.24,y)*(1.0-smoothstep(0.43,0.54,y));
		float extremity=clamp(forearm+shank,0.0,1.0);
		upper_limit=mix(upper_limit,0.014,extremity);
		upper_limit=mix(upper_limit,0.023,back);
		roundness=max(roundness,max(back,extremity));
		// The fully sculpted lower-body mesh already carries the broad
		// quad/hamstring/gastrocnemius heads. Apply only their fine relief to
		// the exposed skin so the calf never becomes a second inflated shell.
		float new_leg=clamp(muscle_owner.z+muscle_owner.w,0.0,1.0);
		float leg_budget=mix(0.015,0.009,muscle_owner.w);
		volume=mix(volume,leg_budget*tanh(volume/leg_budget),new_leg);
		float bounded=clamp(volume+soft,-0.012,max_volume);
		float rounded=upper_limit*tanh(max(volume+soft,0.0)/upper_limit);
		bounded=mix(bounded,rounded,roundness*smoothstep(0.0,0.008,bounded));
		bounded=mix(bounded,broad_volume+soft,outer_flank*developed_core);
		VERTEX+=NORMAL*bounded*exposed*COLOR.a;
	}
	float beard=beard_mask(rest_point);
	float length_hair=beard_style==9?0.015:(beard_style==5?0.008:(beard_style==4?0.004:(beard_style==1?0.0007:0.0025)));
	VERTEX+=NORMAL*beard*beard*length_hair*COLOR.a;
}

float bell(float x, float center, float width) {
	float q = (x-center)/width;
	return exp(-q*q);
}

float stripe(float distance_to_line, float width) {
	float aa = min(width*1.4,max(fwidth(distance_to_line),0.0007));
	return 1.0-smoothstep(width-aa, width+aa, abs(distance_to_line));
}

// Angular veins on a bone-aligned cylinder, tapered before the joints.
// The mask is evaluated on actual skin pixels, not separate tubes.
vec2 limb_veins(vec3 p, vec3 a, vec3 b, float phase, float branch_strength) {
	vec3 axis = normalize(b-a);
	float t = dot(p-a,b-a)/max(dot(b-a,b-a),0.00001);
	vec3 radial = p-a-axis*dot(p-a,axis);
	vec3 front = normalize(vec3(0.0,0.0,-1.0)-axis*dot(axis,vec3(0.0,0.0,-1.0)));
	vec3 tangent = normalize(cross(axis,front));
	float angle = atan(dot(radial,tangent),dot(radial,front));
	float envelope = smoothstep(0.04,0.17,t)*(1.0-smoothstep(0.83,0.98,t));
	float main_path = phase+0.16*sin(t*8.5)+0.055*sin(t*19.0);
	float fork = main_path+0.54*max(t-0.42,0.0);
	float branch_mask = smoothstep(0.42,0.56,t)*(1.0-smoothstep(0.78,0.92,t));
	float core = stripe(angle-main_path,0.045)+branch_strength*branch_mask*stripe(angle-fork,0.028);
	float halo = stripe(angle-main_path+0.043,0.025)+branch_strength*branch_mask*stripe(angle-fork+0.034,0.019);
	return vec2(core,halo)*envelope*smoothstep(0.018,0.030,length(radial));
}

// Rest-space muscle valleys follow the original anatomical surface.
// Height gradients perturb the actual view-space normal, so relief responds
// to changing lights and animation. No UV tangent basis is required.
float muscle_valleys(vec3 p) {
	float x = abs(p.x);
	float y = p.y;
	float z = p.z;
	float trunk = (1.0-smoothstep(0.19,0.28,x))*muscle_owner.x;
	float front = 1.0-smoothstep(-0.075,-0.025,z);
	float rear = smoothstep(0.015,0.075,z);
	float ab = smoothstep(0.985,1.025,y)*(1.0-smoothstep(1.195,1.235,y))*trunk;
	float mid = bell(x,0.0,0.011)*ab;
	float blocks = (bell(y,1.065+0.09*x,0.009)+bell(y,1.129+0.10*x,0.010)+bell(y,1.191+0.08*x,0.010))*bell(x,0.051,0.044)*ab;
	float edge = bell(x,0.113+0.11*(y-1.10),0.014)*ab;
	float oblique_y = y+0.65*(x-0.10);
	float oblique = (bell(oblique_y,1.08,0.008)+bell(oblique_y,1.14,0.009)+bell(oblique_y,1.20,0.009))*bell(x,0.133,0.032)*ab;
	float pec_bottom = bell(y,1.252+0.19*x,0.012)*bell(x,0.092,0.097)*trunk;
	float pec_center = bell(x,0.0,0.012)*smoothstep(1.26,1.29,y)*(1.0-smoothstep(1.40,1.43,y))*trunk;
	float delt = bell(y,1.405-0.39*(x-0.18),0.013)*bell(x,0.225,0.047)*muscle_owner.y;
	float spine = bell(x,0.0,0.012)*smoothstep(1.00,1.10,y)*(1.0-smoothstep(1.43,1.48,y));
	float lat = bell(x,0.09+0.32*(y-1.08),0.017)*smoothstep(1.05,1.17,y)*(1.0-smoothstep(1.38,1.46,y));
	float scapula = bell(y,1.31+0.40*x,0.015)*bell(x,0.105,0.075);
	float arm_gate = smoothstep(0.215,0.27,x)*(1.0-smoothstep(0.36,0.40,x))*muscle_owner.y;
	float biceps = bell(z,-0.038-0.21*(x-0.27),0.012)*arm_gate*bell(y,1.32,0.093);
	float triceps = bell(z,0.025+0.16*(x-0.28),0.014)*arm_gate*bell(y,1.31,0.095);
	float thigh_gate = smoothstep(0.53,0.61,y)*(1.0-smoothstep(0.82,0.89,y));
	float quad = bell(x,0.151-0.10*(y-0.60),0.014)*thigh_gate*(1.0-smoothstep(-0.045,0.0,z));
	float calf = bell(x,0.178,0.014)*bell(y,0.36,0.13)*rear;
	return clamp(front*(core_definition.x*(mid*0.68+blocks*0.80+edge*0.45)+core_definition.y*oblique*0.45+pec_bottom*0.82+pec_center*0.65)+delt*0.64+rear*(spine*0.65+lat*0.66+scapula*0.48)+biceps*0.55+triceps*0.42+quad*0.55+calf*0.42,0.0,1.0);
}

// Soft irregular marks in anatomical rest coordinates, so they follow the
// skinned face in every pose. Separate localised bruise and dried-blood masks.
vec4 face_masks(vec3 p) {
	float front=1.0-smoothstep(-0.035,0.012,p.z);
	float head=smoothstep(1.54,1.60,p.y)*(1.0-smoothstep(1.80,1.83,p.y));
	float wobble=0.005*sin(p.y*160.0+p.x*97.0);
	float left=bell(p.x+wobble,-0.047,0.049)*bell(p.y,1.68,0.064);
	float right=bell(p.x+wobble,0.047,0.049)*bell(p.y,1.68,0.064);
	float nose=bell(p.x+wobble,0.0,0.026)*bell(p.y,1.657,0.039);
	float lips=bell(p.x+wobble,0.0,0.042)*bell(p.y,1.595,0.029);
	return vec4(left,right,nose,lips)*front*head;
}
// Skin maps use the original rest surface rather than the nonstandard
// UVs as a conventional tangent basis. Blend three projections by the
// rest triangle normal, independent of character rotation and skinning.
vec3 skin_projection_weights(vec3 p) {
	vec3 axis=abs(cross(dFdx(p),dFdy(p)));
	vec3 w=pow(axis/max(max(axis.x,axis.y),max(axis.z,0.00000001)),vec3(3.0));
	return (w+vec3(0.000001))/max(dot(w+vec3(0.000001),vec3(1.0)),0.000001);
}
vec3 skin_sample(sampler2D map,vec3 p,vec3 w,float tile) {
	return texture(map,p.zy*tile+vec2(0.37,0.71)).rgb*w.x
		+texture(map,p.xz*tile+vec2(0.18,0.42)).rgb*w.y
		+texture(map,p.xy*tile).rgb*w.z;
}
vec2 skin_normal_slope(vec3 encoded) {
	vec3 n=encoded*2.0-1.0;
	return -n.xy/max(n.z,0.35);
}
// Chain rule projects the sampled tangent-space normal into screen-space
// height derivatives. No mesh tangents needed, and no seam on a bent arm.
vec2 skin_micro_derivatives(vec3 p,vec3 w,float tile) {
	vec2 sx=skin_normal_slope(texture(skin_normal_map,p.zy*tile+vec2(0.37,0.71)).rgb);
	vec2 sy=skin_normal_slope(texture(skin_normal_map,p.xz*tile+vec2(0.18,0.42)).rgb);
	vec2 sz=skin_normal_slope(texture(skin_normal_map,p.xy*tile).rgb);
	vec3 dpdx=dFdx(p), dpdy=dFdy(p);
	return vec2(dot(sx,dpdx.zy)*w.x+dot(sy,dpdx.xz)*w.y+dot(sz,dpdx.xy)*w.z,
		dot(sx,dpdy.zy)*w.x+dot(sy,dpdy.xz)*w.y+dot(sz,dpdy.xy)*w.z);
}

#include "res://assets/body/ankle_knit.gdshaderinc"
void fragment() {
	vec3 p = rest_point;
	float x = abs(p.x);
	float y = p.y;
	float z = p.z;
	float maturity = smoothstep(0.10,0.85,local_growth);
	float leanness=1.0-smoothstep(11.0,28.0,body_fat);
	leanness*=1.0-0.25*local_fat;
	float elite = smoothstep(0.85,1.60,local_growth);
	float defined = smoothstep(0.08,0.78,local_growth)*(0.35+0.65*leanness)*(1.0+elite*0.60+local_tension*0.22-0.18*smoothstep(1.0,1.6,local_growth));
	vec3 skin = clamp(COLOR.rgb*skin_filter,vec3(0.0),vec3(1.0));
	// Vertex attributes deliberately carry physical linear reflectance.
	// Godot Compatibility shades into an sRGB target; only that pipeline
	// needs the standard display transfer after the individual tone filter.
	if (OUTPUT_IS_SRGB) {
		skin=mix(skin*12.92,1.055*pow(skin,vec3(1.0/2.4))-0.055,step(vec3(0.0031308),skin));
	}
	float mottling=sin(p.x*49.0+sin(p.y*37.0))*sin(p.z*58.0+p.y*22.0);
	float face=smoothstep(1.54,1.61,y);
	float facial_front=1.0-smoothstep(-0.09,-0.025,z);
	float nose=face*facial_front*region_bell(x,0.0,0.023)*region_bell(y,1.651,0.042);
	float cheek=face*facial_front*region_bell(x,0.048,0.033)*region_bell(y,1.639,0.039);
	float ears=face*region_bell(x,0.077,0.019)*region_bell(y,1.643,0.047);
	float forehead=face*facial_front*region_bell(y,1.704,0.052);
	float shoulders=region_bell(y,1.40,0.13)*region_bell(x,0.20,0.11);
	float hands=smoothstep(0.47,0.54,x)*(1.0-smoothstep(1.12,1.17,y));
	float elbows=region_bell(x,0.36,0.052)*region_bell(y,1.23,0.042);
	float knees=region_bell(x,0.155,0.064)*region_bell(y,0.516,0.046);
	float folds=clamp(elbows+knees,0.0,1.0);
	float flush=clamp(cheek*0.55+nose*0.42+ears*0.78+shoulders*0.28+folds*0.24,0.0,1.0);
	vec3 projection=skin_projection_weights(p);
	vec3 surface_data=vec3(0.65,1.0,0.5);
	vec2 pore_derivatives=vec2(0.0);
	float pore_height=0.0;
	if (detail_level>0) {
		vec3 pigment=skin_sample(skin_pigment_map,p,projection,3.8);
		surface_data=skin_sample(skin_surface_map,p,projection,8.5);
		skin*=clamp(vec3(1.0)+(pigment-vec3(0.5))*1.65,vec3(0.82),vec3(1.18));
		skin*=1.0+mottling*0.009;
		if (detail_level>=2) {
			// Two filtered pore scales combine the authored PBR normal map
			// with the seamless 4K procedural field. Both remain in rest space,
			// so detail follows skin deformation without UV seams.
			pore_derivatives=skin_micro_derivatives(p,projection,8.5)+skin_micro_derivatives(p,projection,18.0)*0.32;
			float micrograin=skin_sample(skin_microdetail_map,p,projection,10.5).r-0.5;
			float poregrain=skin_sample(skin_microdetail_map,p,projection,26.0).r-0.5;
			skin*=1.0+micrograin*0.014+poregrain*0.006;
			surface_data.r=clamp(surface_data.r+micrograin*0.075+poregrain*0.026,0.22,0.92);
			pore_height+=micrograin*0.00012+poregrain*0.000035;
		}
	}
	skin=mix(skin,skin*vec3(1.07,0.92,0.91),flush*0.55);
	// Orbital crease and the vermilion border follow the neutral mesh. Do
	// not paint the eyes or mouth onto the face; the actual curved forms
	// and shadowed lip contact carry them at gameplay camera distances.
	float eyelid=region_bell(x,0.031,0.019)*region_bell(y,1.676,0.005)*facial_front;
	float philtrum=region_bell(x,0.0,0.008)*region_bell(y,1.618,0.005)*facial_front;
	float lip_edge=region_bell(x,0.014,0.019)*region_bell(y,1.607-0.045*x,0.005)*facial_front;
	float lip_contact=(1.0-smoothstep(0.018,0.035,x))*region_bell(y,1.606-0.06*x,0.0019)*facial_front;
	skin*=vec3(1.0)-eyelid*vec3(0.16,0.20,0.20)-0.07*philtrum;
	skin*=mix(vec3(1.0),vec3(1.04,0.82,0.83),lip_edge);
	skin*=1.0-0.26*lip_contact;
	float height_field = 0.0;
	float core_occlusion=0.0;
	height_field+=pore_height;
	float vein_core = 0.0;
	float vein_highlight = 0.0;
	float visible_pump = pump*smoothstep(0.05,0.60,local_growth);
	if (detail_level > 0) {
		// Macro form is lit by surface gradients, with only very soft
		// contact tint. Do not double the old etched valleys over new lobes.
		if (detail_level==1) {
			vec3 detail_point=p;
			if (p.y>0.98 && p.y<1.24 && abs(p.x)<0.18) detail_point.y=1.10+(p.y-1.10)/shape_traits.x;
			float valley=muscle_valleys(detail_point)*defined;
			skin*=1.0-clamp(valley*0.13,0.0,0.24);
			height_field-=valley*0.0038;
		} else {
			// Increase the actual lit surface displacement (not a painted
			// dark overlay) so trained muscle groups read clearly at gameplay
			// distance. The growth masks still localize each muscle belly.
			float macro=anatomical_relief(p,local_growth,local_tension)*relief_strength*COLOR.a*(sculpt_polish?1.12:0.86);
			height_field+=macro;
			// Use the same signed surface for extra ambient occlusion in
			// concave areas, without adding an albedo pattern.
			float core_zone=smoothstep(0.993,1.04,y)*(1.0-smoothstep(1.226,1.284,y))*(1.0-smoothstep(0.144,0.181,x))*(1.0-smoothstep(-0.053,0.0,z))*muscle_owner.x;
			core_occlusion=0.35*core_zone*smoothstep(0.0,0.004,-macro);
			skin*=1.0-clamp(max(-macro,0.0)*8.0,0.0,0.065);
		}
		// Fine striation on developed deltoids/pecs, distance-filtered.
		if (detail_level>=2) {
			float front=1.0-smoothstep(-0.06,0.015,z);
			float region=region_bell(y,1.33,0.075)*region_bell(x,0.16,0.11)*front*muscle_owner.x;
			float fibre_phase=(y+0.22*x+0.035*sin(x*22.0))*530.0;
			float fade=1.0-smoothstep(0.35,1.2,fwidth(fibre_phase));
			float shoulder_fibre=region_bell(x,0.225,0.064)*region_bell(y,1.40,0.087)*muscle_owner.y;
			float arm_fibre=region_bell(x,0.30,0.072)*region_bell(y,1.32,0.10)*muscle_owner.y;
			float back_fibre=region_bell(x,0.13,0.11)*region_bell(y,1.25,0.14)*smoothstep(0.0,0.06,z)*muscle_owner.x;
			// Fine fibres follow the local muscle direction rather than
			// a single repeated pattern across the entire torso and arms.
			float del_phase=(atan(z+0.02,max(x-0.19,0.012))+y*1.7)*32.0;
			float arm_phase=(z+0.26*(x-0.30)+0.012*sin(y*31.0))*570.0;
			float lat_phase=(y-0.62*x+0.018*sin(y*24.0))*480.0;
			float chest_lines=pow(0.5+0.5*cos(fibre_phase),5.0)*region*fade;
			float del_lines=pow(0.5+0.5*cos(del_phase),5.0)*shoulder_fibre*(1.0-smoothstep(0.35,1.2,fwidth(del_phase)));
			float arm_lines=pow(0.5+0.5*cos(arm_phase),5.0)*arm_fibre*(1.0-smoothstep(0.35,1.2,fwidth(arm_phase)));
			float lat_lines=pow(0.5+0.5*cos(lat_phase),5.0)*back_fibre*(1.0-smoothstep(0.35,1.2,fwidth(lat_phase)));
			float striation=clamp(chest_lines+del_lines*0.65+arm_lines*0.42+lat_lines*0.50,0.0,1.0)*elite*leanness*pow(1.0-smoothstep(10.0,22.0,body_fat),1.3)*(0.40+0.60*skin_strain);
			height_field-=striation*0.00042;
			skin*=1.0-striation*0.014;
		}
		if (veins_enabled) {
			vec3 q = vec3(x,y,z);
			// Different curves on each side, fixed in anatomical rest-space.
			float asym = p.x>0.0 ? 0.10 : -0.07;
			vec2 upper = limb_veins(q,vec3(0.1916,1.4251,-0.0218),vec3(0.3618,1.2300,-0.0196),0.12+asym,0.60);
			vec2 lower = limb_veins(q,vec3(0.3618,1.2300,-0.0196),vec3(0.4971,1.1013,-0.2106),-0.18-asym,0.82);
			vec2 paths = (upper+lower)*smoothstep(0.20,0.28,x);
			float front = 1.0-smoothstep(-0.06,-0.015,z);
			float shoulder_path = 1.405-0.43*(x-0.12)+0.008*sin(x*46.0+asym*8.0);
			float clavicle = stripe(y-shoulder_path,0.0019)*smoothstep(0.10,0.15,x)*(1.0-smoothstep(0.23,0.28,x))*front;
			float pec_path = 1.33-0.28*(x-0.10)+0.006*sin(x*65.0);
			float pec_vein = stripe(y-pec_path,0.0015)*bell(x,0.14,0.065)*front;
			if (detail_level>=2) {
				vec2 thigh = limb_veins(q,vec3(0.1118,0.9503,0.0039),vec3(0.1553,0.5165,-0.0313),0.42+asym,0.38);
				vec2 calf = limb_veins(q,vec3(0.1553,0.5165,-0.0313),vec3(0.1999,0.0736,-0.0193),0.34+asym,0.30);
				paths += (thigh+calf)*0.48*(1.0-smoothstep(0.81,0.88,y));
			}
			float vascular = clamp((maturity*maturity+visible_pump*0.40+local_tension*0.16)*(0.30+0.70*leanness)*(1.0-local_fat*0.46),0.0,1.0);
			vein_core = clamp((paths.x+clavicle*0.58+pec_vein*0.40)*vascular,0.0,1.0);
			vein_highlight = clamp(paths.y*vascular,0.0,1.0);
			skin = mix(skin,skin*vec3(0.66,0.80,0.78),vein_core*0.57);
			skin += vec3(0.028,0.019,0.012)*vein_highlight;
			height_field += vein_core*0.00135;
		}
	}
	if (detail_level>=3) {
		// Only strain-dependent creases remain procedural; pores and pigment
		// come from the mipmapped PBR textures instead of repeated sine waves.
		float elbow_crease=region_bell(x,0.36,0.055)*region_bell(y,1.23,0.04);
		float knee_crease=region_bell(x,0.155,0.065)*region_bell(y,0.516,0.043);
		float wrinkles=pow(0.5+0.5*cos((y+x*0.33)*780.0),8.0)*(elbow_crease+knee_crease)*skin_strain;
		height_field-=wrinkles*0.0006*(1.0-smoothstep(0.7,2.4,fwidth(y*780.0)));
	}
	float beard=beard_mask(p);
	if (beard>0.001) {
		// Irregular short strands, distance-filtered to avoid moire.
		vec2 uv=vec2(p.x+p.z*0.41,p.y);
		float phase=uv.x*1700.0+sin(uv.y*480.0)*1.6;
		float fade=1.0-smoothstep(0.6,2.4,fwidth(phase));
		float strand=0.5+0.5*sin(phase);
		float grain=0.5+0.5*sin(uv.y*1050.0+sin(uv.x*1380.0));
		float fiber=mix(0.5,strand*0.7+grain*0.3,fade);
		float density=beard_style==1?0.68:0.94;
		skin=mix(skin,beard_color.rgb*(0.62+0.72*fiber),beard*density);
		height_field+=beard*(fiber-0.5)*(beard_style==1?0.00014:0.00055)*fade;
	}
	// Screen derivatives of the scalar height field produce a true surface
	// gradient in the deformed view-space mesh, even during skinning.
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dy,n);
	vec3 r2 = cross(n,dx);
	float det = dot(dx,r1);
	float safe_det = (det<0.0 ? -1.0 : 1.0)*max(abs(det),0.000000001);
	float pore_strength=(detail_level>=3?0.68:0.38)*(1.0-0.42*local_fat)*(1.0-0.30*skin_strain);
	pore_strength*=mix(1.0,0.68,face)*(1.0-0.45*beard);
	vec2 relief_derivatives=vec2(dFdx(height_field),dFdy(height_field))+pore_derivatives*pore_strength;
	vec3 gradient = (r1*relief_derivatives.x+r2*relief_derivatives.y)/safe_det;
	float gradient_length = length(gradient);
	if (detail_level>=2) {
		NORMAL = normalize(n-gradient*min(1.0,(sculpt_polish?(0.76+elite*0.33):(0.64+elite*0.28))/max(gradient_length,0.0001)));
	}
	skin = mix(skin,skin*vec3(1.09,0.91,0.88),visible_pump*0.32);
	float injury_wet=0.0;
	if (y>1.54 && y<1.83 && (dot(face_bruise,vec4(1.0))+dot(face_blood,vec4(1.0)))>0.001) {
		vec4 masks=face_masks(p);
		float bruise=clamp(dot(masks,face_bruise),0.0,0.96);
		float mottled=0.82+0.18*sin(p.x*97.0+p.y*41.0)*sin(p.y*123.0);
		bruise*=mottled;
		float irregular=0.65+0.35*sin(p.x*190.0+sin(p.y*130.0))*sin(p.y*205.0);
		skin=mix(skin,skin*vec3(0.42,0.25,0.43),bruise*0.91);
		// Soft swelling shading in the existing surface gradient, no mesh edits.
		// Keep the normal stable on the small head mesh.
		skin=mix(skin,vec3(0.27,0.11,0.10),bruise*bruise*0.20);
		if (injury_blood_visible) {
			float mark=clamp(dot(masks,face_blood)*(0.62+0.38*irregular),0.0,1.0);
			float trail=bell(p.x+0.004*sin(p.y*105.0),0.009,0.010)*bell(p.y,1.615,0.037)*masks.z;
			mark=max(mark,trail*face_blood.z*0.82);
			injury_wet=smoothstep(0.08,0.67,mark);
			skin=mix(skin,vec3(0.20,0.032,0.026),injury_wet*0.87);
		}
	}
	ALBEDO = clamp(skin,vec3(0.0),vec3(1.0));
	METALLIC=0.0;
	// Sebum-rich T zone is more reflective; joints/limbs stay matte.
	float oil_zone=clamp(nose*0.85+forehead*0.65+shoulders*0.36,0.0,1.0);
	ROUGHNESS = clamp(surface_data.r+0.11*folds-0.08*oil_zone-0.025*visible_pump-0.015*skin_strain,0.50,0.90);
	// Micro-AO affects indirect light only, not painted-in shadows.
	AO=mix(1.0,surface_data.g,detail_level>0?0.55:0.0)*(1.0-core_occlusion);
	AO_LIGHT_AFFECT=0.0;
	ROUGHNESS=mix(ROUGHNESS,0.90,beard*0.85);
	ROUGHNESS=mix(ROUGHNESS,0.42,injury_wet*0.55);
	float wetness=0.0;
	float drop=0.0;
	// Sweat is a per-material uniform. Dry skin has no droplets or wet film;
	// skip their procedural field without introducing derivative divergence.
	if (sweat>0.0) {
		float wet_zone=clamp(0.24+0.52*region_bell(y,1.36,0.30)+0.40*forehead+0.20*shoulders,0.0,1.0);
		wetness=clamp(sweat*wet_zone*(0.88+0.24*surface_data.r),0.0,1.0);
		ROUGHNESS=mix(ROUGHNESS,0.38,wetness*0.58);
		float drop_cell=sin((p.x+p.z*0.43)*480.0)*sin(p.y*370.0+sin(p.x*97.0));
		drop=smoothstep(0.88,0.99,drop_cell)*wetness;
		ROUGHNESS=mix(ROUGHNESS,0.29,drop*0.55);
	}
	// Dielectric skin (IOR near 1.4) with a thin water film when sweating.
	SPECULAR = 0.31+0.03*oil_zone+0.035*wetness-0.09*lip_contact;
	CLEARCOAT=wetness*0.12+drop*0.18;
	CLEARCOAT_ROUGHNESS=0.42;
	#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Real Forward+ skin scattering. Thickness is regional, modulated by
	// the material map, not simply tied to muscle size or brightness.
	float thin=clamp(ears*0.96+nose*0.65+hands*0.55+cheek*0.22,0.0,1.0);
	float thickness=clamp(mix(0.68,0.16,thin)+(surface_data.b-0.5)*0.12+local_fat*0.07,0.10,0.88);
	float transmission=(1.0-thickness)*(1.0-0.55*beard)*(1.0-0.70*injury_wet);
	float melanin=clamp(dot(skin_filter,vec3(0.2126,0.7152,0.0722)),0.25,1.0);
	SSS_STRENGTH=detail_level>=2 ? clamp((0.095+0.27*transmission+0.025*visible_pump)*mix(0.80,1.0,melanin),0.0,0.36) : 0.0;
	SSS_TRANSMITTANCE_COLOR=vec4(clamp(skin*vec3(1.18,0.46,0.30),vec3(0.0),vec3(1.0)),transmission);
	SSS_TRANSMITTANCE_DEPTH=mix(0.006,0.021,transmission);
	SSS_TRANSMITTANCE_BOOST=0.08*transmission;
	#endif
	float garment_distance=bottom_distance(rest_point);
	// Antialias in rest-space, independently of mesh resolution and pose.
	float edge_aa=clamp(fwidth(garment_distance),0.0004,0.003);
	float coverage=smoothstep(-edge_aa,edge_aa,garment_distance);
	if (coverage>0.0) {
		float seam = 1.0-smoothstep(0.003,0.010,abs(x-0.155));
		float side_line = stripe(x-(0.207+0.07*(0.6-y)),0.010);
		float hem=pants ? pants_hem : shorts_hem;
		float cuff = 1.0-smoothstep(0.009,0.026,y-hem);
		float band = 1.0-smoothstep(0.026,0.031,bottom_waist-y);
		float top_stitch = stripe(y-(bottom_waist-0.006),0.0014);
		float bottom_stitch = stripe(y-(bottom_waist-0.027),0.0015);
		vec3 cloth = pants_color.rgb * (1.0-0.13*seam);
		if (pants_pattern==1) cloth = mix(cloth,vec3(0.73),side_line*0.85);
		if (pants_pattern==2) cloth *= 0.91+0.09*sin(p.x*95.0+p.y*80.0)*sin(p.z*92.0-p.y*47.0);
		if (pants_pattern==3) cloth = mix(cloth,vec3(0.20),max(side_line,cuff)*0.78);
		if (pants_pattern==4) cloth *= 0.88+0.12*sin(y*76.0+x*42.0);
		if (pants_pattern==5) cloth = mix(cloth,vec3(0.61,0.42,0.17),side_line*0.9);
		// A cut-and-sewn panel rather than painted-on training shorts. The
		// opening arcs from the hip toward the side seam in rest coordinates.
		float panel_x=0.185+0.20*(bottom_waist-y);
		float panel= smoothstep(panel_x-0.020,panel_x+0.028,x);
		float pocket_x=0.132+0.54*(0.953-y);
		float pocket= stripe(x-pocket_x,0.0028)*smoothstep(0.797,0.819,y)*(1.0-smoothstep(0.951,0.969,y))*(1.0-smoothstep(-0.035,0.018,p.z));
		float rail= stripe(x-panel_x+0.005,0.0012)*(1.0-band);
		float weave_phase=(y+0.29*p.z)*1490.0;
		float weave_fade=1.0-smoothstep(0.5,2.1,fwidth(weave_phase));
		float knit=sin(weave_phase)*weave_fade;
		cloth*=1.0+0.11*panel-0.40*pocket+0.026*knit;
		cloth=mix(cloth,cloth*1.35+vec3(0.009),rail*0.82);
		cloth=mix(cloth,cloth*1.26+vec3(0.004),band*(0.5+0.5*knit));
		cloth=mix(cloth,cloth*0.81,band);
		cloth=mix(cloth,cloth*1.16,clamp(top_stitch+bottom_stitch,0.0,1.0)*0.45);
		cloth=mix(cloth,cloth*0.67,cuff*0.75);
		NORMAL=normalize(mix(NORMAL,n,coverage));
		ALBEDO=mix(ALBEDO,cloth,coverage);
		ROUGHNESS=mix(ROUGHNESS,0.94,coverage);
		SPECULAR=mix(SPECULAR,0.12,coverage);
		CLEARCOAT*=1.0-coverage;
		AO=mix(AO,1.0,coverage);
		#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		SSS_STRENGTH*=1.0-coverage;
		SSS_TRANSMITTANCE_COLOR.a*=1.0-coverage;
		SSS_TRANSMITTANCE_BOOST*=1.0-coverage;
		#endif
	}
	// The foot and calf are different surfaces in the rest model. Keep the
	// top of the sock horizontal across both, also when joggers are worn.
	if (y<0.147) {
		float sock=1.0-smoothstep(0.143-edge_aa,0.143+edge_aa,y);
		ALBEDO=mix(ALBEDO,ankle_knit(p),sock);
		NORMAL=normalize(mix(NORMAL,n,sock));
		ROUGHNESS=mix(ROUGHNESS,0.94,sock);
		SPECULAR=mix(SPECULAR,0.12,sock);
		CLEARCOAT*=1.0-sock;
		AO=mix(AO,1.0,sock);
		#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		SSS_STRENGTH*=1.0-sock;
		SSS_TRANSMITTANCE_COLOR.a*=1.0-sock;
		SSS_TRANSMITTANCE_BOOST*=1.0-sock;
		#endif
	}
	// Neutral clay is enabled only by the render-only anatomy preview.
	if (clay_preview) {
		ALBEDO=vec3(0.58);
		ROUGHNESS=0.78;
		SPECULAR=0.22;
		CLEARCOAT=0.0;
	}
	#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	if (clay_preview) {
		SSS_STRENGTH=0.0;
		SSS_TRANSMITTANCE_COLOR=vec4(ALBEDO,0.0);
		SSS_TRANSMITTANCE_DEPTH=0.0;
		SSS_TRANSMITTANCE_BOOST=0.0;
	}
	#endif
}
