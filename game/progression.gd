extends RefCounted
const Balance = preload("res://training_balance.gd")
const Plates = preload("res://plate_load.gd")
const Iron = preload("res://free_weights.gd")
# Achievement targets are independent of equipment unlocks and training rewards.
# Node: [id, title, exercise, kg (total for barbells, per dumbbell, extra for bodyweight), target, recommended prerequisites].
# All targets describe a single clean set or a continuous clean hold.
# Prerequisites guide practice only: an actual qualifying record always counts.
const PATHS = [
	["ТЯГА", [
		["hang", "Вис 15 с", 9, 0, 15, []],
		["pull", "8 подтягиваний", 0, 0, 8, ["hang"]],
		["hang30", "Вис 30 с", 9, 0, 30, ["hang"]],
		["pull10", "15 подтягиваний", 0, 0, 15, ["pull"]],
		["pullw", "8 подтягиваний +10 кг", 0, 10, 8, ["pull"]],
		["mu", "3 выхода силой", 2, 0, 3, ["pull", "dip"]],
		["hang60", "Вис 60 с", 9, 0, 60, ["hang30"]],
		["pull25", "25 подтягиваний", 0, 0, 25, ["pull10"]],
		["pull20w", "8 подтягиваний +20 кг", 0, 20, 8, ["pullw"]],
		["mu8", "8 выходов силой", 2, 0, 8, ["mu"]],
		["muw", "5 выходов +10 кг", 2, 10, 5, ["mu", "pullw"]],
		["pull30w", "10 подтягиваний +30 кг", 0, 30, 10, ["pull20w"]],
		["mu30w", "5 выходов +30 кг", 2, 30, 5, ["muw", "pull30w"]],
		["muassist", "Выход через одну", 17, 0, 1, ["pull"]],
		["mukip", "3 выхода с раскачкой", 18, 0, 3, ["muassist"]],
		["muone", "Выход на одной руке", 19, 0, 1, ["mu8", "pull30w"]]
	]],
	["ЖИМ", [
		["push", "20 отжиманий", 1, 0, 20, []],
		["dip", "10 повторов на брусьях", 5, 0, 10, ["push"]],
		["bench", "Жим 60 кг × 5", 6, 60, 5, []],
		["push40", "40 отжиманий", 1, 0, 40, ["push"]],
		["dip10", "20 повторов на брусьях", 5, 0, 20, ["dip"]],
		["pushw", "20 отжиманий +10 кг", 1, 10, 20, ["push"]],
		["dipw", "10 повторов на брусьях +10 кг", 5, 10, 10, ["dip"]],
		["bench80", "Жим 80 кг × 5", 6, 80, 5, ["bench"]],
		["bench100", "Жим 100 кг × 5", 6, 100, 5, ["bench80"]],
		["push30w", "20 отжиманий +30 кг", 1, 30, 20, ["pushw"]],
		["dip30w", "12 повторов на брусьях +30 кг", 5, 30, 12, ["dipw", "dip10"]],
		["bench140", "Жим 140 кг × 5", 6, 140, 5, ["bench100"]],
		["bench180", "Жим 180 кг × 3", 6, 180, 3, ["bench140"]],
		["bench200", "Жим 200 кг × 3", 6, 200, 3, ["bench180"]],
		["bench220", "Жим 220 кг × 3", 6, 220, 3, ["bench200"]]
	]],
	["СТАТИКА И ТРЮКИ", [
		["lsit", "Уголок 10 с", 3, 0, 10, ["hang"]],
		["lsit15", "Уголок 20 с", 3, 0, 20, ["lsit"]],
		["spin180", "Чистый трюк 180°", 7, 0, 1, ["pull"]],
		["front", "Передний вис 8 с", 4, 0, 8, ["lsit", "pull", "straddle"]],
		["lsit30", "Уголок 30 с", 3, 0, 30, ["lsit15"]],
		["lsitw", "Уголок +10 кг / 15 с", 3, 10, 15, ["lsit15"]],
		["spin360", "Чистый трюк 360°", 8, 0, 1, ["spin180", "mu"]],
		["front10", "Передний вис 15 с", 4, 0, 15, ["front"]],
		["front25", "Передний вис 25 с", 4, 0, 25, ["front10"]],
		["frontw", "Передний вис +10 кг / 12 с", 4, 10, 12, ["front10"]],
		["lsit30w", "Уголок +30 кг / 20 с", 3, 30, 20, ["lsitw", "lsit30"]],
		["front30w", "Передний вис +30 кг / 15 с", 4, 30, 15, ["frontw", "front25"]],
		["tuckfront", "Вис в группировке 5 с", 10, 0, 5, []],
		["advtuck", "Продв. группировка 8 с", 11, 0, 8, ["tuckfront"]],
		["oneleg", "Вис: одна нога 8 с", 12, 0, 8, ["advtuck"]],
		["straddle", "Вис: ноги врозь 8 с", 13, 0, 8, ["oneleg"]],
		["tuckplanche", "Горизонт в группировке 5 с", 14, 0, 5, []],
		["handstand", "Стойка на руках 10 с", 16, 0, 10, ["tuckplanche"]],
		["planche", "Горизонт 8 с", 15, 0, 8, ["tuckplanche", "handstand"]],
		["flag", "Флажок 5 с", 20, 0, 5, ["straddle", "handstand"]],
		["frontpull", "3 подтягивания в переднем висе", 21, 0, 3, ["front10", "pull20w"]]
	]],
	["ЗАЛ", [
		["squat20", "Присед 20 кг × 3", 22, 20, 3, []],
		["squat60", "Присед 60 кг × 5", 22, 60, 5, ["squat20"]],
		["squat100", "Присед 100 кг × 5", 22, 100, 5, ["squat60"]],
		["squat140", "Присед 140 кг × 3", 22, 140, 3, ["squat100"]],
		["scott8", "Скотт 8 кг × 5", 23, 8, 5, []],
		["scott23", "Скотт 23 кг × 5", 23, 23, 5, ["scott8"]],
		["scott35_5", "Скотт 35,5 кг × 5", 23, 35.5, 5, ["scott23"]],
		["scott48", "Скотт 48 кг × 3", 23, 48, 3, ["scott35_5"]],
		["dbpress6", "Жим гантелей по 6 кг × 5", 24, 6, 5, []],
		["dbpress16", "Жим гантелей по 16 кг × 8", 24, 16, 8, ["dbpress6"]],
		["dbpress24", "Жим гантелей по 24 кг × 8", 24, 24, 8, ["dbpress16"]],
		["dbpress32", "Жим гантелей по 32 кг × 5", 24, 32, 5, ["dbpress24"]],
		["dbrow6", "Тяга гантелей по 6 кг × 5", 25, 6, 5, []],
		["dbrow18", "Тяга гантелей по 18 кг × 8", 25, 18, 8, ["dbrow6"]],
		["dbrow28", "Тяга гантелей по 28 кг × 8", 25, 28, 8, ["dbrow18"]],
		["dbrow36", "Тяга гантелей по 36 кг × 5", 25, 36, 5, ["dbrow28"]],
		["dbraise2", "Разведение гантелей по 2 кг × 5", 26, 2, 5, []],
		["dbraise8", "Разведение гантелей по 8 кг × 8", 26, 8, 8, ["dbraise2"]],
		["dbraise12", "Разведение гантелей по 12 кг × 8", 26, 12, 8, ["dbraise8"]],
		["dbraise18", "Разведение гантелей по 18 кг × 5", 26, 18, 5, ["dbraise12"]],
		["dbtriceps6", "Разгибание с гантелью 6 кг × 5", 27, 6, 5, []],
		["dbtriceps12", "Разгибание с гантелью 12 кг × 8", 27, 12, 8, ["dbtriceps6"]],
		["dbtriceps20", "Разгибание с гантелью 20 кг × 8", 27, 20, 8, ["dbtriceps12"]],
		["dbtriceps28", "Разгибание с гантелью 28 кг × 5", 27, 28, 5, ["dbtriceps20"]]
	]],
	["КОЛЬЦА", [
		["ringpull3", "3 подтягивания на кольцах", 28, 0, 3, ["hang"]],
		["ringpull8", "8 подтягиваний на кольцах", 28, 0, 8, ["ringpull3"]],
		["ringpullw5", "Кольца: 3 подтягивания +5 кг", 29, 5, 3, ["ringpull3"]],
		["ringpullw15", "Кольца: 5 подтягиваний +15 кг", 29, 15, 5, ["ringpullw5", "ringpull8"]],
		["ringmu1", "Строгий выход на кольцах", 30, 0, 1, ["ringpull8", "ringdip3"]],
		["ringmu3", "3 строгих выхода на кольцах", 30, 0, 3, ["ringmu1"]],
		["ringkip1", "Выход на кольцах с раскачкой", 31, 0, 1, ["ringpull3", "ringsupport5"]],
		["ringkip3", "3 выхода на кольцах с раскачкой", 31, 0, 3, ["ringkip1"]],
		["ringdip3", "3 отжимания на кольцах", 32, 0, 3, ["ringsupport5"]],
		["ringdip8", "8 отжиманий на кольцах", 32, 0, 8, ["ringdip3"]],
		["ringsupport5", "Упор на кольцах 5 с", 33, 0, 5, []],
		["ringsupport15", "Упор на кольцах 15 с", 33, 0, 15, ["ringsupport5"]]
	]]
]

