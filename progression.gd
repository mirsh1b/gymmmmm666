extends RefCounted
# Each node is [id, title, exercise, added kg, target, prerequisite IDs].
# Records are measured in clean reps (or seconds for static exercises).
const PATHS = [
	["ТЯГА", [
		["hang", "Вис 8 с", 9, 0.0, 8.0, []],
		["pull", "5 подтягиваний", 0, 0.0, 5.0, ["hang"]],
		["pull10", "10 подтягиваний", 0, 0.0, 10.0, ["pull"]],
		["pullw", "5 подтягиваний +10 кг", 0, 10.0, 5.0, ["pull"]],
		["mu", "Чистый выход силой", 2, 0.0, 1.0, ["pull", "dip"]],
		["muw", "Выход силой +10 кг", 2, 10.0, 1.0, ["mu", "pullw"]]
	]],
	["ЖИМ", [
		["push", "10 отжиманий", 1, 0.0, 10.0, []],
		["dip", "5 повторов на брусьях", 5, 0.0, 5.0, ["push"]],
		["dip10", "10 повторов на брусьях", 5, 0.0, 10.0, ["dip"]],
		["pushw", "10 отжиманий +10 кг", 1, 10.0, 10.0, ["push"]],
		["dipw", "5 повторов на брусьях +10 кг", 5, 10.0, 5.0, ["dip"]],
		["bench", "Жим 60 кг", 6, 60.0, 1.0, ["push"]],
		["bench100", "Жим 100 кг", 6, 100.0, 1.0, ["bench"]],
		["bench200", "Жим 200 кг", 6, 200.0, 1.0, ["bench100"]]
	]],
	["СТАТИКА И ТРЮКИ", [
		["lsit", "Уголок 5 с", 3, 0.0, 5.0, ["hang"]],
		["lsit15", "Уголок 15 с", 3, 0.0, 15.0, ["lsit"]],
		["front", "Передний вис 3 с", 4, 0.0, 3.0, ["lsit", "pull"]],
		["front10", "Передний вис 10 с", 4, 0.0, 10.0, ["front"]],
		["spin180", "180°", 7, 0.0, 1.0, ["pull"]],
		["spin360", "360°", 8, 0.0, 1.0, ["spin180", "mu"]]
	]]
]

static func best(records: Dictionary, ex: int, kg: float) -> float:
	var result := 0.0
	for key in records:
		var pieces := str(key).split(":")
		if pieces.size() < 2 or not pieces[0].is_valid_int() or not pieces[1].is_valid_int():
			continue
		if int(pieces[0]) != ex:
			continue
		var recorded_kg := float(int(pieces[1])) / 2.0
		# Bodyweight milestones require bodyweight records. A heavier lift
		# satisfies a weighted milestone at the same repetition count.
		if (kg == 0.0 and recorded_kg == 0.0) or (kg > 0.0 and recorded_kg >= kg):
			result = maxf(result, float(records[key]))
	return result

static func completed(records: Dictionary) -> Dictionary:
	var done := {}
	for path in PATHS:
		for node in path[1]:
			done[node[0]] = best(records, int(node[2]), float(node[3])) >= float(node[4])
	return done

static func recommended(records: Dictionary) -> String:
	var done := completed(records)
	# Guide the beginner toward a first clean muscle-up before optional
	# weighted or high-repetition milestones.
	var priority := ["hang", "push", "pull", "dip", "mu", "lsit", "front", "pull10", "dip10", "pullw", "pushw", "dipw", "bench", "spin180", "spin360", "lsit15", "front10", "muw", "bench100", "bench200"]
	for id in priority:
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
	return "Все цели освоены!"
