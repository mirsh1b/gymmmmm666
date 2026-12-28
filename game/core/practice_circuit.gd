extends RefCounted
## Personal voluntary circuit, for one running session only. Never persisted.
## Pure observer of actually settled ordinary sets; no rewards or gameplay writes.
const PROGRAMS=[
	{"id":"starter","title":"Первый круг","detail":"Базовая практика на площадке и в зале.","steps":[
		{"ex":9,"kg":0.0,"target":6.0,"timed":true,"title":"Вис 6 с"},
		{"ex":1,"kg":0.0,"target":3.0,"timed":false,"title":"3 отжимания"},
		{"ex":22,"kg":20.0,"target":3.0,"timed":false,"title":"Присед 20 кг × 3"}
	]},
	{"id":"gym","title":"Зал","detail":"Гриф и гантели: указанный вес — за один снаряд.","steps":[
		{"ex":23,"kg":8.0,"target":5.0,"timed":false,"title":"Скотт 8 кг × 5"},
		{"ex":24,"kg":6.0,"target":5.0,"timed":false,"title":"Жим гантелей по 6 кг × 5"},
		{"ex":25,"kg":6.0,"target":5.0,"timed":false,"title":"Тяга гантелей по 6 кг × 5"}
	]},
	{"id":"rings","title":"Кольца · сложный","detail":"Когда хватает силы и устойчивости. Можно отменить в любой момент.","steps":[
		{"ex":33,"kg":0.0,"target":6.0,"timed":true,"title":"Упор на кольцах 6 с"},
		{"ex":28,"kg":0.0,"target":1.0,"timed":false,"title":"1 подтягивание на кольцах"},
		{"ex":32,"kg":0.0,"target":1.0,"timed":false,"title":"1 отжимание на кольцах"}
	]}
]
var selected:String=""
var completed:Array[Dictionary]=[]

func program()->Dictionary:
	for item in PROGRAMS:
		if item.id==selected:return item
	return {}

func active()->bool:
	var item:=program()
	return not item.is_empty() and completed.size()<item.steps.size()

func finished()->bool:
	var item:=program()
	return not item.is_empty() and completed.size()==item.steps.size()

func current()->Dictionary:
	return program().steps[completed.size()] if active() else {}

func begin(id:String)->bool:
	if active():return false
	for item in PROGRAMS:
		if item.id==id:
			selected=id
			completed.clear()
			return true
	return false

func cancel()->void:
	selected=""
	completed.clear()

func observe(ex:int,kg:float,reps:int,best_hold:float,credited_hold:float)->bool:
	var step:=current()
	if step.is_empty() or ex!=int(step.ex) or not is_finite(kg) or kg!=float(step.kg):return false
	var units:float=float(reps)
	if bool(step.timed):
		if not is_finite(best_hold) or not is_finite(credited_hold):return false
		# Timed targets are exact two-second ledger multiples. Do not count
		# an uncredited tail, a broken/short hold, or accumulated idle time.
		units=minf(best_hold,credited_hold)
	if units<float(step.target):return false
	# The canonical finish-set caller is inside g.active, before reset;
	# the next required exercise is distinct, so repeating it cannot
	# advance a second step. Nothing is paid or granted here.
	completed.append({"ex":ex,"kg":kg,"units":units,"timed":bool(step.timed)})
	return true

func field_caption()->String:
	if active():return "Круг %d/3 · %s"%[completed.size()+1,str(current().title)]
	if finished():return "Круг 3/3 завершён · Дневник [J]"
	return ""
