extends RefCounted
# Exact numeric IK kernel. One private job per character. No Node or Resource
# access, no global RNG and no mutation of the shared rest-frame inputs.
const Physique=preload("res://anatomical_physique.gd")
const Tissue=preload("res://muscle_tissue.gd")
const BodyClearance=preload("res://body_clearance.gd")
var rest_a: PackedVector3Array
var rest_b: PackedVector3Array
var rest_frames: Array[Basis]
var stride_neutral_transposes: Array[Basis]=[]
var rest_lengths: PackedFloat64Array
var palm_frames: Array[Basis]
var palm_normals: PackedVector3Array
var finger_axes: PackedVector3Array
var positions:=PackedVector3Array()
var rotations: Array[Quaternion]=[]
var previous_arm_rotations: Array[Quaternion]=[]
var previous_bend_directions: Array[Vector3]=[]
var last_target_errors:=PackedFloat32Array([0.0,0.0])
var last_shoulder_corrections:=PackedFloat32Array([0.0,0.0])
var last_foot_errors:=PackedFloat32Array([0.0,0.0])
var muscle_flex:=PackedFloat32Array()
var joint_bends:=Vector4.ZERO
var head_t:=Transform3D.IDENTITY
var external_load: float=0.0
var dt: float=1.0/60.0
var tissue: Tissue
var pump: Array=[]
var tissue_motion_result: Array=[]
var held: float=0.0
var limp: bool=false

static func enabled() -> bool:
	return OS.get_cmdline_user_args().has("--experimental-workers") and not OS.has_feature("web") and DisplayServer.get_name()!="headless" and OS.get_processor_count()>=4 and not OS.get_cmdline_user_args().has("--single-thread-pose")

