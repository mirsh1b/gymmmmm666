extends RefCounted
# Small substeps prevent crossing thin obstacles during slow browser frames.
# A blocked diagonal may slide along the free axis. No extra root distance.
const MAX_STEP: float=0.075
static func move(start: Vector3, displacement: Vector3, blocked: Callable, constrain: Callable) -> Vector3:
	if not start.is_finite() or not displacement.is_finite():
		return start
	var count: int=clampi(ceili(displacement.length()/MAX_STEP),1,128)
	var step: Vector3=displacement/float(count)
	var point: Vector3=start
	for i in range(count):
		var next: Vector3=constrain.call(point+step)
		if not blocked.call(next):
			point=next
			continue
		var along_x: Vector3=constrain.call(point+Vector3(step.x,0,0))
		var along_z: Vector3=constrain.call(point+Vector3(0,0,step.z))
		var can_x: bool=not blocked.call(along_x) and absf(along_x.x-point.x)>0.00001
		var can_z: bool=not blocked.call(along_z) and absf(along_z.z-point.z)>0.00001
		if can_x and (not can_z or absf(step.x)>=absf(step.z)):
			point=along_x
		elif can_z:
			point=along_z
		else:
			break
	return point
