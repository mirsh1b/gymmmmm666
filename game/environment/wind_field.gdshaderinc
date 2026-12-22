// Shared metre-space wind: distant trees and close blades see the same gust.
// Project the global wind onto the instance's local axes; random mesh yaw
// cannot make adjacent blades bend in opposite directions.
uniform vec2 wind_heading = vec2(0.82, 0.57);
uniform float wind_energy : hint_range(0.0, 1.0) = 0.26;
vec2 garden_wind(vec2 metres, float tick) {
	vec2 heading = normalize(wind_heading + vec2(0.00001));
	float front = dot(metres, heading);
	float crosswind = dot(metres, vec2(-heading.y, heading.x));
	float broad = sin(front * 0.14 - tick * 1.13 + sin(crosswind*0.095)*1.6);
	float ripple = sin(front*0.73 + crosswind*0.19 - tick*2.9);
	return heading * wind_energy * (0.50 + 0.35*broad + 0.15*ripple);
}
vec3 world_bend_to_local(mat4 model, vec2 bend) {
	vec3 d = vec3(bend.x, 0.0, bend.y);
	vec3 x = model[0].xyz, y = model[1].xyz, z = model[2].xyz;
	return vec3(dot(d,x)/max(dot(x,x),0.00001),dot(d,y)/max(dot(y,y),0.00001),dot(d,z)/max(dot(z,z),0.00001));
}