# Interleave strength, endurance, grip, static control and explosive skills.
# All prerequisite nodes precede their dependents.
const PRIORITY = ["hang", "push", "pull", "dip", "bench", "lsit", "tuckfront", "tuckplanche", "squat20", "scott8", "dbpress6", "dbrow6", "dbraise2", "dbtriceps6", "ringsupport5", "ringpull3", "hang30", "pull10", "dip10", "push40", "pullw", "muassist", "mukip", "mu", "ringdip3", "ringkip1", "ringpullw5", "bench80", "lsit15", "spin180", "advtuck", "handstand", "pushw", "dipw", "oneleg", "straddle", "front", "bench100", "squat60", "scott23", "dbpress16", "dbrow18", "dbraise8", "dbtriceps12", "ringpull8", "ringsupport15", "ringdip8", "spin360", "hang60", "pull25", "pull20w", "mu8", "muw", "ringmu1", "ringkip3", "ringpullw15", "lsit30", "lsitw", "front10", "push30w", "dip30w", "bench140", "front25", "planche", "frontw", "pull30w", "bench180", "lsit30w", "bench200", "mu30w", "front30w", "flag", "frontpull", "bench220", "muone", "ringmu3", "squat100", "scott35_5", "dbpress24", "dbrow28", "dbraise12", "dbtriceps20", "squat140", "scott48", "dbpress32", "dbrow36", "dbraise18", "dbtriceps28"]

