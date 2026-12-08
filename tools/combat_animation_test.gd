extends SceneTree
const F = preload("res://combat_fighter.gd")
const Pose = preload("res://combat_animation.gd")
const Athlete = preload("res://athlete.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool,message: String) -> void:
	if not value:
		failures+=1
		push_error(message)

func _run() -> void:
	var actor := Athlete.new()
	root.add_child(actor)
	var fighter := F.new()
	var muscles := [0.0,0.0,0.0,0.0,0.0,0.0]
	actor.walk(0.0,0.0,muscles)
	for action in [F.QUICK,F.HEAVY]:
		fighter.configure({})
		check(fighter.begin(action),"Attack begins")
		var hand := 0 if fighter.side<0 else 1
		var initial := Pose.targets(fighter,0.0,0.0)
		fighter.age=fighter.contact
		var impact := Pose.targets(fighter,0.0,0.0)
		fighter.age=fighter.duration
		var final := Pose.targets(fighter,0.0,0.0)
		check(Vector3(impact.hands[hand]).z<Vector3(initial.hands[hand]).z-0.35,"Fist extends at contact")
		check(Vector3(impact.shoulder).z<Vector3(initial.shoulder).z-0.09,"Torso follows strike")
		check(absf(float(impact.gait.pelvis_yaw)-float(initial.gait.pelvis_yaw))>0.15,"Pelvis participates")
		check(Vector3(final.hands[hand]).is_equal_approx(Vector3(initial.hands[hand])),"Recovery returns to guard")
		check(float(impact.gait.curl)>0.9,"Closed fist")
		fighter.age=0.0
		var hits := 0
		for i in range(ceili(fighter.duration*120.0)+2):
			if fighter.tick(1.0/120.0)!=F.IDLE:
				hits+=1
			Pose.pose(actor,fighter,muscles,float(i)/120.0,0.0,1.0/120.0,1.0,0.0)
			for value in [actor.last_pose.hip,actor.last_pose.shoulder,actor.last_pose.head]+actor.last_pose.hands+actor.last_pose.ankles:
				check(Vector3(value).is_finite(),"Finite combat pose")
		check(hits==1,"Exactly one gameplay contact")
	fighter.configure({})
	fighter.begin(F.QUICK)
	fighter.age=fighter.contact
	fighter.side=-1
	var left := Pose.targets(fighter,0.0,0.0)
	fighter.side=1
	var right := Pose.targets(fighter,0.0,0.0)
	check(Vector3(left.hands[0]).z<Vector3(left.hands[1]).z and Vector3(right.hands[1]).z<Vector3(right.hands[0]).z,"Alternating strike arms")
	# Actual skinned rig errors, not only authored target coordinates.
	for growth in [0.0,0.5,1.0]:
		var shape := [growth,growth,growth,growth,growth,growth]
		for action in [F.QUICK,F.HEAVY]:
			for side in [-1,1]:
				fighter.configure({})
				fighter.begin(action)
				fighter.side=side
				for frame in range(31):
					fighter.age=fighter.duration*float(frame)/30.0
					Pose.pose(actor,fighter,shape,0.0,0.0,1.0/60.0,1.0,0.0)
					var model=actor.anatomical_model
					if model.loaded:
						for e in model.last_target_errors:
							check(float(e)<0.012,"Reach-fitted boxing hands")
						for e in model.last_foot_errors:
							check(float(e)<0.012,"Reach-fitted boxing feet")
	fighter.configure({})
	fighter.begin(F.QUICK)
	fighter.side=1
	fighter.age=fighter.contact
	var straight:=Pose.targets(fighter,0.0,0.0)
	fighter.configure({})
	fighter.begin(F.HEAVY)
	fighter.age=fighter.contact
	var hook:=Pose.targets(fighter,0.0,0.0)
	check(Vector3(straight.gait.arm_poles[1]).distance_to(Vector3(hook.gait.arm_poles[1]))>0.3,"Hook uses distinct elbow path")
	check(absf(float(hook.twist))>absf(float(straight.twist)),"Hook has distinct body rotation")
	var left_step:=Pose.stance(0.0,1.6,Vector3.LEFT,0.0)
	var right_step:=Pose.stance(0.0,1.6,Vector3.RIGHT,0.0)
	check(Vector3(left_step.ankles[0]).x<Vector3(right_step.ankles[0]).x,"Directional footwork")
	# No crossed feet in a sideways shuffle, including a direction reversal.
	for direction in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
		for frame in range(61):
			var p:=Pose.stance(0.0,2.25,direction,float(frame)/60.0)
			check(Vector3(p.ankles[1]).x-Vector3(p.ankles[0]).x>=0.18-0.0001,"Lateral steps preserve stance width")
	fighter.configure({})
	fighter.begin(F.QUICK)
	fighter.age=fighter.contact
	var aim_pose:=Pose.targets(fighter,0.0,0.0)
	var original: Vector3=aim_pose.hands[0]
	Pose.aim_strike(aim_pose,fighter,original+Vector3(0.08,0.04,0.10))
	check(Vector3(aim_pose.hands[0]).distance_to(original)>0.08,"Contact pose adapts to target")
	var far_pose:=Pose.targets(fighter,0.0,0.0)
	Pose.aim_strike(far_pose,fighter,Vector3(0,1.5,-100))
	check(Vector3(far_pose.hands[0]).distance_to(original)<=0.1601,"Visual reach adjustment bounded")
	fighter.configure({})
	for frame in range(120):
		var movement:=Vector3.RIGHT if frame<60 else Vector3.LEFT
		actor.position+=movement*(1.6/60.0)
		Pose.pose(actor,fighter,muscles,float(frame)/60.0,1.6,1.0/60.0,1.0,0.0)
		var p: Dictionary=actor.last_pose
		check(Vector3(p.ankles[1]).x-Vector3(p.ankles[0]).x>=0.17,"World step anchors do not cross feet")
		if actor.anatomical_model.loaded:
			for error in actor.anatomical_model.last_foot_errors:
				check(float(error)<0.012,"Moving feet remain reachable")
	fighter.receive(4.0,false)
	fighter.tick(0.12)
	Pose.pose(actor,fighter,muscles,2.1,0.0,0.016,1.0,0.0)
	fighter.receive(4.0,false)
	Pose.pose(actor,fighter,muscles,2.116,0.0,0.016,1.0,0.0)
	check(float(actor.get_meta("combat_pose_time"))<0.02,"Repeated stagger restarts blend")
	actor.queue_free()
	await process_frame
	print("Combat animation tests: ",failures," failures")
	quit(0 if failures==0 else 1)
