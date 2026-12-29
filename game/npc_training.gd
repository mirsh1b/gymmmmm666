extends "res://npc/training_plan.gd"
## Workout execution and adaptation. Roster creation and planning live in training_plan.gd.

const Dose = preload("res://training_dose.gd")
const PaidBodyGrowth=preload("res://core/paid_body_growth.gd")
const EarnedGripGrowth=preload("res://core/earned_grip_growth.gd")
const Itinerary=preload("res://npc/resident_itinerary.gd")

static func decay(p: Dictionary,dt: float) -> void:
	if p.has("local_pump"):
		Physique.decay(p.local_pump,dt)
	for i in range(6):
		p.recent[i]=Balance.dose_decay(float(p.recent[i]),dt)
	p.recent_grip=Balance.dose_decay(float(p.recent_grip),dt)
	p.recent_power=Balance.dose_decay(float(p.recent_power),dt)

static func recover(p: Dictionary,dt: float,resting: bool=true) -> void:
	var rate := 5.0 if resting else 1.5
	for i in range(6):
		p.fatigue[i]=maxf(0.0,float(p.fatigue[i])-rate*dt)
	p.grip_fatigue=maxf(0.0,float(p.grip_fatigue)-rate*dt)
	p.power_fatigue=maxf(0.0,float(p.power_fatigue)-rate*dt)
	decay(p,dt)

static func zero_six() -> Array:
	return [0.0,0.0,0.0,0.0,0.0,0.0]

static func reset_set(a: Dictionary) -> void:
	var itinerary:Variant=a.get("itinerary_v1")
	if itinerary is Dictionary:Itinerary.reset_controller(itinerary)
	a.pending_s=zero_six()
	a.pending_e=zero_six()
	a.pending_g=zero_six()
	a.earned_s=zero_six()
	a.earned_e=zero_six()
	a.earned_g=zero_six()
	a.pending_grip=0.0
	a.pending_power=0.0
	a.earned_grip=0.0
	a.earned_power=0.0
	a.velocity=0.0
	a.sway=0.0
	a.form=0.0 if int(a.ex)==21 else 1.0
	a.kip_charge=0.0
	a.technique=1.0
	a.transition=false
	a.down=int(a.ex) in [5,Balance.SQUAT,32]
	if int(a.ex) in [Balance.SQUAT,32]:a.height=1.0
	a.control=0.0
	a.unit=0.0
	a.trick_power=0.0
	a.trick_phase=0
	a.credited_hold=0.0
	a.failed=false
	a.fall=0.0
	a.stop=false
	a.bad_unit=false
	a.work_time=0.0
	a.pending_mastery_seconds=0.0
	a.effort_mode="balanced"

static func discard(a: Dictionary) -> void:
	a.pending_s=zero_six()
	a.pending_e=zero_six()
	a.pending_g=zero_six()
	a.pending_grip=0.0
	a.pending_power=0.0
	a.pending_mastery_seconds=0.0

# The same local fatigue, intensity and stimulus equations as game.gd.
static func consume(p: Dictionary,a: Dictionary,dt: float,factor: float,productive: bool) -> void:
	var ex := int(a.ex)
	var kg := float(a.kg)
	var w := weights(ex,int(a.grip),bool(a.transition))
	var load_required := demand(p,ex,kg,bool(a.transition))
	var pull_fatigue := 2.35 * Balance.pull_set_fatigue(int(a.get("reps",0))) if ex in [0,28,29] else 1.0
	if not p.has("local_pump"):
		p.local_pump=Physique.zero6()
	Physique.charge(p.local_pump,w,maxf(0.0,dt*factor))
	if productive:
		a.pending_mastery_seconds=float(a.get("pending_mastery_seconds",0.0))+maxf(dt,0.0)
	var quality := Dose.form_quality(ex, a.technique, a.form, a.sway) if productive else 0.0
	for i in range(6):
		var load := float(w[i])*factor*dt
		var relative := load_required*float(w[i])/maxf(float(p.strength[i]),1.0)
		if productive:
			Dose.accumulate(i, load, relative, quality, p.fatigue[i], a.pending_s, a.pending_e, a.pending_g)
		var cost := load*145.0/maxf(float(p.endurance[i]),1.0)*WorkoutPerformance.fatigue_factor(relative)
		if ex in [0,28,29]:
			cost*=pull_fatigue
		elif ex==1:
			cost*=0.85
		elif ex==6:
			cost*=clampf(kg/maxf(capacity(p,ex),1.0),0.45,1.8)
		p.fatigue[i]=minf(100.0,float(p.fatigue[i])+cost*(1.0-0.12*skill(p,ex)))

