extends SceneTree
const Motion=preload("res://social_mocap.gd")
const Bank=preload("res://social_capture_bank.gd")
const Athlete=preload("res://athlete.gd")
const Pull=preload("res://pullup_mocap.gd")
const PullBank=preload("res://pullup_capture_bank.gd")
const Remote=preload("res://remote_athlete.gd")
const Clearance=preload("res://body_clearance.gd")
const Solver=preload("res://body_pose_solver.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func test_arm_clearance(a: Athlete) -> void:
	var model=a.anatomical_model
	var solver:=Solver.new()
	solver.rest_lengths=model.rest_lengths
	var shoulder:=Vector3(0,1.413,0)
	var socket:=shoulder+Vector3.RIGHT*absf(model.rest_a[8].x)
	var goal:=Vector3(0.11,1.05,-0.01)
	var pole:=Vector3(-0.4,-0.5,0.3)
	var shape: Dictionary={"growth":1.6,"radius":0.052,"breadth":0.09,"density":1.0}
	var original: PackedVector3Array=solver.solve_limb(socket,goal,pole,model.bone_length(8),model.bone_length(9))
	var corrected: PackedVector3Array=solver.fit_social_arm(original,socket,goal,pole,Vector3.ZERO,8,Vector3.DOWN,shoulder,Vector3.UP,Vector3.RIGHT,Vector3.BACK,1.0,shape)
	var palm_length: float=model.bone_length(10)*0.52
	var before: float=Clearance.arm_penalty(socket,original,Vector3.DOWN,palm_length,shoulder,Vector3.UP,Vector3.RIGHT,Vector3.BACK,1.0,shape)
	var after: float=Clearance.arm_penalty(socket,corrected,Vector3.DOWN,palm_length,shoulder,Vector3.UP,Vector3.RIGHT,Vector3.BACK,1.0,shape)
	check(before>0.0001 and after<before,"Heavy social arm correction reduces torso penetration penalty")
	check(absf(socket.distance_to(corrected[0])-model.bone_length(8))<0.0001 and absf(corrected[0].distance_to(corrected[1])-model.bone_length(9))<0.0001,"Clearance preserves actual upper and lower arm lengths")
	print("Heavy social arm penetration penalty: ",before," -> ",after)

func _run() -> void:
	check(Motion.emotion_envelope(0.0)==0.0 and Motion.emotion_envelope(2.2)==0.0 and Motion.emotion_envelope(0.8)>0.99,"Emotion enters and releases smoothly")
	var opposite: Vector3=Motion.blend_direction(Vector3.DOWN,Vector3.UP,0.5)
	check(opposite.is_finite() and absf(opposite.length()-1.0)<0.0001,"Opposing hand directions never collapse at mid blend")
	var a:=Athlete.new()
	root.add_child(a)
	test_arm_clearance(a)
	var source: Dictionary=a.standing_targets()
	var target: Dictionary=source.duplicate(true)
	source.ankles[0]=Vector3(-0.18,0.12,-0.18)
	source.ankles[1]=Vector3(0.18,0.085,0.18)
	var settled: Dictionary=source.duplicate(true)
	Motion.settle_feet(source,target,settled,0.25)
	check(settled.ankles[1]==source.ankles[1],"Second foot stays fixed while first foot settles")
	Motion.settle_feet(source,target,settled,0.75)
	check(settled.ankles[0]==target.ankles[0],"First foot supports the second step")
	Motion.settle_feet(source,target,settled,1.0)
	check(Vector3(settled.ankles[0]).is_equal_approx(target.ankles[0]) and Vector3(settled.ankles[1]).is_equal_approx(target.ankles[1]),"Both feet settle at authored targets")
	var muscles: Array=[0.0,0.0,0.0,0.0,0.0,0.0]
	for kind in ["water","stretch","sit","talk_a","talk_b","argument","phone","warmup"]:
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
			if maxf(Vector3(p.hands[0]).distance_to(Vector3(a.standing_targets().hands[0])),Vector3(p.hands[1]).distance_to(Vector3(a.standing_targets().hands[1])))>0.10:
				moved=true
			var gait: Dictionary={"pelvis_yaw":0.0,"pelvis_roll":0.0,"foot_yaws":[0.0,0.0],"arm_poles":[Vector3.LEFT,Vector3.RIGHT],"hand_axes":[Vector3.DOWN,Vector3.DOWN],"curl":0.15,"head_yaw":0.0}
			Motion.apply_gait(gait,capture,1.0)
			p.gait=gait
			a.draw_targets(p,muscles,-1,0,0.0)
		check(moved,"Visible captured action "+kind)
	check(Motion.phase_for("sit",2.0,8.0)==Motion.phase_for("sit",5.0,8.0),"Rest holds seated recording")
	check(is_equal_approx(Motion.phase_for("phone",3.0,6.0),1.0),"Phone retains final recorded dialing pose")
	check(is_equal_approx(Motion.phase_for("warmup",1.0,1.0),1.0),"Short warmup completes source motion")
	check(is_equal_approx(Motion.phase_for("sit",1.0,1.0),1.0),"Short rest can complete standing transition")
	var idle:=a.standing_targets()
	var saved: Dictionary=idle.duplicate(true)
	check(Motion.apply(idle,a,"warmup",8.0,10.0).is_empty() and idle==saved,"Finished capture does not restart")
	check(Motion.speech_envelope(0.0)==0.0 and Motion.speech_envelope(1.0)==0.0,"Dialogue loop seam fades")
	check(Motion.speech_clip("chat",0)=="talk_a" and Motion.speech_clip("chat",1)=="talk_b","Two recorded dialogue speakers")
	var silent:=a.standing_targets()
	var silent_copy: Dictionary=silent.duplicate(true)
	check(Motion.apply(silent,a,"argument",1.0,4.0,0.0).is_empty() and silent==silent_copy,"Silent NPC does not gesture")
	check(PullBank.CLIP.rise_m>0.4,"Measured rise in original captured trial")
	for i in range(61):
		var p:=float(i)/60.0
		a.pose(0,p,0.0,1.0,0.0,muscles,0,false,1.0,1.0/60.0,0,1.2)
		var original: Dictionary=a.last_pose.duplicate(true)
		var hands: Array=original.hands.duplicate()
		Pull.apply(original,p,0.5,0.8)
		check(original.hands==hands,"Capture never moves fixed bar grip")
		for v in [original.hip,original.head,original.shoulder]+original.knees+original.ankles:
			check(Vector3(v).is_finite(),"Captured pull-up is finite")
		check(Pull.sample(p,0.0).size()==8 and Pull.sample(p,1.0).size()==8,"Separate recorded rise and descent")
	var remote:=Remote.new()
	root.add_child(remote)
	await process_frame
	remote.npc=true
	remote.actor.walk(0.0,0.0,muscles)
	remote.set_social({"phase":"social","social_kind":"watch","social_time":0.0,"arena_ring":1,"arena_emote":"cheer","arena_emote_left":2.2,"away":false})
	check(remote.social_emote_key=="cheer" and is_equal_approx(remote.social_emote_clock,0.0),"New spectator emotion starts at a stable local clock")
	remote.set_social({"phase":"social","social_kind":"watch","social_time":0.35,"arena_ring":1,"arena_emote":"cheer","arena_emote_left":1.85,"away":false})
	check(remote.social_emote_clock>0.0 and remote.social_emote_clock<0.35,"Remote emotion timer interpolates between NPC checkpoints")
	var prior_clock:=remote.social_emote_clock
	remote.set_social({"phase":"social","social_kind":"watch","social_time":0.70,"arena_ring":1,"arena_emote":"cheer","arena_emote_left":1.50,"away":false})
	check(remote.social_emote_clock>prior_clock and remote.social_emote_clock<0.70,"Interpolated emotion clock advances monotonically")
	remote.set_social({"phase":"social","social_kind":"watch","social_time":0.71,"arena_ring":1,"arena_emote":"cheer","arena_emote_left":2.2,"away":false})
	check(is_equal_approx(remote.social_emote_clock,0.0),"Repeating the same emotion restarts its gesture clock")
	remote.set_social({"phase":"social","social_kind":"watch","social_time":0.72,"arena_ring":1,"arena_emote":"cheer","arena_emote_left":1.85,"away":false})
	remote.apply_social_pose(1.0/60.0,muscles,0.0)
	var before_switch: Array=remote.actor.last_pose.hands.duplicate()
	remote.set_social({"phase":"social","social_kind":"watch","social_time":0.72,"arena_ring":1,"arena_emote":"clap","arena_emote_left":2.2,"away":false})
	check(is_equal_approx(remote.social_emote_clock,0.0),"Changing emotion restarts only its local animation clock")
	remote.apply_social_pose(1.0/60.0,muscles,0.0)
	var after_switch: Array=remote.actor.last_pose.hands.duplicate()
	check(remote.social_visual_kind.begins_with("watch:clap:") and remote.social_pose_blend<0.1,"New emotion uses a fresh short pose blend")
	check(Vector3(before_switch[0]).distance_to(Vector3(after_switch[0]))<0.25 and Vector3(before_switch[1]).distance_to(Vector3(after_switch[1]))<0.25,"Emotion change does not snap either hand")
	# Exercise the actual skinned legs, not merely the input pose dictionaries.
	# All arena gestures, multiple physiques and the height limits.
	for cm in [167,181,195]:
		remote.actor.set_height_cm(cm)
		var development: float=0.0 if cm==167 else (1.0 if cm==181 else 1.6)
		var sample_growth: Array=[development,development,development,development,development,development]
		remote.actor.walk(0.0,0.0,sample_growth)
		for kind in ["cheer","clap","raise","surprise","tense",""]:
			for frame in range(34):
				var elapsed:=float(frame)/15.0
				remote.set_social({"phase":"social","social_kind":"watch","social_time":elapsed,"arena_ring":1,"arena_emote":kind,"arena_emote_left":maxf(0.0,2.2-elapsed) if kind!="" else 0.0,"away":false})
				remote.apply_social_pose(1.0/15.0,sample_growth,0.0)
				var model=remote.actor.anatomical_model
				model.finish_pose_frame()
				var rig: Skeleton3D=model.rig
				for arm in [2,8]:
					var socket: Vector3=rig.get_bone_pose_position(arm)
					var elbow: Vector3=rig.get_bone_pose_position(arm+1)
					var wrist: Vector3=rig.get_bone_pose_position(arm+2)
					check(socket.is_finite() and elbow.is_finite() and wrist.is_finite(),"Emotion arm finite")
					check(absf(socket.distance_to(elbow)-model.bone_length(arm))<0.0001 and absf(elbow.distance_to(wrist)-model.bone_length(arm+1))<0.0001,"Emotion arm lengths preserved")
				for side in range(2):
					var bone:=5+side*6
					var hip: Vector3=rig.get_bone_pose_position(bone)
					var knee: Vector3=rig.get_bone_pose_position(bone+1)
					var foot: Vector3=rig.get_bone_pose_position(bone+2)
					var axis: Vector3=(foot-hip).normalized()
					var bend: Vector3=knee-hip-axis*(knee-hip).dot(axis)
					check(bend.dot(Vector3.FORWARD)>0.0,"Forward knee: "+kind)
					check(absf(hip.distance_to(knee)-model.bone_length(bone))<0.0001,"Fixed thigh length")
					check(absf(knee.distance_to(foot)-model.bone_length(bone+1))<0.0001,"Fixed shin length")
					check(model.last_foot_errors[side]<0.004,"Reachable social foot: "+kind)
					if frame>=6:
						check(absf(foot.y-model.rest_a[bone+2].y)<0.004,"Grounded emotion shoe: "+kind)
						check(absf(rig.get_bone_pose_rotation(bone+2).dot(rig.get_bone_rest(bone+2).basis.get_rotation_quaternion()))>0.999,"No emotion shoe twist")
	# Check the other live social actions, including seated and staggered poses.
	for kind in ["warmup","stretch","water","phone","sit","chat","chat_wait","player_chat","watch","invite","shadowbox","coach","spectate","arena_watch","lookaround","breathe","stroll","patrol","argument","greet"]:
		for frame in range(25):
			var elapsed:=float(frame)/12.0
			remote.set_social({"phase":"rest" if kind=="greet" else "social","social_kind":kind,"social_time":elapsed,"social_duration":4.0,"speech_left":1.0,"away":false})
			check(remote.apply_social_pose(1.0/12.0,muscles,0.0),"Live social pose: "+kind)
			var model=remote.actor.anatomical_model
			model.finish_pose_frame()
			for side in range(2):
				check(model.last_foot_errors[side]<0.008,"Reachable social action foot: "+kind)
	remote.queue_free()
	await process_frame
	a.queue_free()
	await process_frame
	print("Social mocap failures=",failures)
	quit(0 if failures==0 else 1)
