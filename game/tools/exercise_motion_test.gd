extends SceneTree
const Athlete=preload("res://athlete.gd")
const Motion=preload("res://exercise_motion.gd")
const PoseSolver=preload("res://body_pose_solver.gd")
const Remote=preload("res://remote_athlete.gd")
const Balance=preload("res://training_balance.gd")
var failures:=0
var max_contact:=0.0
var max_step:=0.0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		if failures<=100:
			push_error(msg)
func _run() -> void:
	check_bend_plane_convergence()
	var a:=Athlete.new()
	root.add_child(a)
	var model=a.anatomical_model
	var total:=0
	for profile in [[167,0.0,1.0/60.0],[178,0.7,1.0/30.0],[195,1.3,1.0/120.0]]:
		a.set_height_cm(profile[0])
		var growth: Array=[]
		for group in range(6):
			growth.append(float(profile[1]))
		var dt: float=profile[2]
		for ex in range(Balance.EXERCISE_COUNT):
			a.walk(0.0,0.0,growth)
			var pose_ex: int=0 if ex in [7,8,9] else ex
			var weight: float=80.0 if ex in [6,Balance.SQUAT] else (15.0 if ex in [0,1,2,5] else 0.0)
			if ex==23:weight=18.0
			elif ex in [24,25,26,27]:weight=8.0
			elif ex==29:weight=7.5
			var base: Array=[]
			var prior: Vector3=Vector3.ZERO
			var previous_arm_transforms: Array[Transform3D]=[]
			var previous_leg_rotations: Array[Quaternion]=[]
			for frame in range(61):
				var t: float=float(frame)/60.0
				var p: float=0.5-0.5*cos(t*TAU) if ex not in Balance.STATICS else smoothstep(0.0,0.5,t)
				if ex in [7,8]:
					p*=0.4
				elif ex==9:
					p=0.0
				a.pose(pose_ex,p,0.15*sin(t*TAU),0.94,weight,growth,0,false,1.0,dt,ex)
				total+=1
				var pose: Dictionary=a.last_pose
				check(Vector3(pose.hip).is_finite() and Vector3(pose.shoulder).is_finite(),"Finite exercise pose %d"%ex)
				if frame>0:
					max_step=maxf(max_step,prior.distance_to(Vector3(pose.hip)))
				prior=pose.hip
				if ex==Balance.SQUAT:
					if base.is_empty():
						base=pose.ankles.duplicate()
					for side in range(2):
						check(Vector3(base[side]).distance_to(Vector3(pose.ankles[side]))<0.0001,"Squat keeps both feet planted")
						check(Vector3(pose.hands[side]).y-a.bar.position.y<0.001,"Squat hands follow carried bar")
				elif ex>=23:
					# A dumbbell, preacher bar or suspended ring travels with its user's hands.
					# Verify contact against the live rendered prop rather than a fixed world point.
					check(a.hand_equipment!=null and a.hand_equipment.visible and a.hand_equipment.active_ex==ex,"Correct carried apparatus %d"%ex)
					for side in range(2):
						var hand:Vector3=Vector3(pose.hands[side])*a.stature_scale
						check(hand.distance_to(a.hand_equipment.contact_points[side])<0.00001,"Moving apparatus lost palm: %d"%ex)
						if ex>=28:
							var strap=a.hand_equipment.straps[side]
							var fixed:Vector3=Vector3((-1 if side==0 else 1)*preload("res://special_apparatus_motion.gd").RING_TOP_X,preload("res://special_apparatus_motion.gd").RING_TOP_Y,0)
							check((strap.position+strap.basis.y*.5).distance_to(fixed)<0.00001,"Strap lost fixed rail: %d"%ex)
				elif ex!=6:
					if base.is_empty():
						base=pose.hands.duplicate()
					for side in range(2):
						if ex!=19 or side==1:
							check(Vector3(base[side]).distance_to(Vector3(pose.hands[side]))<0.0001,"Fixed equipment anchor moved: %d"%ex)
				else:
					check(absf(Vector3(pose.hands[0]).y-a.bar.position.y)<0.001,"Bench follows bar")
				for side in range(2):
					if ex==19 and side==0:
						continue
					var error: float=model.last_target_errors[side]*a.stature_scale
					max_contact=maxf(max_contact,error)
					check(error<0.035,"Live grip %.4f, ex=%d height=%d frame=%d"%[error,ex,profile[0],frame])
				for bone in range(44):
					check(model.rig.get_bone_pose_rotation(bone).is_finite(),"Finite joint")
					check(model.rig.get_bone_pose_scale(bone).is_equal_approx(Vector3.ONE),"Rigid bone")
				# Finite rigid bones can still roll 180 degrees in one frame.
				# Measure local axial twist independently of the intended bend.
				for leg_index in range(6):
					var bone_index: int=[5,6,7,11,12,13][leg_index]
					var rotation: Quaternion=model.rig.get_bone_pose_rotation(bone_index)
					if previous_leg_rotations.size()==6:
						var delta: Quaternion=(previous_leg_rotations[leg_index].inverse()*rotation).normalized()
						var axial: float=absf(wrapf(2.0*atan2(delta.y,delta.w),-PI,PI))
						check(axial<0.35,"Exercise leg roll jump ex=%d frame=%d bone=%d twist=%.3f"%[ex,frame,bone_index,axial])
						previous_leg_rotations[leg_index]=rotation
					else:
						previous_leg_rotations.append(rotation)
				if ex==16:
					for foot_error in model.last_foot_errors:
						check(float(foot_error)*a.stature_scale<0.035,"Handstand foot target outside IK reach at frame %d"%frame)
				for arm_index in range(4):
					var bone_index: int = [2,3,8,9][arm_index]
					var current_transform: Transform3D=model.rig.get_bone_global_pose(bone_index)
					var current_basis: Basis=current_transform.basis.orthonormalized()
					if previous_arm_transforms.size()==4:
						var previous_transform: Transform3D=previous_arm_transforms[arm_index]
						var previous_basis: Basis=previous_transform.basis.orthonormalized()
						var axis_alignment: float=current_basis.y.normalized().dot(previous_basis.y.normalized())
						var delta_rotation: Quaternion=(previous_basis.get_rotation_quaternion().inverse()*current_basis.get_rotation_quaternion()).normalized()
						var twist_length: float=sqrt(delta_rotation.y*delta_rotation.y+delta_rotation.w*delta_rotation.w)
						var twist_angle: float=0.0
						if twist_length>0.0001:
							twist_angle=absf(wrapf(2.0*atan2(delta_rotation.y/twist_length,delta_rotation.w/twist_length),-PI,PI))
						var direction_threshold: float=0.35 if ex in [2,17,18,19] else 0.70
						check(axis_alignment>direction_threshold,"Exercise arm direction jump ex=%d frame=%d bone=%d axis=%.3f limit=%.2f dt=%.4f"%[ex,frame,bone_index,axis_alignment,direction_threshold,dt])
						check(twist_angle<1.20,"Exercise arm roll jump ex=%d frame=%d bone=%d twist=%.3f"%[ex,frame,bone_index,twist_angle])
					if previous_arm_transforms.size()<4:
						previous_arm_transforms.append(current_transform)
					else:
						previous_arm_transforms[arm_index]=current_transform
				if a.hanging.visible:
					var belt:=a.dip_belt
					check(belt.visible and belt.route.size()==5 and belt.used_links>8,"Missing physical belt chain")
					check(belt.route[0].distance_to(belt.anchor(0))<0.0001 and belt.route[-1].distance_to(belt.anchor(1))<0.0001,"Weight chain detaches from either belt eye")
					var bore:Vector3=a.hanging.transform*Vector3(0,0,a.chain.position.z)
					check(belt.route[1].lerp(belt.route[2],0.5).distance_to(bore)<0.0001,"Chain misses weight bore")
					check(absf(a.hanging.rotation.x)<=0.361,"Pendulum exceeds safety envelope")
			if ex in [7,8]:
				a.pose(0,0.0,0.0,1.0,0.0,growth)
				var catch_pose: Dictionary=a.last_pose.duplicate(true)
				for frame in range(31):
					a.airborne_pose(float(frame)/30.0,growth,ex==8)
				check(Vector3(a.last_pose.hip).distance_to(Vector3(catch_pose.hip))<0.001,"Trick lands at catch")
			await process_frame
	var motion:=Motion.new()
	motion.reset(0,0.0)
	for i in range(60):
		motion.step(0,float(i)/60.0,1.0/60.0,0.92,0.3,20.0,1.0,false)
	check(motion.speed>0.5 and motion.brace>0.65,"Concentric brace reacts to motion")
	for i in range(120):
		motion.step(0,59.0/60.0,1.0/60.0,1.0,0.0,0.0,1.0,false)
	check(absf(motion.speed)<0.01 and motion.brace<0.5,"Bracing relaxes after effort")
	motion.reset(0,0.0)
	var peak:=0.0
	for i in range(90):
		peak=maxf(peak,absf(motion.pendulum(Vector3(0,1.0,0.15*sin(float(i)/60.0*TAU)),1.0/60.0,20.0)))
	check(peak>0.01,"Weight actually responds to acceleration")
	for i in range(300):
		motion.pendulum(Vector3(0,1.0,0),1.0/60.0,20.0)
	check(absf(motion.weight_angle)<0.005,"Pendulum settles without perpetual motion")
	check_strength_styles(a)
	check_phase_motion()
	check_transition_endpoints(a)
	check_dead_hang_grip([0.0,0.0,0.0,0.0,0.0,0.0])
	var grip_motion:=Motion.new()
	grip_motion.strength_ratio=2.0
	grip_motion.reset(9,0.0)
	for i in range(90):
		grip_motion.step(9,float(i)/60.0,1.0/60.0,1.0,0.0,0.0,1.0,false)
	check(grip_motion.grip_tension<0.01,"Clean grip remains relaxed")
	grip_motion.strength_ratio=0.95
	for i in range(90):
		grip_motion.step(9,1.5+float(i)/60.0,1.0/60.0,1.0,0.0,0.0,1.0,false)
	check(grip_motion.grip_tension>0.80,"Near-limit grip tightens smoothly")
	print("Exercise motion: samples=",total," max contact=",max_contact," max hip step=",max_step," grip tension=",grip_motion.grip_tension," failures=",failures)
	quit(0 if failures==0 else 1)