func solve(hip: Vector3, shoulder: Vector3, head: Vector3, knees: Array, ankles: Array, hands: Array, exercise: int, grip: int, contact: float, foot_pitch: Array, twist: float, gait: Dictionary) -> void:
	positions.resize(rest_a.size())
	rotations.resize(rest_a.size())
	muscle_flex.resize(16)
	contact = clampf(contact,0.0,1.0)
	var up: Vector3 = (shoulder-hip).normalized()
	if up.length_squared()<0.001:
		up = Vector3.UP
	var head_direction: Vector3 = (head-shoulder).normalized()
	if head_direction.length_squared()<0.001:
		head_direction = up
	# Keep the torso rigid. Standing keeps the pelvis in place; apparatus
	# poses prioritize the shoulder line so the grip remains reachable.
	if exercise == -1:
		shoulder = hip+up*bone_length(0)
	else:
		var rooted_hip: Vector3 = shoulder-up*bone_length(0)
		var rooted_shoulder: Vector3 = hip+up*bone_length(0)
		hip = hip.lerp(rooted_hip,contact)
		shoulder = rooted_shoulder.lerp(shoulder,contact)
	var right: Vector3 = Vector3.RIGHT.rotated(up,twist+(PI*contact if exercise==6 else 0.0))
	var back: Vector3 = right.cross(up).normalized()
	right = up.cross(back).normalized()
	if exercise==-1 and gait.has("ragdoll_right"):
		right=Vector3(gait["ragdoll_right"]).normalized()
		back=right.cross(up).normalized()
		if back.length_squared()<0.001:
			back=Vector3(gait.get("ragdoll_back",Vector3.BACK)).normalized()
		right=up.cross(back).normalized()
	var return_arms: Dictionary = gait.get("return_arm_state",{})
	var returning: bool = not return_arms.is_empty()
	var return_weight: float = float(gait.get("return_arm_blend",0.0))
	var locomotion: bool = exercise==-1 and gait.has("pelvis_yaw") and gait.has("pelvis_roll") and not returning
	var stable_stride: bool = locomotion and bool(gait.get("stride_frame",false))
	var use_gait_arms: bool = locomotion or returning
	var pelvis_right: Vector3 = right
	var pelvis_back: Vector3 = back
	if locomotion:
		pelvis_right = Vector3.RIGHT.rotated(Vector3.UP,float(gait.get("pelvis_yaw",0.0))).rotated(Vector3.BACK,float(gait.get("pelvis_roll",0.0)))
		pelvis_back = Vector3.BACK.rotated(Vector3.UP,float(gait.get("pelvis_yaw",0.0)))
		if gait.has("ragdoll_pelvis"):
			pelvis_right=Vector3(gait["ragdoll_pelvis"]).normalized()
			pelvis_back=pelvis_right.cross(up).normalized()
	var effort: Array=Physique.Balance.exercise_weights(exercise,grip,false) if exercise>=0 else [0.10,0.10,0.10,0.10,0.10,0.10]
	if gait.has("tool_kind") and int(gait.tool_kind)<Physique.Balance.EXERCISE_COUNT:
		effort=Physique.Balance.exercise_weights(int(gait.tool_kind),grip,float(gait.get("exercise_phase",0.0))>0.55)
	var exertion:=contact*clampf(0.75+external_load*0.35,0.0,1.0) if exercise>=0 else (0.82 if float(gait.get("curl",0.0))>0.8 else clampf(0.12+external_load*0.55,0.12,0.65))
	var exercise_grip: float=clampf(float(gait.get("exercise_grip",0.0)),0.0,1.0) if exercise>=0 else 0.0
	# The isolated physique studio can request visual co-contraction.
	# Gameplay actors never set this channel; it cannot grant training.
	var studio_flex:=clampf(float(gait.get("physique_flex",0.0)),0.0,1.0)
	if studio_flex>0.0:
		effort=[0.78,0.80,0.90,0.92,0.75,0.78]
		exertion=maxf(exertion,studio_flex)
	if exercise>=0 and gait.has("exercise_drive"):
		var drive: float=clampf(float(gait["exercise_drive"]),0.0,1.0)
		exertion*=lerpf(0.52,1.12,drive)
	for i in range(16):
		muscle_flex[i]=clampf(float(effort[Physique.SOURCE[i]])*exertion*1.65,0.0,1.0)
	var tissue_motion: Array=[]
	var bends:=Vector4.ZERO
	var wrist_goals: Array[Vector3] = []
	var directions: Array[Vector3] = []
	var palms: Array[Vector3] = []
	var radii: Array[float] = []
	var shoulders: Array[Vector3] = []
	var poles: Array[Vector3] = []
	for i in range(2):
		var side: float = -1.0 if i==0 else 1.0
		var x: Vector3 = right*side
		var offset: int = 2+i*6
		var s: Vector3 = shoulder+x*absf(rest_a[offset].x)
		if (stable_stride or returning) and gait.has("shoulder_offsets"):
			s += Vector3(gait["shoulder_offsets"][i])*(return_weight if returning else 1.0)
		var h: Vector3 = hands[i]
		var pole: Vector3 = x*(0.9 if grip==1 or exercise==6 else 0.30)+back*0.7
		if exercise==6:
			# Elbows tuck toward the lower chest, not directly sideways.
			pole = x*0.65+Vector3.BACK*0.60-Vector3.UP*0.40
		elif exercise==0:
			var flare: float = 0.85 if grip==1 else (0.12 if grip==2 else 0.36)
			pole = x*flare+back*(0.62 if grip==2 else 0.43)-up*0.90
		elif exercise in [2,17,18,19]:
			var turnover: float = smoothstep(h.y-0.45,h.y+0.45,s.y)
			pole = (x*0.30+Vector3.BACK*0.60-Vector3.UP*0.90).lerp(x*0.20+Vector3.BACK*0.95-Vector3.UP*0.22,turnover)
			if exercise==17:
				pole += x*0.08*sin(PI*turnover)
			elif exercise==19 and i==0:
				pole = x*0.80+Vector3.BACK*0.30
			elif exercise==19 and i==1:
				# Keep the loaded one-arm elbow closer to the torso through the
				# pull-to-support transition instead of sweeping it sideways.
				pole = (x*0.22+Vector3.BACK*0.78-Vector3.UP*0.50).lerp(x*0.16+Vector3.BACK*0.90-Vector3.UP*0.30,turnover)
		elif exercise==20:
			pole = Vector3.RIGHT*(-0.55 if i==0 else 0.55)+Vector3.BACK*0.85
		elif exercise==21:
			pole = x*0.40+Vector3.BACK*0.75-Vector3.UP*0.45
		elif exercise==Physique.Balance.SQUAT:
			pole=x*2.20+Vector3.BACK*0.45-Vector3.UP*1.35
		elif exercise in [14,15,16]:
			pole = x*0.08+Vector3.BACK*0.90
		elif exercise==5:
			pole = x*0.10+back*0.95-up*0.35
		elif exercise==1:
			pole = x*0.25+back
		if exercise in [0,1,2,5,6,17,18,19,21] and gait.has("exercise_speed"):
			# Technical elbow tracking is local to the moving upper arm. It
			# must never relocate the palms or move a loaded bar independently.
			var progress:=clampf(float(gait.get("exercise_phase",0.0)),0.0,1.0)
			var loaded_arc:=sin(PI*progress)
			var rising:=clampf(float(gait.get("exercise_ascent",0.0)),0.0,1.0)
			match exercise:
				6: # Tuck toward the lower ribs at the chest; open over the shoulder.
					pole+=x*(0.14*smoothstep(0.23,0.83,progress)-0.07)*(loaded_arc)+Vector3.BACK*0.09*(1.0-progress)*loaded_arc
				5: # Elbows travel rearward at the bottom, gather under the rails on the drive.
					pole+=back*(0.13-0.09*rising)*loaded_arc-x*0.045*loaded_arc
				1: # On descent follow the rib cage; flare less during the floor push.
					pole+=x*(0.065-0.10*rising)*loaded_arc+back*0.085*loaded_arc
			var motion: float=clampf(float(gait["exercise_speed"])/2.0,-1.0,1.0)
			var mid: float=sin(PI*clampf(float(gait.get("exercise_phase",0.0)),0.0,1.0))
			pole+=x*motion*mid*0.08+back*absf(motion)*mid*0.055
			# Near-limit repetitions subtly recruit shoulder/elbow drive during
			# ascent only. The existing IK still enforces the wrist and arm lengths.
			var strain: float=clampf(float(gait.get("exercise_strain",0.0)),0.0,1.0)
			var ascent: float=clampf(float(gait.get("exercise_ascent",0.0)),0.0,1.0)
			var grind: float=strain*ascent*mid*mid
			if exercise in [0,1,5,6]:
				pole+=x*grind*(0.14 if exercise==6 else 0.10)+back*grind*0.04
		if exercise==0 and gait.has("exercise_capture_poles"):
			var recorded: Vector3=gait.exercise_capture_poles[i]
			var contact_envelope:=sin(PI*clampf(float(gait.get("exercise_phase",0.0)),0.0,1.0))
			if recorded.length_squared()>0.0001:
				pole=pole.lerp(recorded.normalized(),0.24*contact_envelope)
		if gait.has("tool_poles"):pole=Vector3(gait.tool_poles[i])
		var relaxed_pole: Vector3 = back*0.4+x*0.18
		if use_gait_arms:
			relaxed_pole = gait["arm_poles"][i]
		if returning:
			var original_pole: Vector3 = return_arms["poles"][i]
			if original_pole.length_squared()<0.001:
				original_pole = pole.normalized()
			poles.append(original_pole.lerp(relaxed_pole.normalized(),return_weight))
		else:
			poles.append(relaxed_pole.lerp(pole,contact) if exercise!=-1 else relaxed_pole)
		var relaxed_direction: Vector3 = (h-s).normalized()
		if use_gait_arms:
			relaxed_direction = gait["hand_axes"][i]
		if relaxed_direction.length_squared()<0.001:
			relaxed_direction = -up
		var direction: Vector3 = Vector3(gait.tool_axes[i]) if gait.has("tool_axes") else hand_axis(exercise,grip,back,s,h)
		if direction.length_squared()<0.001:
			direction = relaxed_direction
		# Interpolate complete hand frames rather than vectors that can cancel
		# when the grip points in the opposite direction to the relaxed hand.
		var relaxed_palm: Vector3 = -x
		if use_gait_arms and gait.has("hand_palms"):
			relaxed_palm = gait["hand_palms"][i]
		var relaxed_frame: Basis = basis_along(Vector3.ZERO,relaxed_direction,relaxed_palm)
		var grip_palm:Vector3=Vector3(gait.tool_palms[i]) if gait.has("tool_palms") else (desired_palm(exercise,grip,side,direction) if exercise!=-1 else -x)
		var grip_frame: Basis = basis_along(Vector3.ZERO,direction,grip_palm)
		var hand_contact: float = 0.0 if exercise == 19 and i == 0 else contact
		var frame: Basis = relaxed_frame.slerp(grip_frame,hand_contact)
		if returning:
			var source_frame: Basis = return_arms["frames"][i]
			frame = source_frame.slerp(relaxed_frame,return_weight)
		direction = frame.y
		var palm: Vector3 = frame.z
		var grip_radius: float = 0.0
		if exercise==20:
			grip_radius = 0.075
		elif exercise in [0,2,3,4,9,10,11,12,13,17,18,19,21]:
			grip_radius = 0.034
		elif exercise == 5:
			grip_radius = 0.035
		elif exercise in [6,Physique.Balance.SQUAT]:
			grip_radius = 0.014
		if gait.has("tool_radii"):grip_radius=float(gait.tool_radii[i])
		grip_radius *= hand_contact
		directions.append(direction)
		palms.append(palm)
		radii.append(grip_radius)
		wrist_goals.append(h-direction*bone_length(offset+2)*0.52-palm*grip_radius)
		shoulders.append(s)
		last_shoulder_corrections[i] = 0.0
	# If the grip is just out of reach, translate the entire torso instead
	# of detaching a shoulder. Bound the adjustment; IK clips the remainder.
	var correction: Vector3 = Vector3.ZERO
	if exercise>=0 and exercise!=7:
		for iteration in range(6):
			for i in range(2):
				if exercise == 19 and i == 0:
					continue
				var offset: int = 2+i*6
				var delta: Vector3 = wrist_goals[i]-(shoulders[i]+correction)
				var limit: float = bone_length(offset)+bone_length(offset+1)-0.002
				if delta.length()>limit:
					correction = (correction+delta.normalized()*(delta.length()-limit)).limit_length(0.035*contact)
	hip += correction
	shoulder += correction
	drive_pose_only(0,hip,shoulder,back)
	var head_back: Vector3 = Vector3.BACK.rotated(Vector3.UP,twist*0.12+float(gait.get("head_yaw",0.0))) if locomotion else back
	if gait.has("ragdoll_back"):
		head_back=Vector3(gait["ragdoll_back"])
	head_t = drive_bone(1,shoulder,shoulder+head_direction*bone_length(1),head_back)
	for i in range(2):
		var side: float = -1.0 if i==0 else 1.0
		var x: Vector3 = right*side
		var offset: int = 2+i*6
		var s: Vector3 = shoulders[i]+correction
		last_shoulder_corrections[i] = correction.length()
		# Temporal elbow continuity is needed for bar turnover only. Free
		# locomotion, combat and other exercises use their authored bend poles;
		# inheriting the last pose can lock an elbow on the wrong side of the torso.
		var previous_elbow_bend: Vector3 = previous_bend_directions[i] if (exercise in [2,17,18,19] or int(gait.get("tool_kind",-1)) in [28,29,30,31]) and previous_bend_directions.size()==4 else Vector3.ZERO
		var arm: PackedVector3Array = solve_limb(s,wrist_goals[i],poles[i],bone_length(offset),bone_length(offset+1),previous_elbow_bend,dt)
		if exercise==-1 and bool(gait.get("social_legs",false)) and gait.has("social_clearance"):
			arm=fit_social_arm(arm,s,wrist_goals[i],poles[i],previous_elbow_bend,offset,directions[i],shoulder,up,right,back,side,gait.social_clearance)
		var upper_axis: Vector3=(arm[0]-s).normalized()
		var fore_axis_flex: Vector3=(arm[1]-arm[0]).normalized()
		var bend:=0.5*(1.0-upper_axis.dot(fore_axis_flex))
		var arm_load:=exertion*clampf(maxf(0.38,float(effort[3])*1.75),0.0,1.0)
		muscle_flex[11+i]=smoothstep(0.08,0.82,bend)*arm_load
		muscle_flex[13+i]=(1.0-smoothstep(0.10,0.72,bend))*exertion*clampf(maxf(0.30,float(effort[4])*1.65),0.0,1.0)
		muscle_flex[9+i]=clampf(absf(upper_axis.dot(right))*exertion,0.0,1.0)
		if exercise==19 and i==0:
			for channel in [9,11,13]:
				muscle_flex[channel]*=0.35
		muscle_flex[1]=maxf(muscle_flex[1],exertion*float(effort[0])*smoothstep(0.12,0.7,bend))
		if returning:
			drive_return_arm(offset,s,arm[0],right,return_arms["rotations"][i][0],return_weight)
			drive_return_arm(offset+1,arm[0],arm[1],right,return_arms["rotations"][i][1],return_weight)
		elif stable_stride:
			drive_stride_limb(offset,s,arm[0],right)
			drive_stride_limb(offset+1,arm[0],arm[1],right)
		elif exercise==Physique.Balance.SQUAT:
			drive_stride_limb(offset,s,arm[0],right)
			drive_stride_limb(offset+1,arm[0],arm[1],right)
		elif (exercise>=0 or bool(gait.get("social_legs",false))) and previous_arm_rotations.size()==4:
			# Exercise grips rotate the arm axes through changing planes. Carry
			# the previous bone frames to the new axes to preserve twist continuity.
			var previous_index: int=i*2
			drive_transported_limb(offset,s,arm[0],previous_arm_rotations[previous_index])
			drive_transported_limb(offset+1,arm[0],arm[1],previous_arm_rotations[previous_index+1])
		elif exercise>=0:
			drive_stride_limb(offset,s,arm[0],right)
			drive_stride_limb(offset+1,arm[0],arm[1],right)
		else:
			drive_pose_only(offset,s,arm[0],back)
			drive_pose_only(offset+1,arm[0],arm[1],back)
		if stable_stride or returning:
			# Forearm roll follows the palm; bounded sine avoids PI flips.
			var roll_weight: float = float(gait.get("arm_roll",0.0))*(return_weight if returning else 1.0)
			if roll_weight>0.001:
				var fore_axis: Vector3 = (arm[1]-arm[0]).normalized()
				var rotation: Quaternion = rotations[offset+1]
				var neutral: Basis = rest_frames[offset+1]
				var ref_palm: Vector3 = Basis(rotation)*neutral.transposed()*palm_normals[i]
				ref_palm = (ref_palm-fore_axis*ref_palm.dot(fore_axis)).normalized()
				var wanted: Vector3 = (palms[i]-fore_axis*palms[i].dot(fore_axis)).normalized()
				var roll_angle: float = 0.40*fore_axis.dot(ref_palm.cross(wanted))*roll_weight
				rotations[offset+1]=Quaternion(fore_axis,roll_angle)*rotation
		var hand_t: Transform3D = drive_hand(offset+2,i,arm[1],directions[i],palms[i])
		var relaxed_curl: float = float(gait["curl"]) if use_gait_arms else 0.14
		if (stable_stride or returning) and gait.has("hand_curls"):
			relaxed_curl = float(gait["hand_curls"][i])
		curl_fingers(i,hand_t,exercise,0.0 if exercise == 19 and i == 0 else contact,relaxed_curl,exercise_grip)
		var rest_palm: Vector3 = rest_a[offset+2].lerp(rest_b[offset+2],0.52)
		var source_palm: Vector3 = palm_normals[i]
		last_target_errors[i] = (hand_t*(rest_palm+source_palm*radii[i])).distance_to(hands[i])
		var thigh: Vector3 = hip+pelvis_right*side*absf(rest_a[offset+3].x)
		var ankle: Vector3 = ankles[i]
		# Knee targets specify the bend plane, not an independently movable
		# joint. Bias towards the anatomical forward direction at extension.
		var knee_pole: Vector3 = Vector3(knees[i])-thigh
		var leg_axis: Vector3 = (ankle-thigh).normalized()
		var projected_pole: Vector3 = knee_pole-leg_axis*knee_pole.dot(leg_axis)
		if projected_pole.length_squared()<0.0004:
			knee_pole = -back+x*0.12
		# Legs always honor their current anatomical pole (including sprint).
		var previous_knee_bend: Vector3 = Vector3.ZERO
		var social_legs: bool=exercise==-1 and bool(gait.get("social_legs",false))
		if social_legs:
			# A planted social stance has an anatomical forward knee plane.
			# Do not inherit a reversed bend sign from a fall or exercise.
			knee_pole=-pelvis_back+pelvis_right*side*0.16
			previous_knee_bend=Vector3.ZERO
		var leg: PackedVector3Array = solve_limb(thigh,ankle,knee_pole,bone_length(offset+3),bone_length(offset+4),previous_knee_bend,dt)
		# Horizontal thighs and shins need a lateral frame; the old back
		# reference becomes parallel to the limb and can flip its roll.
		# Preserve the bench-specific turning mount and planted shoe frame.
		if stable_stride or social_legs or (exercise>=0 and exercise!=6):
			drive_stride_limb(offset+3,thigh,leg[0],pelvis_right)
			drive_stride_limb(offset+4,leg[0],leg[1],pelvis_right)
		else:
			drive_pose_only(offset+3,thigh,leg[0],pelvis_back)
			drive_pose_only(offset+4,leg[0],leg[1],pelvis_back)
		last_foot_errors[i] = leg[1].distance_to(ankle)
		# Preserve the actual shoe's rest frame. Using UP as the reference for
		# a downward-sloping rest bone flipped the shoe around its long axis.
		var neutral: Vector3 = (rest_b[offset+5]-rest_a[offset+5]).normalized()
		var toe_direction: Vector3 = neutral
		var yaw: float = PI*contact if exercise==6 else (float(gait["foot_yaws"][i]) if locomotion else 0.0)
		if exercise==Physique.Balance.SQUAT:
			yaw=float(gait.get("foot_yaws",[-0.12,0.12])[i])*contact
		var foot_yaw := Quaternion(Vector3.UP,yaw)
		var foot_reference: Vector3 = foot_yaw*Vector3.BACK
		neutral = foot_yaw*neutral
		toe_direction = neutral
		if exercise in [0,2,7,17,18,19]:
			toe_direction = neutral.lerp((-up*0.06-back*0.055).normalized(),contact).normalized()
		elif exercise in [3,4,10,11,12,13,14,15,16,20,21]:
			# Point toes along the extended leg, not down from the torso.
			var shin_direction: Vector3 = (leg[1]-leg[0]).normalized()
			toe_direction = neutral.lerp((shin_direction-back*0.12).normalized(),contact).normalized()
		if toe_direction.length_squared()<0.0001:
			toe_direction = neutral
		foot_reference = Quaternion(neutral,toe_direction)*foot_reference
		if foot_pitch.size()==2:
			var roll := Quaternion(foot_yaw*Vector3.RIGHT,float(foot_pitch[i]))
			toe_direction = roll*toe_direction
			foot_reference = roll*foot_reference
		# Pointed toes share the lateral frame; shortest-arc neutral-to-toe
		# rotation is ambiguous at inverted poses. Keep planted shoes unchanged.
		if exercise in [0,2,3,4,7,10,11,12,13,14,15,16,17,18,19,20,21]:
			drive_stride_limb(offset+5,leg[1],leg[1]+toe_direction,pelvis_right)
		else:
			drive_pose_only(offset+5,leg[1],leg[1]+toe_direction,foot_reference)
		var upper_leg: Vector3=(leg[0]-thigh).normalized()
		var shin: Vector3=(leg[1]-leg[0]).normalized()
		var knee_dot:=upper_leg.dot(shin)
		var knee_bend:=0.5*(1.0-knee_dot)
		muscle_flex[6]=maxf(muscle_flex[6],knee_bend*exertion*0.85)
		muscle_flex[7]=maxf(muscle_flex[7],knee_bend*exertion*0.65)
		if exercise==Physique.Balance.SQUAT:
			muscle_flex[5]=maxf(muscle_flex[5],knee_bend*exertion)
			muscle_flex[6]=maxf(muscle_flex[6],exertion*(0.6+0.4*knee_bend))
			muscle_flex[7]=maxf(muscle_flex[7],exertion*(0.35+0.5*knee_bend))
		var elbow_angle:=acos(clampf(upper_axis.dot(fore_axis_flex),-1.0,1.0))/PI
		var knee_angle:=acos(clampf(knee_dot,-1.0,1.0))/PI
		bends[i]=elbow_angle
		bends[i+2]=knee_angle
		var elevation:=clampf((upper_axis.dot(up)+1.0)*0.5,0.0,1.0)
		var hip_forward:=clampf(upper_leg.dot(-pelvis_back),-1.0,1.0)
		var ankle_pitch:=clampf(float(foot_pitch[i]),-1.0,1.0) if foot_pitch.size()==2 else 0.0
		var torso_flex:=clampf(up.dot(-Vector3.BACK),-1.0,1.0)
		tissue_motion.append([elbow_angle,elevation,upper_axis.dot(-back),absf(upper_axis.dot(right)),knee_angle,hip_forward,ankle_pitch,torso_flex,clampf(twist*side,-1.0,1.0)])
	joint_bends=bends
	tissue_motion_result=tissue_motion
	held=contact if exercise>=0 else clampf(float(gait.get("curl",0.0))*0.4,0.0,0.4)
	limp=gait.has("ragdoll_right") and exercise<0 and float(gait.get("curl",0.15))<0.40
	if tissue!=null:
		tissue.step(dt,muscle_flex,tissue_motion_result,pump,Physique.SOURCE,held,limp)

