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
	trained_region = regional_workout_pump(m0, m1, m2, m3);
	// Preserve the established standalone pump preview if no regional sample is
	// available. Actual workouts use earned regional channels, including novices.
	if (!workout_regional) {
		trained_region = pump * smoothstep(0.05,0.60,local_growth);
	}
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
		// The continuous CPU pectoral plate now owns rest shape; a normal
		// extrusion here used to lift the nipple/underfold as a separate lip.
		// Retain a small dynamic contraction/depth response, not a second pec.
		float new_pec=muscle_owner.x*front*(1.0-smoothstep(0.135,0.220,x))*smoothstep(1.17,1.24,y)*(1.0-smoothstep(1.42,1.495,y));
		float contract_pec=0.0015+0.0045*clamp(local_tension,0.0,1.0)+0.18*soft;
		bounded=mix(bounded,contract_pec,new_pec);
		// Front and oblique muscles lie on the same curved abdominal sheath.
		// Fat adds smooth superficial thickness; tension draws out shallow
		// differences without growing separate blocks at the waist.
		float belly=muscle_owner.x*smoothstep(0.963,1.024,y)*(1.0-smoothstep(1.214,1.292,y))*(1.0-smoothstep(0.005,0.071,z));
		float smooth_soft=0.013*max(adipose,0.0)*fat_waist;
		float braced=0.0015+0.0030*clamp(local_tension,0.0,1.0);
		// Do not discard the trained rectus shape after calculating it. This
		// is real vertex displacement in rest-space; the contour responds to
		// the view, pose and every actual light. The gate is zero for a novice.
		float active_core=core_sculpt_delta(rest_point,local_growth,muscle_owner.x);
		// Respect the genuine broad shape in the CPU rest mesh. Add only its
		// dynamic fine detail at low fat; adipose softens, rather than painting
		// over or rebuilding, the underlying paired muscle columns at high fat.
		float gu=x/(0.065+0.013*smoothstep(1.145,1.234,y));
		float gy=y-0.008*gu*(1.7-gu)-0.003*tanh(rest_point.x/0.012);
		float grows=0.35*region_bell(gy,1.038,0.036)+0.8*region_bell(gy,1.094,0.030)+region_bell(gy,1.154,0.025)+0.85*region_bell(gy,1.208,0.023);
		float separation=region_bell(gy,1.124,0.014)+0.84*region_bell(gy,1.182,0.013);
		float physical_core=(0.0075*grows*region_bell(gu,0.49,0.48)-0.0027*separation*region_bell(gu,0.51,0.48)-0.0023*region_bell(x,0.0,0.011))*core_rest_strength.x;
		physical_core*=smoothstep(1.002,1.043,y)*(1.-smoothstep(1.233,1.29,y))*(1.-smoothstep(0.137,0.16,x))*(1.-smoothstep(-0.085,-0.032,z));
		bounded=mix(bounded,braced+smooth_soft+0.12*shape_relief+active_core*0.65,belly);
		bounded-=physical_core*0.88*smoothstep(15.,26.,body_fat);

		// Animate only rib-cage skin, not neck, arms, waistband, rig or IK.
		float ribs = torso * smoothstep(1.10,1.22,y) * (1.0-smoothstep(1.39,1.48,y));
		float breath_offset = 0.0;
		if (ribs > 0.0) { breath_offset = ribs * workout_breath(TIME, workout_lower.w); }
		float shake = workout_tremor(TIME, local_tension, y, left);
		VERTEX+=NORMAL*(bounded+breath_offset+shake)*exposed*COLOR.a;
	}
	// Subcutaneous cover rounds the lower rib-to-hip silhouette as well
	// as softening detail. The pants/skin surfaces share this displacement
	// on *both* sides of the waistband; neither a front-only belly nor a
	// ring at the shorts. Reference and lean athletes receive no extra mass.
	float extra_fat=smoothstep(14.0,28.0,body_fat);
	if (extra_fat>0.0 && y>0.61 && y<1.38) {
		float waist_cover=region_bell(y,1.085,0.116);
		float flank=smoothstep(0.038,0.135,x);
		float hip_cover=region_bell(y,0.945,0.103);
		float deep_back=smoothstep(-0.02,0.075,z);
		float lower_trunk=clamp(trunk_weight+thigh_weight*smoothstep(0.825,0.971,y),0.0,1.0);
		float mantle=lower_trunk*(waist_cover*(0.009+0.009*flank+0.0015*deep_back)*clamp(shape_traits.w,0.85,1.15)+0.0060*hip_cover*flank);
		float upper_thigh=thigh_weight*region_bell(y,0.783,0.102)*0.0045;
		VERTEX+=NORMAL*extra_fat*(mantle+upper_thigh);
	}
	if (veins_enabled && detail_level>=1 && COLOR.a>0. && y<1.51) {
		vec2 vascular_flow=trained_vessels(rest_point,muscle_owner,local_growth,body_fat,trained_region);
		VERTEX+=NORMAL*vascular_flow.x*0.0012*exposed*COLOR.a;
	}
	VERTEX+=facial_motion(rest_point,NORMAL)*COLOR.a;
	float beard=beard_mask(rest_point);
	float length_hair=beard_style==9?0.015:(beard_style==5?0.008:(beard_style==4?0.004:(beard_style==1?0.0007:0.0025)));
	VERTEX+=NORMAL*beard*beard*length_hair*COLOR.a;
}
