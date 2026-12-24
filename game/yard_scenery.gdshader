shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform int kind = 0; // 0 generic, 1 foliage, 2 bark, 3 facade, 4 glass, 5 ground, 6 wood
uniform float detail = 1.0;
uniform bool district_finish = false;
varying flat vec3 pane_right;
varying flat vec3 pane_front;
uniform float wetness = -1.0; // A negative value retains the legacy instantaneous weather rendering.
uniform float weather = 0.0;
uniform float night = 0.0;
#include "res://environment/wind_field.gdshaderinc"
varying vec3 world_pos;
varying vec3 local_pos;
varying vec3 instance_center;
varying vec3 mesh_size_world;
float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*0.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0)),f.x),f.y);
}
void vertex() {
	local_pos=VERTEX;
	pane_right=normalize(MODEL_MATRIX[0].xyz);pane_front=normalize(MODEL_MATRIX[2].xyz);
	mesh_size_world=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	instance_center=(MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
	if (kind==1 && detail>0.0) {
		float v=sin(VERTEX.x*17.0+VERTEX.y*8.0)*sin(VERTEX.z*15.0-VERTEX.y*9.0);
		VERTEX*=1.0+v*0.095*detail;
		vec3 sample_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
		float crown=smoothstep(-0.50,0.46,local_pos.y);
		vec2 wind= garden_wind(sample_world.xz,TIME);
		float flutter=sin(TIME*4.8+dot(sample_world.xz,vec2(1.7,0.84))+sample_world.y*0.97);
		VERTEX+=world_bend_to_local(MODEL_MATRIX,wind*(0.11+0.036*flutter)*crown*detail);
	}
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec3 base=COLOR.rgb;
	float rough=0.87;
	float spec=0.25;
	float relief=0.0;
	float wet=wetness<0.0?float(weather>.5 && weather<1.5):clamp(wetness,0.,1.);
	vec2 p=world_pos.xz;
	float variation=0.5;
	// Only the branches that consume variation need to evaluate it.
	if (detail>0.0 && (kind==3 || kind==5 || kind==7 || kind<1 || kind>9)) {
		variation=noise2(p*2.4+world_pos.y*vec2(0.7,1.1));
	}
	if (kind==1) {
		float crown=clamp(local_pos.y+0.50,0.0,1.0);
		float leaves=0.5;
		if (detail>0.0) {
			leaves=noise2(p*13.0+world_pos.y*vec2(8.7,3.8));
		}
		base*=0.72+0.30*crown+0.23*leaves;
		base=mix(base,base*vec3(1.12,1.06,0.78),crown*0.28);
		if (district_finish){
			// New sprays carry a neutral shade on the inner/downturned leaves.
			// Cooler wood-side shade and a modest warm rim, not mint green fill.
			base*=mix(vec3(.71,.78,.70),vec3(.93,.94,.75),crown);
		}
		rough=mix(.87,.96,leaves);
		if(wet>.001){base*=mix(1.,.86,wet);rough=mix(rough,.52,wet);}
		if (abs(weather-2.)<.5) {
			base=mix(base,vec3(0.82,0.88,0.94),smoothstep(0.58,0.98,crown)*0.82);
		}
	} else if (kind==2) {
		float bark=0.5;
		if (detail>0.0) {
			bark=noise2(p*17.0+world_pos.y*vec2(0.34,0.55));
		}
		base*=0.77+0.36*bark;
		relief+=(bark-0.5)*0.009;
		if (detail>0.5) {
			float ridge=noise2(p*35.0+world_pos.y*vec2(0.7,0.35));
			base*=0.87+0.25*ridge;
			relief+=(ridge-0.5)*0.003;
		}
	} else if (kind==3) {
		vec2 uv=vec2(world_pos.x+world_pos.z,world_pos.y);
		float panels=abs(fract(uv.y/2.65)-0.5);
		float joint=smoothstep(0.482,0.499,panels);
		float footprint=max(length(dFdx(world_pos)),length(dFdy(world_pos)));
		float fade=detail*(1.0-smoothstep(0.015,0.07,footprint));
		float grain=0.5;
		if (fade>0.0) { grain=mix(0.5,noise2(uv*42.0),fade); }
		float streak=noise2(vec2(uv.x*3.6,uv.y*0.28));
		base*=0.86+0.19*variation+0.10*streak+0.13*(grain-0.5)-joint*0.12;
		relief+=(grain-0.5)*0.0016-joint*0.004;
		// Rain streaks are on the vertical facade, not screen coordinates.
		base*=1.0-0.08*smoothstep(0.55,0.84,streak)*(1.0-smoothstep(0.1,1.1,mod(uv.y,2.65)));
		rough=0.83;
	} else if (kind==4) {
		float gradient=clamp(local_pos.y+0.5,0.0,1.0);
		base*=0.72+gradient*0.45;
		base=mix(base,vec3(0.48,0.62,0.72),gradient*0.22);
		rough=mix(.19,.29,smoothstep(.57,.87,noise2(instance_center.xz*1.7+world_pos.y*.21)));
		spec=0.55;
		if (district_finish) {
			// Peek past the frame at a second plane 35 cm inside. Curtains
			// stay fixed to the room, not pasted over the dielectric surface.
			vec3 e=normalize(INV_VIEW_MATRIX[3].xyz-world_pos);
			float face=max(abs(dot(e,pane_front)),.26);
			vec2 room=local_pos.xy-.35*vec2(dot(e,pane_right),e.y)/(face*max(mesh_size_world.xy,vec2(.1)));
			float which=hash21(instance_center.xz+instance_center.y*vec2(2.42,5.86));
			float side=which>.5?1.:-1.;
			float aa=max(fwidth(room.x),.008);
			float curtain=smoothstep(.22-aa,.22+aa,room.x*side)*step(.40,which);
			float folds=.8+.20*cos(27.*room.x);
			float eave=smoothstep(.43,.58,max(abs(room.x),abs(room.y)));
			float fresnel=.04+.96*pow(1.-min(face,1.),5.);
			vec3 interior=mix(base*vec3(.40,.44,.47),vec3(.24,.215,.165)*folds,curtain);
			interior*=1.-.29*eave;
			base=mix(interior,base*vec3(.86,.95,1.10),.19+.57*fresnel);
			rough=mix(.105,.18,which);spec=.53;
		}
		// In full daylight the window emission is exactly zero.
		if (night>0.0) {
			float lit=step(0.48,hash21(instance_center.xz+instance_center.y*vec2(13.9,7.3)));
			EMISSION=vec3(0.78,0.49,0.22)*lit*night*(0.6+0.4*gradient);
		}
	} else if (kind==5) {
		float footprint=max(length(dFdx(p)),length(dFdy(p)));
		float fade=(1.0-smoothstep(0.013,0.06,footprint))*detail;
		float grain=0.5;
		if (fade>0.0) { grain=noise2(p*49.0); }
		base*=0.88+0.22*variation+0.16*(grain-0.5)*fade;
		relief+=(grain-0.5)*fade*0.0025;
		rough=0.86;
		if (wet>.001) {
			base*=mix(1.,.69,wet);
			rough=mix(rough,.48,wet);
			spec=mix(spec,.45,wet);
		}
		if (abs(weather-2.)<.5) {
			base=mix(base,vec3(0.84,0.89,0.94),0.72);
		}
	} else if (kind==7) {
		float footprint=max(length(dFdx(p)),length(dFdy(p)));
		float fade=(1.0-smoothstep(0.014,0.06,footprint))*detail;
		float grain=0.5;
		if (fade>0.0) { grain=mix(0.5,noise2(p*39.0),fade); }
		float fissure=(1.0-smoothstep(0.012,0.045+footprint*2.0,abs(noise2(p*1.9)-0.50)))*smoothstep(0.48,0.78,noise2(p*0.67));
		fissure*=1.-smoothstep(.035,.12,footprint);
		base*=0.81+0.27*variation+0.35*(grain-0.5)-0.22*fissure;
		relief+=(grain-0.5)*0.0023-fissure*0.002;
		rough=0.89;
		if (wet>.001) {
			float puddle=smoothstep(0.5,0.74,noise2(p*1.2));
			base*=mix(1.,mix(0.68,0.46,puddle),wet);
			rough=mix(rough,mix(0.63,0.12,puddle),wet);
			spec=mix(spec,.48,wet);
		}
		if (abs(weather-2.)<.5) {
			base=mix(base,vec3(0.85,0.89,0.94),0.68+0.22*variation);
		}
	} else if (kind==9) {
		// World-space running bond, with filtered mortar and worn clay.
		vec2 uv=vec2(world_pos.x+world_pos.z,world_pos.y);
		float row=floor(uv.y/0.085);
		vec2 brick=vec2(uv.x/0.24+mod(row,2.0)*0.5,uv.y/0.085);
		vec2 tile=fract(brick);
		float edge=min(min(tile.x,1.0-tile.x)*0.24,min(tile.y,1.0-tile.y)*0.085);
		float aa=max(fwidth(edge),0.0015);
		float mortar=1.0-smoothstep(0.004-aa,0.004+aa,edge);
		float tone=hash21(floor(brick));
		float footprint=max(length(dFdx(uv)),length(dFdy(uv)));
		float fade=detail*(1.0-smoothstep(0.012,0.065,footprint));
		// Once a brick is subpixel, integrate mortar area and average baked-clay variance.
		float brick_lod=1.-smoothstep(.018,.075,footprint);
		mortar=mix(.12,mortar,brick_lod);
		tone=mix(.5,tone,brick_lod);
		float grain=0.5;
		if (fade>0.0) { grain=mix(0.5,noise2(uv*63.0),fade); }
		base=mix(base*(0.78+0.38*tone+0.14*(grain-0.5)),vec3(0.24,0.22,0.20),mortar);
		relief=(1.0-mortar)*0.0035+(grain-0.5)*0.001;
		rough=0.89;
	} else if (kind==8) {
		EMISSION=vec3(1.0,0.70,0.36)*night*1.5;
		rough=0.36;
	} else if (kind==6) {
		float grain=0.5;
		if (detail>0.0) {
			// Read grain along each plank's own longest direction, including rotated benches.
			vec3 m=local_pos*mesh_size_world;
			vec2 wood=mesh_size_world.y>max(mesh_size_world.x,mesh_size_world.z)?vec2(m.y,m.x+m.z):(mesh_size_world.z>mesh_size_world.x?vec2(m.z,m.x+m.y):vec2(m.x,m.y+m.z));
			float seed=hash21(instance_center.xz+instance_center.y);
			wood+=vec2(seed*5.7,seed*.45);
			float curl=noise2(wood*vec2(.9,4.4))*.036;
			float footprint=max(length(dFdx(world_pos)),length(dFdy(world_pos)));
			float fade=1.-smoothstep(.008,.045,footprint);
			grain=mix(.5,noise2(vec2(wood.x*1.9,(wood.y+curl)*52.)),fade);
		}
		base*=0.82+0.33*grain;
		relief+=(grain-0.5)*0.0025;
		rough=mix(.66,.83,grain);
	} else if (kind==10) {
		// Molded park bins: dielectric polymer, not painted metal or masonry.
		float grain=.5;
		if(detail>.0){grain=noise2(world_pos.xz*18.0+world_pos.y*vec2(7.5,13.8));}
		float chalk=smoothstep(.18,.50,local_pos.y)*(.40+.60*grain);
		base=mix(base,base*.85+vec3(.025),chalk*.58);
		rough=mix(.48,.73,chalk);
		if(wet>.001){rough=mix(rough,.31,wet);base*=mix(1.,.91,wet);}
		spec=.44;
	} else {
		base*=0.94+0.12*variation;
	}
	// Derivative-based real surface relief; no extra texture assets or
	// tangent-space seams on scaled MultiMesh instances.
	if (detail>0.5 && kind!=1 && kind!=4 && kind!=8) {
		vec3 n=normalize(NORMAL);
		vec3 r1=cross(dFdy(VERTEX),n);
		vec3 r2=cross(n,dFdx(VERTEX));
		float det=dot(dFdx(VERTEX),r1);
		float safe_det=(det<0.0?-1.0:1.0)*max(abs(det),0.000000001);
		vec3 grad=(r1*dFdx(relief)+r2*dFdy(relief))/safe_det;
		NORMAL=normalize(n-grad*min(1.0,0.30/max(length(grad),0.0001)));
	}
	ALBEDO=base;
	ROUGHNESS=rough;
	SPECULAR=spec;
}
