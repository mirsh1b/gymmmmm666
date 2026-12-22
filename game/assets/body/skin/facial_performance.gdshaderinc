/* All envelopes are defined on the authored head, in metres. Only displacement
   follows the posed head's up vector; no bone or skinning weights are changed. */
uniform vec4 facial_expression = vec4(0.0); // effort, fatigue, joy, defeat
uniform vec3 facial_up = vec3(0.0,1.0,0.0);
uniform float facial_blink = 0.0;

vec3 facial_motion(vec3 p, vec3 n) {
	if (facial_blink+dot(facial_expression,vec4(1.0))<0.0001 || p.y<1.568 || p.y>1.699 || p.z> -0.104) return vec3(0.0);
	float x=abs(p.x);
	float front=1.0-smoothstep(-0.141,-0.104,p.z);
	float corner=region_bell(x,0.026,0.015)*region_bell(p.y,1.605,0.011);
	float lower=region_bell(x,0.006,0.023)*region_bell(p.y,1.601,0.005);
	float lip=region_bell(x,0.012,0.020)*region_bell(p.y,1.608,0.008);
	float cheek=region_bell(x,0.046,0.019)*region_bell(p.y,1.636,0.019);
	float upper_lid=region_bell(x,0.030,0.014)*region_bell(p.y,1.6745,0.0038);
	float lower_lid=region_bell(x,0.030,0.014)*region_bell(p.y,1.665,0.0036);
	float rise=corner*(0.0052*facial_expression.z-0.0034*facial_expression.w)
		-lower*(0.0026*facial_expression.y+0.0016*facial_expression.w)
		+cheek*0.0022*facial_expression.z
		+facial_blink*(0.0014*lower_lid-0.0038*upper_lid);
	float shape=lip*(0.0016*facial_expression.x-0.0007*facial_expression.y)
		+cheek*0.0016*(facial_expression.x+facial_expression.z);
	return front*(facial_up*rise+n*shape);
}

vec3 face_complexion(vec3 skin,vec3 p) {
	if(p.y<1.567 || p.y>1.71) return skin;
	float x=abs(p.x);
	float front=1.0-smoothstep(-0.143,-0.100,p.z);
	float ala=region_bell(x,0.011,0.007)*region_bell(p.y,1.63,0.007)*front;
	float lower=region_bell(x,0.014,0.019)*region_bell(p.y,1.601,0.0045)*front;
	float concha=region_bell(x,0.078,0.009)*region_bell(p.z,-0.045,0.010)*region_bell(p.y,1.650,0.016);
	float cheek=region_bell(x,0.047,0.024)*region_bell(p.y,1.637,0.021)*front;
	// Relative modulation retains the actor's underlying complexion and beard.
	return skin*mix(vec3(1.0),vec3(1.055,0.93,0.91),
		clamp(0.55*ala+0.75*lower+0.88*concha+cheek*(0.21+0.43*facial_expression.x),0.0,1.0));
}
