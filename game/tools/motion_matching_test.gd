extends SceneTree
const Matcher=preload("res://motion_matching.gd")
const Bank=preload("res://motion_capture_bank.gd")
const Transitions=preload("res://motion_transition_bank.gd")
const Style=preload("res://walk_style.gd")
const Athlete=preload("res://athlete.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		if failures<=20:
			push_error(msg)

func _run() -> void:
	check(Matcher.clip_count()>=50 and Matcher.fragment_count()>=100,"Real capture bank expanded")
	var sources: Dictionary={}
	for clip in Bank.CLIPS:
		var key: String=str(clip.source)+":"+str(clip.frames)
		check(not sources.has(key),"Unique original capture range")
		sources[key]=true
		check(clip.body.size()==24 and clip.arms.size()==24 and clip.feet.size()==2,"Complete channels")
		check(float(clip.stance)>=0.55 and float(clip.stance)<=0.65,"Walking double support")
		for row in clip.body+clip.arms:
			for value in row:
				check(is_finite(float(value)),"Finite imported capture")
		for foot in clip.feet:
			check(float(foot.lift[0])==0.0 and float(foot.lift[-1])==0.0,"Contact endpoints")
			check(foot.travel.size()==13 and float(foot.travel[0])==1.0 and float(foot.travel[-1])==-1.0,"Measured swing travel endpoints")
			for sample in foot.travel:
				check(is_finite(float(sample)) and absf(float(sample))<=1.201,"Bounded captured foot travel")
			check(is_equal_approx(float(foot.support[-1]),float(foot.swing[0])),"Toe-off continuous")
			check(is_equal_approx(float(foot.support[0]),float(foot.swing[-1])),"Touchdown continuous")
	Matcher.prepare_database()
	check(Matcher.descriptors.size()==Matcher.fragment_count(),"Both contact phases indexed")
	var base:=Style.profile(0,7)
	var m:=Matcher.new()
	var peer:=Matcher.new()
	var seen: Dictionary={}
	var phase:=0.0
	var max_jump:=0.0
	var previous:=0.0
	var previous_id: int=-1
	for i in range(720):
		phase=fposmod(phase+1.0/60.0/0.85,1.0)
		var turn: float=0.0 if i<240 else (1.8 if i<480 else -1.8)
		m.update(1.0/60.0,phase,1.55,turn,0.0,0.0,0,7,base,0.0)
		peer.update(1.0/60.0,phase,1.55,turn,0.0,0.0,0,7,base,0.0)
		check(m.current_id==peer.current_id,"Stable same-input selection")
		if m.current_id>=0:
			seen[m.current_id]=true
			check(int(Bank.CLIPS[m.current_id].family)==0,"Healthy actor never selects limp/old source")
		var value: float=m.channel("body",phase,2,Style.channel(base.body,phase,2))
		if i>0:
			max_jump=maxf(max_jump,absf(value-previous))
		if previous_id>=0 and m.current_id!=previous_id:
			check(m.blend==0.0,"Selection begins continuous crossfade")
		previous=value
		previous_id=m.current_id
	check(seen.size()>=4,"Locomotion does not repeat one recording")
	check(m.scans<40,"Search at contacts, not each frame")
	check(max_jump<0.22,"Bounded inter-frame pelvis motion")
	var before: int=m.scans
	for i in range(120):
		m.update(1.0/60.0,0.1,0.0,0.0,0.0,0.0,0,7,base,0.0)
	check(m.current_id<0 and m.scans==before,"Idle does not scan bank")
	var tired:=Matcher.new()
	for i in range(60):
		tired.update(1.0/60.0,float(i)/60.0,1.0,0.0,0.0,0.9,5,7,Style.profile(5,7),0.0)
		if tired.current_id>=0:
			check(int(Bank.CLIPS[tired.current_id].family) in [0,1],"Cautious style uses safe families")
	var start_count:=0
	var stop_count:=0
	for clip in Transitions.CLIPS:
		check(clip.body.size()==17 and clip.arms.size()==17,"Complete non-looping transition")
		if str(clip.kind)=="start":
			start_count+=1
			check(float(clip.exit_speed)>float(clip.entry_speed),"Measured start accelerates")
		else:
			stop_count+=1
			check(float(clip.exit_speed)<float(clip.entry_speed),"Measured stop decelerates")
	check(start_count>=3 and stop_count>=3,"Both actual transition types represented")
	var transition_match:=Matcher.new()
	var transition_seen: Dictionary={}
	for i in range(240):
		var pace: float=clampf(float(i)/60.0,0.0,1.5) if i<120 else maxf(0.0,1.5-float(i-120)*0.025)
		var accel: float=1.0 if i<90 else (-1.5 if i>=120 else 0.0)
		transition_match.update(1.0/60.0,fposmod(float(i)/50.0,1.0),pace,0.0,accel,0.0,0,9,base,0.0)
		if transition_match.transition_id>=0:
			var kind: String=str(Transitions.CLIPS[transition_match.transition_id].kind)
			transition_seen[kind]=true
		check(transition_match.transition_weight()>=0.0 and transition_match.transition_weight()<=0.341,"Bounded transition envelope")
	check(transition_seen.has("start") and transition_seen.has("stop"),"Real starts and stops selected")
	check(transition_match.transition_id<0,"Non-looping transition expires")
	# Rapid start/stop on input reversal, including a coarse frame that
	# skips directly from walking speed to zero.
	var rapid:=Matcher.new()
	rapid.update_transition(0.016,0.0,0.5,2.0,base,9,0.0)
	check(rapid.transition_id>=0 and str(Transitions.CLIPS[rapid.transition_id].kind)=="start","Launch selected")
	rapid.update_transition(0.12,0.1,1.3,2.0,base,9,0.0)
	rapid.update_transition(0.016,0.2,0.0,-5.0,base,9,0.0)
	check(rapid.pending_transition=="stop" and rapid.transition_abort_age>=0.0,"Rapid brake queues a fade instead of dropping the stop")
	for i in range(12):
		rapid.update_transition(1.0/60.0,0.2,0.0,0.0,base,9,0.0)
	check(rapid.transition_id>=0 and str(Transitions.CLIPS[rapid.transition_id].kind)=="stop","Stop survives an interrupted launch")
	rapid.update_transition(0.016,0.25,0.5,2.0,base,9,0.0)
	check(rapid.pending_transition=="start","Restart interrupts a stale stop")
	for i in range(12):
		rapid.update_transition(1.0/60.0,0.3,0.8,1.0,base,9,0.0)
	check(rapid.transition_id>=0 and str(Transitions.CLIPS[rapid.transition_id].kind)=="start","Restart plays a launch after the fade")
	# Directional backpedal/strafe must fade forward-only transition clips,
	# bypass the capture matcher, then cleanly re-enter forward locomotion.
	var directional_transition:=Matcher.new()
	directional_transition.update_transition(0.016,0.0,0.5,2.0,base,9,0.0)
	check(directional_transition.transition_id>=0,"Directional transition test starts with a real launch")
	directional_transition.update_transition(0.016,0.1,0.5,0.0,base,9,0.0,1.0)
	check(directional_transition.transition_abort_age>=0.0,"Directional gait begins a bounded transition fade")
	for i in range(10):
		directional_transition.update_transition(1.0/60.0,0.1,0.5,0.0,base,9,0.0,1.0)
	check(directional_transition.transition_id<0 and directional_transition.pending_transition.is_empty(),"Forward transition is cleared during directional gait")
	var directional_api:=Matcher.new()
	for i in range(12):
		directional_api.update(1.0/60.0,float(i)/60.0,1.6,0.0,0.0,0.0,0,9,base,0.0,1.0)
	check(directional_api.directional_mode and directional_api.current_id<0 and directional_api.transition_id<0,"Backpedal/strafe bypasses forward capture matching")
	directional_api.update(1.0/60.0,0.22,1.6,0.0,0.0,0.0,0,9,base,0.0,0.0)
	check(not directional_api.directional_mode and directional_api.transition_id>=0 and str(Transitions.CLIPS[directional_api.transition_id].kind)=="start","Forward capture transitions resume after directional gait")
	# Exercise the real anatomical actor through a varied locomotion sequence.
	var athlete:=Athlete.new()
	root.add_child(athlete)
	athlete.set_walk_style(4,17)
	var growth: Array=[0.6,0.8,0.7,0.5,0.8,0.6]
	var feet: Array=[Vector3.ZERO,Vector3.ZERO]
	var max_ankle_jump:=0.0
	var actor_seen: Dictionary={}
	for i in range(360):
		var dt: float=1.0/60.0
		var speed: float=1.3 if i<100 else (2.6 if i<180 else (3.9 if i<240 else (1.1 if i<300 else 0.0)))
		athlete.set_gait_fatigue(0.0 if i<150 else 0.85)
		athlete.rotation.y+=0.5*dt if i>=100 and i<180 else 0.0
		athlete.position+=Vector3.FORWARD.rotated(Vector3.UP,athlete.rotation.y)*speed*dt
		athlete.walk(dt,speed,growth)
		if athlete.motion_matching.current_id>=0:
			actor_seen[athlete.motion_matching.current_id]=true
		for foot in range(2):
			var pos: Vector3=athlete.last_pose.ankles[foot]
			check(pos.is_finite(),"Finite anatomical foot")
			var world: Vector3=athlete.to_global(pos)
			if i>0:
				max_ankle_jump=maxf(max_ankle_jump,world.distance_to(Vector3(feet[foot])))
			feet[foot]=world
		check(Vector3(athlete.last_pose.ankles[0]).x<Vector3(athlete.last_pose.ankles[1]).x,"Legs remain separated")
	check(actor_seen.size()>=3,"Actual athlete uses the matching bank")
	check(max_ankle_jump<0.55,"No large foot teleport")
	check(athlete.gait_fatigue>0.65,"Visual fatigue follows actual context")
	check(athlete.gait_speed<0.001 and athlete.gait_settle>=0.999,"Stable idle after braking")
	athlete.idle_clock=59.99
	var before_breath: float=athlete.gait_breath_phase
	athlete.walk(1.0/60.0,0.0,growth)
	check(athlete.idle_clock<0.1 and absf(wrapf(athlete.gait_breath_phase-before_breath,-PI,PI))<0.1,"Breathing continuous across replicated idle-clock wrap")
	athlete.queue_free()
	await process_frame
	print("Motion matching: ",Matcher.clip_count()," cycles / ",Matcher.fragment_count()," contact fragments, ",seen.size()," selected in test, ",failures," failures")
	quit(0 if failures==0 else 1)
