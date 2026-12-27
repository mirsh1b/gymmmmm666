extends SceneTree
## Actual game controller, fixed real 62.5kg career state, no forecast mass.
const Game=preload("res://game.gd")
const DT=1./60.
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(msg)

class Case extends Game:
	# A failure in a direct controller test is a real failed exercise, not
	# an end-to-end death animation/world interaction.
	func die(reason:String)->void:fail(reason)
	func save_game()->bool:return true

func load_for(ex:int)->float:
	match ex:
		6:return 60.
		22:return 40.
		23:return 28.
		24,25:return 12.
		26:return 4.
		27:return 20.
		29:return 10.
		_:return 0.

func setup(ex:int,pct:int,cm:int=178,body:float=62.5,external:float=-1.,strength_at:float=-1.)->Case:
	var g:=Case.new()
	g.athlete=Game.Athlete.new();g.add_child(g.athlete)
	g.height_cm=cm;g.athlete.set_height_cm(cm);g.growth.fill((body-50.)/50.);g.physique=Game.Physique.clean({},g.growth)
	g.grip_strength=260.;g.grip_endurance=130.;g.endurance.fill(145.);g.explosive_power=85.
	g.exercise=ex;g.mass=external if external>=0.0 else load_for(ex);g.reset_set()
	var actual_load:=g.mass
	if strength_at>=0.0:g.mass=strength_at
	# Match realistic game demand/strength rather than bypassing eligibility.
	for i in range(6):
		var sought:=g.demand()*1.34*float(g.weights()[i])
		if Game.Balance.has_transfer(ex):sought=maxf(sought,g.demand(1)*1.34*float(g.weights(1)[i]))
		g.strength[i]=maxf(15.,sought)
	if ex==22:
		g.strength[5]=85.
		if body!=62.5 and external<0.0:
			actual_load=maxf(20.,floorf((g.squat_capacity(true)/1.34-body*.25)/2.5)*2.5)
	if ex==6:
		var training_load:=g.mass
		g.strength[1]=42.*training_load/60.
		g.strength[4]=39.2*training_load/60.;g.strength[2]=39.2*training_load/60.
	if Game.Balance.has_transfer(ex):g.explosive_power=110.
	if ex in [7,8]:g.explosive_power=110.
	g.mass=actual_load
	if g.set_plan.has_method("set_explosive"):
		g.set_plan.call("set_explosive",pct);g.set_plan.call("begin_explosive")
	g.active=true
	return g

func sample(ex:int,pct:int,limit:int=3600,cm:int=178,body:float=62.5,external:float=-1.,strength_at:float=-1.)->Dictionary:
	var g:=setup(ex,pct,cm,body,external,strength_at)
	var first_up:=-1
	var entry:=-1
	var entry_fatigue:=-1.
	var peak:=0.
	var t:=0
	var is_static:=ex in Game.Balance.STATICS or ex==9
	for tick in range(limit):
		if g.failed or g.reps>0 or g.best_hold>=2.0:break
		t=tick+1
		g.control_cooldown=maxf(0.,g.control_cooldown-DT)
		g.decay_training_dose(DT)
		var effort:=g.dip_lowered if ex in [5,22,32] else not g.reached_top
		var tap:=g.sway>=.34 and g.control_cooldown<=0.
		if is_static:effort=true;tap=g.height>=.99 and g.form<=.945 and g.control_cooldown<=0.
		if ex in [7,8]:
			effort=true;tap=(g.trick_phase==0 and g.trick_power>=.82) or (g.trick_phase==1 and g.trick_time/g.trick_duration()>=.84)
		elif Game.Balance.has_transfer(ex):
			if not g.transitioned and not g.reached_top:tap=g.transfer_blocker(true).is_empty()
		if g.uses_grip() and not (ex in [7,8] and g.trick_phase==1) and not g.grip_step(DT,(ex==9 or effort or g.height>0.) and not g.reached_top):g.fail("grip");break
		if ex==22:g.squat_step(DT,effort,tap)
		elif ex==9:g.hang_step(DT,true)
		elif ex in Game.Balance.STATICS:g.static_step(DT,effort,tap)
		elif ex in [7,8]:g.trick_step(DT,true,tap)
		else:g.dynamic_step(DT,effort,tap)
		if first_up<0 and g.last_ascent_time>0.:first_up=roundi(g.last_ascent_time*60.)
		if entry<0:
			if ex in Game.Balance.STATICS and g.height>=.99:entry=t
			elif ex==21 and g.form>=.999:entry=t
			elif ex in [7,8] and g.trick_phase==1:entry=t
			if entry>0:entry_fatigue=g.max_fatigue()
		peak=maxf(peak,g.velocity)
	var earned:=g.earned_power
	var pre_failed:=g.failed
	var reps:=g.reps
	var hold:=g.best_hold
	var tired:=g.power_fatigue
	var start_power:=g.explosive_power
	var start_mass:=g.body_mass()
	var actual_external:=g.mass
	var rig_scale:=g.athlete.scale.y
	var local_fatigue:=g.max_fatigue()
	var kcal:=g.nutrition.kcal
	g.finish_set()
	var result:={"ex":ex,"percent":pct,"ticks":t,"first_up":first_up,"entry":entry,"peak":peak,"reps":reps,"hold":hold,"failed":pre_failed,"earned":earned,"power_delta":g.explosive_power-start_power,"power_fatigue":tired,"body_start":start_mass,"body_after":g.body_mass(),"nutrition_after":kcal,"height_cm":cm,"rig_scale":rig_scale,"external":actual_external,"entry_fatigue":entry_fatigue,"max_fatigue":local_fatigue}
	g.free()
	return result

