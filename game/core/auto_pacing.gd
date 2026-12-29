extends RefCounted
## Read-only pacing forecast. No authority to credit work, change load, or recover an athlete.
const B=preload("res://training_balance.gd")
const P=preload("res://performance.gd")
const R=preload("res://ring_training.gd")
const I=preload("res://free_weights.gd")
const Burst=preload("res://explosive_pull.gd")
const Plan=preload("res://core/set_plan.gd")
const Rows=preload("res://core/personal_training_program.gd")
const MAX_SECONDS:=300.0
const REST_RATE:=5.0
const MAX_REST:=20.0
const EPS:=0.000001

static func snapshot(g:Node)->Dictionary:
	return {"body":g.body_mass(),"groups":g.physique.get("groups",[]).duplicate(),
		"strength":g.strength.duplicate(),"endurance":g.endurance.duplicate(),
		"fatigue":g.fatigue.duplicate(),"mastery":g.mastery.duplicate(),
		"mastered":g.mastered.duplicate(),"mastery_seconds":g.mastery_work_seconds.duplicate(),
		"grip_strength":g.grip_strength,"grip_endurance":g.grip_endurance,"grip_fatigue":g.grip_fatigue,
		"explosive_power":g.explosive_power,"power_fatigue":g.power_fatigue,
		"tempo":g.set_plan.tempo,"explosive_percent":g.set_plan.explosive_percent,
		"dt":1.0/float(maxi(1,Engine.physics_ticks_per_second)),
		"cooldown":g.control_cooldown,"previous_control":g.previous_control}

static func raw_row(row:Dictionary)->Dictionary:
	return {"ex":row.get("ex"),"kg":row.get("kg"),"grip":row.get("grip"),"target":row.get("target"),"sets":row.get("sets")}

static func supported(ex:int)->bool:
	return ex>=0 and ex<B.EXERCISE_COUNT and ex not in [7,8,21] and not B.has_transfer(ex)

static func timed(ex:int)->bool:
	return ex==9 or ex in B.STATICS

static func top_credit(ex:int)->bool:
	return ex in [5,32,B.SQUAT]

static func _finite(v:Variant)->bool:
	return (v is float or v is int) and is_finite(float(v))

static func _array(a:Variant,n:int)->bool:
	if not a is Array or a.size()!=n:return false
	for v in a:
		if not _finite(v):return false
	return true

static func _valid(p:Dictionary)->bool:
	for key in ["body","grip_strength","grip_endurance","grip_fatigue","explosive_power","power_fatigue","tempo","explosive_percent"]:
		if not _finite(p.get(key)):return false
	var step:Variant=p.get("dt",1.0/60.0)
	if not _finite(step) or float(step)<=0.0:return false
	if not _finite(p.get("cooldown",0.0)) or not p.get("previous_control",false) is bool:return false
	if not p.get("groups") is Array or (not p.groups.is_empty() and not _array(p.groups,16)):return false
	if not p.get("mastered") is Array or p.mastered.size()<7:return false
	return _array(p.get("strength"),6) and _array(p.get("endurance"),6) and _array(p.get("fatigue"),6) and _array(p.get("mastery"),B.EXERCISE_COUNT) and _array(p.get("mastery_seconds"),B.EXERCISE_COUNT)

static func _weights(row:Dictionary)->Array:
	return B.exercise_weights(int(row.ex),int(row.grip),false)

static func _demand(s:Dictionary,row:Dictionary)->float:
	return B.exercise_demand(int(row.ex),float(row.kg),float(s.body),false)

static func _capacity(s:Dictionary,row:Dictionary,w:Array)->float:
	var ex:int=int(row.ex)
	if ex==B.SQUAT:return B.squat_capacity(s.groups,float(s.strength[5]),float(s.fatigue[5]))
	if ex==6:
		var potential:=57.0*minf(float(s.strength[1])/30.0,minf(float(s.strength[4])/28.0*1.08,float(s.strength[2])/28.0*1.40))
		var tired:=maxf(float(s.fatigue[1]),maxf(float(s.fatigue[4])*.85,float(s.fatigue[2])*.5))
		return potential*(1.0-tired*.0065)
	var cap:=1000.0
	for k in range(6):
		if float(w[k])>=.48:cap=minf(cap,float(s.strength[k])*(1.0-float(s.fatigue[k])*.0065)/float(w[k]))
	if R.is_ring(ex):cap*=R.capacity_modifier(ex,float(s.mastery[ex]),float(s.mastery[R.base_exercise(ex)]))
	return cap

