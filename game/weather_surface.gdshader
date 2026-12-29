shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 dry_color : source_color = vec4(0.3, 0.35, 0.3, 1.0);
#include "res://world/surface_wear.gdshaderinc"
uniform vec2 pavement_size = vec2(0.0);
uniform float pavement = 0.0;
// 0 soil/grass, 1 rubber tiles, 2 concrete pavers, 3 asphalt.
uniform int surface_kind = 0;
uniform float weather = 0.0;
uniform float wetness : hint_range(-1.,1.) = -1.;
uniform float detail = 1.0;
varying vec3 world_pos;
varying vec2 surface_local;
float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*0.1031);
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0)),f.x),f.y);
}
uniform sampler2D grass_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_surface : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D walk_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D walk_surface : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D track_pigment:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D track_surface:repeat_enable,filter_linear_mipmap_anisotropic;
#include "res://environment/court_epdm.gdshaderinc"
#include "res://environment/grass_photoscan.gdshaderinc"
void vertex() {
	surface_local=VERTEX.xz*vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[2].xyz));
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 p=world_pos.xz;
	float broad=noise2(p*0.43);
	float patch=noise2(p*2.7);
	float footprint=max(length(dFdx(p)),length(dFdy(p)));
	float micro_fade=(1.0-smoothstep(0.012,0.055,footprint))*detail;
	float grit=0.5;
	// Distant microdetail has exactly zero weight. Avoid its noise cost.
	if (micro_fade>0.0) {
		grit=mix(0.5,noise2(p*75.0),micro_fade);
	}
	vec3 base=dry_color.rgb*(0.84+0.23*broad+0.12*patch+0.15*(grit-0.5));
	float rough=0.93;
	float spec=0.23;
	float relief=(grit-0.5)*0.0016;
	float wet_mask=0.0;
	vec2 photo_slopes=vec2(0.);
	if (surface_kind==0) {
		base=mix(base*vec3(1.10,0.96,0.78),base*vec3(0.85,1.07,0.90),smoothstep(0.18,0.85,patch));
		relief+=(patch-0.5)*0.006;
	} else if (surface_kind==3) {
		float aggregate=0.5;
		if (micro_fade>0.0) {
			aggregate=mix(0.5,noise2(p*39.0),micro_fade);
		}
		float wear=noise2(p*0.8);
		float fissure=1.0-smoothstep(0.012,0.045+footprint*2.0,abs(noise2(p*1.9)-0.50));
		fissure*=smoothstep(0.48,0.78,noise2(p*0.67))*(1.-smoothstep(.035,.12,footprint));
		base*=0.86+0.27*wear+0.36*(aggregate-0.5)-0.27*fissure;
		relief+=(aggregate-0.5)*0.0024-fissure*0.0016;
		rough=0.88;
		spec=0.26;
	} else if (surface_kind==1 && detail>.9){
		vec2 m=surface_local+.5*pavement_size;
		vec2 dx=dFdx(m),dy=dFdy(m);float edge_relief=0.;
		outdoor_sport_tile(m,pavement_size,dx,dy,hash21(floor(m)+vec2(2.17,.43)),OUTPUT_IS_SRGB,track_pigment,track_surface,base,rough,photo_slopes,edge_relief);
		base*=.94+.10*broad+.035*patch;relief=edge_relief;spec=.27;
	} else if(surface_kind==1){
		// Same seamless neutral surface at Low/Medium; no red checker or forced seams.
		base*=.93+.09*broad;rough=.82;spec=.27;
	}else if(surface_kind==2 && detail>.9){
		// The physically scanned pavers already contain their recessed seams.
		// Do not superimpose an unrelated .72 m procedural tile relief.
		rough=.78;spec=.30;relief=0.;
	}else {
		vec2 grid=p/.72;
		if (surface_kind==2) {
			grid.x+=mod(floor(grid.y),2.0)*0.5;
		}
		vec2 cell=fract(grid);
		vec2 edge=min(cell,1.0-cell);
		float seam=1.0-smoothstep(0.006,0.013+footprint,min(edge.x,edge.y));
		float variation=hash21(floor(grid));
		base*=mix(0.92,1.07,variation);
		base*=1.0-seam*(surface_kind==1?0.27:0.34);
		relief-=seam*0.0025;
		rough=surface_kind==1?0.91:0.78;
		spec=0.30;
		if (surface_kind==1 && micro_fade>0.0) {
			float flecks=smoothstep(0.80,0.97,hash21(floor(p*95.0)))*micro_fade;
			base+=vec3(0.070,0.050,0.035)*flecks;
			relief+=flecks*0.0007;
		}
	}

	if(detail>.9 && (surface_kind==0 || surface_kind==2)){
		vec2 uv=p*(surface_kind==0?.50:(1.0/1.811));
		vec3 sample_col;vec3 pack;
		if(surface_kind==0){
			grass_photoscan(p,dFdx(p),dFdy(p),noise2(p*.21+vec2(4.17,8.31)),OUTPUT_IS_SRGB,grass_color,grass_surface,sample_col,rough,photo_slopes);
			// Actual lush lawn material, with a little dry autumn variation
			// at long-distance scale; preserve real blade normals.
			float dry=smoothstep(.56,.86,broad*.68+patch*.32);
			sample_col*=mix(vec3(.88,.96,.93),vec3(1.02,.91,.72),dry*.60);
			sample_col*=.86+.17*broad;
		}else{
			sample_col=texture(walk_color,uv).rgb;pack=texture(walk_surface,uv).rgb;
			float stone=dot(sample_col,vec3(.2126,.7152,.0722));
			sample_col=mix(vec3(stone),sample_col,.38)*(.93+.11*broad);
			rough=clamp(pack.b,.47,.97);
			photo_slopes=(pack.rg*2.-1.)*.60;
		}
		base=sample_col;spec=.34;
	}
	if (surface_kind==1 || surface_kind==2) {
		vec2 edge_width=max(vec2(0.),pavement_size*.5-abs(surface_local));
		surface_traces(base,rough,relief,p,min(edge_width.x,edge_width.y),footprint,detail,surface_kind==1);
	}
	bool raining=abs(weather-1.)<.5;
	float damp=wetness<0.?float(raining):wetness;
	if (damp>0. && abs(weather-2.)>=.5) {
		float pools=0.0;
		// Soil has a zero pavement mask; it still darkens in rain.
		if (pavement>0. && damp>.36) {
			float hollow=noise2(p*1.1)*.72+broad*.28;
			pools=smoothstep(.72-damp*.12,.81-damp*.12,hollow)*smoothstep(.36,.88,damp)*pavement;
		}
		wet_mask=pools;
		base*=mix(1.,mix(.69,.46,pools),damp);
		rough=mix(rough,mix(.55,.085,pools),damp);
		spec=mix(spec,mix(.40,.72,pools),damp);
		relief*=1.0-pools*0.92;
		// Small rain ripples, faded at distance to avoid sparkling pixels.
		if (raining && detail>0.5 && micro_fade>0.0 && wet_mask>0.0) {
			vec2 rain_cell=floor(p*3.5);
			vec2 rain_uv=fract(p*3.5)-vec2(hash21(rain_cell),hash21(rain_cell+vec2(13.4,8.7)));
			float life=fract(TIME*0.95+hash21(rain_cell+vec2(5.2)));
			float ripple_distance=length(rain_uv)-life*0.46;
			float wave=sin(ripple_distance*90.0)*exp(-pow(ripple_distance*23.0,2.0));
			relief+=wave*(1.0-life)*wet_mask*micro_fade*0.0007;
		}
	} else if (abs(weather-2.)<.5) {
		float cover=mix(0.94,smoothstep(0.20,0.67,patch),pavement*0.75);
		vec3 snow_color=vec3(0.88,0.92,0.97)*(0.94+0.06*grit);
		base=mix(base,snow_color,cover);
		rough=0.89;
		spec=0.32;
	}
	if (detail>0.5) {
		vec3 n=normalize(NORMAL);
		vec3 r1=cross(dFdy(VERTEX),n);
		vec3 r2=cross(n,dFdx(VERTEX));
		float det=dot(dFdx(VERTEX),r1);
		float safe_det=(det<0.0?-1.0:1.0)*max(abs(det),0.000000001);
		vec3 gradient=(r1*dFdx(relief)+r2*dFdy(relief))/safe_det;
		NORMAL=normalize(n-gradient*min(1.0,0.35/max(length(gradient),0.0001)));
	}
	if(detail>.9 && (surface_kind==0 || surface_kind==1 || surface_kind==2)){
		float layer=abs(weather-2.)<.5?.22:(1.-wet_mask*.9);
		vec3 bump=(VIEW_MATRIX*vec4(photo_slopes.x,0.,photo_slopes.y,0.)).xyz;
		NORMAL=normalize(NORMAL+bump*layer);
	}
	ALBEDO=base;
	ROUGHNESS=rough;
	SPECULAR=spec;
	CLEARCOAT=wet_mask*0.55;
	CLEARCOAT_ROUGHNESS=0.12;
}
