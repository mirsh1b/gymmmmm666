extends SceneTree
# Drive the actual game wrappers on unsaved state, without creating a world.
const Game=preload("res://game.gd")
const Rep=preload("res://repetition_biomechanics.gd")
const Motion=preload("res://exercise_motion.gd")
const Perf=preload("res://performance.gd")
var failures:=0
func ck(value:bool,label:String)->void:
	if not value:
		failures+=1
		push_error(label)
func _initialize()->void:
	var clock:=Rep.new()
	ck(clock.movement_dt(0.01,0,true,0.0,0.88)==0.0 and clock.phase==Rep.Phase.PREPARE,"Preparation does not teleport the body off its start")
	clock.observe(0.1,true,false,false,0.9);ck(clock.phase==Rep.Phase.INITIATE,"Initiation")
	clock.observe(0.5,true,false,false,0.9);ck(clock.phase==Rep.Phase.DRIVE,"Drive")
	clock.observe(1.0,true,true,false,0.9);ck(clock.phase==Rep.Phase.PEAK,"Peak")
	clock.observe(0.55,false,false,false,0.9);ck(clock.phase==Rep.Phase.RETURN,"Controlled return")
	clock.observe(0.0,false,false,true,0.9);ck(clock.phase==Rep.Phase.COMPLETE,"Completion")
	ck(clock.movement_dt(0.20,0,true,0.0,0.9)==0.0,"Exhausted inter-rep pause holds start contact")
	var loaded_leg:=Rep.new()
	loaded_leg.movement_dt(0.0,22,false,1.0,0.9)
	loaded_leg.observe(1.0,true,true,true,0.9)
	ck(loaded_leg.phase==Rep.Phase.PEAK and loaded_leg.settle_left>0.5,"Scored squat recovers at its supported lockout")
	ck(is_equal_approx(loaded_leg.movement_dt(0.8,22,false,1.0,0.9),0.8),"A player can release and descend immediately from lockout")
	loaded_leg.observe(0.4,false,false,false,0.9)
	ck(loaded_leg.phase==Rep.Phase.RETURN,"Scored squat has a controlled descent")
	loaded_leg.observe(0.0,false,false,false,0.9)
	ck(loaded_leg.phase==Rep.Phase.COMPLETE and loaded_leg.settle_left==0.0,"No imposed fatigue hold at the bottom of a loaded squat")
	var fresh:=Perf.concentric_speed(1.05,32.0,0.0,0.48,0.2)
	var tired:=Perf.concentric_speed(1.05,32.0,90.0,0.48,0.2)
	ck(tired<fresh and Rep.stability_rate(0.91,1.04,0.5)>Rep.stability_rate(0.0,1.04,0.5),"Fatigue slows hard reps and reduces stability")
	var g:=Game.new()
	g.exercise=0;g.reset_set();g.strength.fill(180.0);g.endurance.fill(150.0)
	var dt:=1.0/60.0;var seen:Dictionary={}
	for i in 420:
		var effort:=not g.reached_top
		g.dynamic_step(dt,effort,false)
		seen[g.rep_cycle.phase]=true
		if g.reps>0:break
	ck(g.reps==1 and not g.failed and seen.size()==6,"Real game reached all six phases and awarded exactly one clean repetition")
	g.reset_set();g.exercise=0;g.fatigue.fill(100.0)
	g.strength.fill(30.0);g.power_fatigue=100.0;g.height=0.82
	g.dynamic_step(dt,true,false)
	ck(g.failed and g.reps==0 and g.pending_work.max()==0.0,"No training credit for stalled final repetition")
	var rested:=Motion.new();var loaded:=Motion.new()
	rested.strength_ratio=1.22;loaded.strength_ratio=1.22;loaded.fatigue_hint=1.0
	for i in 60:
		var p:=0.20+0.006*float(i)
		rested.step(0,p,dt,1.0,0.0,0.0,1.0,false)
		loaded.step(0,p,dt,1.0,0.0,0.0,1.0,false)
	ck(loaded.breath_phase>rested.breath_phase and loaded.shake_gain>=rested.shake_gain,"Local fatigue changes breathing and tremor under load")
	loaded.authority_phase=Rep.Phase.COMPLETE
	loaded.step(0,0.0,dt,1.0,0.0,0.0,1.0,false)
	ck(loaded.visual_rep_phase==Rep.Phase.COMPLETE,"Player presentation uses the verified stage even at stationary completion")
	var remote:=Motion.new()
	remote.step(0,0.3,dt,1.0,0.0,0.0,1.0,false)
	remote.step(0,0.4,dt,1.0,0.0,0.0,1.0,false)
	remote.step(0,0.4,dt,1.0,0.0,0.0,1.0,false)
	ck(remote.visual_rep_phase==Rep.Phase.DRIVE,"A repeated remote snapshot does not reverse apparent direction")
	var targets:Dictionary={"hip":Vector3(0,0.95,0.0),"shoulder":Vector3(0,1.43,0),"head":Vector3(0,1.63,0),"hands":[Vector3(-0.31,2.65,0),Vector3(0.31,2.65,0)],"knees":[Vector3(-0.1,0.55,0),Vector3(0.1,0.55,0)],"ankles":[Vector3(-0.12,0.09,0),Vector3(0.12,0.09,0)],"pitch":[0.0,0.0],"twist":0.0,"gait":{}}
	var bar_pose:=loaded.pose_overlay(targets,0.5,1.0,0.2)
	ck(bar_pose.hands==targets.hands,"Pull-up scapular motion leaves both bar hand targets fixed")
	loaded.kind=1
	var floor_pose:=loaded.pose_overlay(targets,0.5,1.0,0.2)
	ck(floor_pose.hands==targets.hands and floor_pose.ankles==targets.ankles,"Push-up palms and foot targets stay planted")
	print("Repetition phases: ",seen.size(),"/6; loaded speed ",tired," vs fresh ",fresh,"; failures=",failures)
	g.free();quit(0 if failures==0 else 1)
