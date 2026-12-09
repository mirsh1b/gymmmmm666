extends SceneTree
const F = preload("res://combat_fighter.gd")
const Pose = preload("res://combat_animation.gd")
const Athlete = preload("res://athlete.gd")
const Contact = preload("res://combat_contact.gd")
const Motion = preload("res://combat_mocap.gd")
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
		var cue_window:=Contact.active_window(action,fighter.contact,fighter.duration,1.0/60.0)
		check(cue_window.x>=fighter.contact-0.0121 and cue_window.y<=fighter.contact+0.0121,"Damage cue remains centered on authored contact time")
		fighter.age=fighter.contact
		check(is_equal_approx(Pose.clip_time(fighter),0.45),"Visible fist impact and gameplay contact share one animation key")
		fighter.age=0.0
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
	# Three heavy-shot families reuse the same gameplay contact hand but have
	# visibly different authored trajectories and capture tracks.
	var heavy_heights: Array=[]
	var heavy_clips: Array=[]
	var reference_heavy_duration: float=-1.0
	var reference_heavy_contact: float=-1.0
	for style in range(3):
		fighter.configure({})
		fighter.attacks_started=style
		check(fighter.begin(F.HEAVY),"Heavy variation begins")
		fighter.age=fighter.contact
		var heavy_pose:=Pose.targets(fighter,0.0,0.0)
		var clip:=Motion.select(fighter,Vector3.FORWARD,0.0,0.0,0.0)
		heavy_clips.append(clip)
		heavy_heights.append(Vector3(heavy_pose.hands[1]).y)
		if style==0:
			reference_heavy_duration=fighter.duration
			reference_heavy_contact=fighter.contact
		else:
			check(is_equal_approx(fighter.duration,reference_heavy_duration) and is_equal_approx(fighter.contact,reference_heavy_contact),"Heavy animation variants preserve strike timing")
		var info: Dictionary=Contact.action_info(fighter)
		check(int(info.get("side",-1))==1,"Heavy animation variants preserve the right-hand contact channel")
		check(clip==["hook_right","upper_cut_right","body_hook_right"][style],"Heavy variation selects matching capture")
		check(Motion.load_tracks().has(clip),"Heavy variation has a bundled source capture")
	check(heavy_heights[1]>heavy_heights[0]+0.12,"Uppercut rises above the hook")
	check(heavy_heights[2]<heavy_heights[0]-0.18,"Body hook stays below the hook")
	check(heavy_clips.size()==3 and heavy_clips[0]!=heavy_clips[1] and heavy_clips[1]!=heavy_clips[2],"Heavy variations remain distinct")

	fighter.configure({})
	fighter.state=F.STAGGER
	fighter.duration=0.34
	fighter.age=0.10
	var head_stagger:=Pose.targets(fighter,0.0,0.0,Vector3.FORWARD,0.0,-1.0,"head")
	var body_stagger:=Pose.targets(fighter,0.0,0.0,Vector3.FORWARD,0.0,-1.0,"body")
	check(Vector3(head_stagger.head).distance_to(Vector3(body_stagger.head))>0.08,"Head and body hits use different recoil")
	check(Vector3(body_stagger.hands[0]).y<Vector3(head_stagger.hands[0]).y-0.015,"Body hit draws elbows toward the ribs")
	actor.last_pose=Pose.stance(0.0,0.0,Vector3.ZERO,0.0)
	check(Pose.reaction_zone(actor,{"zone":"guard","point":actor.to_global(Vector3(0,1.68,0))})=="head","High guard contact is classified as a head shot")
	check(Pose.reaction_zone(actor,{"zone":"guard","point":actor.to_global(Vector3(0,0.95,0))})=="body","Low guard contact is classified as a body shot")
	check(Pose.reaction_zone(actor,{"zone":"guard","point":actor.to_global(Vector3(0,1.25,0))})=="mid_guard","Chest-height guard contact keeps the middle block")
	check(Pose.reaction_zone(actor,{"zone":"arm","point":actor.to_global(Vector3(0,1.25,0))})=="arm","Unblocked arm contact remains localized")
	fighter.configure({})
	fighter.state=F.STAGGER
	fighter.duration=0.34
	fighter.age=0.30
	actor.motion_mode=-1
	actor.set_meta("boxing_reaction_zone","body")
	actor.set_meta("boxing_reaction",Vector3.ZERO)
	Pose.pose(actor,fighter,muscles,0.30,0.0,1.0/60.0,1.0,0.0)
	check(actor.get_meta("boxing_reaction_zone","")=="body","Body-shot reaction type persists through the full stagger")
	fighter.configure({})
	Pose.pose(actor,fighter,muscles,0.32,0.0,1.0/60.0,1.0,0.0)
	check(actor.get_meta("boxing_reaction_zone","")=="","Reaction type clears after stagger recovery")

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
	# The new captured heavy styles must stay inside the same anatomical reach
	# envelope at the load, launch, contact, follow-through and recovery keys.
	for style in range(3):
		actor.motion_mode=-1
		if actor.has_meta("combat_ragdoll"):
			actor.remove_meta("combat_ragdoll")
		actor.position=Vector3.ZERO
		actor.rotation=Vector3.ZERO
		actor.walk(0.0,0.0,muscles)
		fighter.configure({})
		fighter.attacks_started=style
		fighter.begin(F.HEAVY)
		for phase in [0.0,0.12,0.27,0.45,0.55,0.74,1.0]:
			fighter.age=fighter.duration*float(phase)
			Pose.pose(actor,fighter,muscles,float(phase),0.0,1.0/60.0,1.0,0.0)
			var model=actor.anatomical_model
			if model.loaded:
				for e in model.last_target_errors:
					check(float(e)<0.012,"Heavy variant keeps hands inside anatomical reach")
				for e in model.last_foot_errors:
					check(float(e)<0.012,"Heavy variant preserves planted foot reach")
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
	# The fixed target correction must preserve the authored fist motion at
	# contact, rather than pinning the palm in space and cancelling impact.
	for move in [[F.QUICK,-1],[F.QUICK,1],[F.HEAVY,1]]:
		fighter.configure({})
		fighter.begin(int(move[0]))
		fighter.side=int(move[1])
		var arm: int=0 if fighter.state==F.QUICK and fighter.side<0 else 1
		fighter.age=fighter.contact
		var peak:=Pose.targets(fighter,0.0,0.0)
		var aim: Vector3=peak.hands[arm]+Vector3(0.03,0.02,0.02)
		fighter.age=fighter.contact-0.007
		var pre:=Pose.targets(fighter,0.0,0.0)
		fighter.age=fighter.contact+0.007
		var post:=Pose.targets(fighter,0.0,0.0)
		var uncorrected: float=Vector3(pre.hands[arm]).distance_to(Vector3(post.hands[arm]))
		fighter.age=fighter.contact-0.007
		Pose.aim_strike(pre,fighter,aim)
		fighter.age=fighter.contact+0.007
		Pose.aim_strike(post,fighter,aim)
		var corrected: float=Vector3(pre.hands[arm]).distance_to(Vector3(post.hands[arm]))
		check(corrected>=uncorrected*0.65,"Aimed fist preserves contact-phase velocity")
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
	# Training overlays have no locomotion arrays. Combat entry must accept
	# those dictionaries as well as an empty or complete gait.
	var boxing_gait: Dictionary=Pose.stance(0.0,0.0,Vector3.ZERO,0.0).gait
	var from_training:=Pose.blend_gait({"exercise_drive":0.8,"exercise_speed":0.5},boxing_gait,0.5)
	check(from_training.arm_poles.size()==2 and from_training.hand_axes.size()==2,"Exercise to boxing gait transition")
	var partial:=Pose.blend_gait({"foot_yaws":[],"hand_axes":[],"hand_palms":[]},boxing_gait,0.5)
	check(partial.foot_yaws.size()==2 and partial.hand_palms.size()==2,"Partial pose transition")
	# Resting weight transfers keep feet planted and hands near the chin.
	var idle_start:=Pose.stance(0.0,0.0,Vector3.ZERO,0.0)
	var idle_later:=Pose.stance(1.0,0.0,Vector3.ZERO,0.0)
	check(Vector3(idle_start.hip).distance_to(Vector3(idle_later.hip))>0.008,"Idle transfers weight")
	check(idle_start.ankles==idle_later.ankles,"Idle feet planted")
	fighter.configure({})
	for i in range(40):
		Pose.pose(actor,fighter,muscles,float(i)/60.0,0.0,1.0/60.0,1.0,0.0)
	var previous_hand: Vector3=actor.last_pose.hands[0]
	var before_time: float=actor.get_meta("combat_pose_time")
	fighter.set_guard(true)
	Pose.pose(actor,fighter,muscles,0.68,0.0,1.0/60.0,1.0,0.0)
	check(float(actor.get_meta("combat_pose_time"))>before_time,"Guard does not restart locomotion transition")
	check(float(actor.get_meta("boxing_guard_weight"))>0.0 and float(actor.get_meta("boxing_guard_weight"))<0.5,"Guard rises gradually")
	check(Vector3(actor.last_pose.hands[0]).distance_to(previous_hand)<0.06,"No sudden hand jump entering guard")
	for i in range(30):
		Pose.pose(actor,fighter,muscles,0.7+float(i)/60.0,0.0,1.0/60.0,1.0,0.0)
	check(float(actor.get_meta("boxing_guard_weight"))>0.95,"Guard settles")
	fighter.set_guard(false)
	Pose.pose(actor,fighter,muscles,1.21,0.0,1.0/60.0,1.0,0.0)
	check(float(actor.get_meta("boxing_guard_weight"))>0.6,"Guard release is smooth")
	for i in range(40):
		Pose.pose(actor,fighter,muscles,1.22+float(i)/60.0,0.0,1.0/60.0,1.0,0.0)
	check(float(actor.get_meta("boxing_guard_weight"))<0.01,"Guard returns to neutral")
	# Defensive poses must preserve the guard and distinguish the direction.
	fighter.configure({})
	fighter.set_guard(true)
	var guard:=Pose.targets(fighter,0.0,0.0)
	check(Vector3(guard.hands[0]).y>1.50 and Vector3(guard.head).y<Vector3(Pose.stance(0.0,0.0,Vector3.ZERO,0.0).head).y,"Guard protects lowered chin")
	fighter.set_guard(false)
	fighter.begin(F.DODGE)
	fighter.age=fighter.duration*0.38
	var slip_left:=Pose.targets(fighter,0.0,1.5,Vector3.LEFT)
	var slip_right:=Pose.targets(fighter,0.0,1.5,Vector3.RIGHT)
	var pull:=Pose.targets(fighter,0.0,1.5,Vector3.BACK)
	var weave:=Pose.targets(fighter,0.0,1.5,Vector3.FORWARD)
	check(Vector3(slip_right.head).x-Vector3(slip_left.head).x>0.25,"Side slips differ")
	check(Vector3(pull.head).z-Vector3(weave.head).z>0.20,"Backward pull and forward weave differ")
	check(Vector3(weave.head).y<Vector3(pull.head).y-0.06,"Forward weave drops lower")
	for growth in [0.0,0.5,1.0]:
		var shape: Array=[growth,growth,growth,growth,growth,growth]
		for direction in [Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD]:
			fighter.configure({})
			fighter.begin(F.DODGE)
			for frame in range(30):
				fighter.age=fighter.duration*float(frame)/29.0
				actor.position+=direction*0.016
				Pose.pose(actor,fighter,shape,0.0,1.5,1.0/60.0,1.0,0.0)
				for error in actor.anatomical_model.last_foot_errors:
					check(float(error)<0.012,"Defence feet remain reachable")
				for error in actor.anatomical_model.last_target_errors:
					check(float(error)<0.012,"Defence hands remain reachable")
	var KO=preload("res://combat_knockout.gd")
	fighter.configure({})
	fighter.ko_source=actor.last_pose.duplicate(true)
	fighter.ko_side=1.0
	fighter.ko_heavy=false
	var light:=KO.targets(actor,fighter,KO.DURATION)
	fighter.ko_heavy=true
	var heavy:=KO.targets(actor,fighter,KO.DURATION)
	check(Vector3(light.head).distance_to(Vector3(heavy.head))>0.20,"KO variants differ")
	check(Vector3(light.head).y<0.35 and Vector3(heavy.head).y<0.35,"Both KO poses land")
	# Recovery supports the nearest hand and mirrors the opposite side.
	var left_source:=actor.last_pose.duplicate(true)
	left_source.hands=[Vector3(-0.2,0.1,0),Vector3(0.2,0.4,0)]
	var right_source:=left_source.duplicate(true)
	right_source.hands.reverse()
	check(Pose.recovery_side(left_source)==1.0 and Pose.recovery_side(right_source)==-1.0,"Recovery adapts to actual support hand")
	# New ragdoll/get-up is kept intact. Recovery starts from its last pose.
	fighter.configure({})
	fighter.state=F.GETUP
	fighter.duration=F.GETUP_TIME
	fighter.age=0.0
	var old_hip: Vector3=actor.last_pose.hip
	Pose.pose(actor,fighter,muscles,0.0,0.0,1.0/60.0,1.0,0.0)
	check(Vector3(actor.last_pose.hip).distance_to(old_hip)<0.001,"Get-up starts at actual fallen pose")
	for frame in range(61):
		fighter.age=fighter.duration*float(frame)/60.0
		Pose.pose(actor,fighter,muscles,0.0,0.0,1.0/60.0,1.0,0.0)
		check(Vector3(actor.last_pose.hip).is_finite(),"Finite recovery")
	check(Vector3(actor.last_pose.hip).y>0.80,"Recovery returns to stance")
	fighter.configure({})
	fighter.begin(F.FINISH)
	fighter.age=fighter.contact
	var finish:=Pose.targets(fighter,0.0,0.0)
	check(Vector3(finish.hands[1]).y<0.55,"Ground follow-up pose preserved")
	for strike in range(F.FINISH_CUES.size()):
		fighter.age=fighter.duration*float(F.FINISH_CUES[strike])
		var sample:=Pose.targets(fighter,0.0,0.0)
		var arm: int=1 if strike%2==0 else 0
		check(Vector3(sample.hands[arm]).y<0.45,"Alternating ground contact")
		check(Vector3(sample.hip).y<0.50,"Mount stays low")
	fighter.age=fighter.duration
	var stand:=Pose.targets(fighter,0.0,0.0)
	check(Vector3(stand.hip).y>0.80,"Finisher returns to standing")
	check_finish_variants(fighter,actor,muscles)
	fighter.configure({})
	for i in range(45):
		Pose.pose(actor,fighter,muscles,3.0+float(i)/60.0,0.0,1.0/60.0,1.0,0.0)
	var physical=actor.get_meta("combat_ragdoll")
	check(physical!=null and physical.driven and physical.step_count>10,"Active physics in standing guard")
	var velocity: Vector3=physical.points[1]-physical.old[1]
	physical.impact(Vector3.BACK,22.0,true)
	check((physical.points[1]-physical.old[1]).distance_to(velocity)>0.005,"All impacts change physical velocity")
	Pose.pose(actor,fighter,muscles,4.0,0.0,1.0/60.0,1.0,0.0)
	check(actor.get_meta("combat_ragdoll")==physical,"Persistent physical skeleton responds")
	fighter.knockdown(true)
	Pose.pose(actor,fighter,muscles,4.1,0.0,1.0/60.0,1.0,0.0)
	check(physical.fallen and not physical.driven,"Same active body loses its motors")
	for i in range(150):
		Pose.pose(actor,fighter,muscles,4.1+float(i)/60.0,0.0,1.0/60.0,1.0,0.0)
	check(physical.landed and Vector3(physical.points[2]).y<0.5,"Physical collapse from active stance")
	fighter.tick(F.DOWN_TIME)
	for i in range(70):
		fighter.tick(1.0/60.0)
		Pose.pose(actor,fighter,muscles,6.6+float(i)/60.0,0.0,1.0/60.0,1.0,0.0)
	check(actor.get_meta("combat_ragdoll")==physical and physical.driven,"Get-up restores same motors")
	# Verify the impulse and contact constraints on a live physical rig.
	fighter.configure({})
	for i in range(30):
		Pose.pose(actor,fighter,muscles,0.0,0.0,1.0/60.0,1.0,0.0)
	var contact_rig=actor.get_meta("combat_ragdoll")
	var wrist: Vector3=contact_rig.frame*contact_rig.points[10]
	var prior_count: int=contact_rig.contact_count
	contact_rig.resist_hand(actor,1,wrist+Vector3.BACK*0.055,Vector3.BACK,wrist)
	check(contact_rig.contact_count==prior_count+1,"Hand contact constraint created")
	check((contact_rig.frame*contact_rig.points[10]).z>=wrist.z+0.05,"Hand is projected outside contact plane")
	var anchor:=wrist+Vector3.BACK*0.055
	contact_rig.resist_hand(actor,1,anchor,Vector3.BACK,wrist,{"shape":0,"along":0.5,"anchor":anchor,"target_basis":Basis.IDENTITY})
	var plane_before: Vector3=contact_rig.hand_contacts[1].point
	var shift:=Vector3(0.03,0,0.04)
	contact_rig.follow_contacts({"basis":Basis.IDENTITY,"shapes":[{"a":anchor+shift-Vector3.UP*0.1,"b":anchor+shift+Vector3.UP*0.1}]})
	check(Vector3(contact_rig.hand_contacts[1].point).is_equal_approx(plane_before+shift),"Contact plane follows moving anatomical anchor")
	contact_rig.follow_contacts({"basis":Basis.IDENTITY,"shapes":[{"a":anchor+Vector3.RIGHT,"b":anchor+Vector3.RIGHT}]})
	check(contact_rig.hand_contacts[1].is_empty(),"Large target departure releases contact")
	var prior_impulse: int=contact_rig.impulse_count
	contact_rig.impact(Vector3.BACK,11.0,false,false,contact_rig.points[10])
	check(contact_rig.impulse_count==prior_impulse+1,"Localized impact reaches rig")
	for i in range(12):
		Pose.pose(actor,fighter,muscles,0.0,0.0,1.0/60.0,1.0,0.0)
	check(contact_rig.hand_contacts[1].is_empty(),"Contact constraint releases automatically")
	# Actual ring rope collision with an overlapping head sphere.
	contact_rig.set_ring(Vector3.ZERO,3.2)
	contact_rig.frame=Transform3D.IDENTITY
	contact_rig.points[2]=Vector3(3.13,0.85,0.0)
	contact_rig.old[2]=Vector3(3.0,0.85,0.0)
	contact_rig.ring_contact(2)
	check(contact_rig.ring_contact_count>0 and contact_rig.points[2].x<3.03,"Physical head is kept outside ring rope")
	contact_rig.points[2]=Vector3(0,0.85,3.13)
	contact_rig.old[2]=Vector3(0,0.85,3.0)
	var count: int=contact_rig.ring_contact_count
	contact_rig.ring_contact(2)
	check(contact_rig.ring_contact_count==count,"Ring entry stays open")
	actor.queue_free()
	await process_frame
	print("Combat animation tests: ",failures," failures")
	quit(0 if failures==0 else 1)

