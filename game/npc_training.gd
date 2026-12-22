extends RefCounted
const Rings=preload("res://ring_training.gd")
const Burst=preload("res://explosive_pull.gd")
# NPCs use the player's adaptation and performance functions; decisions and
# clean-unit simulation are separate from human input and failure timing.
const Balance = preload("res://training_balance.gd")
const WorkoutPerformance = preload("res://performance.gd")
const Progression = preload("res://progression.gd")
const Origins = preload("res://npc_origins.gd")
const Physique=preload("res://anatomical_physique.gd")
const STYLES = ["Новичок","Турникмен","Пауэрлифтер","Бодибилдер","Универсал"]
const NAMES = ["Артём","Максим","Кирилл","Илья","Данил","Роман","Никита","Денис","Саша","Влад","Матвей","Егор","Антон","Миша","Лев","Тимур","Павел","Вадим","Олег","Дима"]
const PLANS = [[1,9,0,1,5,3,10,17],[0,17,18,2,9,10,11,12,13,4,7,0,8,3,20,21,19],[6,1,6,5,6],[1,0,5,6,3,1,14],[0,5,1,6,3,9,17,18,2,10,11,12,13,4,14,15,16,7,8,20,21,19]]

static func create_roster() -> Array:
	var pool := NAMES.duplicate()
	pool.shuffle()
	var result: Array = []
	for i in range(5):
		var s := Balance.BASE_STRENGTH.duplicate()
		var e := Balance.BASE_ENDURANCE.duplicate()
		var g := [0.0,0.0,0.0,0.0,0.0,0.0]
		var bonuses: Array = [[0,0,0,0,0,0],[24,4,12,22,6,24],[7,38,19,6,32,8],[14,20,16,15,20,12],[12,12,12,12,12,12]][i]
		for k in range(6):
			s[k] += float(bonuses[k])
			e[k] += float(bonuses[k])*0.65
			g[k] = float(bonuses[k])*0.007
		result.append({"name":pool[i],"style":i,"hair":randi_range(0,9),"strength":s,"endurance":e,"growth":g,"fatigue":[0.0,0.0,0.0,0.0,0.0,0.0],"recent":[0.0,0.0,0.0,0.0,0.0,0.0],"grip":78.0+float(bonuses[0])*1.1,"grip_endurance":32.0+float(bonuses[3])*0.8,"grip_fatigue":0.0,"power":32.0+float(bonuses[0])*0.7,"training":0.0,"cursor":0,"sets":0,"records":{}})
	for profile in result:
		migrate(profile)
	return result

static func mass(p: Dictionary) -> float:
	return Balance.body_mass(p.growth)

# Legacy NPC saves keep all earned mastery. Derive only whichever of the
# paired progress fields is missing; never rewrite a valid saved skill value
# from rounded work seconds during a host handoff or save migration.
static func migrate(p: Dictionary) -> void:
	var previous: Variant=p.get("mastery",[])
	var saved_work: Variant=p.get("mastery_work_seconds",[])
	var has_saved_work: bool=saved_work is Array and saved_work.size()==Balance.EXERCISE_COUNT
	var skill: Array=[]
	var mastery_time: Array=[]
	for i in range(Balance.EXERCISE_COUNT):
		# Recover each damaged slot independently; other exercises are untouched.
		var old_skill: Variant=previous[i] if previous is Array and i<previous.size() else null
		var valid_skill: bool=(old_skill is int or old_skill is float) and is_finite(float(old_skill))
		var points: float=clampf(float(old_skill),0.0,100.0) if valid_skill else 0.0
		var raw: Variant=saved_work[i] if saved_work is Array and i<saved_work.size() else null
		var valid_work: bool=(raw is int or raw is float) and is_finite(float(raw))
		var seconds: float=0.0
		if valid_work:
			seconds=clampf(float(raw),0.0,Balance.MASTERY_FULL_SECONDS)
		elif valid_skill:
			seconds=points/100.0*Balance.MASTERY_FULL_SECONDS if has_saved_work else Balance.legacy_mastery_seconds(i,points)
		skill.append(points if valid_skill else Balance.mastery_gain(i,seconds))
		mastery_time.append(seconds)
	p.mastery_work_seconds=mastery_time
	p.mastery=skill
	for field in ["power_fatigue","recent_grip","recent_power","failures","deaths"]:
		var value: Variant=p.get(field)
		if not (value is int or value is float) or not is_finite(float(value)):
			p[field]=0.0

