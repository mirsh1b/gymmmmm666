extends RefCounted
## Personal voluntary circuit, for one running session only. Never persisted.
## Pure observer of actually settled ordinary sets. Weekly program uses the same canonical finish.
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
const Weekly=preload("res://core/personal_training_program.gd")
var weekly:=Weekly.new()
var weekly_save:Callable
var weekly_can_edit:Callable
var auto_start_action:Callable
var auto_stop_action:Callable
var auto_view_action:Callable
var weekly_advice_factory:Callable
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
	if active() or weekly.selected():return false
	for item in PROGRAMS:
		if item.id==id:
			selected=id
			completed.clear()
			return true
	return false

func cancel()->void:
	selected=""
	completed.clear()

func observe(ex:int,kg:float,reps:int,best_hold:float,credited_hold:float,grip:int=0,weekly_continuous:float=0.,failed:bool=false,scored:bool=false)->bool:
	if weekly.selected():return weekly.observe(ex,kg,reps,best_hold,weekly_continuous,grip,failed,scored)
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
	if weekly.selected():
		var v:=weekly.view()
		if v.phase=="active":return "Программа %s · %s · %d/%d"%[["A","B","C"][v.session],v.current.title,v.current.done_sets,v.current.sets]
		if v.phase=="between":return "Сессия завершена · Дневник [J]"
		return "Цикл завершён · Дневник [J]"
	if active():return "Круг %d/3 · %s"%[completed.size()+1,str(current().title)]
	if finished():return "Круг 3/3 завершён · Дневник [J]"
	return ""

# Private durable program; consensual changes are saved transactionally.
func bind_weekly_save(save:Callable,can_edit:Callable)->void:
	weekly_save=save
	weekly_can_edit=can_edit

func weekly_templates()->Array:return Weekly.templates()
func weekly_view()->Dictionary:return weekly.view()
func weekly_exercises()->Array[String]:
	var out:Array[String]=[]
	for name in Weekly.NAMES:out.append(str(name))
	return out
func weekly_load_options(ex:int)->Array[float]:return Weekly.load_options(ex)
func weekly_grip_options(ex:int)->Array[String]:
	var out:Array[String]=[]
	if ex>=0 and ex<Weekly.Balance.EXERCISE_COUNT:
		for name in (Weekly.GRIPS if ex==0 else ["Обычный"]):out.append(str(name))
	return out
func weekly_target_limits(ex:int)->Dictionary:return Weekly.target_limits(ex)
func weekly_validate_row(row:Variant)->bool:return not Weekly.clean_row(row).is_empty()
func weekly_snapshot()->Dictionary:return weekly.snapshot()
func restore_weekly(data:Variant)->void:weekly.restore(data)
func weekly_selected()->bool:return weekly.selected()
func weekly_attempt_active()->bool:return weekly.active()
func guidance_active()->bool:return active() or weekly.active()

func transact_weekly(action:Callable,starts:bool=false)->bool:
	if weekly_can_edit.is_valid() and not bool(weekly_can_edit.call()):return weekly.reject("Сначала выйдите со снаряда и закончите подход.")
	if starts and active():return weekly.reject("Сначала завершите или отмените быстрый круг.")
	var prior:=weekly.snapshot()
	var prior_quick:=selected
	var prior_done:=completed.duplicate(true)
	if not bool(action.call()):return false
	if starts:cancel()
	if weekly_save.is_valid() and not bool(weekly_save.call()):
		weekly.restore(prior)
		selected=prior_quick
		completed.assign(prior_done)
		return weekly.reject("Не удалось сохранить программу. Изменения отменены.")
	return true

func begin_week(id:String)->bool:return transact_weekly(weekly.begin.bind(id),true)
func begin_custom_week(days:Array)->bool:return transact_weekly(weekly.begin.bind("custom",days),true)
func begin_next_session()->bool:return transact_weekly(weekly.begin_next_session)
func begin_next_cycle(progress:bool=true)->bool:return transact_weekly(weekly.begin_next_cycle.bind(progress))
func restart_week()->bool:return transact_weekly(weekly.restart_week)
func cancel_week()->bool:return transact_weekly(weekly.cancel_week)

# Optional ephemeral driver is bound only by the actual game. No planner
# authority or save data is added by the adapter.
func bind_automation(start:Callable,stop:Callable,view:Callable)->void:
	auto_start_action=start
	auto_stop_action=stop
	auto_view_action=view
func auto_start()->bool:return bool(auto_start_action.call()) if auto_start_action.is_valid() else false
func auto_stop()->void:
	if auto_stop_action.is_valid():auto_stop_action.call()
func auto_view()->Dictionary:return auto_view_action.call() if auto_view_action.is_valid() else {}

# An optional read-only preview; never changes the current plan or invokes save.
func bind_weekly_advice(factory:Callable)->void:
	weekly_advice_factory=factory
func weekly_advice_available()->bool:return weekly_advice_factory.is_valid()
func weekly_advice_start(preset:String)->RefCounted:
	if not weekly_advice_available() or weekly.selected() or active():return null
	if weekly_can_edit.is_valid() and not bool(weekly_can_edit.call()):return null
	return weekly_advice_factory.call(preset) as RefCounted
