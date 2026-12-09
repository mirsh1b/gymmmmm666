extends RefCounted
# Simulation-only daily life. All decisions are made by NPCCrowd's world owner.
# Independent random streams keep each resident's routine stable across handoff.
const Train = preload("res://npc_training.gd")
const Origins = preload("res://npc_origins.gd")
const Social = preload("res://npc_social.gd")
const Book = preload("res://record_book.gd")
const SPORT = ["workout","gym"]
const CIVIL = ["peace_park","north_square","central_square","street"]
const GANG = ["west_gang","east_gang"]
const LABELS = {"stroll":"Гуляет","patrol":"Обходит квартал","stretch":"Растягивается","shadowbox":"Бой с тенью","coach":"Следит за техникой","spectate":"Наблюдает за подходом","lookaround":"Осматривается","chat_wait":"Ждёт собеседника","greet":"Здоровается","breathe":"Восстанавливает дыхание"}
const ROUTINES = {
	"workout":["stretch","chat","water","spectate","phone","stroll"],
	"gym":["water","stretch","spectate","chat","breathe","phone"],
	"boxing":["shadowbox","shadowbox","stretch","coach","shadowbox","water","chat"],
	"peace_park":["stroll","sit","chat","lookaround","sit","phone","stroll"],
	"north_square":["stroll","lookaround","chat","sit","phone","stroll"],
	"central_square":["chat","stroll","lookaround","chat","sit","phone"],
	"street":["stroll","lookaround","stroll","chat","phone"],
	"west_gang":["patrol","chat","lookaround","patrol","sit","phone"],
	"east_gang":["patrol","lookaround","chat","patrol","sit","phone"],
	"arena":["arena_watch","stroll","lookaround","sit","chat"]
}
static func home(p: Dictionary) -> String:
	return str(p.get("home","workout"))

static func training_regular(p: Dictionary) -> bool:
	return home(p) in SPORT

static func training_zone(zone: String) -> bool:
	return zone in SPORT

static func allows(kind: String,zone: String) -> bool:
	match kind:
		"shadowbox": return zone=="boxing"
		"warmup","stretch": return zone in SPORT or zone=="boxing"
		"coach","spectate": return zone in SPORT or zone=="boxing"
		"watch","invite": return zone in SPORT
		"patrol": return zone in GANG
		"arena_watch": return zone=="arena"
		_: return true

static func training_interval(p: Dictionary,l: Dictionary) -> float:
	var base:=330.0
	if home(p)=="boxing":
		base=240.0
	elif home(p) in GANG:
		base=360.0
	elif home(p)=="arena":
		base=540.0
	return base+roll(l)*150.0

static func temperament(p: Dictionary) -> int:
	# Quiet, outgoing, determined, relaxed; traits change behaviour, not stats.
	var name:=str(p.get("personality",""))
	if name in ["Молчаливый","Сдержанный","Осторожный","Хладнокровный"]:
		return 0
	if name in ["Разговорчивый","Общительный","Весёлый","Дружелюбный","Любопытный"]:
		return 1
	if name in ["Упорный","Амбициозный","Требовательный","Упрямый","Напористый","Самоуверенный","Суровый"]:
		return 2
	return 3 if name!="" else int(p.style)%4

static func leisure_count(p: Dictionary,l: Dictionary) -> int:
	if home(p) in CIVIL:
		return 2+(1 if roll(l)<0.40 else 0)
	if home(p) in GANG or home(p)=="arena":
		return 2
	if home(p)=="boxing":
		return 1+(1 if roll(l)<0.35 else 0)
	return 1

static func walk_speed(p: Dictionary,i: int,social: bool) -> float:
	var variation:=float((i*7)%9)*0.065
	var disposition:=temperament(p)
	var base: float=1.03 if social else 1.26
	if disposition==2:
		base+=0.13
	elif disposition==3:
		base-=0.07
	return base+variation

static func quota(p: Dictionary,i: int) -> int:
	var h := home(p)
	if h in CIVIL or h=="arena":
		return 1
	if h in GANG or h=="boxing":
		return 1+i%2
	return 2+i%2+(1 if temperament(p)==2 else 0)

