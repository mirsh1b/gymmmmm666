// The published Rubberized Track map covers 2x2 m, not one repeat per object.
// A true 4 mm joint: filter its area analytically at distance instead of
// forcing one always-visible pixel of dark grid at every camera angle.
float edpm_integral(float u){
	float f=fract(u);return floor(u)*.004+min(f,.002)+max(0.,f-.998);
}
float edpm_joint(float u,float w){
	w=max(.0001,w);return clamp((edpm_integral(u+.5*w)-edpm_integral(u-.5*w))/w,0.,1.);
}
void outdoor_sport_tile(vec2 m,vec2 span,vec2 dx,vec2 dy,float seed,sampler2D pigment,sampler2D finish,
						out vec3 col,out float roughness,out vec2 slope,out float recess){
	vec2 id=floor(m);
	float rot=floor(seed*4.);
	vec2 u=rot<1.?vec2(1.,0.):rot<2.?vec2(0.,1.):rot<3.?vec2(-1.,0.):vec2(0.,-1.);
	mat2 basis=mat2(u,vec2(-u.y,u.x));vec2 uv=basis*m*.5+vec2(seed,fract(seed*17.23));
	vec3 rubber=textureGrad(pigment,uv,basis*dx*.5,basis*dy*.5).rgb;
	vec3 data=textureGrad(finish,uv,basis*dx*.5,basis*dy*.5).rgb;
	// Unobstructed 1 m cross aisle between the bar row and the mat bays,
	// plus the border of the single existing 32 x 15.3 m safety pad.
	bool aisle=id.x<1.||id.x>=floor(span.x)-1.||id.y<1.||id.y>=floor(span.y)-1.||id.y==6.;
	float lum=dot(rubber,vec3(.2126,.7152,.0722));
	vec3 graphite=lum*vec3(.91,.97,.99);
	float joint=max(edpm_joint(m.x,abs(dx.x)+abs(dy.x)),edpm_joint(m.y,abs(dx.y)+abs(dy.y)));
	float veil=1.-smoothstep(.07,.55,max(length(dx),length(dy)));
	col=(aisle?rubber:graphite)*mix(1.,.93+.14*seed,veil)*(1.-.49*joint);
	roughness=clamp(data.b+.024*joint,.72,.98);slope=transpose(basis)*(data.rg*2.-1.)*.84;
	recess=-.0021*joint;
}
