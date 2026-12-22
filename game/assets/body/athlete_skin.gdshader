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

#include "res://assets/body/skin/anatomical_relief.gdshaderinc"
#include "res://assets/body/skin/facial_performance.gdshaderinc"
#include "res://assets/body/portrait/face_material.gdshaderinc"
// Signed rest-space garment mask. The 30 cm lateral gate includes every
// leg vertex but excludes hands (neutral hand x exceeds 0.51 m here).
float bottom_distance(vec3 p) {
	float hem = pants ? pants_hem : shorts_hem+0.010*smoothstep(0.120,0.185,abs(p.x));
	return min(min(bottom_waist-p.y,p.y-hem),bottom_half_width-abs(p.x));
}
#include "res://assets/body/skin/workout_surface.gdshaderinc"
#include "res://assets/body/skin/vertex_deformation.gdshaderinc"

#include "res://assets/body/skin/surface_sampling.gdshaderinc"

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
			// The face retains its own complexion treatment. On the body,
			// preserve the hue of the existing pigment tile, not neutral noise.
			float skin_body=(1.0-smoothstep(1.46,1.56,y))*COLOR.a;
			float luminance=dot(pigment,vec3(0.2126,0.7152,0.0722));
			vec3 pigment_field=clamp((luminance-0.5)*2.65+(pigment-vec3(luminance))*3.10,vec3(-0.115),vec3(0.115));
			vec2 follicle=epidermal_openings(p)*skin_body*(0.62+0.36*muscle_owner.y);
			// Broad pigment must stay subordinate to the actual volume and
			// fine skin. On a continuous chest wall full-strength contrast
			// reads as irregular bruising rather than complexion.
			skin*=vec3(1.0)+skin_body*(0.46+0.12*muscle_owner.y)*pigment_field;
			skin*=vec3(1.0)-follicle.x*vec3(0.095,0.112,0.12)-follicle.y*vec3(0.017,0.027,0.030);
			surface_data.r=clamp(surface_data.r+follicle.x*0.048+skin_body*(surface_data.b-0.5)*0.13,0.25,0.92);
			pore_height-=follicle.x*0.000095;
		}
	}
	skin=mix(skin,skin*vec3(1.07,0.92,0.91),flush*0.55);
	// Orbital crease and the vermilion border follow the neutral mesh. Do
	// not paint the eyes or mouth onto the face; the actual curved forms
	// and shadowed lip contact carry them at gameplay camera distances.
	float eyelid=region_bell(x,0.031,0.019)*region_bell(y,1.676,0.005)*facial_front;
	float philtrum=region_bell(x,0.0,0.008)*region_bell(y,1.618,0.005)*facial_front;
	float lip_contact=(1.0-smoothstep(0.018,0.035,x))*region_bell(y,1.5997-0.055*x,0.0019)*facial_front;
	skin*=vec3(1.0)-eyelid*vec3(0.16,0.20,0.20)-0.07*philtrum;
	// The native UV pigment owns the vermilion shape; do not paint a
	// second red stripe at the obsolete pre-registration lip coordinate.
	skin=face_complexion(skin,p);
	float registered=restored_portrait_weight(p);
	if(registered>0.){
		skin*=mix(vec3(1.),restored_portrait(p),registered*.94);
	}
	float face_detail=portrait_weight(p);
	float face_ao=1.0;
	float portrait_rough=.65;
	if(face_detail>0.0){
		vec2 fuv=portrait_uv(p);
		vec4 pigment=texture(face_pigment_ao,fuv);
		skin*=mix(vec3(1.),pigment.rgb*2.,face_detail*.58);
		face_ao=mix(1.,pigment.a,face_detail);
		vec3 material=texture(face_slope_rough,fuv).rgb;
		portrait_rough=material.b;
		if(detail_level>=2){
			vec2 slope=(material.rg-vec2(.5))*1.36;
			pore_derivatives+=face_detail*vec2(dot(slope,dFdx(p.xy)),dot(slope,dFdy(p.xy)));
		}
	}
	float height_field = 0.0;
	float core_occlusion=0.0;
	height_field+=pore_height;
	float vein_core = 0.0;
	// Do not substitute global fatigue or permanent muscle size for local load.
	float visible_pump = trained_region;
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
			vec3 q=vec3(x,y,z);
			float asym=p.x>0.0?0.10:-0.07;
			vec2 upper=limb_veins(q,vec3(0.1916,1.4251,-0.0218),vec3(0.3618,1.2300,-0.0196),0.12+asym,0.46,0.116);
			vec2 lower=limb_veins(q,vec3(0.3618,1.2300,-0.0196),vec3(0.4971,1.1013,-0.2106),-0.18-asym,0.60,0.085);
			vec2 paths=max(upper,lower)*muscle_owner.y;
			if (detail_level>=2) {
				vec2 thigh=limb_veins(q,vec3(0.1118,0.9503,0.0039),vec3(0.1553,0.5165,-0.0313),0.42+asym,0.32,0.148);
				vec2 calf=limb_veins(q,vec3(0.1553,0.5165,-0.0313),vec3(0.1999,0.0736,-0.0193),0.34+asym,0.27,0.105);
				paths+=0.48*(thigh*muscle_owner.z+calf*muscle_owner.w);
			}
			// Body fat and muscular development change the baseline. Acute
			// congestion requires earned local work, not simply a large body.
			float vascular=clamp(0.035+0.39*maturity*leanness+(0.31+0.37*leanness)*visible_pump+0.12*local_tension,0.0,1.0)*(1.0-0.58*local_fat);
			vein_core=clamp(paths.x*vascular,0.0,1.0);
			float under=clamp(paths.y*vascular,0.0,1.0);
			skin*=mix(vec3(1.0),vec3(0.78,0.91,0.90),under*0.65);
			height_field+=vein_core*0.00055;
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
		// Isolated tapered follicles, laid in facial flow and mip filtered.
		// Keep skin and pigment visible between hairs. Optical coverage
		// still distinguishes first stubble from a full grey or black beard.
		float fiber=texture(face_slope_rough,portrait_uv(p)).a;
		float fullness=beard_style==1?.11:(beard_style==5||beard_style==9?.56:.35);
		float coverage=clamp(fullness+fiber*(beard_style==1?1.00:1.55),0.,.98);
		float density=beard*mix(.36,1.,smoothstep(.0,.72,beard));
		vec3 shaft=beard_color.rgb*(.44+.92*fiber);
		skin=mix(skin,shaft,density*coverage);
		height_field+=density*fiber*(beard_style==1?.000055:.00022);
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
	float pore_strength=(detail_level>=3?0.93:0.47)*(1.0-0.42*local_fat)*(1.0-0.30*skin_strain);
	pore_strength*=mix(1.0,0.68,face)*(1.0-0.45*beard);
	vec2 relief_derivatives=vec2(dFdx(height_field),dFdy(height_field))+pore_derivatives*pore_strength;
	vec3 gradient = (r1*relief_derivatives.x+r2*relief_derivatives.y)/safe_det;
	float gradient_length = length(gradient);
	if (detail_level>=2) {
		NORMAL = normalize(n-gradient*min(1.0,(sculpt_polish?(0.76+elite*0.33):(0.64+elite*0.28))/max(gradient_length,0.0001)));
	}
	skin = workout_bloodflow(skin, visible_pump, sweat, forehead, shoulders);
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
	AO*=face_ao;
	ROUGHNESS=mix(ROUGHNESS,portrait_rough,face_detail*.88);
	AO_LIGHT_AFFECT=0.16*face_detail;
	ROUGHNESS=mix(ROUGHNESS,0.90,beard*0.85);
	ROUGHNESS=mix(ROUGHNESS,0.42,injury_wet*0.55);
	float wetness=0.0;
	float drop=0.0;
	// A wet film follows gland distribution instead of clearcoating the entire body.
	if (sweat>0.0) {
		wetness=workout_film(p,muscle_owner,sweat,forehead,shoulders)*(1.0-0.63*beard);
		float dry_roughness=ROUGHNESS;
		float damp_roughness=clamp(0.13+0.48*dry_roughness,0.34,0.54);
		ROUGHNESS=mix(dry_roughness,damp_roughness,wetness*0.83);
		if (detail_level>=2 && sweat>0.32) {
			drop=workout_droplet(p,wetness);
			ROUGHNESS=mix(ROUGHNESS,0.245,drop*0.66);
		}
	}
	SPECULAR=0.29+0.035*oil_zone+0.045*wetness-0.09*lip_contact;
	CLEARCOAT=wetness*0.025+drop*0.26;
	CLEARCOAT_ROUGHNESS=mix(0.49,0.22,drop);
	float aperture=aperture_surface(p);
	float grazing=1.-smoothstep(.08,.38,abs(dot(n,normalize(VIEW))));
	float facial_glare=clamp(aperture+registered*.85*grazing,0.,1.);
	SPECULAR*=1.-facial_glare;
	CLEARCOAT*=1.-facial_glare;
	ROUGHNESS=mix(ROUGHNESS,.97,facial_glare);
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