static func _ratio(s:Dictionary,row:Dictionary,w:Array)->float:
	return _capacity(s,row,w)/maxf(_demand(s,row),1.0)

static func _skill(s:Dictionary,ex:int)->float:
	return B.mastery_ratio(float(s.mastery[ex]))

static func _minimum_ratio(ex:int)->float:
	if ex in B.STATICS:return 1.0
	if ex==6:return .97
	if ex==B.SQUAT:return .78
	return .87

static func _rested(p:Dictionary)->Dictionary:
	var s:Dictionary=p.duplicate(true)
	s.fatigue.fill(0.0);s.grip_fatigue=0.0;s.power_fatigue=0.0
	s.cooldown=0.0;s.previous_control=false
	return s

static func _hard_block(p:Dictionary,row:Dictionary)->String:
	var ex:int=int(row.ex)
	if not supported(ex):return "Требуется ручная техника для этого движения."
	if float(row.kg)>0.0 and ex in [0,2,3,4] and not bool(p.mastered[ex]):return "Вес ещё не разблокирован для упражнения."
	var s:=_rested(p);var w:=_weights(row)
	if ex!=9 and _ratio(s,row,w)<_minimum_ratio(ex):return "Даже без усталости не хватает силы для полной амплитуды."
	if B.exercise_uses_grip(ex):
		# True zero-motion lower bound, not a planned peak used as hard impossibility.
		var load:=B.exercise_grip_load(ex,float(row.kg),float(s.body),int(row.grip),0.0,false,0.0)
		if P.grip_ratio(float(s.grip_strength),0.0,load)<1.0:return "Даже без усталости не хватает хвата для этого веса."
	return ""

static func _result(ready:bool,status:String,possible:bool,estimate:float,seconds:float,reason:String)->Dictionary:
	return {"ready":ready,"status":status,"hard_possible":possible,"estimate":estimate,"seconds":seconds,"reason":reason}

static func _plan(s:Dictionary)->Plan:
	var plan:=Plan.new()
	plan.tempo=int(s.tempo)
	plan.set_explosive(int(s.explosive_percent))
	plan.begin_explosive(false)
	return plan

static func _fresh(p:Dictionary,row:Dictionary)->Dictionary:
	var s:Dictionary=p.duplicate(true)
	s.merge({"height":1.0 if top_credit(int(row.ex)) else 0.0,"velocity":0.0,"sway":0.0,"form":1.0,
		"technique":1.0,"cooldown":maxf(0.0,float(p.get("cooldown",0.0))),"previous_control":bool(p.get("previous_control",false)),"active":false,"failed":false,
		"hold_broken":false,"reached_top":false,"dip_lowered":false,"burst_used":false,"burst_active":false,
		"reps":0,"hold_time":0.0,"best_hold":0.0,"credited_hold":0.0,"weekly_hold":0.0,"streak":0.0,
		"pending_mastery":0.0},true)
	return s

static func _live(g:Node)->Dictionary:
	var s:=snapshot(g)
	if g.set_plan.active_explosive_percent>=0:s.explosive_percent=g.set_plan.active_explosive_percent
	s.merge({"height":g.height,"velocity":g.velocity,"sway":g.sway,"form":g.form,"technique":g.technique,
		"cooldown":g.control_cooldown,"previous_control":g.previous_control,"active":g.active,"failed":g.failed,
		"hold_broken":g.hold_broken,"reached_top":g.reached_top,"dip_lowered":g.dip_lowered,
		"burst_used":g.burst_used,"burst_active":g.burst_active,"reps":g.reps,"hold_time":g.hold_time,
		"best_hold":g.best_hold,"credited_hold":g.credited_hold,"weekly_hold":g.weekly_continuous_hold,
		"streak":g.weekly_hold_streak,"pending_mastery":g.pending_mastery_seconds},true)
	return s

static func _units(s:Dictionary,ex:int)->float:
	return float(s.weekly_hold) if timed(ex) else float(s.reps)