# Only the equipment added after the original 22 exercises uses this stricter
# catalogue validator. Legacy exercises keep their established record semantics.
static func valid_new_load(ex: int, kg: float) -> bool:
	if not is_finite(kg) or ex < 22 or ex >= Balance.EXERCISE_COUNT:
		return false
	match ex:
		22:
			return Plates.representable(kg)
		23:
			return Iron.scott_representable(kg)
		24, 25, 26, 27:
			return Iron.DB_LOADS.has(kg)
		29:
			return kg >= 2.5 and kg <= Balance.max_weight(ex) and is_equal_approx(kg / 2.5, roundf(kg / 2.5))
		_:
			return kg == 0.0

# Dynamic records count whole clean repetitions. Timed support starts at the
# same credited two-second minimum as the actual production hold controller.
static func valid_new_value(ex: int, value: float) -> bool:
	return is_finite(value) and (value >= 2.0 if ex == 33 else value > 0.0 and value == floorf(value))

static func best(records: Dictionary, ex: int, kg: float) -> float:
	if ex >= 22 and not valid_new_load(ex, kg):
		return 0.0
	var result := 0.0
	for key in records:
		var pieces := str(key).split(":")
		if pieces.size() < 2 or pieces.size() > 3 or not pieces[0].is_valid_int() or not pieces[1].is_valid_int():
			continue
		if int(pieces[0]) != ex:
			continue
		if pieces.size() == 3 and (ex != 0 or not pieces[2].is_valid_int() or int(pieces[2]) < 0 or int(pieces[2]) > 2):
			continue
		var recorded_kg := float(int(pieces[1])) / 2.0
		# Ignore impossible loads; legacy two-part keys remain supported.
		if recorded_kg < 0.0 or recorded_kg > Balance.max_weight(ex):
			continue
		if ex == 6 and recorded_kg < 20.0:
			continue
		if ex >= 22 and not valid_new_load(ex, recorded_kg):
			continue
		if ex >= 7 and ex < 22 and recorded_kg != 0.0:
			continue
		var value: Variant = records[key]
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) <= 0.0:
			continue
		if ex >= 22 and not valid_new_value(ex, float(value)):
			continue
		# A heavier set can satisfy a weighted goal, but never a bodyweight goal.
		if (kg == 0.0 and recorded_kg == 0.0) or (kg > 0.0 and recorded_kg >= kg):
			result = maxf(result, float(value))
	return result

static func completed(records: Dictionary) -> Dictionary:
	var done := {}
	for path in PATHS:
		for node in path[1]:
			done[node[0]] = best(records, int(node[2]), float(node[3])) >= float(node[4])
	return done

static func recommended(records: Dictionary) -> String:
	var done := completed(records)
	for id in PRIORITY:
		for path in PATHS:
			for node in path[1]:
				if node[0] != id or done[id]:
					continue
				var ready := true
				for dep in node[5]:
					if not done.get(dep, false):
						ready = false
				if ready:
					return str(node[1])
	return "Все достижения выполнены!"
