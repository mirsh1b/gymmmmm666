extends RefCounted
# NPCs use the player's adaptation and performance functions; decisions and
# clean-unit simulation are separate from human input and failure timing.
const Balance = preload("res://training_balance.gd")
const WorkoutPerformance = preload("res://performance.gd")
const Progression = preload("res://progression.gd")
const STYLES = ["Новичок","Турникмен","Пауэрлифтер","Бодибилдер","Универсал"]
const NAMES = ["Артём","Максим","Кирилл","Илья","Данил","Роман","Никита","Денис","Саша","Влад","Матвей","Егор","Антон","Миша","Лев","Тимур","Павел","Вадим","Олег","Дима"]
const PLANS = [[1,9,0,1,5,3],[0,2,9,4,7,0,8,3],[6,1,6,5,6],[1,0,5,6,3,1],[0,5,1,6,3,9,2,4,7,8]]
const LOADS = [
	[0.90,0.02,0.22,0.83,0.02,0.22],
	[0.02,0.77,0.26,0.02,0.75,0.30],
	[1.0,0.04,0.40,0.95,0.06,0.48],
	[0.18,0.01,0.22,0.08,0.01,1.0],
	[1.0,0.05,0.60,0.35,0.10,0.86],
	[0.05,0.80,0.45,0.04,1.0,0.27],
	[0.04,1.0,0.50,0.02,0.85,0.12],
	[1.0,0.04,0.72,0.80,0.10,0.85],
	[1.0,0.04,0.72,0.80,0.10,0.85],
	[0.82,0.01,0.40,0.88,0.01,0.22]]
const DEMAND = [25.0,18.0,42.0,24.0,67.0,27.0,0.0,48.0,65.0,33.0]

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
	return result

static func mass(p: Dictionary) -> float:
	var fractions := [0.23,0.20,0.15,0.11,0.13,0.18]
	var sum := 0.0
	for i in range(6):
		sum += float(p.growth[i])*float(fractions[i])
	return 50.0+50.0*clampf(sum,0.0,1.0)

static func demand(p: Dictionary, ex: int, kg: float) -> float:
	return kg if ex==6 else float(DEMAND[ex])*(1.0+(mass(p)-50.0)/105.0+kg/50.0)

static func capacity(p: Dictionary,ex: int) -> float:
	if ex==6:
		return 57.0*minf(float(p.strength[1])/30.0,minf(float(p.strength[4])/28.0*1.08,float(p.strength[2])/28.0*1.40))*(1.0-maxf(float(p.fatigue[1]),maxf(float(p.fatigue[4])*0.85,float(p.fatigue[2])*0.5))*0.0065)
	var result := 1000.0
	for k in range(6):
		var w := float(LOADS[ex][k])
		if w>=0.48:
			result = minf(result,float(p.strength[k])*(1.0-float(p.fatigue[k])*0.0065)/w)
	if ex==2:
		result = minf(result,float(p.strength[4])*(1.0-float(p.fatigue[4])*0.0065)/0.98)
	return result

static func uses_grip(ex: int) -> bool:
	return ex in [0,2,3,4,7,8,9]

static func grip_load(p: Dictionary,ex: int,kg: float) -> float:
	var factor := 1.2 if ex in [2,4,7,8] else 1.08 if ex in [0,3] else 1.0
	return (mass(p)+kg)*factor

static func can_train(p: Dictionary,ex: int,kg: float) -> bool:
	if ex!=9 and capacity(p,ex)<demand(p,ex,kg)*1.03:
		return false
	if uses_grip(ex) and WorkoutPerformance.grip_ratio(float(p.grip),float(p.grip_fatigue),grip_load(p,ex,kg))<1.04:
		return false
	if ex in [7,8] and float(p.power)<(38.0 if ex==7 else 50.0):
		return false
	return true

static func next_exercise(p: Dictionary) -> int:
	var plan: Array = PLANS[int(p.style)]
	var ex := int(plan[int(p.cursor)%plan.size()])
	p.cursor = int(p.cursor)+1
	if ex!=6 and not can_train(p,ex,0.0):
		return 0 if ex in [2,4,7,8] and can_train(p,0,0.0) else 1
	return ex

static func load_for(p: Dictionary,ex: int) -> float:
	if ex==6:
		return clampf(floorf(capacity(p,ex)*(0.86 if int(p.style)==2 else 0.72)/2.5)*2.5,20.0,220.0)
	if ex not in [0,1,2,3,4,5]:
		return 0.0
	var target := 5.0 if ex in [0,3,5] else 10.0 if ex==1 else 1.0 if ex==2 else 3.0
	if Progression.best(p.records,ex,0.0)<target:
		return 0.0
	for kg in [30.0,25.0,20.0,15.0,10.0,5.0,2.5]:
		if capacity(p,ex)>=demand(p,ex,kg)*1.30 and can_train(p,ex,kg):
			return float(kg)
	return 0.0