static func _local_tired(s:Dictionary,w:Array)->float:
	var tired:=0.0
	for k in range(6):tired=maxf(tired,float(s.fatigue[k])*float(w[k]))
	return maxf(float(s.power_fatigue),tired*.70)

static func _grip_load(s:Dictionary,row:Dictionary,conservative:bool)->float:
	var ex:int=int(row.ex)
	var load:=B.exercise_grip_load(ex,float(row.kg),float(s.body),int(row.grip),float(s.velocity),false,float(s.sway))
	if conservative:load=maxf(load,B.planned_grip_load(ex,float(row.kg),float(s.body),int(row.grip)))
	return load

static func _next_grip(s:Dictionary,row:Dictionary,dt:float,load:float)->float:
	var ex:int=int(row.ex)
	var long_set:=B.pull_set_fatigue(int(s.reps)) if ex in [0,28,29] else 1.0
	return minf(100.0,float(s.grip_fatigue)+P.grip_cost(float(s.grip_strength),float(s.grip_endurance),load)*dt*(1.0-.12*_skill(s,ex))*long_set)

static func _grip_step(s:Dictionary,row:Dictionary,dt:float,conservative:bool)->bool:
	if not B.exercise_uses_grip(int(row.ex)):return true
	var load:=_grip_load(s,row,conservative)
	s.grip_fatigue=_next_grip(s,row,dt,load)
	return P.grip_ratio(float(s.grip_strength),float(s.grip_fatigue),load)>=1.0

static func _consume(s:Dictionary,row:Dictionary,w:Array,dt:float,factor:float,productive:bool=false)->void:
	var ex:int=int(row.ex)
	var demand:=_demand(s,row)
	var skill:=_skill(s,ex)
	if productive:s.pending_mastery=float(s.pending_mastery)+maxf(dt,0.0)
	for k in range(6):
		var relative:=demand*float(w[k])/maxf(float(s.strength[k]),1.0)
		var cost:=float(w[k])*factor*dt*145.0/maxf(float(s.endurance[k]),1.0)*P.fatigue_factor(relative)
		if ex in [0,28,29]:cost*=2.35*B.pull_set_fatigue(int(s.reps))
		elif ex==1:cost*=.85
		elif ex==6:cost*=clampf(float(row.kg)/maxf(_capacity(s,row,w),1.0),.45,1.8)
		s.fatigue[k]=minf(100.0,float(s.fatigue[k])+cost*(1.0-.12*skill))

static func _power(s:Dictionary,row:Dictionary,plan:Plan,dt:float,ratio:float,speed:float)->void:
	var ex:int=int(row.ex)
	s.power_fatigue=minf(100.0,float(s.power_fatigue)+dt*P.power_fatigue_rate(ex,ratio,speed)*plan.explosive_fatigue(ex))

static func _control(s:Dictionary,row:Dictionary,w:Array,useful:bool)->bool:
	if float(s.cooldown)>0.0:return false
	s.cooldown=.65*(1.0-.15*_skill(s,int(row.ex))) if useful else .90
	_consume(s,row,w,.10 if useful else .24,.55)
	return useful

static func _credit_mastery(s:Dictionary,ex:int)->void:
	# This only changes copied forecast data. No payout/dose/wallet simulation.
	var seconds:=maxf(0.0,float(s.pending_mastery));s.pending_mastery=0.0
	if seconds<=0.0:return
	s.mastery_seconds[ex]=minf(B.MASTERY_FULL_SECONDS,float(s.mastery_seconds[ex])+seconds)
	s.mastery[ex]=B.mastery_gain(ex,float(s.mastery_seconds[ex]))

static func _credit_hold(s:Dictionary,ex:int,dt:float)->void:
	s.hold_time=float(s.hold_time)+dt;s.best_hold=maxf(float(s.best_hold),float(s.hold_time))
	if float(s.hold_time)-float(s.credited_hold)>=2.0:
		_credit_mastery(s,ex)
		if float(s.credited_hold)<=0.0:s.streak=0.0
		s.credited_hold=s.hold_time;s.streak=float(s.streak)+2.0
		s.weekly_hold=maxf(float(s.weekly_hold),float(s.streak))

