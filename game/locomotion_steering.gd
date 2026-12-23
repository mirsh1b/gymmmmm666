extends RefCounted
# Inertial steering: faster movement requires a wider turning radius.
const MAX_ANGULAR_ACCEL: float=48.0
const MAX_ANGULAR_BRAKE: float=72.0

# Physical keys keep WASD in the same position across keyboard layouts.
# Stick actions accept all controller device IDs; Godot applies a radial dead zone.
static func read_axes() -> Vector2:
	var keyboard := Vector2(
		float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if not keyboard.is_zero_approx(): return keyboard.limit_length(1.0)
	return Input.get_vector("walk_left","walk_right","walk_forward","walk_back",0.18)

# A freely orbiting third-person camera defines the same frame for every
# direction. The real body follows it with angular inertia, not instantly.
static func intent(input: Vector2,camera_yaw: float,facing_yaw: float) -> Dictionary:
	var stick: Vector2=input.limit_length(1.0)
	if stick.length_squared()<0.0001:
		return {"world":Vector3.ZERO,"heading":facing_yaw,"rotate":false,"local":Vector2(0.0,-1.0)}
	var world:=Vector3(stick.x,0.0,stick.y).rotated(Vector3.UP,camera_yaw).normalized()
	var local:=Vector2(world.x,world.z).rotated(facing_yaw)
	return {"world":world,"heading":atan2(-world.x,-world.z),"rotate":true,"local":local}

static func reversing(current: Vector3,target: Vector3,speed: float) -> bool:
	var a: Vector3=current
	var b: Vector3=target
	a.y=0.0
	b.y=0.0
	return speed>0.08 and a.length_squared()>0.0001 and b.length_squared()>0.0001 and a.normalized().dot(b.normalized()) < -0.35

static func blend_direction(current: Vector3,target: Vector3,speed: float,dt: float) -> Vector3:
	var goal: Vector3=Vector3(target.x,0.0,target.z)
	if goal.length_squared()<0.0001:
		return Vector3(current.x,0.0,current.z).normalized()
	goal=goal.normalized()
	var source: Vector3=Vector3(current.x,0.0,current.z)
	if speed<0.08 or source.length_squared()<0.0001:
		return goal
	var response: float=1.0-exp(-maxf(dt,0.0)*12.0)
	var blended: Vector3=source.normalized().lerp(goal,response)
	return blended.normalized() if blended.length_squared()>0.0001 else goal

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
