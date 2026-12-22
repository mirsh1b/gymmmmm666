extends RefCounted

const Fixture = preload("res://tools/animation_cases/fixture.gd")
const Athlete = preload("res://athlete.gd")
const Steering = preload("res://locomotion_steering.gd")
const MovementGuard = preload("res://movement_guard.gd")

static func run(suite: Fixture) -> void:
	var a := suite.actor
	var model = suite.actor.anatomical_model
	var dt := Fixture.STEP_SECONDS
	# Real gameplay acceleration, not an instant change of desired animation.
	a.position = Vector3.ZERO
	a.rotation = Vector3.ZERO
	a.walk(0.0,0.0,suite.growth)
	var pace: float = 0.0
	var max_launch: float = 0.0
	var first_full: int = -1
	var first_stop: int = -1
	var max_brake: float = 0.0
	var prior_speed: float = 0.0
	for frame in range(420):
		var desired: float = Athlete.RUN_SPEED if frame<252 else 0.0
		pace = Athlete.locomotion_speed(pace,desired,dt)
		suite.check(absf(pace-prior_speed)<=7.1*dt,"Movement speed snaps")
		if frame<252:
			suite.check(pace>=prior_speed,"Acceleration must be monotonic")
		else:
			suite.check(pace<=prior_speed,"Braking must be monotonic")
			suite.check(prior_speed-pace<=4.05*dt,"Braking must ease rather than snap")
			if first_stop<0 and pace<=0.001:
				first_stop=frame
			if frame==269:
				suite.check(pace>2.5 and pace<2.9,"Initial sprint braking too abrupt")
			if frame==305:
				suite.check(pace>0.5 and pace<1.0,"Braking must pass through a slow walk")
		if frame==23:
			suite.check(pace>0.25 and pace<0.9,"Initial sprint launch is too abrupt")
		if frame==71:
			suite.check(pace>1.5 and pace<3.0,"Launch must pass through intermediate paces")
		if first_full<0 and is_equal_approx(pace,Athlete.RUN_SPEED):
			first_full=frame
		a.position += Vector3.FORWARD*pace*dt
		a.walk(dt,pace,suite.growth)
		suite.check_rig(a)
		var gait: Dictionary = a.last_pose.get("gait",{})
		max_launch = maxf(max_launch,float(gait.get("launch",0.0)))
		max_brake = maxf(max_brake,float(gait.get("brake_drive",0.0)))
		for foot in range(2):
			var bone: int = 7+foot*6
			var deform: Transform3D = model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
			for sample in Athlete.SOLE_PROFILE:
				var point: Vector3 = deform*(model.rest_a[bone]+Vector3(0,sample.y,sample.x))
				suite.check(point.y>=-0.008,"Launch/stop sole penetrates ground")
		prior_speed=pace
		await suite.process_frame
	suite.check(first_full>=114 and first_full<=138,"Sprint should reach full speed in 1.9–2.3 seconds")
	suite.check(max_launch>0.6,"Acceleration-specific body drive did not engage")
	suite.check(first_stop>=329 and first_stop<=345,"Sprint braking should take 1.3–1.6 seconds")
	suite.check(max_brake>0.65,"Braking body drive did not engage")
	suite.check(pace<0.001 and a.gait_settle>=0.999,"Braking must return to a stable idle")
	print("Braking: ",float(first_stop-251)*dt," s, drive=",max_brake)
	print("Launch: full speed at ",float(first_full+1)*dt," s, drive=",max_launch)
	# Phase correction must not teleport the visible arms or skip a step.
	a.position = Vector3.ZERO
	a.rotation = Vector3.ZERO
	a.walk(0.0,Athlete.RUN_SPEED,suite.growth)
	a.synchronize_gait_phase(0.95,true)
	a.synchronize_gait_phase(0.12)
	suite.check(is_equal_approx(a.walk_phase,0.95),"Remote packet directly changed the displayed pose")
	var remote_prior: float = a.walk_phase
	var initial_error: float = absf(a.gait_phase_error)
	for frame in range(90):
		a.position += Vector3.FORWARD*Athlete.RUN_SPEED*dt
		a.walk(dt,Athlete.RUN_SPEED,suite.growth)
		var step: float = wrapf(a.walk_phase-remote_prior,-0.5,0.5)
		suite.check(step>0.0 and step<0.036,"Network phase correction skipped a frame: "+str(step))
		remote_prior=a.walk_phase
		suite.check_rig(a)
		await suite.process_frame
	suite.check(absf(a.gait_phase_error)<initial_error*0.05,"Network phase does not converge")
	print("Remote gait phase residual: ",a.gait_phase_error)
	# Actual turning and deceleration rather than stationary walk sampling.
	a.position = Vector3.ZERO
	a.rotation = Vector3.ZERO
	a.walk(0.0,0.0,suite.growth)
	var current_speed: float = 0.0
	var max_joint_jump: float = 0.0
	var previous_ankles: Array = a.last_pose["ankles"].duplicate()
	var angular: float=0.0
	var max_bank: float=0.0
	for frame in range(270):
		var desired_speed: float = 2.6 if frame<60 else (3.9 if frame<150 else 0.0)
		var heading: float = 0.0 if frame<75 else (PI*0.5 if frame<112 else PI)
		var steering: Dictionary=Steering.step(a.rotation.y,angular,heading,current_speed,desired_speed,dt)
		a.rotation.y=float(steering.yaw)
		angular=float(steering.angular)
		current_speed = Athlete.locomotion_speed(current_speed,float(steering.speed),dt)
		a.position += Vector3.FORWARD.rotated(Vector3.UP,a.rotation.y)*current_speed*dt
		a.walk(dt,current_speed,suite.growth)
		max_bank=maxf(max_bank,absf(a.gait_turn_bank))
		suite.check_rig(a)
		for foot in range(2):
			var jump: float = Vector3(a.last_pose["ankles"][foot]).distance_to(Vector3(previous_ankles[foot]))
			max_joint_jump = maxf(max_joint_jump,jump)
		previous_ankles = a.last_pose["ankles"].duplicate()
		await suite.process_frame
	suite.check(max_joint_jump<0.50,"Turn produced an excessive ankle jump: "+str(max_joint_jump))
	suite.check(max_bank>0.04 and max_bank<=0.161,"Moving turns bank naturally")
	suite.check(absf(a.gait_turn_bank)<0.01,"Stopped body returns upright")
	var reversal: Dictionary=Steering.step(0.0,0.0,PI,3.9,3.9,dt)
	suite.check(absf(float(reversal.yaw))<0.025 and float(reversal.speed)<1.0,"Reversal brakes before rotating")
	var retreat_intent: Dictionary=Steering.intent(Vector2(0.0,1.0),0.0,0.0)
	var strafe_intent: Dictionary=Steering.intent(Vector2(1.0,0.0),0.0,0.0)
	var forward_intent: Dictionary=Steering.intent(Vector2(0.0,-1.0),PI*0.5,0.0)
	suite.check(not bool(retreat_intent.rotate) and Vector3(retreat_intent.world).dot(Vector3.BACK)>0.999,"S retreats without turning the body")
	suite.check(not bool(strafe_intent.rotate) and Vector3(strafe_intent.world).dot(Vector3.RIGHT)>0.999,"D strafes while preserving facing")
	suite.check(bool(forward_intent.rotate) and Vector3(forward_intent.world).dot(Vector3.LEFT)>0.999,"W follows the camera heading")
	suite.check(Vector2(retreat_intent.local).is_equal_approx(Vector2(0.0,1.0)),"Retreat direction remains local to the facing")
	suite.check(Steering.reversing(Vector3.FORWARD,Vector3.BACK,2.0),"Full reversal requests braking")
	suite.check(not Steering.reversing(Vector3.FORWARD,Vector3.RIGHT,2.0),"Quarter turn blends without a full stop")
	var blended_direction: Vector3=Steering.blend_direction(Vector3.FORWARD,Vector3.RIGHT,2.0,dt)
	suite.check(blended_direction.is_finite() and blended_direction.x>0.0 and blended_direction.z<0.0,"Lateral direction blends without snapping")
	var blocked_forward: Vector3=MovementGuard.move(Vector3.ZERO,Vector3.FORWARD*0.45,Callable(suite,"test_walk_blocked"),Callable(suite,"test_walk_constrain"))
	var clear_retreat: Vector3=MovementGuard.move(Vector3.ZERO,Vector3.BACK*0.45,Callable(suite,"test_walk_blocked"),Callable(suite,"test_walk_constrain"))
	var clear_side: Vector3=MovementGuard.move(Vector3.ZERO,Vector3.RIGHT*0.45,Callable(suite,"test_walk_blocked"),Callable(suite,"test_walk_constrain"))
	suite.check(blocked_forward.z>-0.30 and clear_retreat.z>0.40 and clear_side.x>0.40,"Collision guard still allows backing away and sidestepping")
	print("Turn bank=",max_bank," reversal target=",reversal.speed)
	suite.check(a.gait_settle>=0.999 and a.gait_speed<0.001,"Stopping must finish in stable stance")
	print("Locomotion: sole error=",suite.max_sole_error," max turn ankle delta=",max_joint_jump)
	# Backpedal and lateral gait use their own foot paths, keep both soles
	# grounded, and never feed forward-only captured motion into the matcher.
	var directional_growth: Array=[0.6,0.8,0.7,0.5,0.8,0.6]
	a.position=Vector3.ZERO
	a.rotation=Vector3.ZERO
	a.set_gait_direction(Vector2(0.0,1.0))
	a.walk(0.0,0.0,directional_growth)
	var retreat_speed: float=0.0
	var max_retreat_ankle_step: float=0.0
	var prior_retreat_ankles: Array=a.last_pose["ankles"].duplicate()
	for frame in range(120):
		retreat_speed=Athlete.locomotion_speed(retreat_speed,1.72,dt)
		a.position+=Vector3.BACK*retreat_speed*dt
		a.walk(dt,retreat_speed,directional_growth)
		suite.check_rig(a)
		var gait: Dictionary=a.last_pose.get("gait",{})
		if frame>30:
			suite.check(float(gait.get("backward",0.0))>0.65,"Backpedal pose does not face the travel direction")
		for foot in range(2):
			var ankle_now: Vector3=a.last_pose["ankles"][foot]
			max_retreat_ankle_step=maxf(max_retreat_ankle_step,ankle_now.distance_to(Vector3(prior_retreat_ankles[foot])))
			prior_retreat_ankles[foot]=ankle_now
			var bone: int=7+foot*6
			var deform: Transform3D=model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
			for sample in Athlete.SOLE_PROFILE:
				var point: Vector3=deform*(model.rest_a[bone]+Vector3(0,sample.y,sample.x))
				suite.check(point.y>=-0.012,"Backpedal shoe penetrates ground")
		await suite.process_frame
	suite.check(max_retreat_ankle_step<0.50,"Backpedal foot trajectory snaps")
	suite.check(a.motion_matching.current_id<0,"Backpedal must not use forward-only capture clips")
	a.position=Vector3.ZERO
	a.rotation=Vector3.ZERO
	a.set_gait_direction(Vector2(1.0,0.0))
	a.walk(0.0,0.0,directional_growth)
	var strafe_speed: float=0.0
	var max_strafe_ankle_step: float=0.0
	var prior_strafe_ankles: Array=a.last_pose["ankles"].duplicate()
	for frame in range(120):
		strafe_speed=Athlete.locomotion_speed(strafe_speed,1.88,dt)
		a.position+=Vector3.RIGHT*strafe_speed*dt
		a.walk(dt,strafe_speed,directional_growth)
		suite.check_rig(a)
		var gait: Dictionary=a.last_pose.get("gait",{})
		if frame>30:
			suite.check(float(gait.get("strafe",0.0))>0.65,"Side-step pose does not preserve forward facing")
		suite.check(Vector2(Vector3(a.last_pose["ankles"][0]).x-Vector3(a.last_pose["ankles"][1]).x,Vector3(a.last_pose["ankles"][0]).z-Vector3(a.last_pose["ankles"][1]).z).length()>0.12,"Side-step feet collapse into one another")
		for foot in range(2):
			var ankle_now: Vector3=a.last_pose["ankles"][foot]
			max_strafe_ankle_step=maxf(max_strafe_ankle_step,ankle_now.distance_to(Vector3(prior_strafe_ankles[foot])))
			prior_strafe_ankles[foot]=ankle_now
			var bone: int=7+foot*6
			var deform: Transform3D=model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
			for sample in Athlete.SOLE_PROFILE:
				var point: Vector3=deform*(model.rest_a[bone]+Vector3(0,sample.y,sample.x))
				suite.check(point.y>=-0.012,"Side-step shoe penetrates ground")
		await suite.process_frame
	suite.check(max_strafe_ankle_step<0.50,"Side-step foot trajectory snaps")
	suite.check(a.motion_matching.current_id<0,"Side-step must not use forward-only capture clips")
