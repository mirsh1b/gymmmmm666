extends SceneTree
const Motion=preload("res://social_mocap.gd")
const Bank=preload("res://social_capture_bank.gd")
const Athlete=preload("res://athlete.gd")
const Pull=preload("res://pullup_mocap.gd")
const PullBank=preload("res://pullup_capture_bank.gd")
const Remote=preload("res://remote_athlete.gd")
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
	remote.queue_free()
	await process_frame
	a.queue_free()
	await process_frame
	print("Social mocap failures=",failures)
	quit(0 if failures==0 else 1)