# First try an outward elbow plane, then bounded lateral/forward wrist
# corrections. Select only an improvement; never stretch the bone chain.
func fit_social_arm(original: PackedVector3Array,socket: Vector3,goal: Vector3,pole: Vector3,previous: Vector3,offset: int,axis: Vector3,shoulder: Vector3,up: Vector3,right: Vector3,back: Vector3,side: float,shape: Dictionary) -> PackedVector3Array:
	var palm_length: float=bone_length(offset+2)*0.52
	var best: PackedVector3Array=original
	var best_error: float=BodyClearance.arm_penalty(socket,best,axis,palm_length,shoulder,up,right,back,side,shape)
	if best_error<0.000004:
		return best
	var outward: Vector3=right*side
	var adjustment: float=clampf(sqrt(best_error)*0.65,0.012,0.10)
	for step in range(3):
		var candidate_goal: Vector3=goal
		var candidate_pole: Vector3=pole+outward*(0.6+0.25*float(step))
		if step==1:
			candidate_goal+=outward*adjustment
		elif step==2:
			# Hands in front of the chest (clap, phone) may stay together.
			candidate_goal-=back*adjustment
		var candidate: PackedVector3Array=solve_limb(socket,candidate_goal,candidate_pole,bone_length(offset),bone_length(offset+1),previous,dt)
		var error: float=BodyClearance.arm_penalty(socket,candidate,axis,palm_length,shoulder,up,right,back,side,shape)
		# Prefer the authored wrist target if two solutions are equally good.
		error+=candidate_goal.distance_squared_to(goal)*0.12
		if error<best_error:
			best=candidate
			best_error=error
	return best

