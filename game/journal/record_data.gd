extends RefCounted
## Read-only calculations for the record book; no Controls or persistent storage.

const Balance = preload("res://training_balance.gd")
const NewTraining=preload("res://free_weights.gd")
const EXERCISES = ["Подтягивания", "Отжимания", "Выход на две силой", "Уголок в висе", "Передний вис", "Брусья", "Жим лёжа", "180°", "360°", "Вис", "Вис в группировке", "Продв. группировка", "Вис: одна нога", "Вис: ноги врозь", "Горизонт в группировке", "Горизонт", "Стойка на руках", "Выход через одну", "Выход с раскачкой", "Выход на одной руке", "Флажок", "Подтягивания в переднем висе","Приседания со штангой"]+NewTraining.NAMES
const GRIPS = ["Обычный хват", "Широкий хват", "Обратный хват"]
const Progress = preload("res://progression.gd")
const MAIN_EXERCISES = [0,1,5,6,2,4,9,3,16,22]
const BODY_MASS_RANK = -100

static func record_rows(records: Dictionary) -> Array:
	var unique := {}
	for key in records:
		var pieces := str(key).split(":")
		if pieces.size() < 2 or pieces.size() > 3 or not pieces[0].is_valid_int() or not pieces[1].is_valid_int():
			continue
		var ex := int(pieces[0])
		var half_kg := int(pieces[1])
		if ex < 0 or ex >= EXERCISES.size() or half_kg < 0:
			continue
		if float(half_kg) / 2.0 > Balance.max_weight(ex) or (ex in [6,22] and half_kg < 40):
			continue
		if pieces.size() == 3 and ex != 0:
			continue
		var grip_id := 0
		if ex == 0 and pieces.size() >= 3:
			if not pieces[2].is_valid_int():
				continue
			grip_id = int(pieces[2])
			if grip_id < 0 or grip_id >= GRIPS.size():
				continue
		var raw = records[key]
		if not (raw is float or raw is int):
			continue
		var value := float(raw)
		if not is_finite(value) or value <= 0.0:
			continue
		if ex >= 22 and (not Progress.valid_new_load(ex, float(half_kg) / 2.0) or not Progress.valid_new_value(ex, value)):
			continue
		var normalized := "%d:%d:%d" % [ex, half_kg, grip_id]
		if not unique.has(normalized) or float(unique[normalized]["value"]) < value:
			unique[normalized] = {"ex": ex, "kg": float(half_kg) / 2.0, "grip": grip_id, "value": value}
	var result: Array = unique.values()
	result.sort_custom(func(a, b):
		if a["ex"] != b["ex"]:
			return a["ex"] < b["ex"]
		if a["grip"] != b["grip"]:
			return a["grip"] < b["grip"]
		return a["kg"] < b["kg"])
	return result

