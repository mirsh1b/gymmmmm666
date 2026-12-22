extends RefCounted

const Fixture = preload("res://tools/animation_cases/fixture.gd")
const Athlete = preload("res://athlete.gd")

static func run(suite: Fixture) -> void:
	var a := suite.actor
	var model = suite.actor.anatomical_model
	var dt := Fixture.STEP_SECONDS
	a.walk(0.0,0.0,suite.growth)
	suite.check_rig(a)
	# Idle must animate gently while both feet stay fixed.
	var idle_start: Vector3 = a.last_pose["hip"]
	var idle_ankles: Array = a.last_pose["ankles"].duplicate()
	var idle_motion: float = 0.0
	for frame in range(120):
		a.walk(1.0/60.0,0.0,suite.growth)
		suite.check_rig(a)
		idle_motion = maxf(idle_motion,Vector3(a.last_pose["hip"]).distance_to(idle_start))
		suite.check(a.last_pose["ankles"]==idle_ankles,"Idle moved its feet")
	suite.check(idle_motion>0.003 and idle_motion<0.025,"Idle weight shift out of bounds")
	for foot in [7,13]:
		var rest_rotation: Quaternion = model.rig.get_bone_rest(foot).basis.get_rotation_quaternion()
		suite.check(absf(rest_rotation.dot(model.rig.get_bone_pose_rotation(foot)))>0.9999,"Standing shoe is twisted away from its rest frame")
		var ankle_position: Vector3 = model.rig.get_bone_pose_position(foot)
		suite.check(absf(ankle_position.y-model.rest_a[foot].y)<0.004,"Standing ankle height differs from shoe rest height")
	# Straight-line locomotion, then a gradual turn, followed by stopping.
	var previous_planted: Array[bool] = [false,false]
	var previous_points: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
	for frame in range(240):
		var speed: float = 2.6 if frame<180 else 0.0
		if frame>=90 and frame<180:
			a.rotation.y += 0.006
		a.position += Vector3.FORWARD.rotated(Vector3.UP,a.rotation.y)*speed*dt
		a.walk(dt,speed,suite.growth)
		suite.check_rig(a)
		for foot in range(2):
			var index: int = 7+foot*6
			var point: Vector3 = a.to_global(model.rig.get_bone_pose_position(index))
			if a.planted[foot] and previous_planted[foot] and a.plant_points[foot].is_equal_approx(previous_points[foot]):
				var anchor: Vector3 = a.plant_points[foot]
				var error: float = Vector2(point.x-anchor.x,point.z-anchor.z).length()
				suite.max_stance_error = maxf(suite.max_stance_error,error)
				suite.check(error<0.035,"Support foot slipped: "+str(error))
			previous_points[foot] = a.plant_points[foot]
			previous_planted[foot] = a.planted[foot]
		await suite.process_frame
	suite.check(a.gait_speed<0.001,"Gait must settle after stopping")
	# Sprint and return to walking, preserving rigid links and network speed range.
	for frame in range(180):
		var speed: float = Athlete.RUN_SPEED if frame<120 else Athlete.WALK_SPEED
		a.position += Vector3.FORWARD.rotated(Vector3.UP,a.rotation.y)*speed*dt
		a.walk(dt,speed,suite.growth)
		suite.check_rig(a)
		if frame==100:
			suite.check(absf(a.gait_speed-Athlete.RUN_SPEED)<0.001,"Run speed must settle")
		await suite.process_frame
	suite.check(absf(a.gait_speed-Athlete.WALK_SPEED)<0.001,"Run must blend back to walk")
	# Human locomotion at all body shapes: walking double support, running
	# flight and bent elbows, opposite pelvis/chest motion and stable feet.
	a.rotation = Vector3.ZERO
	for shape in [0.0,0.5,1.0]:
		suite.growth = [shape,shape,shape,shape,shape,shape]
		for pace in [Athlete.WALK_SPEED,Athlete.RUN_SPEED]:
			a.walk(0.0,pace,suite.growth)
			var double_support: int = 0
			var flight_frames: int = 0
			var peak_lift: float = 0.0
			var peak_knee_drive: float = 0.0
			var min_torso_lean: float = INF
			var arm_range_min: float = INF
			var arm_range_max: float = -INF
			var bend_min: float = 1.0
			var bend_max: float = -1.0
			var max_wrist_bend: float = 0.0
			var min_hand_clearance: float = INF
			var largest_arm_step: float = 0.0
			var twist_correlation: float = 0.0
			var relative_twist_correlation: float = 0.0
			var relative_twist_min: float = INF
			var relative_twist_max: float = -INF
			var largest_rotation_step: float = 0.0
			var largest_rotation_bone: int = -1
			var largest_rotation_frame: int = -1
			var prior_rotations: Array[Quaternion] = []
			var prior_pelvis: Vector3 = Vector3.ZERO
			var largest_pelvis_step: float = 0.0
			for frame in range(120):
				a.position += Vector3.FORWARD*pace*dt
				a.walk(dt,pace,suite.growth)
				suite.check_rig(a)
				if a.planted[0] and a.planted[1]:
					double_support += 1
				if not a.gait_was_support[0] and not a.gait_was_support[1]:
					flight_frames += 1
				var gait: Dictionary = a.last_pose["gait"]
				var hip: Vector3 = model.rig.get_bone_pose_position(0)
				var shoulder: Vector3 = model.rig.get_bone_pose_position(1)
				min_torso_lean = minf(min_torso_lean,(hip.z-shoulder.z)/maxf(0.001,shoulder.y-hip.y))
				var elbow_offset: float = model.rig.get_bone_pose_position(3).z-model.rig.get_bone_pose_position(2).z
				arm_range_min = minf(arm_range_min,elbow_offset)
				arm_range_max = maxf(arm_range_max,elbow_offset)
				if pace==Athlete.WALK_SPEED:
					var pelvis: Vector3 = model.rig.get_bone_pose_position(0)
					suite.min_walk_hip = minf(suite.min_walk_hip,pelvis.y)
					suite.max_walk_hip = maxf(suite.max_walk_hip,pelvis.y)
				var yaw: float = float(gait["pelvis_yaw"])
				var chest_yaw: float = float(a.last_pose["twist"])
				var relative_twist: float = chest_yaw-yaw
				twist_correlation += yaw*chest_yaw
				relative_twist_correlation += yaw*relative_twist
				relative_twist_min = minf(relative_twist_min,relative_twist)
				relative_twist_max = maxf(relative_twist_max,relative_twist)
				if frame>0:
					largest_pelvis_step = maxf(largest_pelvis_step,absf(hip.y-prior_pelvis.y))
					for bone in range(14):
						var angle: float = model.rig.get_bone_pose_rotation(bone).angle_to(prior_rotations[bone])
						if bone in [2,3,4,8,9,10]:
							largest_arm_step=maxf(largest_arm_step,angle)
						if angle>largest_rotation_step:
							largest_rotation_step=angle
							largest_rotation_bone=bone
							largest_rotation_frame=frame
				prior_pelvis = hip
				prior_rotations.clear()
				for bone in range(14):
					prior_rotations.append(model.rig.get_bone_pose_rotation(bone))
				for foot in range(2):
					peak_lift = maxf(peak_lift,Vector3(a.last_pose["ankles"][foot]).y)
					peak_knee_drive = maxf(peak_knee_drive,model.rig.get_bone_pose_position(5+foot*6).z-model.rig.get_bone_pose_position(6+foot*6).z)
					# Measure the real shoe sole through the driven bone transform.
					var bone: int = 7+foot*6
					var deform: Transform3D = model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
					for sample in Athlete.SOLE_PROFILE:
						var sole_point: Vector3 = deform*(model.rest_a[bone]+Vector3(0,sample.y,sample.x))
						suite.max_ground_penetration = maxf(suite.max_ground_penetration,-sole_point.y)
						suite.check(sole_point.y>=-0.008,"Shoe penetrates ground: "+str(sole_point.y))
					if a.planted[foot]:
						var point: Vector3 = a.to_global(model.rig.get_bone_pose_position(7+foot*6))
						var anchor: Vector3 = a.plant_points[foot]
						suite.check(Vector2(point.x-anchor.x,point.z-anchor.z).length()<0.035,"New gait lost planted foot")
						var local_ankle: Vector3 = model.rig.get_bone_pose_position(7+foot*6)
						var h: float = (model.rest_a[7].y+model.rest_a[13].y)*0.5
						var roll: Vector3 = a.shoe_roll_offset(float(a.last_pose["pitch"][foot]),float(gait["foot_yaws"][foot]),h)
						var reference: Vector3 = a.to_global(local_ankle-roll)
						var sole: Vector3 = a.sole_anchors[foot]
						var error: float = Vector2(reference.x-sole.x,reference.z-sole.z).length()
						suite.max_sole_error = maxf(suite.max_sole_error,error)
						suite.check(error<0.035,"Heel-toe contact slipped: "+str(error))
				var upper: Vector3 = model.rig.get_bone_pose_position(3)-model.rig.get_bone_pose_position(2)
				var lower: Vector3 = model.rig.get_bone_pose_position(4)-model.rig.get_bone_pose_position(3)
				var bend: float = upper.normalized().dot(lower.normalized())
				bend_min = minf(bend_min,bend)
				bend_max = maxf(bend_max,bend)
				if pace==Athlete.RUN_SPEED:
					for side in range(2):
						var offset: int = 2+side*6
						var fore: Vector3 = (model.rig.get_bone_pose_position(offset+2)-model.rig.get_bone_pose_position(offset+1)).normalized()
						var hand_axis: Vector3 = gait["hand_axes"][side]
						max_wrist_bend = maxf(max_wrist_bend,fore.angle_to(hand_axis))
						var wrist: Vector3 = model.rig.get_bone_pose_position(offset+2)
						min_hand_clearance = minf(min_hand_clearance,(wrist.x-shoulder.x)*(-1.0 if side==0 else 1.0))
				await suite.process_frame
			if pace==Athlete.WALK_SPEED:
				suite.check(twist_correlation<0.0,"Walking torso must counter-rotate over the full stride")
				suite.check(double_support>0 and flight_frames==0,"Walking must have double support")
				suite.check(bend_max>0.86,"Walking arms never relax")
			else:
				suite.check(flight_frames>0 and double_support==0,"Running needs a flight phase")
				# In the recorded gait, absolute shoulder and pelvic yaw may
				# have the same sign. The spine twists RELATIVE to the pelvis.
				suite.check(relative_twist_correlation<0.0,"Captured spine must counter-rotate relative to pelvis")
				suite.check(relative_twist_max-relative_twist_min>0.14,"Captured spine must articulate")
				suite.check(relative_twist_max-relative_twist_min<0.5,"Excessive spinal twist")
				suite.check(peak_lift>0.29 and peak_lift<0.66,"Captured running heel recovery out of bounds")
				suite.check(peak_knee_drive>0.25,"Sprint lacks forward knee drive")
				suite.check(min_torso_lean>0.07 and min_torso_lean<0.22,"Captured running torso lean out of bounds")
				suite.check(arm_range_max-arm_range_min>0.09,"Captured running shoulders have no swing")
				suite.check(largest_pelvis_step<0.065,"Sprint pelvis jumps between frames: "+str(largest_pelvis_step))
				suite.check(largest_rotation_step<0.80,"Sprint joint snaps between frames: %.3f bone=%d frame=%d" % [largest_rotation_step,largest_rotation_bone,largest_rotation_frame])
				print("Sprint continuity: joint rotation=",largest_rotation_step," pelvis delta=",largest_pelvis_step," bone=",largest_rotation_bone," frame=",largest_rotation_frame)
				print("Sprint shape=",shape," lift=",peak_lift," knee=",peak_knee_drive," lean=",min_torso_lean," arm swing=",arm_range_max-arm_range_min)
				suite.check(bend_max<0.70 and bend_min> -0.45,"Captured running elbow bend out of range")
				suite.check(bend_max-bend_min>0.20,"Running elbow locked at one angle")
				suite.check(max_wrist_bend<0.26,"Running wrist bent too far: "+str(max_wrist_bend))
				suite.check(min_hand_clearance>0.08,"Running hand crosses torso: "+str(min_hand_clearance))
				suite.check(largest_arm_step<0.45,"Arm rotation discontinuity: "+str(largest_arm_step))
				print("Arm continuity: ",largest_arm_step," rad per frame")
				print("Arm review: wrist bend=",max_wrist_bend," side clearance=",min_hand_clearance," elbow range=",bend_min,"..",bend_max)
	suite.check(suite.max_walk_hip-suite.min_walk_hip<0.145,"Walking pelvis sinks too far: "+str(suite.max_walk_hip-suite.min_walk_hip))
	suite.check(suite.min_walk_hip>0.78,"Walking pelvis crouches too low: "+str(suite.min_walk_hip))
	print("Ground penetration=",suite.max_ground_penetration," walk hip range=",suite.min_walk_hip,"..",suite.max_walk_hip)