static func grip_step(p: Dictionary,a: Dictionary,dt: float,productive: bool) -> bool:
	var ex := int(a.ex)
	if not uses_grip(ex):
		return true
	var load := grip_load(p,ex,float(a.kg),int(a.grip),float(a.velocity),bool(a.transition),float(a.sway))
	var long_set := Balance.pull_set_fatigue(int(a.get("reps",0))) if ex in [0,28,29] else 1.0
	p.grip_fatigue=minf(100.0,float(p.grip_fatigue)+WorkoutPerformance.grip_cost(float(p.grip),float(p.grip_endurance),load)*dt*(1.0-0.12*skill(p,ex))*long_set)
	if WorkoutPerformance.grip_ratio(float(p.grip),float(p.grip_fatigue),load)<1.0:
		return false
	if productive:
		var quality := Dose.form_quality(ex, a.technique, a.form, a.sway)
		a.pending_grip += Dose.effective_work(dt * clampf((load/maxf(float(p.grip),1.0)-0.25)/0.65,0.0,1.0), quality, p.grip_fatigue)
	return true

static func power_work(p: Dictionary,a: Dictionary,dt: float,r: float,speed: float,productive: bool=true) -> void:
	var ex := int(a.ex)
	if productive:a.pending_power += dt * WorkoutPerformance.power_training_stimulus(ex, r, speed)
	p.power_fatigue = minf(100.0, float(p.power_fatigue) + dt * WorkoutPerformance.power_fatigue_rate(ex, r, speed))

static func credit(p: Dictionary,a: Dictionary,cap: float,value: float) -> void:
	Dose.commit_unit(cap, p.recent, a.pending_s, a.pending_e, a.pending_g, a.earned_s, a.earned_e, a.earned_g)
	var grip := minf(float(a.pending_grip),cap)
	var power := minf(float(a.pending_power),cap*0.65)
	a.earned_grip+=grip*Balance.reserve_factor(float(p.recent_grip))
	a.earned_power+=power*Balance.reserve_factor(float(p.recent_power))
	p.recent_grip=minf(48.0,float(p.recent_grip)+grip)
	p.recent_power=minf(48.0,float(p.recent_power)+power)
	var ex := int(a.ex)
	var mastery_time: Variant=p.get("mastery_work_seconds",[])
	var mastery_points: Variant=p.get("mastery",[])
	if not mastery_time is Array or mastery_time.size()!=Balance.EXERCISE_COUNT or not mastery_points is Array or mastery_points.size()!=Balance.EXERCISE_COUNT:
		migrate(p)
	var pending: Variant=a.get("pending_mastery_seconds",0.0)
	var work_seconds: float=maxf(0.0,float(pending)) if (pending is int or pending is float) and is_finite(float(pending)) else 0.0
	if ex>=0 and ex<Balance.EXERCISE_COUNT and work_seconds>0.0:
		# Older checkpoints can contain mismatched but valid work/skill pairs.
		# Reconcile on the next earned unit without losing the visible mastery.
		var stored_seconds: float=float(p.mastery_work_seconds[ex])
		var stored_points: float=float(p.mastery[ex])
		var baseline: float=maxf(stored_seconds,clampf(stored_points,0.0,100.0)*Balance.MASTERY_FULL_SECONDS/100.0)
		p.mastery_work_seconds[ex]=minf(Balance.MASTERY_FULL_SECONDS,baseline+work_seconds)
		p.mastery[ex]=Balance.mastery_gain(ex,float(p.mastery_work_seconds[ex]))
	record(p,a,value)
	discard(a)