static func clean_details(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not raw is Dictionary:
		return result
	for key in raw:
		if not str(key).is_valid_int() or int(key)<0 or int(key)>=Balance.EXERCISE_COUNT or not raw[key] is Dictionary:
			continue
		var d: Dictionary = {}
		for field in ["reps","volume","relative","fastest","fastest_kg","hold","sets","quality","streak","best_streak","attempts"]:
			var v: Variant = raw[key].get(field)
			if (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0 and float(v)<=1e9:
				d[field] = clampf(float(v),0.0,1.0) if field=="quality" else float(v)
		result[str(int(key))] = d
	return result

static func rank_records(people: Array, ex: int, kg: float, grip_id: int, by_weight: bool = false) -> Array:
	var ranked: Array = []
	for person in people:
		if not person is Dictionary or not person.get("records") is Dictionary:
			continue
		var best: float = -1.0
		for row in record_rows(person["records"]):
			if int(row["ex"])!=ex or int(row["grip"])!=grip_id:
				continue
			if by_weight:
				best = maxf(best,float(row["kg"]))
			elif is_equal_approx(float(row["kg"]),kg):
				best = maxf(best,float(row["value"]))
		if best>=0.0:
			ranked.append({"name":str(person.get("name","Спортсмен")),"value":best})
	ranked.sort_custom(func(a,b):
		if is_equal_approx(float(a["value"]),float(b["value"])):
			return str(a["name"])<str(b["name"])
		return float(a["value"])>float(b["value"]))
	return ranked


static func goal_rows(records: Dictionary) -> Array:
	var done: Dictionary=Progress.completed(records)
	var nodes: Dictionary={}
	for group in range(Progress.PATHS.size()):
		for node in Progress.PATHS[group][1]:
			var ready: bool=true
			for dep in node[5]:
				if not bool(done.get(dep,false)):
					ready=false
			nodes[node[0]]={"id":str(node[0]),"title":str(node[1]),"ex":int(node[2]),"kg":float(node[3]),"target":float(node[4]),"deps":node[5],"group":group,"done":bool(done.get(node[0],false)),"ready":ready,"best":Progress.best(records,int(node[2]),float(node[3]))}
	var result: Array=[]
	for id in Progress.PRIORITY:
		if nodes.has(id):
			result.append(nodes[id])
	return result

static func next_goals(all_goals: Array,limit: int=3) -> Array:
	var candidates: Array=[]
	for i in range(all_goals.size()):
		var entry: Dictionary=all_goals[i]
		if not entry.done and entry.ready:
			candidates.append({"entry":entry,"priority":i,"fraction":float(entry.best)/maxf(float(entry.target),0.001)})
	candidates.sort_custom(func(a,b):
		if is_equal_approx(float(a.fraction),float(b.fraction)):
			return int(a.priority)<int(b.priority)
		return float(a.fraction)>float(b.fraction))
	var result: Array=[]
	for candidate in candidates.slice(0,maxi(0,limit)):
		result.append(candidate.entry)
	return result

# Best displayed record is meaningful, not the greatest numerical value
# across incomparable weights. Bench shows heaviest clean set; bodyweight
# movements show reps/time with their actual load.
static func featured_row(exercise_rows: Array,ex: int) -> Dictionary:
	if exercise_rows.is_empty():
		return {}
	var best: Dictionary=exercise_rows[0]
	for row in exercise_rows:
		var prefer: bool=false
		if ex==6:
			prefer=float(row.kg)>float(best.kg) or (float(row.kg)==float(best.kg) and float(row.value)>float(best.value))
		elif float(row.kg)==0.0 and float(best.kg)>0.0:
			prefer=true
		elif (float(row.kg)==0.0)==(float(best.kg)==0.0):
			prefer=float(row.value)>float(best.value) or (float(row.value)==float(best.value) and float(row.kg)>float(best.kg))
		if prefer:
			best=row
	return best


# Keep the leaderboard deliberately small: the original curated exercises,
# plus the separate body-mass ranking. Added-weight sets stay in the record
# book but do not create extra leaderboard categories.
static func compact_rankings(people: Array) -> Dictionary:
	var board: Dictionary={}
	var athletes: Array=[]
	for person in people:
		if not person is Dictionary:
			continue
		var athlete_name: String=str(person.get("name","Спортсмен"))
		var human: bool=bool(person.get("human",athlete_name=="Ты" or athlete_name.begins_with("Друг") or athlete_name.begins_with("Хозяин")))
		var raw_mass: Variant=person.get("mass",0.0)
		if raw_mass is int or raw_mass is float:
			var body_weight: float=float(raw_mass)
			if is_finite(body_weight) and body_weight>=35.0 and body_weight<=Balance.MAX_BODY_MASS:
				if not board.has(BODY_MASS_RANK):
					board[BODY_MASS_RANK]=[]
				board[BODY_MASS_RANK].append({"name":athlete_name,"value":body_weight,"human":human,"has_record":true})
		var best: Dictionary={}
		var records: Variant=person.get("records",{})
		if records is Dictionary:
			for row in record_rows(records):
				var ex: int=int(row["ex"])
				if ex not in MAIN_EXERCISES:
					continue
				if ex!=6 and (float(row["kg"])!=0.0 or int(row["grip"])!=0):
					continue
				var value: float=float(row["kg"]) if ex==6 else float(row["value"])
				if not best.has(ex) or value>float(best[ex]):
					best[ex]=value
		athletes.append({"name":athlete_name,"human":human,"best":best})
	for ex in MAIN_EXERCISES:
		board[ex]=[]
		for athlete in athletes:
			var best: Dictionary=athlete["best"]
			if best.has(ex):
				board[ex].append({"name":athlete["name"],"value":float(best[ex]),"human":athlete["human"],"has_record":true})
			elif athlete["human"]:
				board[ex].append({"name":athlete["name"],"value":-1.0,"human":true,"has_record":false})
	for ex in board:
		board[ex].sort_custom(func(a,b):
			var a_record: bool=bool(a.get("has_record",true))
			var b_record: bool=bool(b.get("has_record",true))
			if a_record!=b_record:
				return a_record
			if not a_record:
				return str(a["name"])<str(b["name"])
			if not is_equal_approx(float(a["value"]),float(b["value"])):
				return float(a["value"])>float(b["value"])
			return str(a["name"])<str(b["name"]))
	return board


# Compact numeric rows prevent unbounded save growth and reject malformed history.
static func clean_history(raw: Variant, events: bool) -> Array:
	var result: Array = []
	if not raw is Array:
		return result
	var limit: int = 300 if events else 180
	var width: int = 5 if events else 16+Balance.EXERCISE_COUNT
	for item in raw.slice(maxi(0,raw.size()-limit)):
		if not item is Array:
			continue
		if not events and item.size() in [38,39] and item.size()<width:
			item=item.duplicate()
			while item.size()<width:item.append(0.0)
		if item.size()!=width:
			continue
		var valid: bool = true
		for value in item:
			if not (value is int or value is float) or not is_finite(float(value)) or float(value)<0.0 or float(value)>1e9:
				valid=false
				break
		if not valid:
			continue
		if events and (int(item[1])<0 or int(item[1])>=Balance.EXERCISE_COUNT or float(item[2])>Balance.max_weight(int(item[1])) or int(item[3])>2):
			continue
		result.append(item.duplicate())
	result.sort_custom(func(a,b): return float(a[0])<float(b[0]))
	return result
