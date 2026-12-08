extends RefCounted
const Progress = preload("res://progression.gd")
const CATEGORIES = ["Шорты / штаны", "Кроссовки", "Кепка", "Наушники"]
const ITEMS = [
	["Тёмные шорты", "Серые шорты", "Чёрные джоггеры", "Красные джоггеры", "Синие шорты · полосы", "Оливковые шорты", "Белые шорты · кант", "Графитовые штаны · полосы", "Синие тайтсы", "Чёрно-золотые джоггеры"],
	["Графит", "Белые", "Бордовые", "Золотая серия", "Чёрно-белые", "Синие раннеры", "Оливковые трейл", "Красно-белые", "Ледяные", "Чёрно-золотые"],
	["Без кепки", "Чёрная", "Белая", "Красная назад", "Шапка бини", "Спортивная повязка", "Белый козырёк", "Панама", "Оливковая кепка", "Кепка чемпиона"],
	["Без наушников", "Чёрные", "Серебристые", "Бордовые", "Белые вкладыши", "Чёрные вкладыши", "Синие вкладыши", "Оливковые накладные", "Белые накладные", "Чёрно-золотые"]
]
const REQUIREMENTS = [
	["", "", "", "dip30w", "", "", "push40", "pull25", "handstand", "bench200"],
	["", "", "pull20w", "bench180", "", "", "hang30", "dip10", "front", "bench220"],
	["", "", "spin360", "mu8", "", "", "spin180", "lsit15", "", "muone"],
	["", "", "front10", "planche", "", "", "hang60", "", "", "flag"]
]
const COLORS = [
	[Color("#19232d"), Color("#757b80"), Color("#24272c"), Color("#83343b"), Color("#253d70"), Color("#626a42"), Color("#deded5"), Color("#393e47"), Color("#273450"), Color("#242126")],
	[Color("#323a43"), Color("#e8e8e2"), Color("#812f3c"), Color("#c1a05b"), Color("#14161b"), Color("#354c83"), Color("#687252"), Color("#a03739"), Color("#abc9da"), Color("#252328")],
	[Color("#ffffff"), Color("#202328"), Color("#e1e2de"), Color("#8d3438"), Color("#343942"), Color("#2a3038"), Color("#e6e5dc"), Color("#716a52"), Color("#65704b"), Color("#222329")],
	[Color("#ffffff"), Color("#24272c"), Color("#bfc4c8"), Color("#8d3438"), Color("#e8e8e5"), Color("#272a30"), Color("#506ca3"), Color("#687250"), Color("#e0e0df"), Color("#272429")]
]
# Stable item IDs: old slots retain indices 0..3.
const LONG_BOTTOMS = [2,3,7,8,9]
const BOTTOM_PATTERNS = [0,0,0,0,1,2,3,1,4,5]
const SHOE_PATTERNS = [0,0,1,5,2,3,4,2,3,5]
const CAP_HAIR_HIDDEN = [1,2,3,4,7,8,9]

static func item_count(category: int) -> int:
	return ITEMS[category].size() if category>=0 and category<ITEMS.size() else 0

static func clean(value: Variant) -> Array:
	var result := [0,0,0,0]
	if not value is Array or value.size() != ITEMS.size():
		return result
	for i in range(ITEMS.size()):
		var v: Variant = value[i]
		if (v is int or v is float) and is_finite(float(v)) and float(v) == floorf(float(v)) and float(v) >= 0.0 and float(v) < item_count(i):
			result[i] = int(v)
	return result

static func available(category: int, item: int, done: Dictionary) -> bool:
	if category<0 or category>=ITEMS.size() or item<0 or item>=item_count(category):
		return false
	var id: String = REQUIREMENTS[category][item]
	return id.is_empty() or bool(done.get(id,false))

static func condition(category: int, item: int) -> String:
	if category<0 or category>=ITEMS.size() or item<0 or item>=item_count(category):
		return "Недоступно"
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
	for i in range(ITEMS.size()):
		if not available(i,int(result[i]),done):
			result[i] = 0
	return result

static func npc_outfit(profile: Dictionary) -> Array:
	var style := clampi(int(profile.get("style",0)),0,4)
	var result: Array = clean(profile.outfit) if profile.has("outfit") else [[0,1,0,0],[4,5,5,4],[2,4,4,1],[5,4,8,7],[2,5,1,5]][style].duplicate()
	var done := Progress.completed(profile.get("records",{}))
	for i in range(ITEMS.size()):
		for item in range(item_count(i)-1,1,-1):
			if not str(REQUIREMENTS[i][item]).is_empty() and available(i,item,done):
				result[i] = item
				break
	return result