func basis_along(a: Vector3,b: Vector3,reference: Vector3) -> Basis:
	var y: Vector3 = (b-a).normalized()
	if y.length_squared()<0.0001:
		y = Vector3.UP
	var z: Vector3 = reference-y*reference.dot(y)
	if z.length_squared()<0.001:
		z = Vector3.RIGHT-y*Vector3.RIGHT.dot(y)
	z = z.normalized()
	var x: Vector3 = y.cross(z).normalized()
	return Basis(x,y,x.cross(y).normalized())

# All poses use rigid transforms. The rest length is never scaled by animation.

func drive_pose_only(index: int, a: Vector3, b: Vector3, back: Vector3) -> void:
	positions[index]=a
	rotations[index]=basis_along(a,b,back).get_rotation_quaternion()

# Only the head attachment consumes the extra rest-space transform.
func drive_bone(index: int, a: Vector3, b: Vector3, back: Vector3) -> Transform3D:
	var source: Basis = rest_frames[index]
	var target: Basis = basis_along(a,b,back)
	positions[index]=a
	rotations[index]=target.get_rotation_quaternion()

	var deformation: Basis = target*source.transposed()
	return Transform3D(deformation,a-deformation*rest_a[index])

# A sagittal limb must not use the forward/back axis as its twist guide:
# at a horizontal forearm or thigh that reference becomes parallel to the
# bone, and the old basis could suddenly roll by nearly 180 degrees.