func burst_trial(ex:int,pct:int,partial:bool)->void:
	var g:=setup(ex,pct,178,80.,10. if ex==29 else 0.)
	var launches:=0
	var top_seen:=false
	var previous_power:=g.explosive_power
	for tick in range(3600):
		if g.failed or g.reps>0:break
		g.control_cooldown=maxf(0.,g.control_cooldown-DT)
		g.decay_training_dose(DT)
		var effort:=not g.reached_top
		if not g.grip_step(DT,effort or (g.height>0. and not g.reached_top)):g.fail("grip");break
		var before:=g.burst_used
		# Repeated Shift input inside the launch window must still count once.
		var tap:=g.height>=.08 and g.height<=.28
		g.dynamic_step(DT,effort,tap)
		if not before and g.burst_used:launches+=1
		if g.reached_top and not top_seen:
			top_seen=true
			ck(launches==1 and g.burst_height<=Game.Burst.NETWORK_MAX_HEIGHT,"one timed high arc, within original network cap ex=%d"%ex)
			var pending:=g.pending_power
			for wait in range(60):g.dynamic_step(DT,true,true)
			ck(g.pending_power==pending and g.earned_power==0.0,"holding top and spamming Shift creates no new pending/earned points")
			if partial:break
	ck(top_seen and launches==1,"actual timed Shift arc reached")
	ck(g.reps==0 if partial else g.reps==1,"partial/full clean unit gate")
	ck(g.earned_power==0.0 if partial else (g.earned_power>0.0 and g.earned_power<=3.2*.65),"existing unit cap covers all actual high-arc work only once")
	var dose:=g.earned_power
	var fatigue:=g.power_fatigue
	g.finish_set()
	var after:=g.explosive_power
	ck(after==previous_power if partial else after>previous_power,"partial high arc not awarded, full high arc earns power once")
	g.finish_set()
	ck(g.explosive_power==after,"repeated exit cannot re-award old Shift dose")
	print("BURST_EFFORT ex=%d percent=%d partial=%s launches=%d power_dose=%.9f fatigue=%.6f gain=%.9f"%[ex,pct,str(partial),launches,dose,fatigue,after-previous_power])
	g.free()

func matrix()->void:
	var passed:int=0
	var dynamic_gain:int=0
	var high_fatigue:int=0
	var high_or_equal_gain:int=0
	var slowed:int=0
	var hold_controls:int=0
	var no_credit_controls:int=0
	var routes:int=0
	for cm in [167,178,195]:
		for body in [50.,80.,130.]:
			for ex in range(Game.Balance.EXERCISE_COUNT):
				var low:=sample(ex,0,3600,cm,body)
				var middle:=sample(ex,50,3600,cm,body)
				var high:=sample(ex,100,3600,cm,body)
				routes+=3
				for row in [low,middle,high]:
					print("MATRIX_EFFORT ",JSON.stringify(row))
					ck(is_equal_approx(row.body_start,body) and is_equal_approx(row.rig_scale,float(cm)/178.),"real mass and rig scale")
					if row.reps>0 or row.hold>=2.0:passed+=1
					else:ck(row.earned==0.0 and row.power_delta==0.0,"failed clean unit cannot earn explosive power");no_credit_controls+=1
				if ex in Game.Balance.STATICS or ex==9:
					for row in [low,middle,high]:ck(row.earned==0.0 and row.power_delta==0.0,"static held time has no explosive reward")
					if high.hold>=2. and middle.hold>=2. and low.hold>=2.:
						ck(is_equal_approx(low.hold,middle.hold) and is_equal_approx(high.hold,middle.hold),"actual hold duration unchanged")
						hold_controls+=1
					if ex==9:ck(low.ticks==middle.ticks and high.ticks==middle.ticks,"hang not affected")
					elif low.entry>0 and high.entry>0 and middle.entry>0:
						ck(high.entry<=middle.entry and low.entry>=middle.entry,"entry speed varies only before hold")
						ck(high.entry_fatigue>=middle.entry_fatigue-.000001,"higher static-entry intent is not a free fatigue saving")
				else:
					if high.reps>0 and middle.reps>0:
						dynamic_gain+=1
						if high.power_delta>=middle.power_delta:high_or_equal_gain+=1
						if high.power_fatigue>=middle.power_fatigue:high_fatigue+=1
						if ex not in [7,8]:ck(high.first_up<=middle.first_up,"stronger intent not slower when both succeed")
					if low.reps>0 and middle.reps>0 and ex not in [7,8]:
						ck(low.first_up>=middle.first_up,"controlled intent not faster")
						if low.first_up>middle.first_up:slowed+=1
					var partial:=sample(ex,100,6,cm,body)
					ck(partial.reps==0 and partial.earned==0.0 and partial.power_delta==0.0,"all high partial attempts award zero")
					no_credit_controls+=1
	# Equal actual strength, weight varied. No intensity selection erases mass.
	for cm in [167,178,195]:
		for body in [50.,80.,130.]:
			for row in [[0,0.,10.],[5,0.,15.],[29,2.5,20.],[6,60.,100.]]:
				var ex:int=row[0]
				var a:=sample(ex,100,3600,cm,body,row[1],row[2])
				var b:=sample(ex,100,3600,cm,body,row[2],row[2])
				if a.reps>0 and b.reps>0:ck(b.first_up>=a.first_up,"more external load does not accelerate the same athlete")
				if b.reps==0:ck(b.power_delta==0.0,"heavier failed load pays no points")
				print("LOAD_EFFORT ",JSON.stringify({"ex":ex,"cm":cm,"body":body,"light":a,"heavy":b}))
	print("EFFORT_MATRIX %d checks/%d failures; routes=%d completed=%d dynamic pairs=%d high_gain_ge=%d high_fatigue_ge=%d slower_control=%d hold_controls=%d no_credit_controls=%d"%[checks,failures,routes,passed,dynamic_gain,high_or_equal_gain,high_fatigue,slowed,hold_controls,no_credit_controls])
	quit(0 if failures==0 else 1)