static func _ring_sway(s:Dictionary,ex:int,dt:float,effort:bool)->float:
	var value:=float(s.sway)
	if R.is_ring(ex) and effort and not bool(s.reached_top):
		value=clampf(value+dt*R.instability(ex,float(s.mastery[ex]),float(s.mastery[R.base_exercise(ex)]))*.16,0.0,1.0)
	return value

static func _next_form(s:Dictionary,row:Dictionary,w:Array,dt:float,ratio:float)->float:
	var ex:int=int(row.ex);var tired:=0.0
	for k in range(6):tired=maxf(tired,float(s.fatigue[k])*float(w[k]))
	var ring_drift:=.034*R.instability(ex,float(s.mastery[ex]),float(s.mastery[R.base_exercise(ex)])) if ex==33 else 0.0
	return float(s.form)-dt*(.035+ring_drift+tired*.0025+maxf(0.0,1.0-ratio)*.12)*(1.0-.20*_skill(s,ex))

static func _decision(effort:bool=false,shift_edge:bool=false,settle:bool=false,abort:bool=false,reason:String="",must_exit:bool=false)->Dictionary:
	return {"effort":effort,"shift_edge":shift_edge,"settle":settle,"abort":abort,"reason":reason,"must_exit":must_exit}

static func _decide(s:Dictionary,row:Dictionary,dt:float)->Dictionary:
	var ex:int=int(row.ex)
	if bool(s.failed) or bool(s.hold_broken):return _decision(false,false,false,true,"Подход сорван; отдых или ручная попытка.")
	if _units(s,ex)>=float(row.target):return _decision(false,false,true)
	if bool(s.burst_active):return _decision(false,false,false,true,"Неожиданная взрывная фаза; требуется ручное управление.")
	var w:=_weights(row);var ratio:=_ratio(s,row,w)
	var effort:=true
	if ex==9:effort=not bool(s.active)
	elif top_credit(ex):effort=not bool(s.active) or bool(s.dip_lowered)
	elif ex not in B.STATICS:effort=not bool(s.reached_top)
	# Grip is pre-motion and is loaded even on release for non-iron apparatus.
	if B.exercise_uses_grip(ex) and (not I.is_iron(ex) or bool(s.active) or effort):
		var load:=_grip_load(s,row,false)
		if P.grip_ratio(float(s.grip_strength),_next_grip(s,row,dt,load),load)<1.0:
			return _decision(false,false,false,true,"Хват не выдержит следующий кадр.",true)
	var available:=float(s.cooldown)<=0.0 and not bool(s.previous_control)
	if ex==9:return _decision(effort)
	if ex in B.STATICS:
		if float(s.height)<.99:
			if ratio<1.0:return _decision(false,false,false,true,"Силы для полного входа в удержание не хватает.")
			return _decision(true)
		if ratio<.43:return _decision(false,false,false,true,"Силы для удержания не хватает.")
		var form:=_next_form(s,row,w,dt,ratio)
		var shift:=available and form>.65 and form<=.95
		var corrected:=minf(1.0,form+.12) if shift else form
		if corrected<.90:return _decision(false,false,false,true,"Контроль формы достиг предела.")
		return _decision(true,shift)
	if top_credit(ex) and not bool(s.dip_lowered):return _decision(effort)
	# A finished top can still be lowered honestly even when ascent strength is exhausted.
	if effort and ratio<_minimum_ratio(ex):return _decision(false,false,false,true,"Силы для следующей полной амплитуды не хватает.")
	if ex==B.SQUAT:return _decision(effort,available and float(s.sway)>.15)
	var sway:=_ring_sway(s,ex,dt,effort)
	var shift:=available and sway>=.27
	if shift and effort and not bool(s.reached_top) and not bool(s.burst_used) and Burst.can_launch(ex,float(s.height),float(s.velocity),ratio,sway,float(s.technique)):
		shift=false # a correction must never accidentally trigger the separate burst action
	return _decision(effort,shift)