static func skill(p: Dictionary,ex: int) -> float:
	return Balance.mastery_ratio(float(p.mastery[ex]))

static func is_hold(ex: int) -> bool:
	return ex==9 or ex in Balance.STATICS

static func is_floor(ex: int) -> bool:
	return ex==1 or ex in Balance.FLOOR_STATICS

static func uses_grip(ex: int) -> bool:
	return Balance.exercise_uses_grip(ex)

static func weights(ex: int,grip: int=0,transition: bool=false) -> Array:
	return Balance.exercise_weights(ex,grip,transition)

static func demand(p: Dictionary,ex: int,kg: float,transition: bool=false) -> float:
	return Balance.exercise_demand(ex,kg,mass(p),transition)

static func capacity(p: Dictionary,ex: int,grip: int=0,transition: bool=false) -> float:
	if ex==6:
		return 57.0*minf(float(p.strength[1])/30.0,minf(float(p.strength[4])/28.0*1.08,float(p.strength[2])/28.0*1.40))*(1.0-maxf(float(p.fatigue[1]),maxf(float(p.fatigue[4])*0.85,float(p.fatigue[2])*0.5))*0.0065)
	var result := 1000.0
	var w := weights(ex,grip,transition)
	for i in range(6):
		if float(w[i])>=0.48:
			result=minf(result,float(p.strength[i])*(1.0-float(p.fatigue[i])*0.0065)/float(w[i]))
	if Rings.is_ring(ex):
		result*=Rings.capacity_modifier(ex,float(p.mastery[ex]),float(p.mastery[Rings.base_exercise(ex)]))
	return result

static func ratio(p: Dictionary,ex: int,kg: float,grip: int=0,transition: bool=false) -> float:
	return capacity(p,ex,grip,transition)/maxf(demand(p,ex,kg,transition),1.0)

static func grip_load(p: Dictionary,ex: int,kg: float,grip: int=0,velocity: float=0.0,transition: bool=false,sway: float=0.0) -> float:
	return Balance.exercise_grip_load(ex,kg,mass(p),grip,velocity,transition,sway)

static func local_power(p: Dictionary,w: Array) -> float:
	var tired := 0.0
	for i in range(6):
		tired=maxf(tired,float(p.fatigue[i])*float(w[i]))
	return maxf(float(p.power_fatigue),tired*0.70)

static func reserve(p: Dictionary,ex: int,kg: float,grip: int=0) -> float:
	var r := ratio(p,ex,kg,grip)
	if Balance.has_transfer(ex):
		r=minf(r,ratio(p,ex,kg,grip,true))
		if Rings.is_ring(ex) and float(p.power)<Balance.muscle_up_min_power(ex):
			return 0.0
	if ex==9:
		r=10.0
	if uses_grip(ex):
		r=minf(r,WorkoutPerformance.grip_ratio(float(p.grip),float(p.grip_fatigue),Balance.planned_grip_load(ex,kg,mass(p),grip)))
		if ex in [7,8]:
			r=minf(r,WorkoutPerformance.grip_ratio(float(p.grip),minf(100.0,float(p.grip_fatigue)+5.0),mass(p)*1.38))
			r=minf(r,WorkoutPerformance.power_factor(float(p.power),local_power(p,weights(ex)))/(0.82 if ex==7 else 1.02))
	return r

static func can_train(p: Dictionary,ex: int,kg: float) -> bool:
	return reserve(p,ex,kg)>=1.03

static func next_exercise(p: Dictionary) -> int:
	var plan: Array = Origins.plan(p)
	if plan.is_empty():
		plan=PLANS[int(p.style)]
	var ex := int(plan[int(p.cursor)%plan.size()])
	p.cursor=int(p.cursor)+1
	# Progressions are genuinely strength-limited, not unlocked by a timer.
	if ex in Balance.FRONT_VARIANTS:
		var index := Balance.FRONT_VARIANTS.find(ex)
		while index>0 and (not can_train(p,int(Balance.FRONT_VARIANTS[index]),0.0) or Progression.best(p.records,int(Balance.FRONT_VARIANTS[index-1]),0.0)<5.0):
			index-=1
		ex=int(Balance.FRONT_VARIANTS[index])
	if ex!=6 and reserve(p,ex,0.0)<0.95:
		if uses_grip(ex) and can_train(p,0,0.0):
			return 0
		return 1
	return ex

