extends SceneTree
const Athlete = preload("res://athlete.gd")
const Steering = preload("res://locomotion_steering.gd")
const MovementGuard = preload("res://movement_guard.gd")
const NpcCrowd = preload("res://npc_crowd.gd")
const RemoteAthlete = preload("res://remote_athlete.gd")
var failures: int = 0
var max_length_error: float = 0.0
var max_grip_error: float = 0.0
var max_stance_error: float = 0.0
var max_sole_error: float = 0.0
var min_walk_hip: float = INF
var max_walk_hip: float = -INF
var max_ground_penetration: float = 0.0

func _initialize() -> void:
	call_deferred("_run")

func test_walk_blocked(point: Vector3) -> bool:
	return point.z < -0.24 and absf(point.x)<0.30

func test_walk_constrain(point: Vector3) -> Vector3:
	return point

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		if failures<=15:
			push_error(message)

func check_rig(a: Athlete) -> void:
	var model = a.anatomical_model
	var rig: Skeleton3D = model.rig
	for i in range(44):
		var pos: Vector3 = rig.get_bone_pose_position(i)
		var rot: Quaternion = rig.get_bone_pose_rotation(i)
		check(pos.is_finite() and rot.is_finite(),"Non-finite joint: "+str(i))
		check(rig.get_bone_pose_scale(i).is_equal_approx(Vector3.ONE),"Scaled bone: "+str(i))
	for pair in [[0,1],[2,3],[3,4],[5,6],[6,7],[8,9],[9,10],[11,12],[12,13]]:
		var first: int = int(pair[0])
		var second: int = int(pair[1])
		var length_error: float = absf(rig.get_bone_pose_position(first).distance_to(rig.get_bone_pose_position(second))-model.bone_length(first))
		max_length_error = maxf(max_length_error,length_error)
		check(length_error<0.0001,"Length error at "+str(first)+": "+str(length_error))