static func record(p: Dictionary,a: Dictionary,value: float) -> void:
	var ex := int(a.ex)
	var key := "%d:%d" % [ex,roundi(float(a.kg)*2.0)]
	if ex==0:
		key+=":"+str(int(a.grip))
	p.records[key]=maxf(float(p.records.get(key,0.0)),value)

static func apply_earned(p: Dictionary,a: Dictionary) -> void:
	var identity:=int(p.get("physique_id",-1))
	p.physique=Physique.clean(p.get("physique",{}),p.growth,identity)
	# Residents have always used genuinely completed, normally nourished work
	# (they have no player grocery ledger). Use the same paid local-dose curve
	# and grip adaptation as a normally fed player, preserving identity bias.
	# No score, skill, strength or set is granted here except the existing dose.
	var prior_growth:Array=p.growth.duplicate()
	var regional:=Physique.region_doses(a.earned_g,float(a.earned_grip),int(a.ex),int(a.grip))
	Dose.adapt(p.strength, p.endurance, p.growth, a.earned_s, a.earned_e, a.earned_g)
	var body:=PaidBodyGrowth.advance(prior_growth,p.physique,regional,int(a.ex),identity)
	p.growth=body.growth
	p.physique.groups=body.groups
	var grip:=float(p.grip);var grip_endurance:=float(p.grip_endurance)
	p.grip=maxf(grip,minf(1000.0,grip+EarnedGripGrowth.strength_gain(grip,float(a.earned_grip))))
	p.grip_endurance=maxf(grip_endurance,minf(1000.0,grip_endurance+EarnedGripGrowth.endurance_gain(grip_endurance,float(a.earned_grip))))
	p.power+=Balance.attribute_gain(float(p.power),WorkoutPerformance.BASE_POWER,float(a.earned_power),0.13,35.0)
	a.earned_s=zero_six()
	a.earned_e=zero_six()
	a.earned_g=zero_six()
	a.earned_grip=0.0
	a.earned_power=0.0
	discard(a)

static func ordinary_risk_roll(p:Dictionary,a:Dictionary)->float:
	var itinerary:Variant=a.get("itinerary_v1")
	if itinerary is Dictionary and itinerary.get("stage")=="work_active" and Itinerary.restorable_work(itinerary,p,a):return Itinerary.roll(itinerary)
	return randf()

static func risk(p: Dictionary,a: Dictionary) -> float:
	# Decision error is sampled once per attempt, not every frame.
	var ex := int(a.ex)
	var margin := reserve(p,ex,float(a.kg),int(a.grip))
	return clampf((0.008+0.065*clampf((1.22-margin)/0.35,0.0,1.0)+(0.045 if int(a.intensity)==3 else 0.0))*(1.0-0.65*skill(p,ex)),0.003,0.15)

static func should_stop(p: Dictionary,a: Dictionary) -> bool:
	if bool(a.get("challenge",false)):
		# During a duel the athlete attempts the next unit until actual failure.
		return false
	var ex := int(a.ex)
	var margin := reserve(p,ex,float(a.kg),int(a.grip))
	var mode:=str(a.get("effort_mode","balanced"))
	if mode=="failure":
		return float(a.work_time)>110.0
	var threshold := float([1.35,1.16,1.05,0.91][int(a.intensity)])
	if mode=="easy":
		threshold=maxf(threshold,1.38)
	if ex==9:
		threshold=maxf(threshold,1.12)
	return margin<threshold or float(a.work_time)>110.0

