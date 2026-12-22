extends SceneTree
# Drive the actual movement/credit functions at 60 Hz. Keep every other stat,
# load, trigger height, recovery, grip and technique identical across power.
const G=preload("res://game.gd")
const A=preload("res://athlete.gd")
const B=preload("res://training_balance.gd")
const DT:=1./60.
var tests:=0
var errs:=0
func check(ok:bool,what:String)->void:
	tests+=1
	if not ok:errs+=1;push_error(what)
func run_rep(ex:int,power:float,action:String,strength:float=80.,grip:float=150.,weight:float=0.)->Dictionary:
	var g:=G.new();g.athlete=A.new();g.exercise=ex;g.strength.fill(strength);g.endurance.fill(90.);g.explosive_power=power;g.grip_strength=grip;g.mass=weight;g.reset_set();g.active=true
	var start:=g.explosive_power;var max_h:=0.;var peak_v:=0.;var transfer_t:=-1.;var topped:=false;var triggered:=false;var prev_control:=false;var tick:=0;var height_025:=0.;var top_t:=0.;var top_hold:=0.;var cost:=0.;var entered_time:=-1.
	for frame in range(600):
		tick=frame
		var effort:=not g.reached_top
		if action=="partial" and g.height>=.48:effort=false
		if action=="hold_top" and g.reached_top and top_hold<1.6:effort=true;top_hold+=DT
		var control:bool=action in ["timed","partial","hold_top"] and not triggered and g.height>=0.15
		if action=="held":control=true
		if action=="late":control=not triggered and g.height>=0.53
		if B.has_transfer(ex):control=not g.transitioned and g.height>=((g.muscle_up_window().x+g.muscle_up_window().y)*0.5)
		var tap:=control and not prev_control;prev_control=control
		if tap:triggered=true
		g.control_cooldown=maxf(0.,g.control_cooldown-DT)
		if g.uses_grip() and not g.grip_step(DT,effort and not g.reached_top):break
		g.dynamic_step(DT,effort,tap)
		if frame==14:height_025=g.height
		if g.transitioned and transfer_t<0.:transfer_t=(frame+1)*DT
		if entered_time<0. and g.height>=.15:entered_time=(frame+1)*DT
		if not topped and g.reached_top:top_t=(frame+1)*DT;topped=true
		max_h=maxf(max_h,g.height);peak_v=maxf(peak_v,g.velocity)
		if action=="partial" and not effort:break
		if g.reps>0 or g.failed:break
	var n:=g.reps;var failed:=g.failed;cost=g.power_fatigue
	g.finish_set()
	var report:={"ex":ex,"power":power,"action":action,"strength":strength,"weight":weight,"reps":n,"failed":failed,"peak":max_h,"v":peak_v,"h025":height_025,"transfer_seconds":transfer_t,"top_seconds":top_t,"gain":g.explosive_power-start,"fatigue":cost,"seconds":(tick+1)*DT}
	g.athlete.free();g.free();return report
func spin(ex:int,power:float)->Dictionary:
	var g:=G.new();g.athlete=A.new();g.exercise=ex;g.strength.fill(105.);g.endurance.fill(90.);g.grip_strength=145.;g.explosive_power=power;g.reset_set();g.active=true
	var release_time:=0.;var time:=0.
	for frame in range(540):
		var release:=g.trick_phase==0 and g.trick_power>=.74
		var tap:=release or (g.trick_phase==1 and g.trick_time/g.trick_duration()>=.84)
		var up:=g.trick_phase==0
		if up and not g.grip_step(DT,true):break
		g.trick_step(DT,up,tap);time+=DT
		if release:release_time=time
		if g.trick_phase==2 or g.failed:break
	var reps:=g.reps;g.finish_set();g.athlete.free();g.free()
	return {"ex":ex,"power":power,"release":release_time,"total":time,"reps":reps}
func _initialize()->void:call_deferred("run")
func run()->void:
	for ex in [0,28,29]:
		var previous:={}
		for power in [60.,100.,140.,200.]:
			var r:=run_rep(ex,power,"timed",80.,150.,15. if ex==29 else 0.)
			var normal:=run_rep(ex,power,"none",80.,150.,15. if ex==29 else 0.)
			print("BURST ",JSON.stringify(r))
			check(r.reps==1 and r.peak>1.0 and normal.reps==1 and normal.peak==1.0,"Optional actual high pull, ordinary rep unchanged")
			check(r.gain>normal.gain and r.fatigue>normal.fatigue,"More explosive training, costs more power reserve")
			if not previous.is_empty():
				check(r.peak>previous.peak+.008 and r.v>previous.v+.035,"Late power still changes genuine height/peak velocity")
			previous=r
	var medium:=run_rep(0,100.,"timed",58.,150.,0.)
	var held:=run_rep(0,100.,"held",58.,150.,0.)
	var late:=run_rep(0,100.,"late",58.,150.,0.)
	var stationary:=run_rep(0,100.,"hold_top",58.,150.,0.)
	var partial:=run_rep(0,100.,"partial",58.,150.,0.)
	check(held.peak==1.0 and late.peak==1.0 and medium.peak>1.0,"Holding the button or pressing late never activates deliberate high pull")
	check(partial.gain==0.0 and partial.reps==0,"A partial burst never pays power")
	check(absf(stationary.gain-medium.gain)<0.000001,"Waiting at the high point produces no extra power")
	check(run_rep(0,200.,"timed",12.,150.).reps==0 and run_rep(0,200.,"timed",80.,20.).reps==0,"Power cannot bypass deficient strength or grip")
	for ex in [2,18,19,30,31]:
		var prior:={}
		for power in [60.,100.,140.,200.]:
			var r:=run_rep(ex,power,"transfer",125. if ex==19 else 80.,180.)
			print("TRANSFER ",JSON.stringify(r))
			if ex==19 and power<72.:
				check(r.reps==0,"One-arm raw power prerequisite remains")
				continue
			check(r.reps==1,"Actual strength, transfer and press still required for "+str(ex))
			if not prior.is_empty():check(r.v>prior.v+.01,"Strict/kipping upper range is not flattened at power 100")
			prior=r
	for ex in [7,8]:
		var previous_time:=INF
		for power in [60.,100.,140.,200.]:
			var r:=spin(ex,power)
			check(r.reps==1 and r.release<previous_time-.014,"Late power shortens a real swing-up, not the catch window")
			print("SPIN ",JSON.stringify(r))
			previous_time=r.release
	print("Explosive pull and timed transfers: %d checks, %d failures"%[tests,errs]);quit(1 if errs else 0)
