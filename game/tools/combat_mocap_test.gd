extends SceneTree
const Motion=preload("res://combat_mocap.gd")
const Pose=preload("res://combat_animation.gd")
const F=preload("res://combat_fighter.gd")
const Athlete=preload("res://athlete.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	check(not Motion.valid_clip({}),"Missing capture samples rejected")
	check(not Motion.valid_clip({"samples":[[]]}),"Single frame rejected")
	check(not Motion.valid_clip({"samples":[[],[]]}),"Short capture frame rejected")
	var invalid: Array=[]
	invalid.resize(33)
	invalid.fill(0.0)
	invalid[4]="bad"
	check(not Motion.valid_clip({"samples":[invalid,invalid]}),"Nonnumeric capture rejected")
	var clips:=Motion.load_tracks()
	check(clips.size()==36,"All 36 source captures bundled")
	var athlete:=Athlete.new()
	root.add_child(athlete)
	var fighter:=F.new()
	fighter.configure({})
	for name in clips:
		var clip: Dictionary=clips[name]
		check(clip.samples.size()==25 and str(clip.sha256).length()==64,"Source provenance and sample count")
		var changed:=false
		for j in range(11):
			check(Motion.sample(name,0.0,j)==Vector3.ZERO and Motion.sample(name,1.0,j)==Vector3.ZERO,"Smooth clip endpoints")
			for i in range(25):
				var v:=Motion.sample(name,float(i)/24.0,j)
				check(v.is_finite(),"Finite source samples")
				if v.length()>0.01:
					changed=true
		check(changed,"Nonempty capture")
		for growth in [0.0,0.5,1.0]:
			var muscles: Array=[growth,growth,growth,growth,growth,growth]
			athlete.anatomical_model.update_growth(muscles)
			var p:=Pose.stance(0.0,0.0,Vector3.ZERO,0.0)
			Motion.apply_track(p,name,0.45,0.25)
			Pose.separate_feet(p)
			Pose.ground_feet(athlete,p,athlete.anatomical_model)
			Pose.fit_rig(p,athlete.anatomical_model)
			athlete.draw_targets(p,muscles,-1,0,0.0)
			for value in [p.hip,p.head,p.shoulder]+p.hands+p.ankles:
				check(Vector3(value).is_finite(),"Retargeted finite rig")
			for e in athlete.anatomical_model.last_target_errors:
				check(float(e)<0.012,"Retargeted wrist reach")
	for action in [F.QUICK,F.HEAVY]:
		fighter.configure({})
		fighter.begin(action)
		fighter.age=fighter.contact
		var authored:=Pose.targets(fighter,0.0,0.0)
		var captured: Dictionary=authored.duplicate(true)
		var arm:=0 if action==F.QUICK and fighter.side<0 else 1
		Motion.apply(captured,fighter,Vector3.FORWARD,0.0,0.0,0.0,0.0,0.45,Pose.stance(0.0,0.0,Vector3.FORWARD,0.0))
		check(Vector3(captured.hands[arm]).is_equal_approx(Vector3(authored.hands[arm])),"Recorded strike preserves contact key")
		check(captured.ankles==authored.ankles,"Recorded strike preserves support feet")
		check(Vector3(captured.knees[0]).distance_to(Vector3(authored.knees[0]))<=0.056,"Capture knee travel bounded")
	for action in [F.QUICK,F.HEAVY,F.DODGE]:
		fighter.configure({})
		fighter.begin(action)
		for frame in range(45):
			fighter.age=fighter.duration*float(frame)/45.0
			Pose.pose(athlete,fighter,[0,0,0,0,0,0],float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		check(not str(athlete.get_meta("boxing_mocap","")).is_empty(),"Capture layer active in gameplay")
	athlete.queue_free()
	await process_frame
	print("Mocap clips: ",clips.size(),"; failures: ",failures)
	quit(0 if failures==0 else 1)