func stride_basis(axis: Vector3, lateral: Vector3) -> Basis:
	var y: Vector3 = axis.normalized()
	var x: Vector3 = (-lateral+y*lateral.dot(y)).normalized()
	if x.length_squared()<0.0001:
		return basis_along(Vector3.ZERO,y,Vector3.BACK)
	return Basis(x,y,x.cross(y).normalized())

func stride_limb_rotation(index: int, a: Vector3, b: Vector3, lateral: Vector3) -> Quaternion:
	# Direct numeric callers may not supply the optional rest-frame cache.
	var neutral_t: Basis
	if stride_neutral_transposes.size()==rest_a.size():
		neutral_t=stride_neutral_transposes[index]
	else:
		neutral_t=stride_basis(rest_b[index]-rest_a[index],Vector3.RIGHT).transposed()
	return (stride_basis(b-a,lateral)*neutral_t*rest_frames[index]).get_rotation_quaternion()

func drive_stride_limb(index: int, a: Vector3, b: Vector3, lateral: Vector3) -> void:
	positions[index]=a
	rotations[index]=stride_limb_rotation(index,a,b,lateral)


func transported_limb_rotation(a: Vector3, b: Vector3, original: Quaternion) -> Quaternion:
	var axis: Vector3 = (b-a).normalized()
	var source: Basis = Basis(original)
	var transport: Quaternion = Quaternion(source.y,axis) if source.y.dot(axis)>-0.9999 else Quaternion(source.z,PI)
	return transport*original

