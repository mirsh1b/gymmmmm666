extends RefCounted
const Train = preload("res://npc_training.gd")
const Origins = preload("res://npc_origins.gd")
const Progress = preload("res://progression.gd")
const Book = preload("res://record_book.gd")
const CHARACTERS = ["Скромный и любознательный","Азартный и уверенный","Спокойный и методичный","Дисциплинированный и общительный","Дружелюбный и соревновательный"]
const HABITS = ["Разминка и наблюдение за старшими","Сложные элементы и короткий отдых","Долгий отдых после тяжёлых подходов","Вода, телефон и объёмные тренировки","Общение и совместные тренировки"]
const ACTIVITIES = ["warmup","water","phone","sit","chat","watch","wait","invite"]
const LABELS = {"player_chat":"Разговаривает с игроком","warmup":"Разминается","water":"Пьёт воду","phone":"Смотрит телефон","sit":"Отдыхает на лавочке","chat":"Общается","watch":"Смотрит подход","wait":"Ждёт снаряд","invite":"Предлагает соревнование","away":"Ушёл домой","arrive":"Приходит во двор","leave":"Уходит домой"}
const GOALS = [[[0,0,8],[9,0,30],[17,0,1]],[[17,0,3],[2,0,5],[4,0,10],[7,0,1],[8,0,1],[21,0,3],[19,0,1]],[[6,80,1],[6,100,1],[6,140,1],[6,180,1],[6,220,1]],[[1,0,25],[5,0,15],[6,80,5],[14,0,10],[15,0,5]],[[0,0,10],[2,0,3],[4,0,5],[6,100,1],[20,0,5],[21,0,3]]]
const SUPPORT = {0:[0,9],2:[0,17,5],4:[10,11,12,13,0,3],6:[6,5,1],7:[0,9,7],8:[0,7,9],14:[1,14,16],15:[14,16,5],17:[0,5],19:[0,2,9],20:[0,16,3],21:[4,13,0]}
static func migrate(p: Dictionary) -> void:
	if not p.get("relations") is Dictionary:
		p.relations={}
	for key in ["solo","host","guest"]:
		var rel: Variant=p.relations.get(key,{})
		if not rel is Dictionary:
			rel={}
		for field in ["trust","respect","rivalry","meetings","wins","losses","draws","shared"]:
			rel[field]=clampf(float(rel.get(field,0.0)),0.0,100.0 if field in ["trust","respect","rivalry"] else 100000.0)
		p.relations[key]=rel
	if not p.has("visits"):
		p.visits=0
	if not p.has("goal_cursor"):
		p.goal_cursor=0

static func relationship(p: Dictionary,role: String) -> Dictionary:
	migrate(p)
	return p.relations.get(role,p.relations["solo"])

static func goal(p: Dictionary) -> Array:
	var goals: Array=Origins.goals(p)
	if goals.is_empty():
		goals=GOALS[int(p.style)]
	for item in goals:
		if Progress.best(p.records,int(item[0]),float(item[1]))<float(item[2]):
			return item
	var last: Array=goals[-1]
	var best: float=Progress.best(p.records,int(last[0]),float(last[1]))
	return [last[0],last[1],maxf(float(last[2]),floorf(best)+1.0)]

static func goal_text(p: Dictionary) -> String:
	var item: Array=goal(p)
	var ex: int=int(item[0])
	var best: float=Progress.best(p.records,ex,float(item[1]))
	var unit: String="с" if Train.is_hold(ex) else "повт."
	return "%s%s: %.1f / %.1f %s" % [Book.EXERCISES[ex]," · %.1f кг" % float(item[1]) if float(item[1])>0.0 else "",best,float(item[2]),unit]

static func planned_exercise(p: Dictionary) -> int:
	var item: Array=goal(p)
	var ex: int=int(item[0])
	p.goal_cursor=int(p.get("goal_cursor",0))+1
	if int(p.goal_cursor)%3!=0:
		return Train.next_exercise(p)
	if Train.can_train(p,ex,float(item[1])):
		return ex
	var options: Array=SUPPORT.get(ex,[ex,0,1])
	for i in range(options.size()):
		var candidate: int=int(options[(i+int(p.goal_cursor)/3)%options.size()])
		if Train.can_train(p,candidate,20.0 if candidate==6 else 0.0):
			return candidate
	return Train.next_exercise(p)

static func activity_label(kind: String) -> String:
	if kind=="argument":
		return "Выясняет отношения"
	if kind=="arena_prepare":
		return "Идёт на бой / ждёт соперника"
	const EXTRA = {"stroll":"Гуляет","patrol":"Обходит квартал","stretch":"Растягивается","shadowbox":"Бой с тенью","coach":"Следит за техникой","spectate":"Наблюдает за подходом","lookaround":"Осматривается","chat_wait":"Ждёт собеседника","greet":"Здоровается","breathe":"Восстанавливает дыхание","arena_watch":"Наблюдает за ареной"}
	return str(LABELS.get(kind,EXTRA.get(kind,"Отдыхает")))

static func apply_event(p: Dictionary,role: String,kind: String,ex: int=0,kg: float=0.0,grip: int=0,value: float=0.0) -> String:
	var rel: Dictionary=relationship(p,role)
	var style: int=int(p.style)
	match kind:
		"hello":
			rel.meetings+=1
			rel.trust=minf(100.0,float(rel.trust)+1.0)
			return "Снова привет!" if float(rel.meetings)>1.0 else "Привет! Рад познакомиться."
		"record":
			var key: String="%d:%d" % [ex,roundi(kg*2.0)]
			if ex==0:
				key+=":"+str(grip)
			var own: float=float(p.records.get(key,0.0))
			rel.respect=minf(100.0,float(rel.respect)+2.0)
			if own>0.0 and value>own:
				rel.rivalry=minf(100.0,float(rel.rivalry)+4.0)
				return "Ого, ты обошёл мой результат! Надо реванш." if style in [1,4] else "Сильный результат. Поздравляю!"
			return ["Круто! Я тоже так хочу.","Хороший подход!","Уважаю. Чистая работа.","Вот это прогресс!","Красавчик, новый рекорд!"][style]
		"fall":
			rel.trust=minf(100.0,float(rel.trust)+0.5)
			return "Всё нормально? Не спеши, отдохни."
		"win","loss","draw","shared":
			rel.shared+=1
			rel.trust=minf(100.0,float(rel.trust)+3.0)
			if kind=="win":
				rel.wins+=1
				rel.respect=minf(100.0,float(rel.respect)+5.0)
				rel.rivalry=minf(100.0,float(rel.rivalry)+5.0)
				return "Хорошая победа. В следующий раз реванш!"
			if kind=="loss":
				rel.losses+=1
				return "Неплохая попытка. Ещё потренируемся!"
			if kind=="draw":
				rel.draws+=1
				return "Ровно! Отличная тренировка."
			return "Хорошо потренировались вместе."
	return ""