# Select intensity, not a fixed number of kilograms. Beginners test less often.
static func choose_intensity(style: int,roll: float) -> int:
	if roll<0.24:
		return 0 # light technique
	if roll<0.70:
		return 1 # volume
	if roll< (0.985 if style==0 else 0.95 if style==2 or style==1 else 0.97):
		return 2 # heavy
	return 3 # limit attempt

# Select intention once per set, without inventing failed repetitions.
static func effort_mode(p: Dictionary,roll: float) -> String:
	var name:=str(p.get("personality",""))
	var hard: bool=name in ["Упорный","Амбициозный","Требовательный","Упрямый","Напористый","Самоуверенный","Суровый"]
	var easy: bool=name in ["Спокойный","Расслабленный","Осторожный","Сдержанный","Молчаливый"]
	var threshold: float=0.68 if hard else (0.18 if easy else 0.43)
	if roll<threshold:
		return "failure"
	if roll>(0.62 if easy else (0.88 if hard else 0.76)):
		return "easy"
	return "balanced"

# When a planned apparatus is busy, favor a different, recovered muscle group.
static func alternative_score(p: Dictionary,ex: int,previous: int) -> float:
	var w:=weights(ex)
	var fatigue_sum:=0.0
	var total:=0.0
	for k in range(6):
		fatigue_sum+=float(w[k])*float(p.fatigue[k])
		total+=float(w[k])
	var tired:=fatigue_sum/maxf(0.01,total)
	var margin:=reserve(p,ex,20.0 if ex==6 else 0.0)
	return minf(margin,2.0)*12.0-tired*0.65-(8.0 if previous==ex else 0.0)

static func effort_intensity(p: Dictionary,mode: String,roll: float) -> int:
	if mode=="easy":
		return 0 if roll<0.72 else 1
	if mode=="failure":
		return 1 if roll<0.58 else 2
	return choose_intensity(int(p.style),roll)

static func target_reached(a: Dictionary,value: float,target: float) -> bool:
	return str(a.get("effort_mode","balanced"))!="failure" and value>=target

static func weight_unlocked(p: Dictionary,ex: int) -> bool:
	if ex in [1,5,6]:
		return true
	if ex>=7:
		return false
	var thresholds := [5.0,10.0,1.0,5.0,3.0,5.0,1.0]
	return Progression.best(p.records,ex,0.0)>=float(thresholds[ex])

static func load_for(p: Dictionary,ex: int,intensity: int=1,grip: int=0,threaded: bool=true) -> float:
	var minimum := 20.0 if ex==6 else 0.0
	if not weight_unlocked(p,ex):
		return minimum
	var desired := float([1.60,1.33,1.13,0.99][intensity])
	var chosen := minimum
	var best_error := INF
	var first: int=roundi(minimum/2.5)
	var last: int=roundi(Balance.max_weight(ex)/2.5)+1
	# Ordered reduction retains the original strict first-best comparison.
	var count: int=ceili(float(last-first)/16.0)
	var results: Array=[]
	results.resize(count)
	if threaded and count>=3 and OS.get_cmdline_user_args().has("--experimental-workers") and not OS.has_feature("web") and OS.get_processor_count()>=4 and not OS.get_cmdline_user_args().has("--single-thread-ai"):
		var task: int=WorkerThreadPool.add_group_task(load_chunk.bind(p,ex,intensity,grip,desired,first,last,results),count,-1,true,"NPC training weight decision")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for chunk in range(count):
			load_chunk(chunk,p,ex,intensity,grip,desired,first,last,results)
	for result in results:
		if float(result[1])<best_error:
			best_error=float(result[1])
			chosen=float(result[0])
	return chosen

static func load_chunk(chunk: int,p: Dictionary,ex: int,intensity: int,grip: int,desired: float,first: int,last: int,results: Array) -> void:
	var best_error:=INF
	var chosen:=0.0
	for step in range(first+chunk*16,mini(first+(chunk+1)*16,last)):
		var kg := float(step)*2.5
		var r := reserve(p,ex,kg,grip)
		if r<(0.94 if intensity==3 else 1.05):
			continue
		var error := absf(r-desired)
		if error<best_error:
			best_error=error
			chosen=kg
	results[chunk]=[chosen,best_error]

