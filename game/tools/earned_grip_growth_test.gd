extends SceneTree
## Stronger grip is earned by real controller work, independently from mass.
## Private prior-career forms make matched heavy/weighted comparisons; no
## production athlete stats or competition results are fabricated.
const Game=preload("res://game.gd")
const Rule=preload("res://core/earned_grip_growth.gd")
const DT:=1./60.
var checks:=0
var failures:=0
class Career extends Game:
	func die(reason:String)->void:fail(reason)
	func save_game()->bool:return true
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func _initialize()->void:call_deferred("run")
func fixture(body:float,grip_strength:float,endurance:float)->Career:
	var g:=Career.new();g.height_cm=167;g.athlete=Game.Athlete.new();g.add_child(g.athlete)
	g.growth.fill((body-50.)/50.);g.physique=Game.Physique.clean({},g.growth)
	g.strength=[88.,102.,77.,86.,107.,73.];g.endurance=[105.,121.,110.,118.,140.,100.]
	g.grip_strength=grip_strength;g.grip_endurance=endurance;g.explosive_power=55.;g.nutrition.kcal=2400.
	g.mastered[0]=true;g.athlete.set_height_cm(167)
	return g
func attempt(g:Career,ex:int,grip:int,kg:float,target:int=10)->Dictionary:
	g.exercise=ex;g.mass=kg;g.grip=grip;g.reset_set();g.active=true;g.set_plan.begin_explosive(false)
	var first_up:=-1.;var peak:=0.;var max_load:=0.;var t:=0.;var start:=g.grip_strength;var prior_end:=g.grip_endurance;var start_mass:=g.body_mass()
	var reason:=""
	for i in range(60*80):
		if g.failed or g.reps>=target or g.best_hold>=float(target):break
		g.control_cooldown=maxf(0.,g.control_cooldown-DT);g.decay_training_dose(DT)
		var effort:=true if ex==9 else not g.reached_top
		var tap:=g.sway>=.34 and g.control_cooldown<=0.
		max_load=maxf(max_load,g.grip_load())
		if g.uses_grip() and not g.grip_step(DT,(ex==9 or effort or g.height>0.) and not g.reached_top):g.fail("actual grip failure");break
		if ex==9:g.hang_step(DT,true)
		else:g.dynamic_step(DT,effort,tap)
		if first_up<0. and g.last_ascent_time>0.:first_up=g.last_ascent_time
		peak=maxf(peak,g.velocity);t+=DT
	var nr:int=g.reps;var nh:float=g.best_hold;var dose:=g.earned_grip;var failed:=g.failed;reason=g.message
	var old_gain:=Game.Balance.attribute_gain(start,Game.WorkoutPerformance.BASE_GRIP,dose,.14,50.)
	var old_endo:=Game.Balance.attribute_gain(prior_end,Game.WorkoutPerformance.BASE_GRIP_ENDURANCE,dose,.12,45.)
	g.finish_set()
	ck(absf(g.grip_strength-start-Rule.strength_gain(start,dose))<1.e-7,"actual source finish_set gains only certified earned grip")
	ck(absf(g.grip_endurance-prior_end-Rule.endurance_gain(prior_end,dose))<1.e-7,"actual endurance gain from same certified dose")
	if nr==0 and nh<2.:ck(dose==0. and g.grip_strength==start,"no partial-rep attribute advancement")
	return {"exercise":ex,"grip":grip,"external":kg,"mass":start_mass,"reps":nr,"hold":nh,"failed":failed,"reason":reason,"peak_load":max_load,"first_ascent_s":first_up,"peak_velocity":peak,"time":t,"earned_grip":dose,"grip_start":start,"grip_after":g.grip_strength,"endurance_start":prior_end,"endurance_after":g.grip_endurance,"previous_gain_same_dose":old_gain,"previous_endo_same_dose":old_endo}
func sample(body:float,strength:float,endo:float,ex:int,grip:int,kg:float,target:int=10)->Dictionary:
	var g:=fixture(body,strength,endo);var r:=attempt(g,ex,grip,kg,target);g.free();return r