# Exercise elbow history must converge to the authored pole even when
# the prior bend is exactly opposite. This reproduces a stuck turnover.
func check_bend_plane_convergence() -> void:
	var solver:=PoseSolver.new()
	var goal:=Vector3(0,0.35,0)
	var wanted:=Vector3.RIGHT
	for hz in [30,60,120]:
		var delta: float=1.0/float(hz)
		var previous:=Vector3.LEFT
		for frame in range(hz):
			var points: PackedVector3Array=solver.solve_limb(Vector3.ZERO,goal,wanted,0.26,0.27,previous,delta)
			var projected: Vector3=points[0]-Vector3.UP*points[0].y
			var bend: Vector3=projected.normalized()
			check(bend.is_finite(),"Bend direction is finite")
			check(previous.angle_to(bend)<=18.0*delta+0.001,"Bend change remains rate limited")
			check(absf(points[0].length()-0.26)<0.00001 and absf(points[0].distance_to(points[1])-0.27)<0.00001,"Bend smoothing preserves both bone lengths")
			check(points[1].distance_to(goal)<0.00001,"Bend smoothing preserves the equipment anchor")
			previous=bend
		check(previous.dot(wanted)>0.999,"Opposite elbow pole converges at %d Hz"%hz)

# Shared strength blend: no roster-specific variation and no contact drift.
func check_dead_hang_grip(growth: Array) -> void:
	var actor:=Athlete.new()
	root.add_child(actor)
	actor.walk(0.0,0.0,growth)
	var neutral: Array[Quaternion]=[]
	for bone in range(14,44):
		neutral.append(actor.anatomical_model.rig.get_bone_pose_rotation(bone))
	# game.gd deliberately routes the dead hang through pull-up IK while
	# retaining visual kind 9 for its passive-hang body motion.
	actor.pose(0,0.0,0.0,1.0,0.0,growth,0,false,1.0,1.0/60.0,9)
	var max_curl:=0.0
	for i in range(30):
		var current: Quaternion=actor.anatomical_model.rig.get_bone_pose_rotation(14+i)
		max_curl=maxf(max_curl,2.0*acos(clampf(absf(current.dot(neutral[i])),0.0,1.0)))
	check(max_curl>0.20,"Dead hang fingers must wrap around the bar")
	for side in range(2):
		check(actor.anatomical_model.last_target_errors[side]*actor.stature_scale<0.035,"Dead hang grip remains anchored")
	actor.queue_free()

