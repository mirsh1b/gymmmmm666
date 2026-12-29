// The two photoscan projections retain the new 1.4 m lawn-asset texel scale but
// rotate by different non-cardinal angles. Mix in world metres, never by
// object/camera or a per-cell UV jump. Source slopes use the inverse rotation.
void grass_photoscan(vec2 p,vec2 dx,vec2 dy,float distribution,bool srgb_output,
					sampler2D pigment,sampler2D finish,
					out vec3 col,out float roughness,out vec2 slope) {
	const mat2 a=mat2(vec2(.956304756,.292371705),vec2(-.292371705,.956304756)); // +17 degrees
	const mat2 b=mat2(vec2(.777145961,-.629320391),vec2(.629320391,.777145961)); // -39 degrees
	vec2 uv=a*p*.7142857+vec2(.137,.619);
	vec3 c=textureGrad(pigment,uv,a*dx*.7142857,a*dy*.7142857).rgb;
	vec3 data=textureGrad(finish,uv,a*dx*.7142857,a*dy*.7142857).rgb;
	vec2 sl=transpose(a)*(data.rg*2.-1.);
	// At the horizon the mip chain already integrates individual leaves;
	// avoid a second pair of samples entirely beyond the fade.
	float footprint=max(length(dx),length(dy));
	float w=mix(.16,.84,smoothstep(.15,.85,distribution))*(1.-smoothstep(.18,.65,footprint));
	if (w>0.) {
		vec2 uv2=b*p*.7142857+vec2(.731,.283);
		vec3 col2=textureGrad(pigment,uv2,b*dx*.7142857,b*dy*.7142857).rgb;
		vec3 data2=textureGrad(finish,uv2,b*dx*.7142857,b*dy*.7142857).rgb;
		c=mix(c,col2,w);
		// Linear mean measured from the shipped photoscan. Mild contrast
		// restoration retains fine stems without clipping or oversaturation.
		vec3 mean=srgb_output?vec3(.37824,.42636,.18909):vec3(.12615,.16091,.03462);
		c=clamp(mean+(c-mean)*(1.+.26*4.*w*(1.-w)),0.,1.);
		sl=mix(sl,transpose(b)*(data2.rg*2.-1.),w);
		data.b=mix(data.b,data2.b,w);
	}
	col=c;
	roughness=clamp(.74+.21*data.b,.74,.95);
	slope=sl*.53;
}