static func migrate(a: Dictionary,i: int,p: Dictionary) -> void:
	if not a.get("life") is Dictionary:
		a.life={}
		a.visit_left=minf(float(a.get("visit_left",180.0)),95.0+float((i*37)%101))
	var l: Dictionary=a.life
	var ex:=int(a.get("ex",1))
	var record_key: String="%d:%d"%[ex,roundi(float(a.get("kg",0.0))*2.0)]
	if ex==0:
		record_key+=":"+str(int(a.get("grip",0)))
	var current_record: float=float(p.get("records",{}).get(record_key,0.0))
	var defaults := {"rng":(i+1)*7919+113,"attempts":quota(p,i) if i%3!=0 else 0,"breaks":0,"last_kind":"","last_partner":-1,"chat_turn":0,"chat_count":0,"notice_left":4.0+float(i%9)*1.3,"look_left":0.0,"look_role":"","elapsed":0.0,"observed":-1,"next_comment":0.0,"leisure_left":0,"record_before":current_record,"training_left":(100.0+float((i*37)%140)) if home(p)=="boxing" else 260.0+float((i*53)%180)}
	for key in defaults:
		if not l.has(key):
			l[key]=defaults[key]
	if not p.get("neighbors") is Dictionary:
		p.neighbors={}

static func roll(l: Dictionary) -> float:
	var state := maxi(1,int(l.rng))%2147483647
	state=(state*48271)%2147483647
	l.rng=maxi(1,state)
	return float(l.rng)/2147483647.0

static func choose(l: Dictionary,items: Array) -> Variant:
	return items[mini(items.size()-1,int(roll(l)*items.size()))]

static func fatigue(p: Dictionary) -> float:
	var value:=maxf(float(p.get("grip_fatigue",0.0)),float(p.get("power_fatigue",0.0)))
	for f in p.fatigue:
		value=maxf(value,float(f))
	return value

static func next_break(p: Dictionary,l: Dictionary,zone: String="") -> String:
	if fatigue(p)>50.0:
		return "breathe"
	var current:=home(p) if zone.is_empty() else zone
	var choices: Array=ROUTINES.get(current,ROUTINES.street).duplicate()
	if str(p.get("role","")).begins_with("Тренер") and current in SPORT:
		choices=["coach","spectate","chat","stretch","water"]
	elif str(p.get("role","")).begins_with("Тренер") and current=="boxing":
		choices=["coach","shadowbox","chat","stretch","water"]
	if temperament(p)==1:
		choices.append_array(["chat","chat"])
	elif temperament(p)==0:
		choices.erase("chat")
		choices.append("lookaround")
	var kind:=str(choose(l,choices))
	if kind==str(l.last_kind):
		while choices.has(kind):
			choices.erase(kind)
		if not choices.is_empty():
			kind=str(choose(l,choices))
	l.last_kind=kind
	l.breaks=int(l.breaks)+1
	return kind

static func duration(kind: String,l: Dictionary,p: Dictionary) -> float:
	var base:=float({"stroll":4.0,"patrol":5.0,"stretch":9.0,"shadowbox":15.0,"coach":13.0,"spectate":11.0,"lookaround":9.0,"chat":12.0,"phone":7.0,"water":5.0,"breathe":12.0,"greet":3.5,"sit":20.0,"arena_watch":16.0}.get(kind,6.0))
	var adjustment: float=1.0
	if temperament(p)==3:
		adjustment=1.20
	elif temperament(p)==2:
		adjustment=0.92
	return base*(0.78+roll(l)*0.55)*adjustment+minf(fatigue(p)*0.06,5.0)

static func rest_seconds(p: Dictionary,l: Dictionary) -> float:
	var home_delay:=12.0 if home(p) in CIVIL else 4.0 if home(p) in GANG else 0.0
	return 4.0+home_delay+roll(l)*4.0+minf(fatigue(p)*0.18,13.0)

static func familiar(p: Dictionary,other: int) -> int:
	return int(p.get("neighbors",{}).get(str(other),0))

static func remember(p: Dictionary,other: int) -> void:
	var memory: Dictionary=p.neighbors
	memory[str(other)]=mini(10000,familiar(p,other)+1)