func run()->void:
	# Mathematics: same earned dose, zero or positive gain at any body size is
	# independent of body weight; progress curve is strictly diminishing.
	var last_s:=INF;var last_e:=INF
	for current in range(78,1000):
		var s:=Rule.strength_gain(float(current),1.0);var e:=Rule.endurance_gain(float(current)-46.,1.)
		ck(s<last_s and e<last_e and s>0. and e>0.,"smooth diminishing clean-grip return")
		ck(Rule.strength_gain(float(current),0.)==0. and Rule.endurance_gain(float(current),0.)==0.,"no current/old save attribute freebies without dose")
		last_s=s;last_e=e
	ck(Rule.strength_gain(200.,NAN)==0. and Rule.endurance_gain(80.,-5.)==0.,"invalid and negative doses no gains")
	# Exact formerly limiting 130 kg prior form with unchanged muscle/power.
	# The comparison's higher grip is a test form, not an awarded stat. Actual
	# long closed-loop training separately verifies reaching these values.
	var old_total:=0;var new_total:=0
	for grip in range(3):
		for kg in [0.,10.,20.]:
			var baseline:=sample(130.,152.,96.,0,grip,kg)
			var trained:=sample(130.,220.,145.,0,grip,kg)
			old_total+=int(baseline.reps);new_total+=int(trained.reps)
			ck(trained.reps>=baseline.reps and trained.reps>0,"all three grips and actual weighted load more viable")
			ck(trained.peak_load>=baseline.peak_load-.01,"heavier grip does not reduce required physical load")
			print("GRIP_MATCHED ",JSON.stringify({"before":baseline,"after":trained}))
	ck(new_total>old_total,"actual heavy pullups improve without changing lifting strength or power")
	for body in [80.,100.,130.]:
		var base:=sample(body,220.,145.,0,0,0.)
		var loaded:=sample(body,220.,145.,0,0,20.)
		ck(loaded.peak_load>base.peak_load and loaded.reps<=base.reps,"real added weight still harder at same grip/strength")
		print("GRIP_LOAD ",JSON.stringify({"unweighted":base,"weighted":loaded}))
	var light:=sample(80.,220.,145.,0,0,0.)
	var heavy:=sample(130.,220.,145.,0,0,0.)
	ck(heavy.peak_load>light.peak_load and heavy.reps<=light.reps and heavy.first_ascent_s>=light.first_ascent_s,"higher body weight still genuinely slower/harder at identical stats")
	for ex in [28,29]:
		var kg:=15. if ex==29 else 0.
		var r:=sample(130.,220.,145.,ex,0,kg)
		ck(r.reps>0,"actual ring pullup variant remains playable")
		print("GRIP_RING ",JSON.stringify(r))
	# Real weighted pull-ups build grip; no synthetic direct dose is injected.
	# Compare afterward on the same independent unweighted fixture, holding
	# the six muscle stats, body mass and power fixed to isolate grip transfer.
	var athlete:=fixture(110.,165.,108.)
	var start_g:=athlete.grip_strength;var start_e:=athlete.grip_endurance
	var old_unweighted:=sample(110.,start_g,start_e,0,0,0.,20)
	var reps:=0;var earned:=0.
	for i in range(16):
		var r:=attempt(athlete,0,i%3,10.,5)
		reps+=int(r.reps);earned+=float(r.earned_grip)
		athlete.resting=true;var rest:float=athlete.max_fatigue()/athlete.REST_RECOVERY+3.;athlete.recover_step(rest);athlete.decay_training_dose(rest);athlete.resting=false
	var new_unweighted:=sample(110.,athlete.grip_strength,athlete.grip_endurance,0,0,0.,20)
	ck(reps>0 and earned>0. and athlete.grip_strength>start_g and athlete.grip_endurance>start_e,"real weighted sets earn independent grip and grip endurance")
	ck(new_unweighted.reps>=old_unweighted.reps and (new_unweighted.reps>old_unweighted.reps or new_unweighted.grip_after>old_unweighted.grip_after),"actual weighted training carries to unweighted matched control")
	print("WEIGHTED_TRANSFER ",JSON.stringify({"real_weighted_reps":reps,"earned_grip":earned,"before":old_unweighted,"after":new_unweighted}))
	athlete.free()
	print("Earned grip adaptation: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
