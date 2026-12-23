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
	float rectus=front*abs_strength*(0.0118*bellies-0.0054*intersections-0.0048*center-0.0027*outer);
	// Slips wrap from the lower ribs down and inward. Unlike a constant-X
	// stripe this stays on the flank as the front and back surfaces turn.
	float side=region_bell(x,half_width+0.025,0.028)*flank;
	float axis=y-0.91*(x-0.096)-0.30*(z+0.069);
	float slips=0.5*region_bell(axis,1.061,0.047)+region_bell(axis,1.134,0.036)+0.82*region_bell(axis,1.197,0.024);
	float grooves=0.42*region_bell(axis,1.088,0.013)+region_bell(axis,1.169,0.011)+0.68*region_bell(axis,1.225,0.012);
	float lower_v=region_bell(x,0.075+0.87*(y-1.047),0.014)*region_bell(y,1.063,0.049)*front;
	float oblique=oblique_strength*(side*(0.0054*slips-0.0028*grooves)-0.0021*lower_v);
	// Competition-stage look is additive only on developed local muscles.
	// Lower rectus is elongated; the subcostal rows arc outward, not a grid.
	float stage_dry=(1.-smoothstep(5.,12.5,body_fat));
	float lower_pair=region_bell(x,0.035+0.12*(y-1.045),0.027)*region_bell(arch,1.058,0.034);
	float oblique_edge=region_bell(x,0.100+0.32*(y-1.12),0.013)*region_bell(y,1.134,0.085);
	float extra=front*abs_strength*(0.0038*lower_pair+0.0025*bellies-0.0020*intersections)
		+oblique_strength*(side*(0.0058*slips-0.0038*grooves)-0.0025*lower_v-0.0025*oblique_edge);
	return 0.90*clamp((rectus+oblique)*gate,-0.0095,0.014)+stage_dry*extra*gate;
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
	float stage_dry=(1.-smoothstep(5.,12.5,body_fat))*smoothstep(.30,1.25,growth);
	tone*=1.+.39*stage_dry;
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
	// Scapular spine, the diagonal lower lat margin and lumbar columns are
	// broad lit transitions. Stage conditioning reveals them, not grids of black ink.
	float fan_edge=region_bell(x,0.068+0.44*(y-1.11),0.015)*region_bell(y,1.23,.104);
	float blade_edge=region_bell(y,1.314+0.28*x,0.012)*region_bell(x,.102,.056);
	float lumbar_twins=region_bell(x,.040+.12*(y-1.11),.021)*region_bell(y,1.16,.104);
	value+=rear*trunk*lat*(.0040*lumbar_twins-.0075*fan_edge-.0070*blade_edge)*(.43+.57*stage_dry);
	float cover=1.0-smoothstep(10.0,26.0,body_fat);
	float trained_core=smoothstep(0.55,0.96,core_definition.x)*cover;
	float core=core_sculpt_delta(source,growth,muscle_owner.x)*(1.0+0.32*trained_core);
	// The CPU owns the large form. Keep the dynamic normal relief below
	// the size of the underlying surface; do not light each rectus head,
	// rib, sternum edge or digit of serratus as another separate object.
	float chest_wall=trunk*smoothstep(0.985,1.055,y)*(1.0-smoothstep(1.40,1.49,y))*(1.0-smoothstep(-0.015,0.065,z));
	float wall_detail=mix(0.31,0.22,smoothstep(1.16,1.255,y));
	float authored=clamp(clamp(value*tone,-0.012,0.035)*mix(1.0,wall_detail,chest_wall)+core,-0.013,0.040);
	// At competition cover, stacking the old three scapular seam masks on
	// top of a new CPU scapula saturated flat terraces. Model a single
	// oblique, softly bounded posterior surface for both lighting and skin.
	float mantle=rear*trunk*smoothstep(1.010,1.083,y)*(1.-smoothstep(1.419,1.493,y));
	if(mantle>0.001) {
		float fan_axis=0.071+0.38*(y-1.11);
		float wide_fan=region_bell(x,fan_axis+.034,.056)*region_bell(y,1.246,.112);
		float sweep_edge=region_bell(x,fan_axis-.014,.019)*region_bell(y,1.220,.086);
		float scap_head=region_bell(y,1.305+.57*x,.046)*region_bell(x,.098,.064);
		float teres_head=region_bell(y,1.265+.47*x,.032)*region_bell(x,.137,.045);
		float blade_wrap=region_bell(y,1.288+.64*x,.025)*region_bell(x,.103,.057);
		float middle_trap=region_bell(x,.028+.49*(y-1.306),.039)*region_bell(y,1.390,.093);
		float long_erector=region_bell(x,.037+.12*(y-1.09),.026)*region_bell(y,1.158,.115);
		float spine_line=region_bell(x,0.,.016)*region_bell(y,1.269,.162);
		float raw=lat*(.012*wide_fan-.0035*sweep_edge+.0060*scap_head+.0053*teres_head-.0024*blade_wrap)
			+trap*(.0072*middle_trap+.0060*long_erector-.0017*spine_line);
		float skin_plane=.022*tanh(raw*(1.+.30*stage_dry)/.022)*lean;
		authored=mix(authored,skin_plane,.93*mantle);
	}
	return authored;
}