# Rack squats begin standing. Existing per-set unit is the depth latch;
# only a complete descent followed by a stable stand pays the ordinary ledger.
static func squat_step(p:Dictionary,a:Dictionary,dt:float,r:float)->String:
	if bool(a.down):
		a.velocity=move_toward(float(a.velocity),-0.65,dt*2.7)
		a.height=maxf(0.0,float(a.height)+float(a.velocity)*dt)
		consume(p,a,dt,0.40,true)
		if float(a.height)<=0.0:
			a.unit=1.0
			a.down=false
			a.velocity=0.0
		return "continue"
	if r<0.78:return "failed"
	var speed:=clampf(WorkoutPerformance.concentric_speed(r,float(p.power),float(p.fatigue[5]),float(a.height),float(a.kg)/200.0),0.18,1.05)
	a.velocity=move_toward(float(a.velocity),speed,dt*2.8)
	a.height=minf(1.0,float(a.height)+float(a.velocity)*dt)
	a.sway=clampf(float(a.sway)+dt*maxf(0.04,1.05-r)*0.45,0.0,1.0)
	consume(p,a,dt,1.0+float(a.kg)/150.0,true)
	power_work(p,a,dt,r,float(a.velocity))
	if float(a.height)<1.0:return "continue"
	if float(a.unit)<1.0 or float(a.sway)>0.84 or bool(a.bad_unit):return "failed"
	a.reps=int(a.reps)+1
	credit(p,a,3.2,float(a.reps))
	a.unit=0.0
	a.velocity=0.0
	a.sway=0.0
	a.down=true
	if target_reached(a,float(a.reps),float(a.target)) or should_stop(p,a):return "done"
	a.bad_unit=ordinary_risk_roll(p,a)<risk(p,a)
	return "continue"