func drive_transported_limb(index: int, a: Vector3, b: Vector3, original: Quaternion) -> void:
	positions[index]=a
	rotations[index]=transported_limb_rotation(a,b,original)

func drive_return_arm(index: int, a: Vector3, b: Vector3, lateral: Vector3, original: Quaternion, weight: float) -> void:
	positions[index]=a
	rotations[index]=transported_limb_rotation(a,b,original).slerp(stride_limb_rotation(index,a,b,lateral),weight)


func bone_length(index: int) -> float:
	return rest_lengths[index]

# Project the target before solving either joint. Never stretch a limb to
# satisfy an unreachable controller target; the reported residual is explicit.

func solve_limb(origin: Vector3, goal: Vector3, pole: Vector3, l1: float, l2: float, previous_bend_direction: Vector3=Vector3.ZERO, delta_time: float=1.0/60.0) -> PackedVector3Array:
	var delta: Vector3 = goal-origin
	var raw: float = delta.length()
	var axis: Vector3 = delta/raw if raw > 0.00001 else Vector3.DOWN
	var distance: float = clampf(raw,absf(l1-l2)+0.001,l1+l2-0.001)
	var projection: float = (l1*l1-l2*l2+distance*distance)/(2.0*distance)
	var bend: float = sqrt(maxf(0.0,l1*l1-projection*projection))
	var direction: Vector3 = pole-axis*pole.dot(axis)
	var previous_direction: Vector3 = previous_bend_direction-axis*previous_bend_direction.dot(axis)
	if previous_direction.length_squared()>0.0001:
		previous_direction=previous_direction.normalized()
		if direction.length_squared()<0.000001:
			direction=previous_direction
		else:
			direction=direction.normalized()
			# A bend pole is an oriented direction, not an unoriented plane.
			# Negating the target would permanently trap an elbow on the
			# wrong side. Rotate along the reachable circle towards it.
			var sine: float=axis.dot(previous_direction.cross(direction))
			var cosine: float=clampf(previous_direction.dot(direction),-1.0,1.0)
			var angle: float=PI if absf(sine)<0.000001 and cosine<0.0 else atan2(sine,cosine)
			var max_angle: float=clampf(delta_time*18.0,0.0,0.60)
			if absf(angle)>max_angle:
				direction=previous_direction.rotated(axis,clampf(angle,-max_angle,max_angle))
	if direction.length_squared() < 0.000001:
		var fallback: Vector3 = Vector3.RIGHT if absf(axis.x)<0.8 else Vector3.FORWARD
		direction = fallback-axis*fallback.dot(axis)
	direction=direction.normalized()
	return PackedVector3Array([origin+axis*projection+direction*bend,origin+axis*distance])