func _run() -> void:
	# The local direction must reflect rendered movement, not the NPC's
	# intended heading, while the body rotates through a corner.
	for yaw in [0.0,PI*0.5,-PI*0.5,PI]:
		var travel: Vector3=Vector3.FORWARD.rotated(Vector3.UP,yaw)
		check(RemoteAthlete.local_travel_direction(travel,yaw).distance_to(Vector2(0,-1))<0.0001,"NPC actual forward travel")
		var lateral: Vector3=Vector3.RIGHT.rotated(Vector3.UP,yaw)
		check(RemoteAthlete.local_travel_direction(lateral,yaw).distance_to(Vector2(1,0))<0.0001,"NPC actual lateral travel")
	for identity in range(30):
		check(absf(Athlete.idle_gaze(59.99999,identity)-Athlete.idle_gaze(0.0,identity))<0.0001,"Idle gaze continuous across network clock wrap")
	check(not is_equal_approx(Athlete.idle_gaze(8.0,1),Athlete.idle_gaze(8.0,2)),"Resident gaze varies with identity")
	# Camera/body yaw conversion must preserve the same local gait direction.
	for yaw in [0.0,PI*0.5,-PI*0.5,PI]:
		var forward_intent: Dictionary=Steering.intent(Vector2(0.0,-1.0),yaw,yaw)
		var forward_local: Vector2=forward_intent.local
		check(forward_local.distance_to(Vector2(0.0,-1.0))<0.0001,"Forward gait changed under body yaw")
		var backward_intent: Dictionary=Steering.intent(Vector2(0.0,1.0),yaw,yaw)
		var backward_local: Vector2=backward_intent.local
		check(backward_local.distance_to(Vector2(0.0,1.0))<0.0001,"Backward gait changed under body yaw")
		var side_intent: Dictionary=Steering.intent(Vector2(1.0,0.0),yaw,yaw)
		var side_local: Vector2=side_intent.local
		check(side_local.distance_to(Vector2(1.0,0.0))<0.0001,"Strafe gait changed under body yaw")
	var a: Athlete = Athlete.new()
	root.add_child(a)
	if not a.anatomical_model.loaded:
		push_error("Character mesh did not load")
		quit(1)
		return
	var model = a.anatomical_model
	var growth: Array = [0.0,0.0,0.0,0.0,0.0,0.0]
	a.walk(0.0,0.0,growth)
	check_rig(a)
	# Idle must animate gently while both feet stay fixed.
	var idle_start: Vector3 = a.last_pose["hip"]
	var idle_ankles: Array = a.last_pose["ankles"].duplicate()
	var idle_motion: float = 0.0
	for frame in range(120):
		a.walk(1.0/60.0,0.0,growth)
		check_rig(a)
		idle_motion = maxf(idle_motion,Vector3(a.last_pose["hip"]).distance_to(idle_start))
		check(a.last_pose["ankles"]==idle_ankles,"Idle moved its feet")
	check(idle_motion>0.003 and idle_motion<0.025,"Idle weight shift out of bounds")
	for foot in [7,13]:
		var rest_rotation: Quaternion = model.rig.get_bone_rest(foot).basis.get_rotation_quaternion()
		check(absf(rest_rotation.dot(model.rig.get_bone_pose_rotation(foot)))>0.9999,"Standing shoe is twisted away from its rest frame")
		var ankle_position: Vector3 = model.rig.get_bone_pose_position(foot)
		check(absf(ankle_position.y-model.rest_a[foot].y)<0.004,"Standing ankle height differs from shoe rest height")
	# Straight-line locomotion, then a gradual turn, followed by stopping.
	var previous_planted: Array[bool] = [false,false]
	var previous_points: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
	var dt: float = 1.0/60.0
	for frame in range(240):
		var speed: float = 2.6 if frame<180 else 0.0
		if frame>=90 and frame<180:
			a.rotation.y += 0.006
		a.position += Vector3.FORWARD.rotated(Vector3.UP,a.rotation.y)*speed*dt
		a.walk(dt,speed,growth)
		check_rig(a)
		for foot in range(2):
			var index: int = 7+foot*6
			var point: Vector3 = a.to_global(model.rig.get_bone_pose_position(index))
			if a.planted[foot] and previous_planted[foot] and a.plant_points[foot].is_equal_approx(previous_points[foot]):
				var anchor: Vector3 = a.plant_points[foot]
				var error: float = Vector2(point.x-anchor.x,point.z-anchor.z).length()
				max_stance_error = maxf(max_stance_error,error)
				check(error<0.035,"Support foot slipped: "+str(error))
			previous_points[foot] = a.plant_points[foot]
			previous_planted[foot] = a.planted[foot]
		await process_frame
	check(a.gait_speed<0.001,"Gait must settle after stopping")
	# Sprint and return to walking, preserving rigid links and network speed range.
	for frame in range(180):
		var speed: float = Athlete.RUN_SPEED if frame<120 else Athlete.WALK_SPEED
		a.position += Vector3.FORWARD.rotated(Vector3.UP,a.rotation.y)*speed*dt
		a.walk(dt,speed,growth)
		check_rig(a)
		if frame==100:
			check(absf(a.gait_speed-Athlete.RUN_SPEED)<0.001,"Run speed must settle")
		await process_frame
	check(absf(a.gait_speed-Athlete.WALK_SPEED)<0.001,"Run must blend back to walk")
	# Human locomotion at all body shapes: walking double support, running
	# flight and bent elbows, opposite pelvis/chest motion and stable feet.
	a.rotation = Vector3.ZERO
	for shape in [0.0,0.5,1.0]:
		growth = [shape,shape,shape,shape,shape,shape]
		for pace in [Athlete.WALK_SPEED,Athlete.RUN_SPEED]:
			a.walk(0.0,pace,growth)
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
				a.walk(dt,pace,growth)
				check_rig(a)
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
					min_walk_hip = minf(min_walk_hip,pelvis.y)
					max_walk_hip = maxf(max_walk_hip,pelvis.y)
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
						max_ground_penetration = maxf(max_ground_penetration,-sole_point.y)
						check(sole_point.y>=-0.008,"Shoe penetrates ground: "+str(sole_point.y))
					if a.planted[foot]:
						var point: Vector3 = a.to_global(model.rig.get_bone_pose_position(7+foot*6))
						var anchor: Vector3 = a.plant_points[foot]
						check(Vector2(point.x-anchor.x,point.z-anchor.z).length()<0.035,"New gait lost planted foot")
						var local_ankle: Vector3 = model.rig.get_bone_pose_position(7+foot*6)
						var h: float = (model.rest_a[7].y+model.rest_a[13].y)*0.5
						var roll: Vector3 = a.shoe_roll_offset(float(a.last_pose["pitch"][foot]),float(gait["foot_yaws"][foot]),h)
						var reference: Vector3 = a.to_global(local_ankle-roll)
						var sole: Vector3 = a.sole_anchors[foot]
						var error: float = Vector2(reference.x-sole.x,reference.z-sole.z).length()
						max_sole_error = maxf(max_sole_error,error)
						check(error<0.035,"Heel-toe contact slipped: "+str(error))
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
				await process_frame
			if pace==Athlete.WALK_SPEED:
				check(twist_correlation<0.0,"Walking torso must counter-rotate over the full stride")
				check(double_support>0 and flight_frames==0,"Walking must have double support")
				check(bend_max>0.86,"Walking arms never relax")
			else:
				check(flight_frames>0 and double_support==0,"Running needs a flight phase")
				# In the recorded gait, absolute shoulder and pelvic yaw may
				# have the same sign. The spine twists RELATIVE to the pelvis.
				check(relative_twist_correlation<0.0,"Captured spine must counter-rotate relative to pelvis")
				check(relative_twist_max-relative_twist_min>0.14,"Captured spine must articulate")
				check(relative_twist_max-relative_twist_min<0.5,"Excessive spinal twist")
				check(peak_lift>0.29 and peak_lift<0.66,"Captured running heel recovery out of bounds")
				check(peak_knee_drive>0.25,"Sprint lacks forward knee drive")
				check(min_torso_lean>0.07 and min_torso_lean<0.22,"Captured running torso lean out of bounds")
				check(arm_range_max-arm_range_min>0.09,"Captured running shoulders have no swing")
				check(largest_pelvis_step<0.065,"Sprint pelvis jumps between frames: "+str(largest_pelvis_step))
				check(largest_rotation_step<0.80,"Sprint joint snaps between frames: %.3f bone=%d frame=%d" % [largest_rotation_step,largest_rotation_bone,largest_rotation_frame])
				print("Sprint continuity: joint rotation=",largest_rotation_step," pelvis delta=",largest_pelvis_step," bone=",largest_rotation_bone," frame=",largest_rotation_frame)
				print("Sprint shape=",shape," lift=",peak_lift," knee=",peak_knee_drive," lean=",min_torso_lean," arm swing=",arm_range_max-arm_range_min)
				check(bend_max<0.70 and bend_min> -0.45,"Captured running elbow bend out of range")
				check(bend_max-bend_min>0.20,"Running elbow locked at one angle")
				check(max_wrist_bend<0.26,"Running wrist bent too far: "+str(max_wrist_bend))
				check(min_hand_clearance>0.08,"Running hand crosses torso: "+str(min_hand_clearance))
				check(largest_arm_step<0.45,"Arm rotation discontinuity: "+str(largest_arm_step))
				print("Arm continuity: ",largest_arm_step," rad per frame")
				print("Arm review: wrist bend=",max_wrist_bend," side clearance=",min_hand_clearance," elbow range=",bend_min,"..",bend_max)
	check(max_walk_hip-min_walk_hip<0.145,"Walking pelvis sinks too far: "+str(max_walk_hip-min_walk_hip))
	check(min_walk_hip>0.78,"Walking pelvis crouches too low: "+str(min_walk_hip))
	print("Ground penetration=",max_ground_penetration," walk hip range=",min_walk_hip,"..",max_walk_hip)
	# Real gameplay acceleration, not an instant change of desired animation.
	a.position = Vector3.ZERO
	a.rotation = Vector3.ZERO
	a.walk(0.0,0.0,growth)
	var pace: float = 0.0
	var max_launch: float = 0.0
	var first_full: int = -1
	var first_stop: int = -1
	var max_brake: float = 0.0
	var prior_speed: float = 0.0
	for frame in range(420):
		var desired: float = Athlete.RUN_SPEED if frame<252 else 0.0
		pace = Athlete.locomotion_speed(pace,desired,dt)
		check(absf(pace-prior_speed)<=7.1*dt,"Movement speed snaps")
		if frame<252:
			check(pace>=prior_speed,"Acceleration must be monotonic")
		else:
			check(pace<=prior_speed,"Braking must be monotonic")
			check(prior_speed-pace<=4.05*dt,"Braking must ease rather than snap")
			if first_stop<0 and pace<=0.001:
				first_stop=frame
			if frame==269:
				check(pace>2.5 and pace<2.9,"Initial sprint braking too abrupt")
			if frame==305:
				check(pace>0.5 and pace<1.0,"Braking must pass through a slow walk")
		if frame==23:
			check(pace>0.25 and pace<0.9,"Initial sprint launch is too abrupt")
		if frame==71:
			check(pace>1.5 and pace<3.0,"Launch must pass through intermediate paces")
		if first_full<0 and is_equal_approx(pace,Athlete.RUN_SPEED):
			first_full=frame
		a.position += Vector3.FORWARD*pace*dt
		a.walk(dt,pace,growth)
		check_rig(a)
		var gait: Dictionary = a.last_pose.get("gait",{})
		max_launch = maxf(max_launch,float(gait.get("launch",0.0)))
		max_brake = maxf(max_brake,float(gait.get("brake_drive",0.0)))
		for foot in range(2):
			var bone: int = 7+foot*6
			var deform: Transform3D = model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
			for sample in Athlete.SOLE_PROFILE:
				var point: Vector3 = deform*(model.rest_a[bone]+Vector3(0,sample.y,sample.x))
				check(point.y>=-0.008,"Launch/stop sole penetrates ground")
		prior_speed=pace
		await process_frame
	check(first_full>=114 and first_full<=138,"Sprint should reach full speed in 1.9–2.3 seconds")
	check(max_launch>0.6,"Acceleration-specific body drive did not engage")
	check(first_stop>=329 and first_stop<=345,"Sprint braking should take 1.3–1.6 seconds")
	check(max_brake>0.65,"Braking body drive did not engage")
	check(pace<0.001 and a.gait_settle>=0.999,"Braking must return to a stable idle")
	print("Braking: ",float(first_stop-251)*dt," s, drive=",max_brake)
	print("Launch: full speed at ",float(first_full+1)*dt," s, drive=",max_launch)
	# Phase correction must not teleport the visible arms or skip a step.
	a.position = Vector3.ZERO
	a.rotation = Vector3.ZERO
	a.walk(0.0,Athlete.RUN_SPEED,growth)
	a.synchronize_gait_phase(0.95,true)
	a.synchronize_gait_phase(0.12)
	check(is_equal_approx(a.walk_phase,0.95),"Remote packet directly changed the displayed pose")
	var remote_prior: float = a.walk_phase
	var initial_error: float = absf(a.gait_phase_error)
	for frame in range(90):
		a.position += Vector3.FORWARD*Athlete.RUN_SPEED*dt
		a.walk(dt,Athlete.RUN_SPEED,growth)
		var step: float = wrapf(a.walk_phase-remote_prior,-0.5,0.5)
		check(step>0.0 and step<0.036,"Network phase correction skipped a frame: "+str(step))
		remote_prior=a.walk_phase
		check_rig(a)
		await process_frame
	check(absf(a.gait_phase_error)<initial_error*0.05,"Network phase does not converge")
	print("Remote gait phase residual: ",a.gait_phase_error)
	# Actual turning and deceleration rather than stationary walk sampling.
	a.position = Vector3.ZERO
	a.rotation = Vector3.ZERO
	a.walk(0.0,0.0,growth)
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
		a.walk(dt,current_speed,growth)
		max_bank=maxf(max_bank,absf(a.gait_turn_bank))
		check_rig(a)
		for foot in range(2):
			var jump: float = Vector3(a.last_pose["ankles"][foot]).distance_to(Vector3(previous_ankles[foot]))
			max_joint_jump = maxf(max_joint_jump,jump)
		previous_ankles = a.last_pose["ankles"].duplicate()
		await process_frame
	check(max_joint_jump<0.50,"Turn produced an excessive ankle jump: "+str(max_joint_jump))
	check(max_bank>0.04 and max_bank<=0.161,"Moving turns bank naturally")
	check(absf(a.gait_turn_bank)<0.01,"Stopped body returns upright")
	var reversal: Dictionary=Steering.step(0.0,0.0,PI,3.9,3.9,dt)
	check(absf(float(reversal.yaw))<0.025 and float(reversal.speed)<1.0,"Reversal brakes before rotating")
	var retreat_intent: Dictionary=Steering.intent(Vector2(0.0,1.0),0.0,0.0)
	var strafe_intent: Dictionary=Steering.intent(Vector2(1.0,0.0),0.0,0.0)
	var forward_intent: Dictionary=Steering.intent(Vector2(0.0,-1.0),PI*0.5,0.0)
	check(not bool(retreat_intent.rotate) and Vector3(retreat_intent.world).dot(Vector3.BACK)>0.999,"S retreats without turning the body")
	check(not bool(strafe_intent.rotate) and Vector3(strafe_intent.world).dot(Vector3.RIGHT)>0.999,"D strafes while preserving facing")
	check(bool(forward_intent.rotate) and Vector3(forward_intent.world).dot(Vector3.LEFT)>0.999,"W follows the camera heading")
	check(Vector2(retreat_intent.local).is_equal_approx(Vector2(0.0,1.0)),"Retreat direction remains local to the facing")
	check(Steering.reversing(Vector3.FORWARD,Vector3.BACK,2.0),"Full reversal requests braking")
	check(not Steering.reversing(Vector3.FORWARD,Vector3.RIGHT,2.0),"Quarter turn blends without a full stop")
	var blended_direction: Vector3=Steering.blend_direction(Vector3.FORWARD,Vector3.RIGHT,2.0,dt)
	check(blended_direction.is_finite() and blended_direction.x>0.0 and blended_direction.z<0.0,"Lateral direction blends without snapping")
	var blocked_forward: Vector3=MovementGuard.move(Vector3.ZERO,Vector3.FORWARD*0.45,Callable(self,"test_walk_blocked"),Callable(self,"test_walk_constrain"))
	var clear_retreat: Vector3=MovementGuard.move(Vector3.ZERO,Vector3.BACK*0.45,Callable(self,"test_walk_blocked"),Callable(self,"test_walk_constrain"))
	var clear_side: Vector3=MovementGuard.move(Vector3.ZERO,Vector3.RIGHT*0.45,Callable(self,"test_walk_blocked"),Callable(self,"test_walk_constrain"))
	check(blocked_forward.z>-0.30 and clear_retreat.z>0.40 and clear_side.x>0.40,"Collision guard still allows backing away and sidestepping")
	print("Turn bank=",max_bank," reversal target=",reversal.speed)
	check(a.gait_settle>=0.999 and a.gait_speed<0.001,"Stopping must finish in stable stance")
	print("Locomotion: sole error=",max_sole_error," max turn ankle delta=",max_joint_jump)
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
		check_rig(a)
		var gait: Dictionary=a.last_pose.get("gait",{})
		if frame>30:
			check(float(gait.get("backward",0.0))>0.65,"Backpedal pose does not face the travel direction")
		for foot in range(2):
			var ankle_now: Vector3=a.last_pose["ankles"][foot]
			max_retreat_ankle_step=maxf(max_retreat_ankle_step,ankle_now.distance_to(Vector3(prior_retreat_ankles[foot])))
			prior_retreat_ankles[foot]=ankle_now
			var bone: int=7+foot*6
			var deform: Transform3D=model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
			for sample in Athlete.SOLE_PROFILE:
				var point: Vector3=deform*(model.rest_a[bone]+Vector3(0,sample.y,sample.x))
				check(point.y>=-0.012,"Backpedal shoe penetrates ground")
		await process_frame
	check(max_retreat_ankle_step<0.50,"Backpedal foot trajectory snaps")
	check(a.motion_matching.current_id<0,"Backpedal must not use forward-only capture clips")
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
		check_rig(a)
		var gait: Dictionary=a.last_pose.get("gait",{})
		if frame>30:
			check(float(gait.get("strafe",0.0))>0.65,"Side-step pose does not preserve forward facing")
		check(Vector2(Vector3(a.last_pose["ankles"][0]).x-Vector3(a.last_pose["ankles"][1]).x,Vector3(a.last_pose["ankles"][0]).z-Vector3(a.last_pose["ankles"][1]).z).length()>0.12,"Side-step feet collapse into one another")
		for foot in range(2):
			var ankle_now: Vector3=a.last_pose["ankles"][foot]
			max_strafe_ankle_step=maxf(max_strafe_ankle_step,ankle_now.distance_to(Vector3(prior_strafe_ankles[foot])))
			prior_strafe_ankles[foot]=ankle_now
			var bone: int=7+foot*6
			var deform: Transform3D=model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
			for sample in Athlete.SOLE_PROFILE:
				var point: Vector3=deform*(model.rest_a[bone]+Vector3(0,sample.y,sample.x))
				check(point.y>=-0.012,"Side-step shoe penetrates ground")
		await process_frame
	check(max_strafe_ankle_step<0.50,"Side-step foot trajectory snaps")
	check(a.motion_matching.current_id<0,"Side-step must not use forward-only capture clips")
	# Returning from apparatus poses must preserve the real hand frame until
	# the gait solver takes over. Check the last blend frame and first stride.
	var max_return_jump: float = 0.0
	for ex in [0,5,6,14]:
		a.walk(0.0,0.0,growth)
		a.pose(ex,0.5,0.0,1.0,0.0,growth,0,false,1.0)
		var old_arm_rot: Array[Quaternion] = []
		for bone in [2,3,4,8,9,10]:
			old_arm_rot.append(model.rig.get_bone_pose_rotation(bone))
		for frame in range(30):
			a.walk(dt,0.0,growth)
			check_rig(a)
			var i: int = 0
			for bone in [2,3,4,8,9,10]:
				var rot: Quaternion = model.rig.get_bone_pose_rotation(bone)
				if frame>=16:
					max_return_jump = maxf(max_return_jump,rot.angle_to(old_arm_rot[i]))
				old_arm_rot[i]=rot
				i+=1
			await process_frame
		check(a.return_source.is_empty(),"Exercise return did not finish")
	check(max_return_jump<0.50,"Arm snaps at exercise return boundary: "+str(max_return_jump))
	print("Arm return boundary: ",max_return_jump," rad")
	# Sample all exercises, all pull-up grips and the three physique stages.
	for stage in [0.0,0.5,1.0]:
		growth = [stage,stage,stage,stage,stage,stage]
		for exercise in [0,1,2,3,4,5,6,10,11,12,13,14,15,16,17,18,19,20,21]:
			for grip in range(3 if exercise==0 else 1):
				a.walk(0.0,0.0,growth)
				for frame in range(13):
					a.pose(exercise,0.0,0.0,1.0,0.0,growth,grip,false,smoothstep(0.0,1.0,float(frame)/12.0))
					check_rig(a)
				for frame in range(21):
					a.pose(exercise,float(frame)/20.0,0.0,1.0,0.0,growth,grip)
					check_rig(a)
					for hand in range(2):
						max_grip_error = maxf(max_grip_error,model.last_target_errors[hand])
						if exercise!=19 or hand==1:
							check(model.last_target_errors[hand]<0.008,"Apparatus grip error: "+str(exercise)+"/"+str(grip)+": "+str(model.last_target_errors[hand]))
					await process_frame
				if exercise in [3,4]:
					for side in range(2):
						var base: int = 2+side*6
						for first in [base,base+3]:
							var start: Vector3 = model.rig.get_bone_pose_position(first)
							var mid: Vector3 = model.rig.get_bone_pose_position(first+1)
							var end: Vector3 = model.rig.get_bone_pose_position(first+2)
							check((mid-start).normalized().dot((end-mid).normalized())>0.96,"Full hold has bent limbs: "+str(exercise)+"/"+str(first))
				if exercise in [10,11,12,13,14,15,16,17,18,19,20,21,2]:
					for first in [2,8]:
						if exercise==21 or (exercise==19 and first==2):
							continue
						var upper: Vector3 = model.rig.get_bone_pose_position(first+1)-model.rig.get_bone_pose_position(first)
						var lower: Vector3 = model.rig.get_bone_pose_position(first+2)-model.rig.get_bone_pose_position(first+1)
						check(upper.normalized().dot(lower.normalized())>0.90,"Advanced exercise lockout: "+str(exercise)+"/"+str(first))
					if exercise in [14,15,16]:
						check(Vector3(a.last_pose["hip"]).y>0.40,"Floor hold hip collapsed")
						for foot in [7,13]:
							check(model.rig.get_bone_pose_position(foot).y>0.05,"Floor hold foot underground")
					if exercise==16:
						check(Vector3(a.last_pose["hip"]).y>Vector3(a.last_pose["shoulder"]).y+0.46,"Handstand not inverted")
					if exercise in [13,15,16,20,21]:
						for first in [5,11]:
							var upper: Vector3 = model.rig.get_bone_pose_position(first+1)-model.rig.get_bone_pose_position(first)
							var lower: Vector3 = model.rig.get_bone_pose_position(first+2)-model.rig.get_bone_pose_position(first+1)
							check(upper.normalized().dot(lower.normalized())>0.96,"Straight leg hold bent: "+str(exercise))
					if exercise==13:
						check(Vector3(a.last_pose["ankles"][0]).distance_to(Vector3(a.last_pose["ankles"][1]))>1.0,"Straddle is too narrow")
					if exercise==20:
						check(Vector3(a.last_pose["hip"]).z>Vector3(a.last_pose["shoulder"]).z+0.46,"Flag not extended sideways")
						check(Vector3(a.last_pose["hands"][0]).y>Vector3(a.last_pose["hands"][1]).y,"Flag hands are crossed")
					if exercise==21:
						for entry in range(21):
							a.pose(21,0.0,0.0,float(entry)/20.0,0.0,growth)
							check_rig(a)
							for hand in range(2):
								check(model.last_target_errors[hand]<0.008,"Front pull entry lost grip")
					if exercise in [2,17,18,19]:
						check(Vector3(a.last_pose["shoulder"]).y>3.10,"Muscle-up support too low")
					for frame in range(20,-1,-1):
						a.pose(exercise,float(frame)/20.0,0.0,1.0,0.0,growth,grip)
						check_rig(a)
						for hand in range(2):
							if exercise!=19 or hand==1:
								check(model.last_target_errors[hand]<0.008,"Return lost grip: "+str(exercise))
				for frame in range(22):
					a.walk(dt,0.0,growth)
					check_rig(a)
		# Live holds and transitions, not only isolated static samples.
		for exercise in [3,4,10,11,12,13,14,15,16,20,21]:
			a.walk(0.0,0.0,growth)
			a.pose(exercise,1.0,0.0,1.0,0.0,growth)
			var original: Dictionary = a.last_pose.duplicate(true)
			var motion: float = 0.0
			for frame in range(90):
				a.pose(exercise,1.0,0.0,1.0,0.0,growth,0,false,1.0,dt)
				check_rig(a)
				motion = maxf(motion,Vector3(a.last_pose["hip"]).distance_to(Vector3(original["hip"])))
				check(a.last_pose["hands"]==original["hands"],"Hold hand target moved")
				for hand in range(2):
					check(model.last_target_errors[hand]<0.008,"Live hold lost contact: "+str(exercise))
			check(motion>0.001 and motion<0.040,"Hold movement is absent/excessive: "+str(exercise))
		for pair in [[0,2],[4,20],[14,16],[19,0]]:
			a.walk(0.0,0.0,growth)
			a.pose(pair[0],1.0,0.0,1.0,0.0,growth)
			var before: Vector3 = a.last_pose["hip"]
			a.pose(pair[1],0.0,0.0,1.0,0.0,growth,0,false,1.0,dt)
			check(Vector3(a.last_pose["hip"]).distance_to(before)<0.06,"Exercise switch snapped")
			for frame in range(24):
				a.pose(pair[1],0.0,0.0,1.0,0.0,growth,0,false,1.0,dt)
				check_rig(a)
			check(a.switch_source.is_empty(),"Exercise switch never finished")
		for ex in [0,4,10,19,20,21]:
			a.walk(0.0,0.0,growth)
			a.pose(ex,1.0,0.0,1.0,0.0,growth)
			var before: Vector3 = a.last_pose["hip"]
			a.slip_pose(0.0,growth)
			check(Vector3(a.last_pose["hip"]).distance_to(before)<0.0001,"Slip snapped to another exercise")
			for frame in range(31):
				a.slip_pose(float(frame)/30.0,growth)
				check_rig(a)
			check(Vector3(a.last_pose["hip"]).distance_to(Vector3(a.standing_targets()["hip"]))<0.001,"Slip did not recover")
		# Fall and tuck lever used to share the same motion-mode integer.
		a.pose(10,1.0,0.0,1.0,0.0,growth)
		var tuck_start: Vector3 = a.last_pose["hip"]
		a.fall_pose(0.0,growth)
		check(Vector3(a.last_pose["hip"]).distance_to(tuck_start)<0.0001,"Tuck/fall state collision")
		# Dynamic exercise endpoints, including maximum physique and added load.
		for grip in range(3):
			a.pose(0,0.0,0.0,1.0,20.0,growth,grip)
			for first in [2,8]:
				var upper: Vector3 = model.rig.get_bone_pose_position(first+1)-model.rig.get_bone_pose_position(first)
				var lower: Vector3 = model.rig.get_bone_pose_position(first+2)-model.rig.get_bone_pose_position(first+1)
				check(upper.normalized().dot(lower.normalized())>0.94,"Pull-up dead hang has bent arms: "+str(grip))
			a.pose(0,1.0,0.5,1.0,20.0,growth,grip)
			check(Vector3(a.last_pose["head"]).y>2.76,"Pull-up did not clear bar")
			check(a.hanging.visible,"Pull-up weight missing")
		a.pose(5,1.0,0.5,1.0,20.0,growth)
		for first in [2,8]:
			var upper: Vector3 = model.rig.get_bone_pose_position(first+1)-model.rig.get_bone_pose_position(first)
			var lower: Vector3 = model.rig.get_bone_pose_position(first+2)-model.rig.get_bone_pose_position(first+1)
			check(upper.normalized().dot(lower.normalized())>0.94,"Dip top has bent arms")
		check(absf(Vector3(a.last_pose["hands"][0]).y-1.20)<0.0001,"Dip hand is not on rail")
		var bench_feet: Array = []
		for failed in [false,true]:
			for frame in range(21):
				a.pose(6,float(frame)/20.0,0.7,1.0,100.0,growth,0,failed)
				check_rig(a)
				check(absf(a.bar.rotation.z)<0.0001,"Bench bar rotated away from hands")
				for hand in range(2):
					check(model.last_target_errors[hand]<0.008,"Bench palm lost bar on failed/loaded rep")
				if bench_feet.is_empty():
					bench_feet = a.last_pose["ankles"].duplicate()
				check(a.last_pose["ankles"]==bench_feet,"Bench foot targets moved")
				await process_frame
		for full_turn in [false,true]:
			a.pose(0,0.0,0.0,1.0,0.0,growth)
			var hang: Dictionary = a.last_pose.duplicate(true)
			for frame in range(31):
				a.airborne_pose(float(frame)/30.0,growth,full_turn)
				check_rig(a)
			check(Vector3(a.last_pose["hip"]).distance_to(Vector3(hang["hip"]))<0.0001,"Flight did not return to catch pose")
			check(Vector3(a.last_pose["hands"][0]).distance_to(Vector3(hang["hands"][0]))<0.0001,"Flight did not return to grip")
		for frame in range(31):
			a.fall_pose(float(frame)/30.0,growth)
			check_rig(a)
		check(Vector3(a.last_pose["hip"]).y<0.25,"Fall did not land")
		a.walk(0.0,0.0,growth)
	# Turn in place in both directions. The support foot remains still
	# while the other lifts; the body follows with bounded angular inertia.
	for shape in [0.0,0.5,1.0]:
		growth=[shape,shape,shape,shape,shape,shape]
		a.position=Vector3.ZERO
		a.rotation=Vector3.ZERO
		a.walk(0.0,0.0,growth)
		a.walk(dt,0.0,growth)
		var lifted: int=0
		var fixed: int=0
		var prior: Array=a.last_pose.ankles.duplicate()
		var old_world: Array=[a.to_global(prior[0]),a.to_global(prior[1])]
		for frame in range(180):
			if frame<45:
				a.rotation.y+=PI/45.0
			elif frame>=90 and frame<135:
				a.rotation.y-=PI/45.0
			a.walk(dt,0.0,growth)
			check_rig(a)
			var now: Array=[a.to_global(a.last_pose.ankles[0]),a.to_global(a.last_pose.ankles[1])]
			var min_delta: float=minf(Vector3(now[0]).distance_to(old_world[0]),Vector3(now[1]).distance_to(old_world[1]))
			if min_delta<0.003:
				fixed+=1
			for i in range(2):
				if Vector3(a.last_pose.ankles[i]).y>model.rest_a[7+i*6].y+0.025:
					lifted+=1
				check(Vector3(now[i]).distance_to(old_world[i])<0.22,"Pivot foot jumped")
			old_world=now
		check(lifted>10 and fixed>60,"Pivot should lift a foot and keep support")
		check(not a.turn_motion.active and absf(a.turn_motion.lag)<0.01,"Pivot settles")
		# Physics-driven training fall from an actual mounted position.
		a.pose(0,0.0,0.0,1.0,0.0,growth)
		for frame in range(145):
			a.physical_fall_pose(minf(1.0,float(frame)*dt/0.72),growth,dt)
			check_rig(a)
		check(a.physical_fall!=null and a.physical_fall.landed,"Physical fall contacts ground")
		check(Vector3(a.last_pose.hip).y<0.40,"Physical fall settles low")
		a.walk(0.0,0.0,growth)
	# A small network/world correction during a planted pivot used to leave
	# TurnMotion holding world-space anchors at the old location. Re-seed
	# both foot contacts before the next stance/swing transition.
	# Directional-gait stress above must not leak its local input into this
	# independent forward-only root-correction regression.
	a.set_gait_direction(Vector2(0.0,-1.0))
	a.position=Vector3.ZERO
	a.rotation=Vector3.ZERO
	a.walk(0.0,0.0,growth)
	a.walk(dt,0.0,growth)
	for frame in range(16):
		a.rotation.y+=0.07
		a.walk(dt,0.0,growth)
	check(a.turn_motion.active,"Pivot stress setup did not enter planted turning")
	a.position+=Vector3(0.25,0.0,-0.20)
	a.walk(dt,0.0,growth)
	check(not a.turn_motion.active,"Pivot retained stale anchors after root correction")
	check(a.turn_motion.last_position.distance_to(a.global_position)<0.0001,"Pivot did not rebase to corrected root position")
	for foot in range(2):
		var ankle: Vector3=a.last_pose.ankles[foot]
		check(absf(ankle.x)<0.45 and ankle.y>0.02 and ankle.y<0.20 and absf(ankle.z)<0.45,"Corrected pivot produced an unreachable ankle")
		check(a.sole_anchors[foot]==Vector3.ZERO,"Corrected pivot retained an old sole anchor")
		check(a.last_gait_world[foot].distance_to(a.to_global(ankle))<0.0001,"Corrected pivot cached a stale foot position")
	var corrected_prior: Array=a.last_pose.ankles.duplicate()
	for frame in range(90):
		var recovery_pace: float=1.6 if frame<24 else (Athlete.WALK_SPEED if frame<52 else 0.0)
		a.position+=Vector3.FORWARD.rotated(Vector3.UP,a.rotation.y)*recovery_pace*dt
		a.walk(dt,recovery_pace,growth)
		check_rig(a)
		for foot in range(2):
			var jump: float=Vector3(a.last_pose.ankles[foot]).distance_to(Vector3(corrected_prior[foot]))
			check(jump<0.50,"First stride after root correction snapped a foot")
		corrected_prior=a.last_pose.ankles.duplicate()
	# Degenerate and unreachable limb goals must clamp without NaN or scaling.
	for goal in [Vector3.ZERO,Vector3.DOWN*10.0,Vector3.RIGHT*0.01]:
		var points: PackedVector3Array = model.solve_limb(Vector3.ZERO,goal,Vector3.DOWN,0.26,0.27)
		check(points[0].is_finite() and points[1].is_finite(),"Degenerate IK")
		check(absf(points[0].length()-0.26)<0.0001,"First link length")
		check(absf(points[0].distance_to(points[1])-0.27)<0.0001,"Second link length")
	# Bench entries: four distinct ways to sit, reach and lie back.
	var bench_midpoints: Array[Dictionary]=[]
	for style in range(4):
		var bench_actor: Athlete=Athlete.new()
		root.add_child(bench_actor)
		bench_actor.bench_entry_style=style
		bench_actor.walk(0.0,0.0,growth)
		var previous_hip: Vector3=bench_actor.last_pose["hip"]
		var max_mount_step:=0.0
		for frame in range(37):
			var progress:=float(frame)/36.0
			bench_actor.pose(6,0.0,0.0,1.0,60.0,growth,0,false,progress,dt,6)
			check_rig(bench_actor)
			var current_hip: Vector3=bench_actor.last_pose["hip"]
			max_mount_step=maxf(max_mount_step,current_hip.distance_to(previous_hip))
			previous_hip=current_hip
			if frame==18:
				bench_midpoints.append(bench_actor.last_pose.duplicate(true))
		check(max_mount_step<0.16,"Bench entry has a visible pose snap: style "+str(style))
		var previous_exit: Vector3=bench_actor.last_pose["hip"]
		var max_exit_step:=0.0
		for frame in range(1,37):
			var progress:=1.0-float(frame)/36.0
			bench_actor.pose(6,0.0,0.0,1.0,60.0,growth,0,false,progress,dt,6)
			check_rig(bench_actor)
			var current_exit: Vector3=bench_actor.last_pose["hip"]
			max_exit_step=maxf(max_exit_step,current_exit.distance_to(previous_exit))
			previous_exit=current_exit
		check(max_exit_step<0.16,"Bench dismount has a visible pose snap: style "+str(style))
		check(Vector3(bench_actor.last_pose["hip"]).distance_to(Vector3(bench_actor.standing_targets()["hip"]))<0.002,"Bench dismount must return to standing: style "+str(style))
		bench_actor.queue_free()
	await process_frame
	for style in range(1,bench_midpoints.size()):
		var difference:=Vector3(bench_midpoints[0]["hip"]).distance_to(Vector3(bench_midpoints[style]["hip"]))+Vector3(bench_midpoints[0]["shoulder"]).distance_to(Vector3(bench_midpoints[style]["shoulder"]))+Vector3(bench_midpoints[0]["hands"][0]).distance_to(Vector3(bench_midpoints[style]["hands"][0]))
		check(difference>0.045,"Bench entry styles look too similar: "+str(style))
	# Pull-up bars and parallel bars use staged hand-first entries. Each path
	# must stay continuous, finish on the real apparatus anchors, and reverse.
	for ex in [0,5]:
		var entry_midpoints: Array[Dictionary]=[]
		for style in range(4):
			var bar_actor: Athlete=Athlete.new()
			root.add_child(bar_actor)
			bar_actor.equipment_entry_style=style
			bar_actor.walk(0.0,0.0,growth)
			var previous_hip: Vector3=bar_actor.last_pose["hip"]
			var max_step:=0.0
			for frame in range(37):
				var progress:=float(frame)/36.0
				bar_actor.pose(ex,0.0,0.0,1.0,0.0,growth,0,false,progress,dt,ex)
				check_rig(bar_actor)
				var current_hip: Vector3=bar_actor.last_pose["hip"]
				max_step=maxf(max_step,current_hip.distance_to(previous_hip))
				previous_hip=current_hip
				if frame==18:
					entry_midpoints.append(bar_actor.last_pose.duplicate(true))
			check(max_step<0.16,"Equipment mount snaps: ex="+str(ex)+" style="+str(style))
			var anchor_y: float=2.65 if ex==0 else 1.20
			for side in range(2):
				check(absf(Vector3(bar_actor.last_pose["hands"][side]).y-anchor_y)<0.001,"Equipment hand misses final anchor ex="+str(ex))
				check(bar_actor.anatomical_model.last_target_errors[side]<0.008,"Equipment hand IK loses contact ex="+str(ex))
			var previous_exit: Vector3=bar_actor.last_pose["hip"]
			var max_exit_step:=0.0
			for frame in range(1,37):
				var progress:=1.0-float(frame)/36.0
				bar_actor.pose(ex,0.0,0.0,1.0,0.0,growth,0,false,progress,dt,ex)
				check_rig(bar_actor)
				var current_exit: Vector3=bar_actor.last_pose["hip"]
				max_exit_step=maxf(max_exit_step,current_exit.distance_to(previous_exit))
				previous_exit=current_exit
			check(max_exit_step<0.16,"Equipment dismount snaps ex="+str(ex)+" style="+str(style))
			check(Vector3(bar_actor.last_pose["hip"]).distance_to(Vector3(bar_actor.standing_targets()["hip"]))<0.002,"Equipment dismount does not return to standing ex="+str(ex))
			bar_actor.queue_free()
		await process_frame
		for style in range(1,entry_midpoints.size()):
			var difference:=Vector3(entry_midpoints[0]["hip"]).distance_to(Vector3(entry_midpoints[style]["hip"]))+Vector3(entry_midpoints[0]["shoulder"]).distance_to(Vector3(entry_midpoints[style]["shoulder"]))+Vector3(entry_midpoints[0]["hands"][0]).distance_to(Vector3(entry_midpoints[style]["hands"][0]))
			check(difference>0.035,"Equipment entry styles look too similar ex="+str(ex)+" style="+str(style))
	check(is_equal_approx(NpcCrowd.EQUIPMENT_MOUNT_DURATION,0.62),"NPC mount duration matches the player")
	check(is_equal_approx(NpcCrowd.equipment_exit_blend(0.0),1.0),"NPC exit starts fully mounted")
	check(is_equal_approx(NpcCrowd.equipment_exit_blend(0.31),0.5),"NPC exit uses a smooth half-way release")
	check(is_equal_approx(NpcCrowd.equipment_exit_blend(0.62),0.0),"NPC exit reaches standing endpoint")
	check(NpcCrowd.snapshot_mounted("exit",0.5),"NPC remains in equipment pose during exit")
	check(not NpcCrowd.snapshot_mounted("exit",0.0),"NPC releases station after exit")
	var remote_style:=RemoteAthlete.new()
	root.add_child(remote_style)
	remote_style.set_motion({"equipment_entry_style":3,"bench_entry_style":2,"gait_direction":[0,1]})
	check(remote_style.actor.equipment_entry_style==3 and remote_style.actor.bench_entry_style==2,"Co-op peer must replay the host's equipment entry variants")
	check(remote_style.actor.gait_direction_target.is_equal_approx(Vector2(0.0,1.0)),"Co-op peer receives backpedal gait direction")
	remote_style.queue_free()
	await process_frame
	print("Animation regression: length error=",max_length_error," grip error=",max_grip_error," stance error=",max_stance_error," failures=",failures)
	quit(0 if failures==0 else 1)