static func duration(p: Dictionary,ex: int,kg: float) -> float:
	if ex in [3,4,9]:
		return 2.0
	if ex in [7,8]:
		return 3.2
	var ratio := capacity(p,ex)/maxf(demand(p,ex,kg),1.0)
	return clampf(1.0/WorkoutPerformance.concentric_speed(ratio,float(p.power),0.0,0.5,kg/220.0)+0.85,1.25,5.0)

static func recover(p: Dictionary,dt: float) -> void:
	for i in range(6):
		p.fatigue[i] = maxf(0.0,float(p.fatigue[i])-5.0*dt)
		p.recent[i] = Balance.dose_decay(float(p.recent[i]),dt)
	p.grip_fatigue = maxf(0.0,float(p.grip_fatigue)-5.0*dt)

static func train_unit(p: Dictionary,ex: int,kg: float,seconds: float,record: float) -> bool:
	# A complete simulated repetition or uninterrupted two-second hold.
	if not can_train(p,ex,kg):
		return false
	var loads: Array = LOADS[ex].duplicate()
	if ex==2:
		loads = [0.75,0.32,0.45,0.55,0.65,0.42]
	var demand_value := demand(p,ex,kg)
	var costs: Array = []
	for i in range(6):
		var w := float(loads[i])
		var relative := demand_value*w/maxf(float(p.strength[i]),1.0)
		var work := w*seconds*(0.16 if ex==9 else 0.73 if ex in [3,4] else 0.85)
		var cost := work*145.0/maxf(float(p.endurance[i]),1.0)*WorkoutPerformance.fatigue_factor(relative)
		if ex==0:
			cost *= 2.35
		costs.append(cost)
	var grip_cost := 0.0
	if uses_grip(ex):
		grip_cost = WorkoutPerformance.grip_cost(float(p.grip),float(p.grip_endurance),grip_load(p,ex,kg))*seconds
		if WorkoutPerformance.grip_ratio(float(p.grip),float(p.grip_fatigue)+grip_cost,grip_load(p,ex,kg))<1.0:
			p.grip_fatigue = minf(100.0,float(p.grip_fatigue)+grip_cost)
			return false
	for i in range(6):
		if float(p.fatigue[i])+float(costs[i])>95.0:
			return false
	for i in range(6):
		var w := float(loads[i])
		var relative := demand_value*w/maxf(float(p.strength[i]),1.0)
		var work := w*seconds*(0.16 if ex==9 else 0.73 if ex in [3,4] else 0.85)
		var sd := minf(3.2,work*Balance.strength_stimulus(relative))
		var ed := minf(3.2,work*Balance.endurance_stimulus(relative))
		var gd := minf(3.2,work*Balance.growth_stimulus(relative))
		var reserve := Balance.reserve_factor(float(p.recent[i]))
		p.strength[i] += Balance.strength_gain(float(p.strength[i]),float(Balance.BASE_STRENGTH[i]),sd*reserve)
		p.endurance[i] += Balance.endurance_gain(float(p.endurance[i]),float(Balance.BASE_ENDURANCE[i]),ed*reserve)
		p.growth[i] = minf(1.0,float(p.growth[i])+Balance.muscle_gain(float(p.growth[i]),gd*reserve))
		p.fatigue[i] = minf(100.0,float(p.fatigue[i])+float(costs[i]))
		p.recent[i] = minf(48.0,float(p.recent[i])+maxf(sd,maxf(ed,gd)))
	if uses_grip(ex):
		p.grip_fatigue = minf(100.0,float(p.grip_fatigue)+grip_cost)
		var dose := minf(3.2,seconds*clampf((grip_load(p,ex,kg)/float(p.grip)-0.25)/0.65,0.0,1.0))
		p.grip += Balance.attribute_gain(float(p.grip),78.0,dose,0.14,50.0)
		p.grip_endurance += Balance.attribute_gain(float(p.grip_endurance),32.0,dose,0.12,45.0)
	if ex not in [3,4,9]:
		p.power += Balance.attribute_gain(float(p.power),32.0,minf(2.0,seconds*0.25),0.13,35.0)
	p.training += seconds
	var key := "%d:%d" % [ex,roundi(kg*2.0)]
	if ex==0:
		key += ":0"
	p.records[key] = maxf(float(p.records.get(key,0.0)),record)
	return true
