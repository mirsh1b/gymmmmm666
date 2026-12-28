extends RefCounted
const Rings=preload("res://ring_training.gd")
const Burst=preload("res://explosive_pull.gd")
# NPCs use the player's adaptation and performance functions; decisions and
# clean-unit simulation are separate from human input and failure timing.
const Balance = preload("res://training_balance.gd")
const Iron=preload("res://free_weights.gd")
const PlateLoad=preload("res://plate_load.gd")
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
	if ex==Balance.SQUAT:
		return Balance.squat_capacity(p.get("physique",{}).get("groups",[]),float(p.strength[5]),float(p.fatigue[5]))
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

static func minimum_load(ex:int)->float:
	if ex in [6,Balance.SQUAT]:return PlateLoad.BAR
	if ex==Iron.SCOTT:return Iron.SCOTT_BAR
	if Iron.is_dumbbell(ex):return float(Iron.DB_LOADS[0])
	return 0.0

static func actual_load(ex:int,kg:float)->bool:
	return Progression.valid_new_load(ex,kg) if ex==Balance.SQUAT or Iron.is_iron(ex) else true

static func can_train(p: Dictionary,ex: int,kg: float) -> bool:
	return actual_load(ex,kg) and reserve(p,ex,kg)>=1.03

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
	if ex!=6 and reserve(p,ex,minimum_load(ex))<0.95:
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
	if ex in [1,5,6,Balance.SQUAT] or Iron.is_iron(ex):
		return true
	if ex>=7:
		return false
	var thresholds := [5.0,10.0,1.0,5.0,3.0,5.0,1.0]
	return Progression.best(p.records,ex,0.0)>=float(thresholds[ex])

static func load_for(p: Dictionary,ex: int,intensity: int=1,grip: int=0,threaded: bool=true) -> float:
	var minimum := minimum_load(ex)
	if not weight_unlocked(p,ex):
		return minimum
	var desired := float([1.60,1.33,1.13,0.99][intensity])
	var chosen := minimum
	var best_error := INF
	if Iron.is_iron(ex):
		# EZ totals start at the actual bar, DB mass always means per bell.
		var loads:Array=Iron.DB_LOADS
		if ex==Iron.SCOTT:
			loads=[]
			for step in range(1+floori((Iron.SCOTT_MAX-Iron.SCOTT_BAR)/2.5)):
				var kg:=Iron.SCOTT_BAR+2.5*float(step)
				if Progression.valid_new_load(ex,kg):loads.append(kg)
		for kg:float in loads:
			var margin:=reserve(p,ex,kg,grip)
			if margin<(0.94 if intensity==3 else 1.05):continue
			var error:=absf(margin-desired)
			if error<best_error:
				best_error=error
				chosen=kg
		return chosen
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
		if ex in [6,Balance.SQUAT] and not PlateLoad.representable(kg):continue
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
