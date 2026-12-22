extends RefCounted

const Fixture = preload("res://tools/animation_cases/fixture.gd")
const Athlete = preload("res://athlete.gd")

static func run(suite: Fixture) -> void:
	var a := suite.actor
	var model = suite.actor.anatomical_model
	var dt := Fixture.STEP_SECONDS
	# Turn in place in both directions. The support foot remains still
	# while the other lifts; the body follows with bounded angular inertia.
	for shape in [0.0,0.5,1.0]:
		suite.growth=[shape,shape,shape,shape,shape,shape]
		a.position=Vector3.ZERO
		a.rotation=Vector3.ZERO
		a.walk(0.0,0.0,suite.growth)
		a.walk(dt,0.0,suite.growth)
		var lifted: int=0
		var fixed: int=0
		var prior: Array=a.last_pose.ankles.duplicate()
		var old_world: Array=[a.to_global(prior[0]),a.to_global(prior[1])]
		for frame in range(180):
			if frame<45:
				a.rotation.y+=PI/45.0
			elif frame>=90 and frame<135:
				a.rotation.y-=PI/45.0
			a.walk(dt,0.0,suite.growth)
			suite.check_rig(a)
			var now: Array=[a.to_global(a.last_pose.ankles[0]),a.to_global(a.last_pose.ankles[1])]
			var min_delta: float=minf(Vector3(now[0]).distance_to(old_world[0]),Vector3(now[1]).distance_to(old_world[1]))
			if min_delta<0.003:
				fixed+=1
			for i in range(2):
				if Vector3(a.last_pose.ankles[i]).y>model.rest_a[7+i*6].y+0.025:
					lifted+=1
				suite.check(Vector3(now[i]).distance_to(old_world[i])<0.22,"Pivot foot jumped")
			old_world=now
		suite.check(lifted>10 and fixed>60,"Pivot should lift a foot and keep support")
		suite.check(not a.turn_motion.active and absf(a.turn_motion.lag)<0.01,"Pivot settles")
		# Physics-driven training fall from an actual mounted position.
		a.pose(0,0.0,0.0,1.0,0.0,suite.growth)
		for frame in range(145):
			a.physical_fall_pose(minf(1.0,float(frame)*dt/0.72),suite.growth,dt)
			suite.check_rig(a)
		suite.check(a.physical_fall!=null and a.physical_fall.landed,"Physical fall contacts ground")
		suite.check(Vector3(a.last_pose.hip).y<0.40,"Physical fall settles low")
		a.walk(0.0,0.0,suite.growth)
	# A small network/world correction during a planted pivot used to leave
	# TurnMotion holding world-space anchors at the old location. Re-seed
	# both foot contacts before the next stance/swing transition.
	# Directional-gait stress above must not leak its local input into this
	# independent forward-only root-correction regression.
	a.set_gait_direction(Vector2(0.0,-1.0))
	a.position=Vector3.ZERO
	a.rotation=Vector3.ZERO
	a.walk(0.0,0.0,suite.growth)
	a.walk(dt,0.0,suite.growth)
	for frame in range(16):
		a.rotation.y+=0.07
		a.walk(dt,0.0,suite.growth)
	suite.check(a.turn_motion.active,"Pivot stress setup did not enter planted turning")
	a.position+=Vector3(0.25,0.0,-0.20)
	a.walk(dt,0.0,suite.growth)
	suite.check(not a.turn_motion.active,"Pivot retained stale anchors after root correction")
	suite.check(a.turn_motion.last_position.distance_to(a.global_position)<0.0001,"Pivot did not rebase to corrected root position")
	for foot in range(2):
		var ankle: Vector3=a.last_pose.ankles[foot]
		suite.check(absf(ankle.x)<0.45 and ankle.y>0.02 and ankle.y<0.20 and absf(ankle.z)<0.45,"Corrected pivot produced an unreachable ankle")
		suite.check(a.sole_anchors[foot]==Vector3.ZERO,"Corrected pivot retained an old sole anchor")
		suite.check(a.last_gait_world[foot].distance_to(a.to_global(ankle))<0.0001,"Corrected pivot cached a stale foot position")
	var corrected_prior: Array=a.last_pose.ankles.duplicate()
	for frame in range(90):
		var recovery_pace: float=1.6 if frame<24 else (Athlete.WALK_SPEED if frame<52 else 0.0)
		a.position+=Vector3.FORWARD.rotated(Vector3.UP,a.rotation.y)*recovery_pace*dt
		a.walk(dt,recovery_pace,suite.growth)
		suite.check_rig(a)
		for foot in range(2):
			var jump: float=Vector3(a.last_pose.ankles[foot]).distance_to(Vector3(corrected_prior[foot]))
			suite.check(jump<0.50,"First stride after root correction snapped a foot")
		corrected_prior=a.last_pose.ankles.duplicate()
	# Degenerate and unreachable limb goals must clamp without NaN or scaling.
	for goal in [Vector3.ZERO,Vector3.DOWN*10.0,Vector3.RIGHT*0.01]:
		var points: PackedVector3Array = model.solve_limb(Vector3.ZERO,goal,Vector3.DOWN,0.26,0.27)
		suite.check(points[0].is_finite() and points[1].is_finite(),"Degenerate IK")
		suite.check(absf(points[0].length()-0.26)<0.0001,"First link length")
		suite.check(absf(points[0].distance_to(points[1])-0.27)<0.0001,"Second link length")
