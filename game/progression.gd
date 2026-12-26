extends RefCounted
const Balance = preload("res://training_balance.gd")
# Achievement targets are independent of equipment unlocks and training rewards.
# Node: [id, title, exercise, kg (total for bench), target, recommended prerequisites].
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
		["russiandip", "8 русских отжиманий", 36, 0, 8, ["dip"]],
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
		["frontpull", "3 подтягивания в переднем висе", 21, 0, 3, ["front10", "pull20w"]],
		["pbknees", "15 подъёмов коленей на брусьях", 35, 0, 15, ["dip"]],
		["pblsit", "Уголок на брусьях 12 с", 34, 0, 12, ["lsit", "dip"]]
	]]
]

# Interleave strength, endurance, grip, static control and explosive skills.
# All prerequisite nodes precede their dependents.
const PRIORITY = ["hang", "push", "pull", "dip", "bench", "lsit", "tuckfront", "tuckplanche", "pbknees", "hang30", "pull10", "dip10", "push40", "pullw", "muassist", "mukip", "mu", "bench80", "lsit15", "pblsit", "spin180", "advtuck", "handstand", "pushw", "dipw", "russiandip", "oneleg", "straddle", "front", "bench100", "spin360", "hang60", "pull25", "pull20w", "mu8", "muw", "lsit30", "lsitw", "front10", "push30w", "dip30w", "bench140", "front25", "planche", "frontw", "pull30w", "bench180", "lsit30w", "bench200", "mu30w", "front30w", "flag", "frontpull", "bench220", "muone"]

static func best(records: Dictionary, ex: int, kg: float) -> float:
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
		if ex >= 7 and Balance.max_weight(ex) <= 0.0 and recorded_kg != 0.0:
			continue
		var value: Variant = records[key]
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) <= 0.0:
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
