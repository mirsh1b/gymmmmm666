extends RefCounted
# Inertial steering: faster movement requires a wider turning radius.
const MAX_ANGULAR_ACCEL: float=48.0
const MAX_ANGULAR_BRAKE: float=72.0

static func step(yaw: float, angular: float, heading: float, speed: float, desired: float, dt: float) -> Dictionary:
	var error: float=wrapf(heading-yaw,-PI,PI)
	var pace: float=clampf(speed/3.9,0.0,1.0)
	var max_rate: float=lerpf(9.5,4.0,pace)
	var desired_rate: float=signf(error)*minf(max_rate,sqrt(2.0*MAX_ANGULAR_BRAKE*absf(error)))
	var limit: float=MAX_ANGULAR_BRAKE if absf(desired_rate)<absf(angular) or desired_rate*angular<0.0 else MAX_ANGULAR_ACCEL
	var next: float=move_toward(angular,desired_rate,limit*dt)
	var delta: float=next*dt
	if delta*error>0.0 and absf(delta)>=absf(error):
		delta=error
		next=0.0
	var turn_yaw: float=yaw+delta
	var remaining: float=absf(wrapf(heading-turn_yaw,-PI,PI))
	var slowdown: float=1.0-0.82*smoothstep(0.35,2.60,maxf(absf(error),remaining))
	var curve_limit: float=1.0-0.30*smoothstep(1.7,4.5,absf(next))*pace
	return {"yaw":turn_yaw,"angular":next,"speed":desired*minf(slowdown,curve_limit)}

static func release(angular: float,dt: float) -> float:
	return move_toward(angular,0.0,MAX_ANGULAR_BRAKE*dt)
