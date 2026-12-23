extends RefCounted
## Deterministic human-input driver: no earned stat is assigned. Only the scene's
## sound/camera/death presentation and disk IO are omitted. Use isolated copies
## for probes; probing a maximum must not earn training in the reference career.
const Game=preload("res://game.gd")
class Player extends Game:
	func die(reason:String)->void: fail(reason)
	func save_game()->bool:return true
const Balance=preload("res://training_balance.gd")
const Rings=preload("res://ring_training.gd")
const Plates=preload("res://plate_load.gd")
const Iron=preload("res://free_weights.gd")
static func new_player()->Player:
	var g:=Player.new()
	g.athlete=Game.Athlete.new()
	g.add_child(g.athlete)
	g.physique=Game.Physique.clean({},g.growth)
	return g

static func run_set(g:Player, ex:int, kg:float, intensity:float, target:int, hz:int, max_seconds:=600.)->Dictionary:
	g.exercise=ex;g.mass=kg;g.grip=0;g.reset_set();g.active=true;g.set_explosive_effort(intensity)
	var dt:=1./hz
	var t:=0.;var first:=0.
	while t<max_seconds and not g.failed and not g.hold_broken and g.reps<target and g.best_hold<target:
		g.control_cooldown=maxf(0.,g.control_cooldown-dt)
		var lifting:=not g.reached_top
		if ex in [5,32,22]:lifting=g.dip_lowered
		var tap:=g.sway>=.34
		if Balance.has_transfer(ex):tap=not g.transitioned and lifting and g.height>=g.muscle_up_window().x and g.velocity>=g.muscle_up_min_speed()
		if ex in [0,28,29] and intensity>=85.:tap=tap or (not g.burst_used and g.height>=.09 and g.height<=.28)
		if ex in [7,8]:tap=g.trick_power>=.74 if g.trick_phase==0 else g.trick_time/g.trick_duration()>=.80
		if ex in Balance.STATICS:tap=g.form<=.945
		var grip:=ex==9 or lifting or g.height>0.
		if g.uses_grip() and not (ex in [7,8] and g.trick_phase==1) and not g.grip_step(dt,grip and not g.reached_top):
			g.fail("Хват")
			break
		g.decay_training_dose(dt)
		g.total_training+=dt
		t+=dt
		if ex in Balance.STATICS:g.static_step(dt,true,tap)
		elif ex==9:g.hang_step(dt,true)
		elif ex==22:g.squat_step(dt,lifting,tap)
		elif ex in [7,8]:
			g.trick_step(dt,true,tap)
			if g.trick_phase==2:break
		else:g.dynamic_step(dt,lifting,tap)
		if first<=0. and g.reps>0:first=g.last_ascent_time
	var result:={"reps":g.reps,"hold":g.best_hold,"time":t,"first_ascent":first,"final_ascent":g.last_ascent_time,"message":g.message}
	g.finish_set()
	return result
static func rest(g:Player,seconds:float)->void:
	g.resting=true
	g.recover_step(seconds)
	g.decay_training_dose(seconds)
static func probe(g:Player,ex:int,effort:float,hz:int,kg:float=0.,goal:int=250)->Dictionary:
	# A fresh reading of the same earned state. Nothing from this throwaway
	# challenge is fed back into live training, not even extra rest.
	var copy:=new_player()
	for key in ["strength","endurance","growth","physique","mastery","grip_strength","grip_endurance","explosive_power"]:
		var x:Variant=g.get(key)
		copy.set(key,x.duplicate(true) if x is Array or x is Dictionary else x)
	var result:=run_set(copy,ex,kg,effort,goal,hz,750.)
	copy.free()
	return result
static func load_for(g:Player,ex:int)->float:
	g.exercise=ex
	if ex==6:return clampf(floorf(g.bench_limit(true)*.70/2.5)*2.5,20.,Plates.MAX_TOTAL)
	if ex==22:return clampf(floorf((g.squat_capacity(true)*.68-g.body_mass()*.25)/2.5)*2.5,20.,Balance.max_weight(ex))
	if ex==23:return Iron.SCOTT_BAR
	if Iron.is_dumbbell(ex):
		var mass:=float(Iron.DB_LOADS.front())
		for kg:float in Iron.DB_LOADS:
			if Iron.demand(ex,kg)>g.capacity(g.weights())*.74:break
			mass=kg
		return mass
	if ex in [3,4] and g.mastered[ex]:
		var base:=Balance.exercise_demand(ex,0.,g.body_mass(),false)
		var kg:float=(g.capacity(g.weights())*.74-base)*50./(24. if ex==3 else 67.)
		kg=minf(kg,g.grip_strength/1.5-g.body_mass())
		return clampf(floorf(kg/2.5)*2.5,0.,Balance.max_weight(ex))
	if ex in [0,5,29]:
		if ex==0 and not g.mastered[0]:return 0.
		var base:=Balance.exercise_demand(ex,0.,g.body_mass(),false)
		var kg:float=(g.capacity(g.weights())*.72-base)*50./(26. if ex==29 else 27. if ex==5 else 25.)
		if ex in [0,29]:kg=minf(kg,g.grip_strength/1.62-g.body_mass())
		return clampf(floorf(kg/2.5)*2.5,2.5 if ex==29 else 0.,Balance.max_weight(ex))
	return 0.

static func bench_single(g:Player,hz:int)->float:
	var legal:Array=[]
	for i in range(1+roundi((Plates.MAX_TOTAL-20.)/2.5)):
		var weight:=20.+i*2.5
		if Plates.matches(Plates.for_weight(weight),weight):legal.append(weight)
	var low:=0;var high:=legal.size()-1;var best:=0.
	while low<=high:
		var mid:=floori((low+high)*.5)
		var kg:float=legal[mid]
		if probe(g,6,50.,hz,kg,1).reps==1:
			best=kg;low=mid+1
		else:high=mid-1
	return best