static func _squat(s:Dictionary,row:Dictionary,plan:Plan,dt:float,effort:bool,tap:bool)->void:
	var w:=_weights(row);var ratio:=_ratio(s,row,w);var ex:=B.SQUAT
	if tap and _control(s,row,w,float(s.sway)>.15):s.sway=float(s.sway)*.35
	if not effort:
		if float(s.height)>0.0:
			s.velocity=move_toward(float(s.velocity),plan.limit_speed(-.65,ex),dt*2.7)
			s.height=maxf(0.0,float(s.height)+float(s.velocity)*dt)
			_consume(s,row,w,dt,.40,true)
		if float(s.height)<=0.0:s.dip_lowered=true;s.velocity=0.0
		return
	if float(s.height)>=1.0:return
	if ratio<.78:s.failed=true;s.pending_mastery=0.0;return
	var natural:=P.concentric_speed(ratio,float(s.explosive_power),float(s.fatigue[5]),float(s.height),float(row.kg)/200.0)
	var speed:=clampf(natural*plan.explosive_speed(ex),.18,1.05)
	s.velocity=move_toward(float(s.velocity),plan.limit_speed(speed,ex),dt*2.8*plan.explosive_acceleration(ex))
	s.height=minf(1.0,float(s.height)+float(s.velocity)*dt)
	s.sway=clampf(float(s.sway)+dt*maxf(.04,1.05-ratio)*.45,0.0,1.0)
	_consume(s,row,w,dt,1.0+float(row.kg)/150.0,true)
	_power(s,row,plan,dt,ratio,maxf(0.0,float(s.velocity)))
	if float(s.height)>=1.0:
		if bool(s.dip_lowered) and float(s.sway)<=.84:
			s.reps=int(s.reps)+1;_credit_mastery(s,ex)
		else:s.pending_mastery=0.0
		s.dip_lowered=false;s.velocity=0.0;s.sway=0.0

static func _dynamic(s:Dictionary,row:Dictionary,plan:Plan,dt:float,effort:bool,tap:bool)->void:
	var ex:int=int(row.ex);var w:=_weights(row)
	s.sway=_ring_sway(s,ex,dt,effort)
	if ex in [5,32] and not bool(s.dip_lowered):
		if effort:_consume(s,row,w,dt,.20)
		else:
			s.height=move_toward(float(s.height),0.0,dt*.72)
			_consume(s,row,w,dt,.28)
			if float(s.height)<=0.0:s.dip_lowered=true
		return
	var ratio:=_ratio(s,row,w);var corrected:=false
	if tap:
		corrected=_control(s,row,w,float(s.sway)>=.27)
		if corrected:
			s.sway=float(s.sway)*(.30 if float(s.sway)<=.70 else .65)
			s.technique=minf(1.0,float(s.technique)+.08)
	if effort:
		if bool(s.reached_top):_consume(s,row,w,dt,.28);return
		if ratio<(.97 if ex==6 else .87):
			var limit:=clampf(ratio*.52,.06,.48) if ex==6 else clampf(ratio*.61,.07,.52)
			if float(s.height)>=limit or ratio<.28:s.failed=true;return
		var tired:=_local_tired(s,w)
		var extra:=maxf(float(row.kg)-20.0,0.0)/200.0 if ex==6 else float(row.kg)/70.0
		var speed:=minf(2.55,P.concentric_speed(ratio,float(s.explosive_power),tired,float(s.height),extra)*plan.explosive_speed(ex))
		if I.is_iron(ex):speed=minf(speed,1.10 if ex in [24,25] else .92)
		if ratio<.87:speed*=maxf(.35,1.0-float(s.height)*1.4)
		speed=plan.limit_speed(speed,ex)
		s.velocity=move_toward(float(s.velocity),speed,dt*P.acceleration(float(s.explosive_power),tired)*plan.explosive_acceleration(ex))
		s.height=float(s.height)+float(s.velocity)*dt
		_power(s,row,plan,dt,ratio,maxf(0.0,float(s.velocity)))
		var strain:=clampf(1.35-ratio,0.0,.65)
		s.sway=clampf(float(s.sway)+dt*(.12+strain*.60+maxf(float(s.velocity)-1.6,0.0)*.10)*(1.0-.20*_skill(s,ex)),0.0,1.0)
		_consume(s,row,w,dt,(1.0+float(row.kg)/(150.0 if ex==6 else 65.0))*(1.0+float(s.sway)*.40),true)
		if float(s.height)>=1.0:
			s.height=1.0;s.reached_top=true;s.velocity=0.0
			if ex in [5,32]:
				if float(s.sway)<=.84:s.reps=int(s.reps)+1;_credit_mastery(s,ex)
				else:s.pending_mastery=0.0
				s.dip_lowered=false;s.reached_top=false;s.sway=0.0;return
			if float(s.sway)>.78:s.technique=.65
	else:
		s.velocity=move_toward(float(s.velocity),plan.limit_speed(-.75,ex),dt*2.8)
		if corrected:s.velocity=maxf(float(s.velocity),-.52)
		s.height=maxf(0.0,float(s.height)+float(s.velocity)*dt)
		if float(s.height)>0.0:_consume(s,row,w,dt,.16+float(s.sway)*.16,bool(s.reached_top))
		if float(s.height)<=0.0:
			if bool(s.reached_top) and float(s.technique)>=.80 and float(s.sway)<=.84:s.reps=int(s.reps)+1;_credit_mastery(s,ex)
			s.pending_mastery=0.0;s.reached_top=false;s.sway=0.0;s.technique=1.0;s.velocity=0.0

