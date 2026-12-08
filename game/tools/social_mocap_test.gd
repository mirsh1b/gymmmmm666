extends SceneTree
const Motion=preload("res://social_mocap.gd")
const Bank=preload("res://social_capture_bank.gd")
const Athlete=preload("res://athlete.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var a:=Athlete.new()
	root.add_child(a)
	var muscles: Array=[0.0,0.0,0.0,0.0,0.0,0.0]
	for kind in ["water","stretch","sit"]:
		var clip: Dictionary=Bank.CLIPS[kind]
		check(clip.samples.size()>60 and int(clip.trim[1])<int(clip.source_frames),"Real source frame range")
		var moved:=false
		for i in range(61):
			var t:=float(i)/60.0
			var data:=Motion.sample(kind,t)
			check(data.size()==13,"Full-body channels")
			for v in data:
				check(Vector3(v).is_finite(),"Finite captured direction")
			var p:=a.standing_targets()
			var feet: Array=p.ankles.duplicate()
			var capture:=Motion.apply(p,a,kind,t*3.0,6.0)
			check(p.ankles==feet,"World foot targets unchanged")
			for value in [p.hip,p.head,p.shoulder]+p.hands+p.knees:
				check(Vector3(value).is_finite(),"Finite retargeted pose")
			if Vector3(p.hands[1]).distance_to(Vector3(a.standing_targets().hands[1]))>0.15:
				moved=true
			var gait: Dictionary={"pelvis_yaw":0.0,"pelvis_roll":0.0,"foot_yaws":[0.0,0.0],"arm_poles":[Vector3.LEFT,Vector3.RIGHT],"hand_axes":[Vector3.DOWN,Vector3.DOWN],"curl":0.15,"head_yaw":0.0}
			Motion.apply_gait(gait,capture,1.0)
			p.gait=gait
			a.draw_targets(p,muscles,-1,0,0.0)
		check(moved,"Visible captured action "+kind)
	check(Motion.phase_for("sit",2.0,8.0)==Motion.phase_for("sit",5.0,8.0),"Rest holds seated recording")
	a.queue_free()
	await process_frame
	print("Social mocap failures=",failures)
	quit(0 if failures==0 else 1)
