// The seamless crumb-Rubber004 source covers 0.75m x 0.75m. No simulated
// red lanes or forced grid pixels. Continuous dual projections preserve
// granulate size and suppress repeat patterns over the 32m safety pad.
void outdoor_sport_tile(vec2 m,vec2 span,vec2 dx,vec2 dy,float seed,bool srgb_output,sampler2D pigment,sampler2D finish,
						out vec3 col,out float roughness,out vec2 slope,out float recess){
	const mat2 a=mat2(vec2(.956304756,.292371705),vec2(-.292371705,.956304756));
	const mat2 b=mat2(vec2(.777145961,-.629320391),vec2(.629320391,.777145961));
	const float unit=1.33333333;
	vec2 uv=a*m*unit+vec2(.13,.62);
	vec3 rubber=textureGrad(pigment,uv,a*dx*unit,a*dy*unit).rgb;
	vec3 data=textureGrad(finish,uv,a*dx*unit,a*dy*unit).rgb;
	vec2 sl=transpose(a)*(data.rg*2.-1.);
	float footprint=max(length(dx),length(dy));
	float mix_w=.42*(1.-smoothstep(.06,.32,footprint));
	if(mix_w>.001){
		vec2 uv2=b*m*unit+vec2(.71,.27);
		vec3 second=textureGrad(pigment,uv2,b*dx*unit,b*dy*unit).rgb;
		vec3 data2=textureGrad(finish,uv2,b*dx*unit,b*dy*unit).rgb;
		rubber=mix(rubber,second,mix_w);
		sl=mix(sl,transpose(b)*(data2.rg*2.-1.),mix_w);
		data.b=mix(data.b,data2.b,mix_w);
	}
	float lum=dot(rubber,vec3(.2126,.7152,.0722));
	// Lightly temper the original dark charcoal, not a greyed red pigment.
	// Keep the physical rubber matte and its source slope variation visible.
	// The owner's reference is neutral cool graphite rather than brown black.
	// Grade the genuine crumb without changing the source granule scale or relief.
	col=mix(vec3(lum),rubber,.40)*(srgb_output?1.39:2.07);
	col*=srgb_output?vec3(.96,1.03,1.09):vec3(.90,1.02,1.16);
	roughness=clamp(.65+.25*data.b,.74,.92);
	slope=sl*1.05;
	recess=0.;
}
