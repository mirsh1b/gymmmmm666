shader_type sky;
uniform vec4 top_color : source_color = vec4(0.28,0.48,0.70,1.0);
uniform vec4 horizon_color : source_color = vec4(0.78,0.84,0.89,1.0);
uniform vec4 cloud_color : source_color = vec4(0.96,0.97,1.0,1.0);
// RGBM numerical field in linear radiance (not an sRGB photo sampler).
uniform sampler2D daylight_field:filter_linear_mipmap,repeat_enable;
uniform vec2 capture_sun_uv=vec2(.5951530721,.8358404);
uniform float field_mix=0.;
uniform float cloud_cover = 0.38;
uniform vec2 cloud_offset=vec2(0.0);
uniform float detail = 1.0;
uniform float night = 0.0;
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
void sky() {
	vec3 dir=normalize(EYEDIR);
	float h=max(dir.y,0.0);
	vec3 col=mix(horizon_color.rgb,top_color.rgb,pow(h,0.48));
	if (dir.y<0.0) {
		col=mix(horizon_color.rgb,horizon_color.rgb*0.63,smoothstep(0.0,0.7,-dir.y));
	}
	if (field_mix<.999 && detail>0.0 && h>0.015) {
		vec2 uv=dir.xz/(h+0.26)*2.1+vec2(5.2,9.3)+cloud_offset;
		float n=noise2(uv)*0.58+noise2(uv*2.13)*0.28+noise2(uv*4.29)*0.14;
		float cloud=smoothstep(1.0-cloud_cover,1.13-cloud_cover,n)*smoothstep(0.02,0.22,h);
		col=mix(col,cloud_color.rgb*(0.80+0.20*n),cloud*0.87);
	}
	// Anchor the photographed clear-sky aureole to the actual sole directional
	// sun. This monotone elevation mapping fixes both horizon and zenith while
	// moving the source sun to the live solar altitude; no second disk is baked.
	if (field_mix>0. && dir.y>=-.008 && LIGHT0_ENABLED) {
		vec3 real_sun=normalize(LIGHT0_DIRECTION);
		float alt=asin(clamp(real_sun.y,.025,.995));
		float lat=asin(clamp(dir.y,-.008,.999999));
		float source_lat=atan(tan(lat)*tan(capture_sun_uv.y)/tan(alt));
		float u=fract(capture_sun_uv.x+(atan(dir.x,dir.z)-atan(real_sun.x,real_sun.z))/TAU);
		float v=clamp((.5-source_lat/PI)*(1024./528.),.5/528.,1.-.5/528.);
		vec4 encoded=texture(daylight_field,vec2(u,v));
		vec3 sampled=encoded.rgb*(4.*encoded.a);
		// Native exposure matching, sky only. Preserve neutral cloud whites
		// while separating a clear air column from gray haze/overexposed blue.
		float dry_blue=smoothstep(.04,.31,(sampled.b-sampled.r)/max(.001,sampled.b));
		vec3 observed=sampled*mix(vec3(.67),vec3(.39,.62,.91),dry_blue);
		// Leave diffuse values alone; softly roll cloud rims into one exposure
		// instead of allowing an entire photographic cloud to clip to white.
		float lum=dot(observed,vec3(.2126,.7152,.0722));
		float mapped=.61+.34*(1.-exp(-max(0.,lum-.61)/.34));
		observed*=lum>.61?mapped/lum:1.;
		col=mix(col,observed,field_mix*smoothstep(-.008,.018,dir.y));
	}
	if (LIGHT0_ENABLED && night<0.89) {
		float sun_dot=max(dot(dir,LIGHT0_DIRECTION),0.0);
		float sun_glow=pow(sun_dot,36.0)*0.15*(1.0-cloud_cover);
		float sun_disc=smoothstep(0.9996,0.99985,sun_dot)*(1.0-cloud_cover);
		col+=LIGHT0_COLOR*(sun_glow+sun_disc*0.65)*smoothstep(0.11,0.84,1.0-night);
	}
	if (night>0.0 && h>0.08 && detail>0.0) {
		vec2 star_uv=dir.xz/(h+0.12)*180.0;
		float star=step(0.996,hash21(floor(star_uv)))*(1.0-smoothstep(0.03,0.18,length(fract(star_uv)-0.5)));
		col+=vec3(0.42,0.49,0.65)*star*night*(1.0-cloud_cover);
	}
	if (LIGHT0_ENABLED && night>0.89) {
		// Align the visible moon with the actual shadow-casting night key.
		vec3 moon_dir=normalize(LIGHT0_DIRECTION);
		float md=max(dot(dir,moon_dir),0.0);
		float moon=smoothstep(0.99966,0.99989,md);
		col+=vec3(0.56,0.68,0.88)*(moon*0.70+pow(md,120.0)*0.055)*smoothstep(0.89,0.99,night)*(1.0-cloud_cover);
	}
	COLOR=col;
}
