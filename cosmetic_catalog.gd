extends RefCounted
const Progress = preload("res://progression.gd")
const CATEGORIES = ["Шорты / штаны", "Кроссовки", "Кепка", "Наушники"]
const ITEMS = [
	["Тёмные шорты", "Серые шорты", "Чёрные джоггеры", "Красные джоггеры"],
	["Графит", "Белые", "Бордовые", "Золотая серия"],
	["Без кепки", "Чёрная", "Белая", "Красная назад"],
	["Без наушников", "Чёрные", "Серебристые", "Бордовые"]
]
const REQUIREMENTS = [
	["", "", "", "dip30w"],
	["", "", "pull20w", "bench180"],
	["", "", "spin360", "mu8"],
	["", "", "front10", "planche"]
]
const COLORS = [
	[Color("#19232d"), Color("#757b80"), Color("#24272c"), Color("#83343b")],
	[Color("#323a43"), Color("#e8e8e2"), Color("#812f3c"), Color("#c1a05b")],
	[Color.WHITE, Color("#202328"), Color("#e1e2de"), Color("#8d3438")],
	[Color.WHITE, Color("#24272c"), Color("#bfc4c8"), Color("#8d3438")]
]

static func clean(value: Variant) -> Array:
	var result := [0,0,0,0]
	if not value is Array or value.size() != 4:
		return result
	for i in range(4):
		var v: Variant = value[i]
		if (v is int or v is float) and is_finite(float(v)) and float(v) == floorf(float(v)) and float(v) >= 0.0 and float(v) < 4.0:
			result[i] = int(v)
	return result

static func available(category: int, item: int, done: Dictionary) -> bool:
	if category < 0 or category >= 4 or item < 0 or item >= 4:
		return false
	var id: String = REQUIREMENTS[category][item]
	return id.is_empty() or bool(done.get(id,false))

static func condition(category: int, item: int) -> String:
	var id: String = REQUIREMENTS[category][item]
	if id.is_empty():
		return "Доступно сразу"
	for path in Progress.PATHS:
		for node in path[1]:
			if node[0] == id:
				return str(node[1])
	return "Достижение"

static func unlocked_outfit(value: Variant, records: Dictionary) -> Array:
	var result := clean(value)
	var done := Progress.completed(records)
	for i in range(4):
		if not available(i,int(result[i]),done):
			result[i] = 0
	return result

static func npc_outfit(profile: Dictionary) -> Array:
	var style := clampi(int(profile.get("style",0)),0,4)
	var result: Array = clean(profile.outfit) if profile.has("outfit") else [[0,1,0,0],[1,0,1,0],[2,1,0,1],[0,0,1,1],[2,0,0,1]][style].duplicate()
	var done := Progress.completed(profile.get("records",{}))
	for i in range(4):
		for item in range(3,1,-1):
			if not str(REQUIREMENTS[i][item]).is_empty() and available(i,item,done):
				result[i] = item
				break
	return result