func check_strength_styles(a: Athlete) -> void:
	check(is_equal_approx(Motion.strain_for_ratio(1.65),0.0),"Strong clean style")
	check(is_equal_approx(Motion.strain_for_ratio(0.9),1.0),"Near-limit grind style")
	check(Motion.strain_for_ratio(1.2)>Motion.strain_for_ratio(1.4),"Smooth force response")
	a.set_height_cm(178)
	var growth: Array=[0.0,0.0,0.0,0.0,0.0,0.0]
	for ex in [0,1,5,6]:
		var poses: Array=[]
		for ratio in [2.0,0.95]:
			a.walk(0.0,0.0,growth)
			a.pose(ex,0.5,0.0,1.0,40.0 if ex==6 else 0.0,growth,0,false,1.0,1.0/60.0,ex,ratio)
			var pose: Dictionary=a.last_pose.duplicate(true)
			poses.append(pose)
			for side in range(2):
				check(a.anatomical_model.last_target_errors[side]*a.stature_scale<0.035,"Strength style grip error ex=%d"%ex)
				if ex==6:
					check(absf(Vector3(pose.hands[side]).y-a.bar.position.y)<0.001,"Strength bench follows bar")
				elif poses.size()==2:
					check(Vector3(pose.hands[side]).distance_to(Vector3(poses[0].hands[side]))<0.0001,"Strength style keeps hands anchored")
				if poses.size()==2 and ex in [1,6]:
					check(Vector3(pose.ankles[side]).distance_to(Vector3(poses[0].ankles[side]))<0.0001,"Strength style keeps planted feet")
		if ex==6:
			check(absf(Vector3(poses[0].hands[0]).z-Vector3(poses[1].hands[0]).z)>0.001,"Different press trajectories")
		else:
			check(Vector3(poses[0].hip).distance_to(Vector3(poses[1].hip))>0.001,"Different effort poses ex=%d"%ex)
	var controller:=Motion.new()
	controller.strength_ratio=2.0
	controller.reset(0,0.5)
	controller.strength_ratio=0.95
	controller.step(0,0.5,1.0/60.0,1.0,0.0,0.0,1.0,false)
	check(controller.strain_blend>0.0 and controller.strain_blend<0.25,"No sudden style jump")
	for i in range(120):
		controller.step(0,0.5,1.0/60.0,1.0,0.0,0.0,1.0,false)
	check(controller.strain_blend>0.95,"Settles into heavy style")