static func _static(s:Dictionary,row:Dictionary,plan:Plan,dt:float,effort:bool,tap:bool)->void:
	var ex:int=int(row.ex);var w:=_weights(row);var ratio:=_ratio(s,row,w)
	if not effort:
		if float(s.height)>.95:s.hold_broken=true
		s.height=move_toward(float(s.height),0.0,dt*1.1)
		if float(s.height)<=0.0:
			s.hold_time=0.0;s.credited_hold=0.0;s.pending_mastery=0.0;s.hold_broken=false;s.form=1.0
		return
	if float(s.height)<.99:
		if ratio<1.0 and float(s.height)>=clampf(ratio*.68,.06,.68):s.failed=true;return
		var natural:=clampf(ratio*.75,.16,1.1)
		var actual:=clampf(ratio*.75*plan.explosive_speed(ex),.16,1.1)
		var before:=float(s.height)
		s.height=minf(1.0,before+dt*actual)
		s.power_fatigue=minf(100.0,float(s.power_fatigue)+plan.entry_power_cost(ex,float(s.height)-before))
		_consume(s,row,w,dt,.8*plan.entry_cost(ex,actual,natural))
		return
	s.form=_next_form(s,row,w,dt,ratio)
	if tap and _control(s,row,w,float(s.form)>.65 and float(s.form)<=.95):
		s.form=minf(1.0,float(s.form)+.12);_consume(s,row,w,.18,1.0)
	_consume(s,row,w,dt,.73*(1.0+float(row.kg)/65.0),not bool(s.hold_broken) and float(s.form)>=.90)
	if float(s.form)<.90:s.hold_broken=true
	if not bool(s.hold_broken):_credit_hold(s,ex,dt)
	if float(s.form)<.58 or ratio<.43:s.failed=true

static func _project(s:Dictionary,row:Dictionary,plan:Plan,decision:Dictionary,dt:float,conservative_grip:bool)->bool:
	# One exact motion frame on copied data; conservative grip is optional for the forecast only.
	var ex:int=int(row.ex);var effort:=bool(decision.effort);var tap:=bool(decision.shift_edge)
	s.previous_control=tap
	if effort and not bool(s.active):s.active=true
	if B.exercise_uses_grip(ex) and (not I.is_iron(ex) or bool(s.active)):
		if not _grip_step(s,row,dt,conservative_grip):s.failed=true;return false
	if not bool(s.active):return true
	if ex==9:
		_consume(s,row,_weights(row),dt,.16 if effort else .10,true);_credit_hold(s,ex,dt)
	elif ex in B.STATICS:_static(s,row,plan,dt,effort,tap)
	elif ex==B.SQUAT:_squat(s,row,plan,dt,effort,tap)
	else:_dynamic(s,row,plan,dt,effort,tap)
	return not bool(s.failed)