func hand_axis(exercise: int,grip: int,back: Vector3,s: Vector3,h: Vector3) -> Vector3:
	if exercise in [2,17,18,19]:
		var turnover: float = smoothstep(h.y-0.45,h.y+0.45,s.y)
		var angle: float = lerpf(0.36,PI-0.30,turnover)
		return Vector3(0,cos(angle),-sin(angle))
	if exercise==20:
		return Vector3(0,0.65 if h.y>1.60 else -0.65,-0.76).normalized()
	if exercise in [0,3,4,9,10,11,12,13,21]:
		return Vector3(0,0.86,0.51 if exercise==0 and grip==2 else -0.51).normalized()
	if exercise in [1,14,15,16]:
		return Vector3(0,-0.26,-0.97).normalized()
	if exercise == 5:
		return Vector3(0,-0.60,-0.80).normalized()
	if exercise == 6:
		return Vector3(0,0.90,-0.43).normalized()
	if exercise==Physique.Balance.SQUAT:
		return Vector3(0,0.92,0.39).normalized()
	return (h-s).normalized()

# The palm reference frame is anatomical, not an arbitrary world-Z axis.

func desired_palm(exercise: int,grip: int,side: float,direction: Vector3) -> Vector3:
	var normal: Vector3 = Vector3(-side,0,0)
	if exercise==20:
		normal = Vector3.FORWARD
	elif exercise in [0,2,3,4,9,10,11,12,13,17,18,19,21]:
		normal = Vector3(0,direction.z,-direction.y)
		if exercise==0 and grip==2:
			normal = Vector3(0,-direction.z,direction.y)
	elif exercise in [1,5,14,15,16]:
		normal = Vector3.DOWN
	elif exercise==6:
		normal = Vector3(0,0.45,0.89)
	elif exercise==Physique.Balance.SQUAT:
		normal=Vector3(0,0.39,-0.92)
	normal = normal-direction*normal.dot(direction)
	if normal.length_squared()<0.0001:
		normal = Vector3.BACK-direction*direction.z
	return normal.normalized()