static func match_score(p: Dictionary,other: Dictionary,l: Dictionary,j: int,distance: float) -> float:
	var score:=distance
	if home(p)==home(other):
		score-=0.5
	if str(p.get("faction",""))!="" and p.get("faction")==other.get("faction",""):
		score-=0.6
	if int(l.last_partner)==j:
		score+=3.0
	var rel: Dictionary=p.get("arena_relations",{}).get(str(j),{})
	return score-minf(float(familiar(p,j))*0.06,0.5)+float(rel.get("grudge",0.0))*0.08

static func greeting(p: Dictionary,relation: Dictionary,l: Dictionary) -> String:
	if fatigue(p)>55.0:
		return str(choose(l,["Привет. Перевожу дух.","Здорово! Сейчас немного отдохну."]))
	if float(relation.get("meetings",0))>0.0:
		return str(choose(l,["О, снова ты! Как прогресс?","Привет! Рад снова видеть.","Здорово! Сегодня тренируешься?"]))
	match home(p):
		"boxing": return str(choose(l,["Здорово! Работаешь над формой?","Привет. Заглядывай в клуб."]))
		"gym": return str(choose(l,["Привет! Сегодня силовая?","Здорово! Не забывай разминку."]))
		"west_gang","east_gang": return str(choose(l,["Здорово. Как дела?","Привет. Осваиваешься в районе?"]))
		_: return str(choose(l,["Привет!","Здорово! Как дела?","Хорошей тренировки!"]))

static func conversation(p: Dictionary,other: Dictionary,l: Dictionary,turn: int,known: bool=false) -> String:
	var name:=(Origins.nickname(other) if not Origins.nickname(other).is_empty() else str(other.name))
	var tired:=fatigue(p)
	if turn==0:
		if known:
			return str(choose(l,["%s, как сегодня форма?"%name,"%s, давно не виделись!"%name,"%s, как продвигается тренировка?"%name]))
		return str(choose(l,["%s, привет! Как дела?"%name,"%s, как тренировка?"%name,"%s, есть минутка?"%name]))
	if turn==1:
		if tired>42.0:
			return str(choose(l,["Сегодня тяжеловато. Надо восстановиться.","Руки забились, пока отдыхаю."]))
		if int(p.sets)>0:
			return "Неплохо. За всё время уже %d подходов."%int(p.sets)
		return str(choose(l,["Только разогреваюсь, посмотрим.","Пока набираю форму."]))
	if turn==2:
		var habit: String=Origins.habit(p)
		if not habit.is_empty() and habit.length()<=80:
			return habit
		if home(p)=="boxing":
			return str(choose(l,["Поработаю над движением и стойкой.","Сегодня хочу хорошо размяться."]))
		if home(p) in GANG:
			return str(choose(l,["После отдыха пройдусь по кварталу.","Давай потом увидимся на площадке."]))
		if home(p) in CIVIL:
			return str(choose(l,["Погуляю ещё немного и пойду на площадку.","Сегодня хорошо на улице."]))
		return "Моя цель — "+Social.goal_text(p)+"."
	return str(choose(l,["Удачи! До встречи.","Ладно, не буду отвлекать.","Давай, ещё увидимся."]))

static func observe_line(p: Dictionary,other: Dictionary,a: Dictionary,l: Dictionary) -> String:
	if str(a.phase) in ["failed","fall"]:
		return str(choose(l,["Всё нормально? Отдохни.","Не торопись, восстановись."]))
	var ex:=clampi(int(a.ex),0,Book.EXERCISES.size()-1)
	if str(p.get("role","")).begins_with("Тренер"):
		return str(choose(l,["%s, держи форму!"%(Origins.nickname(other) if not Origins.nickname(other).is_empty() else str(other.name)),"Контролируй движение, не спеши.","Хороший темп. Дыши ровно."]))
	if int(a.reps)>0:
		return "%s, уже %d! Держись."%[(Origins.nickname(other) if not Origins.nickname(other).is_empty() else str(other.name)),int(a.reps)]
	return str(choose(l,["%s — непростое упражнение."%str(Book.EXERCISES[ex]),"Интересно, как получится этот подход."]))
