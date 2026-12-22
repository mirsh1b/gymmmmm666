extends SceneTree
## Actual MakeHuman IK diagnostics on complete, loaded reps, including
## eccentric reversal. No world, player profile, or save is created.
const Athlete = preload("res://athlete.gd")
const Balance = preload("res://training_balance.gd")
var failures := 0
var max_palm := 0.0
var max_squat_foot := 0.0
var max_anchor_drift := 0.0
var min_pullup_curl := INF
var min_elbow_flexion := INF
var samples := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures < 12:
			push_error(label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var athlete := Athlete.new()
	root.add_child(athlete)
	for cm in [167, 195]:
		var growth: Array = [0.0,0.0,0.0,0.0,0.0,0.0] if cm == 167 else [1.3,1.3,1.3,1.3,1.3,1.3]
		athlete.set_height_cm(cm)
		athlete.set_gait_fatigue(1.0)
		for ex in [0, 1, Balance.SQUAT]:
			for grip in (range(3) if ex == 0 else range(1)):
				athlete.walk(0.0,0.0,growth)
				var neutral: Array[Quaternion] = []
				for id in range(14,44):
					neutral.append(athlete.anatomical_model.rig.get_bone_pose_rotation(id))
				var fixed: Array = []
				var hang_elbow: Array = [0.0,0.0]
				for frame in range(81):
					var p := 0.5 - 0.5*cos(TAU*float(frame)/80.0)
					var mass := 75.0 if ex == Balance.SQUAT else 25.0
					athlete.pose(ex,p,0.35*sin(PI*p),0.93,mass,growth,grip,false,1.0,1.0/60.0,ex,0.95)
					var model = athlete.anatomical_model
					var points: Array = athlete.last_pose.ankles if ex == Balance.SQUAT else athlete.last_pose.hands
					if fixed.is_empty():
						fixed = points.duplicate()
					for side in range(2):
						max_anchor_drift = maxf(max_anchor_drift,Vector3(fixed[side]).distance_to(points[side])*athlete.stature_scale)
						var palm_error: float = model.last_target_errors[side]*athlete.stature_scale
						max_palm = maxf(max_palm,palm_error)
						check(palm_error<0.035,"Rendered palm misses support: ex=%d height=%d grip=%d frame=%d error=%.5f" % [ex,cm,grip,frame,palm_error])
						if ex == Balance.SQUAT:
							var foot_error:float = model.last_foot_errors[side]*athlete.stature_scale
							max_squat_foot = maxf(max_squat_foot,foot_error)
							check(foot_error<0.015,"Actual ankle IK misses planted foot")
						if ex == 0:
							var arm := 2+side*6
							var shoulder:Vector3=model.rig.get_bone_global_pose(arm).origin
							var elbow:Vector3=model.rig.get_bone_global_pose(arm+1).origin
							var wrist:Vector3=model.rig.get_bone_global_pose(arm+2).origin
							var angle:float=(shoulder-elbow).angle_to(wrist-elbow)
							if frame==0:
								hang_elbow[side]=angle
							elif frame==40:
								var flexion:float=hang_elbow[side]-angle
								min_elbow_flexion=minf(min_elbow_flexion,flexion)
								check(flexion>0.38,"Actual elbow must flex rather than slide on pull-up: %.4f rad" % flexion)
							var curl:=0.0
							for finger_id in range(side*15,side*15+15):
								var q:Quaternion=model.rig.get_bone_pose_rotation(14+finger_id)
								curl=maxf(curl,2.0*acos(clampf(absf(q.dot(neutral[finger_id])),0.0,1.0)))
							min_pullup_curl=minf(min_pullup_curl,curl)
							check(curl>0.20,"Pull-up fingers must wrap either hand, including under fatigue")
					samples+=1
				await process_frame
	check(max_anchor_drift<0.0001,"Fixed hand/foot targets moved during loaded repetitions")
	print("Rep contacts: ",samples," actual poses; max palm error ",max_palm," m; max squat ankle error ",max_squat_foot," m; max target drift ",max_anchor_drift," m; min peak finger curl ",min_pullup_curl," rad; min hang-to-peak elbow flexion ",min_elbow_flexion," rad; failures=",failures)
	athlete.queue_free()
	quit(0 if failures==0 else 1)