static func forecast(profile:Dictionary,rich_row:Dictionary,_completed:int=0)->Dictionary:
	# Always forecast a whole fresh set. Earlier sets cannot supply the new target.
	var row:=raw_row(rich_row)
	if not Rows.valid_row(row) or not _valid(profile):return _result(false,"invalid",false,0.0,0.0,"Некорректный план или данные спортсмена.")
	if not supported(int(row.ex)):return _result(false,"manual",false,0.0,0.0,"Требуется ручная техника для этого движения.")
	var block:=_hard_block(profile,row)
	if not block.is_empty():return _result(false,"impossible",false,0.0,0.0,block)
	var s:=_fresh(profile,row);var plan:=_plan(s);var ex:int=int(row.ex)
	var dt:=clampf(float(profile.get("dt",1.0/60.0)),1.0/240.0,1.0/15.0)
	var elapsed:=0.0
	var last_units:=0.0
	var since_credit:=0.0
	for _i in range(ceili(MAX_SECONDS/dt)):
		s.cooldown=maxf(0.0,float(s.cooldown)-dt)
		var d:=_decide(s,row,dt)
		if bool(d.settle):return _result(true,"ready",true,_units(s,ex),elapsed,"Цель достижима по текущему прогнозу.")
		if bool(d.abort):return _result(false,"unsafe",true,_units(s,ex),elapsed,str(d.reason))
		if not _project(s,row,plan,d,dt,true):return _result(false,"unsafe",true,_units(s,ex),elapsed+dt,"Прогноз запаса или хвата не подтверждает полный подход.")
		elapsed+=dt
		var amount:=_units(s,ex)
		if amount>last_units:last_units=amount;since_credit=0.0
		else:since_credit+=dt
		if since_credit>30.0:return _result(false,"bounded",true,amount,elapsed,"Прогноз не подтверждает новый непрерывный зачёт за 30 с.")
		if bool(s.hold_broken):return _result(false,"unsafe",true,_units(s,ex),elapsed,"Прогноз теряет непрерывную форму.")
	if _units(s,ex)>=float(row.target) and not bool(s.failed):return _result(true,"ready",true,_units(s,ex),elapsed,"Цель достижима по текущему прогнозу.")
	return _result(false,"bounded",true,_units(s,ex),elapsed,"Прогноз не подтвердил цель за допустимое время; попробуй вручную.")

static func rest_decision(profile:Dictionary,row:Dictionary)->Dictionary:
	var now:=forecast(profile,row)
	if bool(now.ready):return {"action":"begin","check_seconds":0.0,"max_rest":0.0,"forecast":now,"reason":now.reason}
	if not bool(now.hard_possible):return {"action":"blocked","check_seconds":0.0,"max_rest":0.0,"forecast":now,"reason":now.reason}
	var max_fatigue:=maxf(float(profile.grip_fatigue),float(profile.power_fatigue))
	for value in profile.fatigue:max_fatigue=maxf(max_fatigue,float(value))
	var bound:=clampf(max_fatigue/REST_RATE,0.0,MAX_REST)
	if bound<=EPS:return {"action":"blocked","check_seconds":0.0,"max_rest":0.0,"forecast":now,"reason":"Запасы восстановлены, прогноз всё ещё не подтверждает цель."}
	var fully:=forecast(_rested(profile),row)
	if not bool(fully.ready):return {"action":"blocked","check_seconds":0.0,"max_rest":0.0,"forecast":fully,"reason":"Даже после полного отдыха безопасный прогноз не подтверждает цель; доступно ручное управление."}
	return {"action":"recover","check_seconds":minf(2.0,bound),"max_rest":bound,"forecast":now,"reason":"Фактический отдых восстанавливает запас; проверим возможность снова."}

static func intent(g:Node,rich_row:Dictionary,dt:float)->Dictionary:
	var row:=raw_row(rich_row)
	if not Rows.valid_row(row) or not supported(int(row.ex)) or not is_finite(dt) or dt<=0.0:return _decision(false,false,false,true,"Ручная техника или некорректные данные.")
	if g.death_time>0.0 or g.slip_time>0.0 or Plan.scored_attempt(g):return _decision(false,false,false,true,"Автоматическое управление сейчас недоступно.")
	if not g.mounted or g.dismounting or g.mount_blend<1.0:return _decision()
	# One normal release frame clears a previously held manual input.
	if not g.active and (g.set_plan.wait_release or g.hang_wait_release):return _decision()
	if g.exercise!=int(row.ex) or float(g.mass)!=float(row.kg) or (int(row.ex)==0 and g.grip!=int(row.grip)):
		return _decision(false,false,false,true,"Фактический снаряд, вес или хват не совпадают с планом.")
	var s:=_live(g)
	if not _valid(s):return _decision(false,false,false,true,"Некорректные показатели спортсмена.")
	return _decide(s,row,dt)