func check_finish_variants(fighter,actor,muscles: Array) -> void:
	var seen: Dictionary={}
	for variant in range(F.FinishStyles.COUNT):
		fighter.configure({})
		fighter.begin(F.FINISH)
		fighter.finish_variant=variant
		actor.motion_mode=-1
		if actor.has_meta("combat_ragdoll"):
			actor.remove_meta("combat_ragdoll")
		actor.position=Vector3.ZERO
		actor.rotation.y=0.0
		actor.walk(0.0,0.0,muscles)
		var signature: Array=[]
		for strike in range(F.FINISH_CUES.size()):
			var cue: float=float(F.FINISH_CUES[strike])
			fighter.age=fighter.duration*(cue-0.075)
			var chamber:=Pose.targets(fighter,0.0,0.0)
			signature.append([chamber.hip,chamber.hands])
			for sample_time in [cue-0.055,cue,cue+0.070]:
				fighter.age=fighter.duration*sample_time
				var p:=Pose.targets(fighter,0.0,0.0)
				Pose.aim_strike(p,fighter,Vector3(0.0,0.34,-0.48))
				Pose.fit_rig(p,actor.anatomical_model)
				actor.draw_targets(p,muscles,-1,0,0.0)
				for error in actor.anatomical_model.last_target_errors:
					check(float(error)<0.020,"Finisher wrists stay reachable for variant "+str(variant))
				var bends: Vector4=actor.anatomical_model.joint_bends
				check(bends.x>0.025 and bends.y>0.025,"Both finisher elbows remain flexed for variant "+str(variant))
				var left_shoulder: Vector3=actor.to_local(Contact.joint(actor.anatomical_model,2))
				var left_elbow: Vector3=actor.to_local(Contact.joint(actor.anatomical_model,3))
				var right_shoulder: Vector3=actor.to_local(Contact.joint(actor.anatomical_model,8))
				var right_elbow: Vector3=actor.to_local(Contact.joint(actor.anatomical_model,9))
				check(left_elbow.x<left_shoulder.x+0.02,"Left elbow stays outside the torso for variant "+str(variant))
				check(left_shoulder.distance_to(left_elbow)>0.08,"Left arm keeps a visible elbow bend for variant "+str(variant))
				check(right_elbow.x>right_shoulder.x-0.02,"Right elbow stays outside the torso for variant "+str(variant))
				check(right_shoulder.distance_to(right_elbow)>0.08,"Right arm keeps a visible elbow bend for variant "+str(variant))
			fighter.age=fighter.duration*cue
			var sample:=Pose.targets(fighter,0.0,0.0)
			var arm: int=F.FinishStyles.arm(variant,strike)
			check(Vector3(sample.hands[arm]).y<0.46,"Selected contact arm reaches authored key")
			check(Vector3(sample.ankles[0]).x<Vector3(sample.ankles[1]).x,"Finish support order")
			for v in [sample.hip,sample.head,sample.shoulder]+sample.hands+sample.knees+sample.ankles:
				check(Vector3(v).is_finite(),"Finite finisher target")
			signature.append([sample.hip,arm])
		var key:=str(signature)
		check(not seen.has(key),"Distinct finisher choreography "+str(variant))
		seen[key]=true
		fighter.age=fighter.duration
		var upright:=Pose.targets(fighter,0.0,0.0)
		check(Vector3(upright.hip).y>0.80,"All variants exit to stance")
	check(seen.size()==30,"30 unique finishers")
