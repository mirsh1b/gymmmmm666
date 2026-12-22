extends RefCounted
## Roll compensation for linear blend skinning. The curve of the arm is
## determined by IK already; solve only how the skin turns around that curve.
## Two rigid frames may be individually continuous yet opposite one another.
## A 50/50 elbow ring collapses to a thread if both rotations differ by PI.
static func align(rotations:Array, rest:Array, i:int, upper:Vector3, lower:Vector3)->void:
	var upper_frame:=Basis(Quaternion(rotations[i]))
	var lower_frame:=Basis(Quaternion(rotations[i+1]))
	var transport:Basis=upper_frame*Basis(rest[i]).transposed()
	var predicted:Basis=transport*Basis(rest[i+1])
	var expected_axis:=predicted.y.normalized()
	var axis:=lower.normalized()
	if axis.length_squared()<0.5 or upper.length_squared()<0.5:return
	# At near-antipodal axes, choose the carried frame's transverse axis
	# rather than relying on a cross product with zero length.
	var swing:=Quaternion(predicted.x.normalized(),PI) if expected_axis.dot(axis)<-0.99999 else Quaternion(expected_axis,axis)
	var target_x:Vector3=swing*predicted.x
	var actual_x:=lower_frame.x
	var err:=atan2(axis.dot(target_x.cross(actual_x)),target_x.dot(actual_x))
	# Keep some physiological forearm roll, distributed to both segments.
	# Palm orientation/pronation stays independent, as do the finger joints.
	var correction:float=err-clampf(err,-0.65,0.65)
	if absf(correction)<0.0001:return
	rotations[i]=(Quaternion(upper.normalized(),0.45*correction)*Quaternion(rotations[i])).normalized()
	rotations[i+1]=(Quaternion(axis,-0.55*correction)*Quaternion(rotations[i+1])).normalized()
