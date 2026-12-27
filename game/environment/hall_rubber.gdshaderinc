// Isolated coordinate-based PBR evaluation shared by the live floor and offline material QA.
// p = metres measured from the SW corner of the 22 by 15 m slab.
// Fixed 1 m tile. The analytic line integral maintains ~3 mm total dark joint
// width at distance instead of forcing a one-screen-pixel grid at every angle.
float rubber_joint_integral(float u) {
	const float hw=.0016;
	float f=fract(u);
	return floor(u)*(2.*hw)+min(f,hw)+max(0.,f-(1.-hw));
}
float rubber_joint(float u,float width) {
	float w=max(width,.0001);
	return clamp((rubber_joint_integral(u+.5*w)-rubber_joint_integral(u-.5*w))/w,0.,1.);
}
float rubber_id(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.1027,.0973)); v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
void hall_finish(vec2 p,vec2 dx,vec2 dy,vec3 body,vec3 fleck,sampler2D pack,
                 out vec3 alb,out float rough,out vec2 slope) {
	vec2 id=floor(p);
	float seed=rubber_id(id+vec2(.73,.29));
	// Rotated repeat of a 0.5 m losslessly packed grain. Explicit gradients do
	// not blow up at per-tile orientation/offset boundaries.
	float rot=floor(seed*4.);
	vec2 axis=rot<1.?vec2(1,0):(rot<2.?vec2(0,1):(rot<3.?vec2(-1,0):vec2(0,-1)));
	vec2 ortho=vec2(-axis.y,axis.x);
	mat2 r=mat2(axis,ortho);
	vec2 offset=vec2(seed,rubber_id(id+vec2(2.17,4.36)));
	vec4 grain=textureGrad(pack,r*p*2.+offset,r*dx*2.,r*dy*2.);
	float footprint=max(length(dx),length(dy));
	float tile_signal=(seed-.5)*(1.-smoothstep(.06,.45,footprint));
	float joint=max(rubber_joint(p.x,abs(dx.x)+abs(dy.x)),rubber_joint(p.y,abs(dx.y)+abs(dy.y)));
	// Foot traffic gently burnishes the route from the door and between
	// lifting stations; wear changes roughness more than pigment.
	float aisle=1.-smoothstep(.35,2.1,abs((p.x-9.)-.15*sin(p.y*.59)));
	float crosslane=(1.-smoothstep(.20,1.30,abs(p.y-8.3)))*smoothstep(2.,6.,p.x)*(1.-smoothstep(18.,21.,p.x));
	float wear=max(aisle,crosslane);
	// Separate bound-rubber lifting strips sit inside the four *existing*
	// narrow lane markings at x=-5.28/-2.14 and 7.85/10.96, z=-12.3.
	vec2 world=p-vec2(9.,20.);
	float across=min(abs(world.x+3.71)-1.57,abs(world.x-9.405)-1.555);
	float boundary=max(across,abs(world.y+12.3)-5.15);
	float edge_aa=max(.00065,.5*max(length(dx),length(dy)));
	float bay=1.-smoothstep(-edge_aa,edge_aa,boundary);
	vec3 compound=body*(.82+.37*grain.a+.095*tile_signal);
	compound*=mix(vec3(1.),vec3(.66,.695,.72),bay);
	alb=mix(compound,fleck,grain.b*mix(.81,.46,bay))*(1.-.033*wear)*(1.-.38*joint);
	rough=clamp(.875+.03*bay-.087*wear+.09*(grain.a-.5)+.028*joint,.75,.96);
	slope=transpose(r)*((grain.rg*2.-1.)*.38)*(1.-.36*wear);
}