func check_phase_motion() -> void:
	var m:=Motion.new()
	m.strength_ratio=0.95
	m.reset(6,0.0)
	var max_shake:=0.0
	for i in range(60):
		var p: float=float(i)/59.0
		m.step(6,p,1.0/60.0,1.0,0.0,80.0,1.0,false)
		var offset: Vector2=m.bench_shake(p)
		max_shake=maxf(max_shake,offset.length())
		check(offset.length()<=0.005,"Bar tremor remains bounded")
		check(absf(m.breath())<=1.0,"Breathing stays bounded")
	check(max_shake>0.0001,"Near-limit bar responds to effort")
	check(m.bench_shake(0.0).length()<0.00001 and m.bench_shake(1.0).length()<0.00001,"Bar endpoints stay exact")
	for i in range(120):
		m.step(6,1.0,1.0/60.0,1.0,0.0,80.0,1.0,false)
	check(m.drive_blend<0.01 and m.shake_gain<0.01,"Effort settles during a pause")
	m.strength_ratio=2.0
	m.reset(6,0.0)
	for i in range(60):
		m.step(6,float(i)/59.0,1.0/60.0,1.0,0.0,20.0,1.0,false)
	check(m.shake_gain<0.00001,"Clean press has no artificial bar tremor")

func check_transition_endpoints(a: Athlete) -> void:
	var mount:=0.0
	for i in range(60):
		mount=Remote.settle_channel(mount,1.0,0.15)
	check(mount==1.0,"Remote mount reaches exact endpoint")
	var release:=1.0
	for i in range(60):
		release=Remote.settle_channel(release,0.0,0.15)
	check(release==0.0,"Remote release reaches exact endpoint")
	var growth: Array=[0.0,0.0,0.0,0.0,0.0,0.0]
	a.walk(0.0,0.0,growth)
	a.pose(0,0.4,0.0,1.0,0.0,growth)
	a.airborne_pose(1.0,growth)
	a.airborne_pose(0.0,growth)
	check(a.airborne_progress==0.0,"Repeated flight resets progress")
	var first: Dictionary=a.last_pose.duplicate(true)
	a.airborne_pose(0.01,growth)
	check(Vector3(a.last_pose.hip).distance_to(Vector3(first.hip))<0.05,"Repeated flight starts smoothly")
	a.airborne_pose(1.0,growth)
	check(Vector3(a.last_pose.hip).distance_to(Vector3(a.airborne_catch.hip))<0.001,"Repeated flight returns to catch")
