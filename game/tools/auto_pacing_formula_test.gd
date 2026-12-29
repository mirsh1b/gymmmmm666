extends SceneTree
## Differential one-frame forecast parity against actual ordinary controller functions.
## Synthetic unmounted Game fixtures only, no scene, save, route or payouts awarded by forecast.
const Game=preload("res://game.gd")
const Pace=preload("res://core/auto_pacing.gd")
const Rows=preload("res://core/personal_training_program.gd")
const B=preload("res://training_balance.gd")
const Phys=preload("res://anatomical_physique.gd")
const Iron=preload("res://free_weights.gd")
var checks:=0
var bad:=0
func expect(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func near(a:float,b:float,msg:String)->void:expect(absf(a-b)<0.0000001,msg+" %.12f != %.12f"%[a,b])
func _initialize()->void:call_deferred("run")
func fixture(ex:int,kg:float,trained:bool,tempo:int,percent:int)->Node:
	var g:=Game.new()
	if trained:
		g.strength.fill(195.0);g.endurance.fill(145.0);g.growth.fill(.5);g.mastered.fill(true)
		g.grip_strength=290.;g.grip_endurance=240.;g.explosive_power=128.
		for k in range(B.EXERCISE_COUNT):g.mastery_work_seconds[k]=1200.;g.mastery[k]=B.mastery_gain(k,1200.)
	g.physique=Phys.clean(g.physique,g.growth)
	g.exercise=ex;g.mass=kg;g.grip=0;g.reset_set();g.set_plan.tempo=tempo;g.set_plan.set_explosive(percent)
	return g
func compare(s:Dictionary,g:Node,tag:String)->void:
	for k in range(6):near(float(s.fatigue[k]),float(g.fatigue[k]),tag+" fatigue%d"%k)
	for k in ["height","velocity","sway","form","technique","grip_fatigue","power_fatigue","hold_time","best_hold","credited_hold"]:
		near(float(s[k]),float(g.get(k)),tag+" "+k)
	near(float(s.cooldown),g.control_cooldown,tag+" cooldown")
	near(float(s.weekly_hold),g.weekly_continuous_hold,tag+" credited chunks")
	near(float(s.streak),g.weekly_hold_streak,tag+" current contiguous credited chunks")
	near(float(s.pending_mastery),g.pending_mastery_seconds,tag+" pending mastery")
	near(float(s.mastery[g.exercise]),float(g.mastery[g.exercise]),tag+" actual credited mastery")
	for k in ["active","failed","hold_broken","reached_top","dip_lowered","reps"]:expect(s[k]==g.get(k),tag+" phase "+k)
func frame(g:Node,row:Dictionary,dt:float,tag:String)->Dictionary:
	g.control_cooldown=maxf(0.,g.control_cooldown-dt)
	var s:=Pace._live(g);var d:=Pace._decide(s,row,dt)
	if bool(d.abort) or bool(d.settle):return d
	var p:=Pace._plan(s)
	var effort:=bool(d.effort);var tap:=bool(d.shift_edge)
	Pace._project(s,row,p,d,dt,false)
	g.previous_control=tap
	if effort and not g.active:g.active=true;g.set_plan.begin_explosive(false)
	if g.uses_grip() and (not Iron.is_iron(g.exercise) or (g.active and not g.failed)):
		var productive_grip:bool=g.active and not g.failed and (g.exercise==9 or effort or g.height>0.0) and not g.reached_top and not g.hold_broken
		expect(g.grip_step(dt,productive_grip),tag+" guarded actual next grip")
	if g.active and not g.failed:
		if g.exercise==9:g.hang_step(dt,effort)
		elif g.exercise in B.STATICS:g.static_step(dt,effort,tap)
		elif g.exercise==22:g.squat_step(dt,effort,tap)
		else:g.dynamic_step(dt,effort,tap)
	compare(s,g,tag);return d
func sample(ex:int,trained:bool,hz:int,tempo:int,percent:int)->void:
	var kg:float=Rows.load_options(ex)[0]
	var row:=Rows.row(ex,kg,2 if Pace.timed(ex) else 1,1)
	var g:=fixture(ex,kg,trained,tempo,percent)
	var before:=Pace.snapshot(g);var profile:=before.duplicate(true);profile.dt=1.0/float(hz)
	var forecast:=Pace.forecast(profile,row);Pace.rest_decision(profile,row)
	expect(Pace.snapshot(g)==before,"forecast never changes real fixture")
	var tag:="ex%d trained%d %dHz cadence%d effort%d"%[ex,int(trained),hz,tempo,percent]
	var settled:=false
	for i in range(ceili(24.0*hz)):
		var d:=frame(g,row,1.0/float(hz),tag)
		if bool(d.settle):settled=true;break
		if bool(d.abort):break
	if bool(forecast.ready) and float(forecast.seconds)<=24.:expect(settled,tag+" no optimistic ready forecast")
	g.free()
func negative()->void:
	var g:=fixture(9,0,true,0,50)
	var profile:=Pace.snapshot(g)
	var r:=Rows.row(9,0,2,1)
	profile.dt=NAN
	expect(not Pace.forecast(profile,r).hard_possible,"Nonfinite profile timestep rejected")
	profile=Pace.snapshot(g)
	profile.grip_strength=1.0
	expect(not Pace.forecast(profile,r).hard_possible,"Rested true minimum grip impossible")
	expect(not Pace.forecast(profile,Rows.row(7,0,1,1)).hard_possible and Pace.forecast(profile,Rows.row(7,0,1,1)).status=="manual","Unsupported trick is manual, not claimed physiological impossibility")
	g.free()
	var weak:=fixture(0,2.5,false,0,50)
	expect(not Pace.forecast(Pace.snapshot(weak),Rows.row(0,2.5,1,1)).hard_possible,"Weighted legacy pull requires ordinary mastery")
	weak.free()
func run()->void:
	negative()
	for hz in [30,60,120]:
		for ex in range(B.EXERCISE_COUNT):
			if not Pace.supported(ex):continue
			for trained in [false,true]:sample(ex,trained,hz,0,50)
		for ex in [0,6,9,22,23,26,28,33]:
			for combo in [[1,0],[2,100]]:sample(ex,true,hz,int(combo[0]),int(combo[1]))
	print("AUTO PACING FORMULA ",checks," checks, ",bad," failures")
	quit(0 if bad==0 else 1)
