extends SceneTree
## Shared actor, 60 Hz simulation step, and accumulated regression metrics.
const Athlete = preload("res://athlete.gd")
const STEP_SECONDS: float = 1.0/60.0

var actor: Athlete
var growth: Array = [0.0,0.0,0.0,0.0,0.0,0.0]
var failures: int = 0
var max_length_error: float = 0.0
var max_grip_error: float = 0.0
var max_stance_error: float = 0.0
var max_sole_error: float = 0.0
var min_walk_hip: float = INF
var max_walk_hip: float = -INF
var max_ground_penetration: float = 0.0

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