func _initialize()->void:
	if OS.get_cmdline_user_args().has("--matrix"):
		matrix();return
	var probe:=Case.new()
	var supported:=probe.set_plan.has_method("set_explosive")
	if supported:
		ck(probe.set_plan.call("set_explosive",95),"prep selection accepted")
		probe.set_plan.call("begin_explosive")
		ck(not probe.set_plan.call("set_explosive",0),"active set cannot edit intensity")
		probe.set_plan.call("release_input",false)
		ck(not probe.set_plan.call("set_explosive",0),"window focus loss does not unlock active set")
		probe.set_plan.reset(false)
		ck(probe.set_plan.call("set_explosive",0),"next preparation unlocks selection")
	probe.free()
	if supported:
		for ex in [0,28,29]:
			for pct in [50,100]:
				burst_trial(ex,pct,false);burst_trial(ex,pct,true)
	var all:Array=[]
	for ex in range(Game.Balance.EXERCISE_COUNT):
		var reference:=sample(ex,50)
		all.append(reference)
		print("EFFORT_QA ",JSON.stringify(reference))
		if not supported:continue
		var low:=sample(ex,0);var high:=sample(ex,100)
		all.append(low);all.append(high)
		print("EFFORT_QA ",JSON.stringify(low));print("EFFORT_QA ",JSON.stringify(high))
		var is_static:=ex in Game.Balance.STATICS or ex==9
		if is_static:
			for row in [low,reference,high]:ck(row.earned==0.0 and row.power_delta==0.0,"static actual clock never mints explosive power ex=%d"%ex)
			if ex==9:
				ck(low.ticks==reference.ticks and high.ticks==reference.ticks and low.hold==high.hold,"passive hanging unaffected by analog intensity")
			else:
				ck(low.entry>0 and reference.entry>0 and high.entry>0 and low.entry>=reference.entry and high.entry<=reference.entry,"static entry variation, no fake hold clock ex=%d"%ex)
				ck(is_equal_approx(low.hold,reference.hold) and is_equal_approx(high.hold,reference.hold),"all hold clocks count same real 2s ex=%d"%ex)
		else:
			for row in [low,reference,high]:
				if row.reps==0:ck(row.earned==0.0 and row.power_delta==0.0,"failed clean-unit gate gives no power ex=%d"%ex)
			if reference.reps>0 and high.reps>0:ck(high.power_delta>=reference.power_delta and high.power_delta>0.0,"observed explosive effort earns at least the neutral dose in this challenge fixture ex=%d"%ex)
			if low.reps>0 and reference.reps>0:ck(low.power_delta<=reference.power_delta,"slower realized motion cannot beat neutral explosive dose in this challenge fixture ex=%d"%ex)
			if reference.reps>0 and high.reps>0 and ex not in [7,8]:ck(high.first_up<=reference.first_up,"higher intent does not slow valid ordinary ascent ex=%d"%ex)
			if low.reps>0 and reference.reps>0 and ex not in [7,8]:ck(low.first_up>=reference.first_up,"lower intent does not speed valid ordinary ascent ex=%d"%ex)
			if ex in [7,8] and low.entry>0 and high.entry>0:ck(high.entry<=reference.entry and low.entry>=reference.entry,"real trick charge varies, airborne catch gate unchanged")
			var partial:=sample(ex,100,6)
			ck(partial.reps==0 and partial.earned==0.0 and partial.power_delta==0.0,"partial dynamic attempt pays nothing at 100 ex=%d"%ex)
	print("EFFORT_QA_RESULT %d checks, %d failures; %d full/failed routes"%[checks,failures,all.size()])
	quit(0 if failures==0 else 1)
