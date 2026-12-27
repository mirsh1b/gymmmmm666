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
	if exercise in [14,15,16]:
		return Vector3(0,.04,-1.).normalized()
	if exercise==1:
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
		if digit==0 and exercise in [14,15,16] and contact>0.:
			# The resting thumb is opposed to the palm. Abduct it onto the
			# support plane before loading the hand, keeping its base anchored.
			var base_id:=14+side*15
			var from:Vector3=(hand_t.basis*(rest_b[base_id+2]-rest_a[base_id])).normalized()
			var across:=Vector3(from.x,0,from.z)
			if across.length_squared()>.00001:
				var spread:=Vector3(across.normalized().x,.07,across.normalized().z).normalized()
				var turn:=Basis(Quaternion.IDENTITY.slerp(Quaternion(from,spread),smoothstep(.15,.95,contact)))
				var pivot_world:Vector3=hand_t*rest_a[base_id]
				chain=Transform3D(turn,pivot_world-turn*pivot_world)*hand_t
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