func drive_hand(index: int,side: int,wrist: Vector3,direction: Vector3,palm: Vector3) -> Transform3D:
	var source_frame: Basis = palm_frames[side]
	var target_frame: Basis = basis_along(wrist,wrist+direction,palm)
	var deformation: Basis = target_frame*source_frame.transposed()
	var rest_frame: Basis = rest_frames[index]
	var t: Transform3D = Transform3D(deformation,wrist-deformation*rest_a[index])
	positions[index]=wrist
	rotations[index]=(deformation*rest_frame).get_rotation_quaternion()

	return t

func curl_fingers(side: int,hand_t: Transform3D,exercise: int,contact: float,relaxed: float = 0.14,tension: float = 0.0) -> void:
	var amount: float = 0.0
	if exercise in [0,2,3,4,5,9,10,11,12,13,17,18,19,20,21]:
		amount = 0.76
	elif exercise in [6,Physique.Balance.SQUAT]:
		amount = 0.93
	elif exercise == -1:
		amount = 0.14
	elif exercise == 7:
		amount = 0.03
	amount = lerpf(relaxed,amount,contact)
	if exercise in [0,2,3,4,5,6,9,10,11,12,13,17,18,19,20,21]:
		amount = minf(1.0,amount+0.07*clampf(tension,0.0,1.0)*contact)
	var angles: Array[float] = [deg_to_rad(48.0)*amount,deg_to_rad(65.0)*amount,deg_to_rad(34.0)*amount]
	var relaxed_running: bool=exercise==-1 and contact<0.001
	var relaxed_factor: float=smoothstep(0.30,0.50,relaxed) if relaxed_running else 0.0
	for digit in range(5):
		var chain: Transform3D = hand_t
		var digit_factor: float=1.0
		if digit==0:
			digit_factor=0.47
		elif relaxed_running:
			digit_factor=lerpf(1.0,0.82+0.095*float(digit),relaxed_factor)
		for segment in range(3):
			var id: int = side*15+digit*3+segment
			var index: int = 14+id
			var axis: Vector3 = finger_axes[id]
			# Same per-digit running curl, calculated once rather than per joint.
			var angle: float=angles[segment]*digit_factor
			var rotation: Basis = Basis(axis,angle)
			var pivot: Vector3 = rest_a[index]
			chain = chain*Transform3D(rotation,pivot-rotation*pivot)
			var rest_frame: Basis = rest_frames[index]
			positions[index]=chain*pivot
			rotations[index]=(chain.basis*rest_frame).get_rotation_quaternion()