static func duration(p: Dictionary,ex: int,kg: float) -> float:
	if is_hold(ex):
		return 2.0
	if ex in [7,8]:
		return 3.2
	var speed := WorkoutPerformance.concentric_speed(ratio(p,ex,kg),float(p.power),float(p.power_fatigue),0.5,kg/220.0)
	if Balance.has_transfer(ex):
		speed = minf(speed,Burst.transfer_cap(Balance.muscle_up_pull_speed_cap(ex),float(p.power),float(p.power_fatigue),false))
	return clampf(1.0/maxf(speed,0.1)+0.85,1.25,8.0)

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
	a.down=int(a.ex) in [5,32]
	if int(a.ex)==32:a.height=1.0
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
	for i in range(6):
		var load := float(w[i])*factor*dt
		var relative := load_required*float(w[i])/maxf(float(p.strength[i]),1.0)
		if productive:
			a.pending_s[i]+=load*Balance.strength_stimulus(relative)
			a.pending_e[i]+=load*Balance.endurance_stimulus(relative)
			a.pending_g[i]+=load*Balance.growth_stimulus(relative)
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
		a.pending_grip+=dt*clampf((load/maxf(float(p.grip),1.0)-0.25)/0.65,0.0,1.0)
	return true

static func power_work(p: Dictionary,a: Dictionary,dt: float,r: float,speed: float,productive: bool=true) -> void:
	var ex := int(a.ex)
	if productive:a.pending_power += dt * WorkoutPerformance.power_training_stimulus(ex, r, speed)
	p.power_fatigue = minf(100.0, float(p.power_fatigue) + dt * WorkoutPerformance.power_fatigue_rate(ex, r, speed))

static func credit(p: Dictionary,a: Dictionary,cap: float,value: float) -> void:
	for i in range(6):
		var sd := minf(float(a.pending_s[i]),cap)
		var ed := minf(float(a.pending_e[i]),cap)
		var gd := minf(float(a.pending_g[i]),cap)
		var f := Balance.reserve_factor(float(p.recent[i]))
		a.earned_s[i]+=sd*f
		a.earned_e[i]+=ed*f
		a.earned_g[i]+=gd*f
		p.recent[i]=minf(48.0,float(p.recent[i])+maxf(sd,maxf(ed,gd)))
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
	p.physique=Physique.clean(p.get("physique",{}),p.growth,int(p.get("physique_id",-1)))
	Physique.growth_step(p.physique,a.earned_g,int(a.ex),int(a.grip),bool(a.transition),int(p.get("physique_id",-1)),float(a.earned_grip))
	for i in range(6):
		p.strength[i]+=Balance.strength_gain(float(p.strength[i]),float(Balance.BASE_STRENGTH[i]),float(a.earned_s[i]))
		p.endurance[i]+=Balance.endurance_gain(float(p.endurance[i]),float(Balance.BASE_ENDURANCE[i]),float(a.earned_e[i]))
		p.growth[i]=minf(Balance.MAX_GROWTH,float(p.growth[i])+Balance.muscle_gain(float(p.growth[i]),float(a.earned_g[i])))
	p.grip+=Balance.attribute_gain(float(p.grip),WorkoutPerformance.BASE_GRIP,float(a.earned_grip),0.14,50.0)
	p.grip_endurance+=Balance.attribute_gain(float(p.grip_endurance),WorkoutPerformance.BASE_GRIP_ENDURANCE,float(a.earned_grip),0.12,45.0)
	p.power+=Balance.attribute_gain(float(p.power),WorkoutPerformance.BASE_POWER,float(a.earned_power),0.13,35.0)
	a.earned_s=zero_six()
	a.earned_e=zero_six()
	a.earned_g=zero_six()
	a.earned_grip=0.0
	a.earned_power=0.0
	discard(a)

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

# Result: continue, completed set, ordinary failed rep, or fall.
# All effort is charged immediately; only clean units are credited.
static func tick(p: Dictionary,a: Dictionary,dt: float) -> String:
	var ex := int(a.ex)
	var kg := float(a.kg)
	var w := weights(ex,int(a.grip),bool(a.transition))
	var r := ratio(p,ex,kg,int(a.grip),bool(a.transition))
	var tired := local_power(p,w)
	a.control=maxf(0.0,float(a.control)-dt)
	a.work_time+=dt
	p.training+=dt
	decay(p,dt)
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
			a.bad_unit=randf()<risk(p,a)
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