# Result: continue, completed set, ordinary failed rep, or fall.
# All effort is charged immediately; only clean units are credited.
static func tick(p: Dictionary,a: Dictionary,dt: float) -> String:
	var ex := int(a.ex)
	var kg := float(a.kg)
	if not actual_load(ex,kg):return "failed"
	var w := weights(ex,int(a.grip),bool(a.transition))
	var r := ratio(p,ex,kg,int(a.grip),bool(a.transition))
	var tired := local_power(p,w)
	a.control=maxf(0.0,float(a.control)-dt)
	a.work_time+=dt
	p.training+=dt
	decay(p,dt)
	if ex==Balance.SQUAT:return squat_step(p,a,dt,r)
	if int(a.trick_phase)!=1 and not grip_step(p,a,dt,true):
		return "fall"
	if ex in [7,8]:
		if int(a.trick_phase)==0:
			var drive := WorkoutPerformance.power_factor(float(p.power),tired)*Burst.windup_multiplier(float(p.power),tired)
			var was_charging := float(a.trick_power)<1.0
			a.trick_power=minf(1.0,float(a.trick_power)+dt*0.55*drive)
			a.height=absf(sin(float(a.trick_power)*TAU))*0.7
			a.sway=absf(sin(float(a.trick_power)*TAU))
			consume(p,a,dt,0.85,was_charging)
			power_work(p,a,dt,r,drive,was_charging)
			if float(a.trick_power)>=0.72:
				if ratio(p,ex,kg,int(a.grip))<0.92 or WorkoutPerformance.power_factor(float(p.power),local_power(p,w))<(0.82 if ex==7 else 1.02):
					return "fall"
				a.trick_phase=1
				a.unit=0.0
			return "continue"
		a.unit+=dt
		a.pending_mastery_seconds=float(a.get("pending_mastery_seconds",0.0))+maxf(dt,0.0)
		a.air=clampf(float(a.unit)/((0.94 if ex==7 else 1.18)*0.79),0.0,1.0)
		if float(a.air)>=1.0:
			if bool(a.bad_unit) or r<0.80 or WorkoutPerformance.grip_ratio(float(p.grip),minf(100.0,float(p.grip_fatigue)+5.0),mass(p)*1.38)<1.0:
				return "fall"
			p.grip_fatigue=minf(100.0,float(p.grip_fatigue)+5.0)
			a.reps=int(a.reps)+1
			credit(p,a,3.2,float(a.reps))
			return "done"
		return "continue"
	if is_hold(ex):
		if ex!=9 and float(a.height)<0.99:
			if r<1.0 and float(a.height)>=clampf(r*0.68,0.06,0.68):
				return "failed"
			a.height=minf(1.0,float(a.height)+dt*clampf(r*0.75,0.16,1.1))
			consume(p,a,dt,0.8,false)
			return "continue"
		if ex!=9:
			a.height=1.0
			var local_tired: float = 0.0
			for i in range(6):
				local_tired = maxf(local_tired,float(p.fatigue[i])*float(w[i]))
			var ring_drift:float=0.034*Rings.instability(ex,float(p.mastery[ex]),float(p.mastery[Rings.base_exercise(ex)])) if ex==33 else 0.0
			a.form=float(a.form)-dt*(0.035+ring_drift+local_tired*0.0025+maxf(0.0,1.0-r)*0.12)*(1.0-0.20*skill(p,ex))
			var trigger := 0.91 if bool(a.bad_unit) else 0.945
			if float(a.form)<trigger and float(a.control)<=0.0:
				a.form=minf(1.0,float(a.form)+0.12)
				a.control=0.65*(1.0-0.15*skill(p,ex))
				consume(p,a,0.18,1.0,false)
			if float(a.form)<0.90:
				consume(p,a,dt,0.73,false)
				return "fall" if float(a.form)<0.65 and ex in Balance.FLOOR_STATICS else "failed"
		if ex!=9 and r<0.43:
			return "failed"
		consume(p,a,dt,0.10 if ex==9 else 0.73*(1.0+kg/65.0),true)
		a.hold+=dt
		record(p,a,float(a.hold))
		if float(a.hold)-float(a.credited_hold)>=2.0:
			a.credited_hold=float(a.hold)
			credit(p,a,1.6,float(a.hold))
			if target_reached(a,float(a.hold),float(a.target)*2.0) or should_stop(p,a):
				return "done"
		return "continue"
	if ex==21 and float(a.form)<0.999 and float(a.height)<=0.0 and not bool(a.down):
		if r<1.0 and float(a.form)>=clampf(r*0.68,0.06,0.68):
			return "failed"
		a.form=minf(1.0,float(a.form)+dt*clampf(r*0.75,0.16,1.1))
		consume(p,a,dt,0.8,false)
		return "continue"
	if ex in [18,31] and float(a.height)<=0.0 and not bool(a.down) and not bool(a.transition) and float(a.kip_charge)<1.0:
		a.kip_charge=minf(1.0,float(a.kip_charge)+dt*1.6*WorkoutPerformance.power_factor(float(p.power),tired)*Burst.windup_multiplier(float(p.power),tired))
		a.sway=0.12 if float(a.kip_charge)>=1.0 else 0.5*absf(sin(float(a.kip_charge)*PI))
		consume(p,a,dt,0.30,false)
		return "continue"
	if ex==21 and r<0.95:
		a.form=maxf(0.0,float(a.form)-dt*0.35)
		if float(a.form)<0.90:
			return "failed"
	# Dynamic ascent uses the same acceleration, sticking point, demand and
	# fatigue-dependent speed as the human player's repetitions.
	if Rings.is_ring(ex) and not bool(a.down):
		a.sway=clampf(float(a.sway)+dt*Rings.instability(ex,float(p.mastery[ex]),float(p.mastery[Rings.base_exercise(ex)]))*0.16,0.0,1.0)
	if float(a.sway)>=0.27 and float(a.control)<=0.0 and not bool(a.bad_unit) and (not Balance.has_transfer(ex) or bool(a.transition) or bool(a.down)):
		a.sway*=0.30 if float(a.sway)<=0.70 else 0.65
		a.control=0.65*(1.0-0.15*skill(p,ex))
		a.technique=minf(1.0,float(a.technique)+0.08)
		consume(p,a,0.10,0.55,false)
	if bool(a.down):
		var descent := 0.72 if ex in [5,32] else 0.75
		a.velocity=move_toward(float(a.velocity),-descent,dt*2.8)
		a.height=maxf(0.0,float(a.height)+float(a.velocity)*dt)
		consume(p,a,dt,0.28 if ex in [5,32] else 0.16+float(a.sway)*0.16,ex not in [5,32])
		if float(a.height)<=0.0:
			if ex not in [5,32]:
				if float(a.sway)<=0.84 and float(a.technique)>=0.80 and not bool(a.bad_unit):
					a.reps=int(a.reps)+1
					credit(p,a,3.2,float(a.reps))
				else:
					return "failed"
				if target_reached(a,float(a.reps),float(a.target)) or should_stop(p,a):
					return "done"
			a.down=false
			a.kip_charge=0.0
			a.technique=1.0
			a.transition=false
			a.velocity=0.0
			a.sway=0.0
			a.bad_unit=ordinary_risk_roll(p,a)<risk(p,a)
		return "continue"
	var window: Vector2 = Balance.muscle_up_window(ex)
	if Balance.has_transfer(ex) and not bool(a.transition):
		var transition_height := lerpf(window.x,window.y,0.35)
		if float(a.height)>=transition_height and float(a.height)<=window.y and not bool(a.bad_unit):
			if float(p.power) < Balance.muscle_up_min_power(ex):
				consume(p,a,dt,1.0,false)
				return "failed"
			if float(a.velocity)>=Balance.muscle_up_min_speed(ex):
				a.transition=true
				w=weights(ex,int(a.grip),true)
				r=ratio(p,ex,kg,int(a.grip),true)
				tired=local_power(p,w)
		elif float(a.height)>window.y+0.01:
			consume(p,a,dt,1.0,false)
			return "failed"
	if r<(0.97 if ex==6 else 0.87):
		var limit := clampf(r*(0.52 if ex==6 else 0.61),0.06,0.48 if ex==6 else 0.52)
		if Balance.has_transfer(ex) and bool(a.transition):
			limit=0.66
		if float(a.height)>=limit or r<0.28:
			consume(p,a,dt,1.0,false)
			return "failed"
	var extra := maxf(kg-20.0,0.0)/200.0 if ex==6 else kg/70.0
	var speed := WorkoutPerformance.concentric_speed(r,float(p.power),tired,float(a.height),extra)
	if Iron.is_iron(ex):speed=minf(speed,1.10 if ex in [24,25] else 0.92)
	if Balance.has_transfer(ex):
		var speed_cap: float = Balance.muscle_up_pull_speed_cap(ex) if not bool(a.transition) else Balance.muscle_up_press_speed_cap(ex)
		speed = minf(speed,Burst.transfer_cap(speed_cap,float(p.power),tired,bool(a.transition)))
	if r<0.87:
		speed*=maxf(0.35,1.0-float(a.height)*1.4)
	a.velocity=move_toward(float(a.velocity),speed,dt*WorkoutPerformance.acceleration(float(p.power),tired))
	a.height=minf(1.0,float(a.height)+float(a.velocity)*dt)
	power_work(p,a,dt,r,maxf(0.0,float(a.velocity)))
	a.sway=clampf(float(a.sway)+dt*(0.12+clampf(1.35-r,0.0,0.65)*0.60+maxf(float(a.velocity)-1.6,0.0)*0.10)*(1.0-0.20*skill(p,ex)),0.0,1.0)
	consume(p,a,dt,(1.0+kg/(150.0 if ex==6 else 65.0))*(1.0+float(a.sway)*0.40),true)
	if float(a.height)>=1.0:
		a.velocity=0.0
		a.down=true
		if ex not in [5,32] and float(a.sway)>0.78:
			a.technique=0.65
		if ex in [5,32]:
			if float(a.sway)>0.84 or bool(a.bad_unit):
				return "failed"
			a.reps=int(a.reps)+1
			credit(p,a,3.2,float(a.reps))
			if target_reached(a,float(a.reps),float(a.target)) or should_stop(p,a):
				return "done"
	return "continue"
