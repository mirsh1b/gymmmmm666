extends RefCounted
## Opt-in driver of the ordinary player controller. No score, rep, position,
## fatigue, nutrition, currency, occupancy, or save authority is duplicated.
const Route=preload("res://core/program_route.gd")
const Pace=preload("res://core/auto_pacing.gd")
const Rows=preload("res://core/personal_training_program.gd")
const Plates=preload("res://plate_load.gd")
const Iron=preload("res://free_weights.gd")
const Stations=preload("res://station_layout.gd")
const MAX_ROUTE_REPLANS=3
const MAX_SEARCH_SECONDS=120.0
const MAX_REST_SECONDS=20.0
const MAX_CONFIG_SECONDS=15.0
const MAX_SETTLE_SECONDS=4.0
const MAX_SET_SECONDS=900.0
var route:=Route.new()
var active:=false
var phase:="idle"
var detail:="Автоматическая тренировка не запущена."
var error:=""
var row:Dictionary={}
var cycle:=0
var day:=-1
var row_index:=-1
var set_index:=0
var prefix:=0
var station:=-1
var elapsed:=0.0
var set_elapsed:=0.0
var search_elapsed:=0.0
var next_check:=0.0
var route_replans:=0
var recovery_remount:=0
var avoid:Array=[]
var plate_goal:Array=[]
var loading_plates:=false
var settle_kind:="mark"
var last_units:=0.0
var stagnant:=0.0
var prior_height:=0.0
var prior_control:=false
var perform_tempo:=-1
var perform_percent:=-1
var current_dt:=1.0/60.0
var rest_limit:=0.0
var since_credit:=0.0

func view()->Dictionary:
	return {"active":active,"phase":phase,"detail":detail,"error":error,"day":day,"row":row_index,"set_index":set_index,"station":station,"elapsed":elapsed}

static func empty_intent()->Dictionary:
	return {"move":Vector2.ZERO,"e":false,"f":false,"effort":false,"shift":false}

func enter(next:String,message:String)->void:
	phase=next;detail=message;elapsed=0.0;next_check=0.0

func halt(kind:String,message:String,why:String="")->void:
	active=false;route.clear();station=-1;loading_plates=false;plate_goal.clear();prior_control=false
	error=why
	enter(kind,message)

func stop()->void:
	if active:halt("stopped","Автоматическая тренировка остановлена. Управление у вас.")

func blocked(message:String)->Dictionary:
	halt("blocked","Автоматическая тренировка приостановлена.",message)
	return empty_intent()

static func scored(g:Node)->bool:
	return g.sport_meet.locked() or g.sport_meet.meet.can_attempt() or (is_instance_valid(g.npc_crowd) and g.npc_crowd.duel_active())

static func context_blocker(g:Node,allow_journal:bool=false)->String:
	if not is_instance_valid(g) or not g.session_ready or g.returning_to_menu:return "Игровая сессия закрывается."
	if g.death_time>0.0 or g.slip_time>0.0 or g.collision_fall_time>=0.0:return "Падение или срыв хвата. Сначала восстановитесь."
	if g.watch_id>=0:return "Режим наблюдения."
	if scored(g):return "Соревнование доступно: выберите действие вручную."
	if is_instance_valid(g.npc_crowd) and not g.npc_invitation.offer.is_empty():return "Приглашение спортсмена: решите вручную."
	if is_instance_valid(g.online_connection) and (g.online_connection.reconnecting or not g.online_connection.ready_online):return "Соединение прервано. Возобновите вручную."
	if g.pause_interface_active():return "Открыта пауза. Возобновите автоматически только новым запуском."
	if g.modal_ui_open() and not (allow_journal and is_instance_valid(g.record_book) and g.record_book.visible):return "Открыто другое меню."
	if is_instance_valid(g.load_workbench) and g.load_workbench.visible:return "Открыто меню снаряда."
	if is_instance_valid(g.set_plan_panel) and g.set_plan_panel.editing_options():return "Открыты параметры текущего подхода."
	return ""

func start(g:Node)->bool:
	if active:return false
	var why:=context_blocker(g,true)
	var v:Dictionary=g.practice_circuit.weekly_view()
	if not why.is_empty():
		halt("blocked","Автоматическая тренировка не запущена.",why);return false
	if g.mounted or g.active or g.dismounting or g.set_plan.latched:
		halt("blocked","Автоматическая тренировка не запущена.","Сначала закончите текущий подход и выйдите со снаряда.");return false
	if not (is_instance_valid(g.record_book) and g.record_book.visible) and Route.manual_input(g):
		halt("blocked","Автоматическая тренировка не запущена.","Отпустите ручные кнопки перед запуском.");return false
	if v.phase!="active" or v.current.is_empty():
		halt("blocked","Автоматическая тренировка не запущена.","Выберите активную тренировку в личной программе.");return false
	active=true;error=""
	if not select_next(g):
		halt("blocked","Автоматическая тренировка не запущена.","Не найдена следующая действительная строка программы.");return false
	enter("queued","Закройте дневник, чтобы начать автоматически.")
	return true

func select_next(g:Node)->bool:
	var v:Dictionary=g.practice_circuit.weekly_view()
	if v.phase!="active" or v.current.is_empty():return false
	var r:Dictionary=v.current
	var raw:Dictionary={}
	for k in ["ex","kg","grip","target","sets"]:
		if not r.has(k):return false
		raw[k]=r[k]
	if not Rows.valid_row(raw):return false
	row=r.duplicate(true);cycle=int(v.cycle);day=int(r.day);row_index=int(r.row);set_index=int(r.done_sets)+1;prefix=int(v.done_sets)
	route.clear();station=-1;avoid=[];route_replans=0;search_elapsed=0.0;set_elapsed=0.0;recovery_remount=0
	loading_plates=false;plate_goal=[];settle_kind="mark";prior_control=false;last_units=0.0;stagnant=0.0;prior_height=0.0;since_credit=0.0;rest_limit=0.0
	return true

func same_prefix(g:Node)->bool:
	var v:Dictionary=g.practice_circuit.weekly_view()
	if v.phase!="active" or int(v.cycle)!=cycle or int(v.done_sets)!=prefix or v.current.is_empty():return false
	for k in ["day","row","ex","kg","grip","target","sets","done_sets"]:
		if v.current.get(k)!=row.get(k):return false
	return true

# Raw input always remains in the ordinary Game input path. Never mark it
# handled here: cancelling the runner gives the exact same event to the player.
func on_manual_event(g:Node,event:InputEvent)->void:
	if not active:return
	if phase=="queued" and is_instance_valid(g.record_book) and g.record_book.visible:return
	if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) or (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value)>.18) or (event is InputEventScreenTouch and event.pressed):
		stop()

# Called before any physics early-return (pause, menu, failure). No elapsed
# time, movement or training input can advance while a modal owns the game.
func guard(g:Node)->void:
	if not active:return
	var waiting:bool=phase=="queued" and is_instance_valid(g.record_book) and g.record_book.visible
	var why:=context_blocker(g,waiting)
	if not why.is_empty():blocked(why);return
	if g.failed or g.bench_failed:
		blocked("Фактический подход не удался. Завершите и отдохните вручную.");return
	if not waiting and (Route.manual_input(g) or g.set_plan.latched):stop();return
	if not waiting and phase!="settle" and not same_prefix(g):blocked("Текущий план изменился. Запустите заново.")

func owns_attempt()->bool:return active and phase in ["perform","settle"]

static func matching_station(g:Node,id:int)->bool:
	if not g.mounted or g.dismounting:return false
	if id<0:return int(g.station_id)==-1 and int(g.station)==1
	return int(g.station_id)==id and int(g.station)==Stations.family(int(g.exercise))

func actual_units(g:Node)->float:
	return float(g.weekly_continuous_hold) if bool(row.timed) else float(g.reps)

func current_profile(g:Node)->Dictionary:
	var profile:Dictionary=Pace.snapshot(g)
	profile.dt=current_dt
	return profile

func ready_for_route(g:Node)->Dictionary:
	var decision:Dictionary=Pace.rest_decision(current_profile(g),row)
	match str(decision.action):
		"begin":
			enter("seek","Ищем свободный подходящий снаряд.")
		"recover":
			if not g.resting:g.rest()
			if not g.resting:return blocked("Не удалось начать обычный отдых.")
			enter("recover","Восстановление мышц, хвата и взрывного резерва.")
			rest_limit=clampf(float(decision.get("max_rest",MAX_REST_SECONDS)),0.0,MAX_REST_SECONDS)
			next_check=minf(rest_limit,clampf(float(decision.get("check_seconds",1.0)),.15,2.0))
		_:return blocked(str(decision.get("reason","Указанная нагрузка сейчас недоступна.")))
	return empty_intent()

func replan(kind:String)->Dictionary:
	if station>=0:avoid.append(station)
	elif route.station==-1:avoid.append(route.target)
	route.clear();station=-1;route_replans+=1
	if route_replans>MAX_ROUTE_REPLANS or search_elapsed>=MAX_SEARCH_SECONDS:return blocked(kind)
	enter("seek","Ищем другое свободное место.")
	next_check=.5
	return empty_intent()

func plate_step(g:Node)->int:
	# Return 1 only when actual mounted weight equals prescription, 0 while a
	# canonical manual load action is pending, -1 on a physical mismatch.
	var ex:int=row.ex;var kg:float=row.kg
	if not Rows.legal_load(ex,kg):return -1
	if float(g.mass)==kg:return 1
	if ex in [6,22,23]:
		var options:Array=Iron.SCOTT_VALUES if ex==23 else Plates.VALUES
		var loaded:Array=g.scott_stack if ex==23 else (g.squat_stack if ex==22 else g.bench_stack)
		if not loading_plates:
			plate_goal=Iron.scott_for_weight(kg) if ex==23 else Plates.for_weight(kg)
			var total:float=Iron.scott_total(plate_goal) if ex==23 else Plates.total(plate_goal)
			if total!=kg:return -1
			loading_plates=true
		var prefix_ok:=loaded.size()<=plate_goal.size()
		if prefix_ok:
			for i in range(loaded.size()):
				if loaded[i]!=plate_goal[i]:prefix_ok=false;break
		if not prefix_ok:
			if loaded.is_empty():return -1
			g.edit_bench_plates(0)
			return 0 if (g.scott_stack if ex==23 else (g.squat_stack if ex==22 else g.bench_stack)).is_empty() else -1
		if loaded.size()>=plate_goal.size():return -1
		var value:float=plate_goal[loaded.size()]
		var index:=options.find(value)
		if index<0 or not is_instance_valid(g.bench_plate_select) or g.bench_plate_select.item_count!=options.size() or g.bench_plate_select.disabled:return -1
		if not (Iron.can_add_scott(loaded,value) if ex==23 else Plates.can_add(loaded,value)):return -1
		var n:=loaded.size()
		g.bench_plate_select.select(index)
		g.edit_bench_plates(1)
		var actual:Array=g.scott_stack if ex==23 else (g.squat_stack if ex==22 else g.bench_stack)
		return 0 if actual.size()==n+1 and actual[-1]==value else -1
	if not g.weight_available():return -1
	var before:float=g.mass
	g.change_weight(1 if kg>before else -1)
	return 0 if g.mass!=before and absf(float(g.mass)-kg)<absf(before-kg) else -1

func tick(g:Node,dt:float)->Dictionary:
	var out:=empty_intent()
	if not active:return out
	guard(g)
	if not active:return out
	if phase=="queued" and is_instance_valid(g.record_book) and g.record_book.visible:return out
	if not is_finite(dt) or dt<=0.0 or dt>.25:return blocked("Нестабильный шаг симуляции.")
	current_dt=dt
	elapsed+=dt;set_elapsed+=dt;next_check=maxf(0.0,next_check-dt)
	if set_elapsed>MAX_SET_SECONDS:return blocked("Подход занял слишком много игрового времени.")
	if phase in ["seek","approach"]:search_elapsed+=dt
	if phase!="settle" and not same_prefix(g):return blocked("Программа изменилась.")
	match phase:
		"queued":
			if g.mounted or g.active:return blocked("Сначала выйдите со снаряда.")
			return ready_for_route(g)
		"recover":
			if g.mounted or g.dismounting:return blocked("Отдых разрешён только без снаряда.")
			if not g.resting and g.max_fatigue()>.0001:return blocked("Обычный отдых прерван.")
			if elapsed>MAX_REST_SECONDS+current_dt:return blocked("Предел непрерывного отдыха достигнут. Проверьте состояние.")
			if next_check<=0.0 or elapsed>=rest_limit-.000001 or not g.resting:
				var decision:Dictionary=Pace.rest_decision(current_profile(g),row)
				if decision.action=="begin":
					if g.resting:g.rest()
					enter("seek","Резерв восстановлен. Ищем снаряд.")
				elif decision.action=="recover":
					if elapsed>=rest_limit-.000001:return blocked("После расчётного отдыха безопасный прогноз не подтверждает цель.")
					next_check=minf(maxf(0.0,rest_limit-elapsed),clampf(float(decision.get("check_seconds",1.0)),.15,2.0))
				else:return blocked(str(decision.get("reason","После отдыха цель недоступна.")))
		"seek":
			if g.mounted or g.active or g.dismounting:return blocked("Снаряд уже занят вами вручную.")
			if search_elapsed>MAX_SEARCH_SECONDS:return blocked("Нет доступного свободного снаряда.")
			if next_check>0.0:return out
			var result:Dictionary=route.plan(g,row,avoid)
			if not bool(result.ok):
				detail=str(result.error)
				next_check=2.0
				return out
			station=int(result.station)
			enter("approach","Идём к свободному снаряду." if station>=0 else "Идём к свободному месту для упражнения.")
		"approach":
			if search_elapsed>MAX_SEARCH_SECONDS:return blocked("Предел поиска свободного места достигнут.")
			var intent:Dictionary=route.intent(g,dt)
			if bool(intent.invalid):return replan(str(intent.error))
			if not bool(intent.arrived):
				out.move=intent.move
				return out
			var decision:Dictionary=Pace.rest_decision(current_profile(g),row)
			if decision.action!="begin":
				route.clear();station=-1
				return ready_for_route(g)
			# Actual E/F input edge is consumed by Game's unchanged interaction
			# branch; the route itself has not reserved or mounted anything.
			enter("mount","Занимаем выбранный снаряд.")
			if station<0:out.f=true
			else:out.e=true
			return out
		"mount":
			if elapsed>2.5:return replan("Не удалось занять выбранный снаряд.")
			if not g.mounted:return out
			if not matching_station(g,station):return blocked("Фактический снаряд не совпал с выбранным.")
			if g.mount_blend<1.0:return out
			enter("configure","Выставляем упражнение, физический вес и хват.")
		"configure":
			if not matching_station(g,station) or g.active:return blocked("Не удалось безопасно подготовить обычный подход.")
			if elapsed>MAX_CONFIG_SECONDS:return blocked("Не удалось выставить точный вес/хват.")
			if int(g.exercise)!=int(row.ex):
				if int(row.ex) not in g.station_options():return blocked("Упражнение недоступно на этом снаряде.")
				g.choose(int(row.ex))
				if int(g.exercise)!=int(row.ex):return blocked("Упражнение не переключилось.")
				return out
			if int(row.ex)==0 and int(g.grip)!=int(row.grip):
				var before:int=g.grip
				g.change_grip()
				if g.grip==before:return blocked("Хват не переключился.")
				return out
			var load_state:=plate_step(g)
			if load_state<0:return blocked("Точный физический вес недоступен.")
			if load_state==0:return out
			var possibility:Dictionary=Pace.forecast(current_profile(g),row)
			if not bool(possibility.ready):
				var recovery:Dictionary=Pace.rest_decision(current_profile(g),row)
				if recovery.action!="recover" or recovery_remount>=1:return blocked(str(recovery.get("reason","Резерв после подготовки ниже цели.")))
				recovery_remount+=1;settle_kind="recover"
				enter("settle","Освобождаем снаряд перед восстановлением.")
				out.e=true
				return out
			last_units=actual_units(g);prior_height=float(g.height);stagnant=0.0;prior_control=false;since_credit=0.0
			perform_tempo=int(g.set_plan.tempo);perform_percent=int(g.set_plan.explosive_percent)
			enter("perform","Выполняем запланированный подход.")
		"perform":
			if not matching_station(g,station):return blocked("Фактический подход прерван до завершения.")
			if int(g.set_plan.tempo)!=perform_tempo or int(g.set_plan.explosive_percent)!=perform_percent or g.set_plan.latched:return blocked("Параметры подхода изменены вручную.")
			if elapsed>minf(300.0,clampf(12.0*float(row.target)+30.0,45.0,650.0)):return blocked("Подход не уложился в предел времени.")
			var units:=actual_units(g)
			if units>last_units:since_credit=0.0
			else:since_credit+=dt
			if units>last_units or absf(float(g.height)-prior_height)>.001:stagnant=0.0
			else:stagnant+=dt
			last_units=units;prior_height=float(g.height)
			# Static ledger naturally advances only every 2+ seconds.
			if stagnant>24.0 or since_credit>30.0:return blocked("Нет нового реального зачёта подхода.")
			var intent:Dictionary=Pace.intent(g,row,dt)
			if bool(intent.abort):
				# Mere release is unsafe if the very next real grip tick will
				# fail even at zero effort. For this one pre-motion risk, use
				# a single ordinary E exit now. No target is awarded here.
				var immediate_exit:bool=bool(intent.get("must_exit",false)) and g.mounted and not g.dismounting and not g.failed and not g.bench_failed and not Route.manual_input(g)
				var denied:=blocked(str(intent.reason))
				if immediate_exit:denied.e=true
				return denied
			if bool(intent.settle):
				settle_kind="mark";enter("settle","Завершаем подход и освобождаем снаряд.")
				out.e=true
				return out
			out.effort=bool(intent.effort)
			out.shift=bool(intent.shift_edge) and not prior_control
			prior_control=bool(out.shift)
			return out
		"settle":
			if elapsed>MAX_SETTLE_SECONDS:return blocked("Снаряд не освобождён после обычного выхода.")
			if g.mounted or g.dismounting:return out
			var v:Dictionary=g.practice_circuit.weekly_view()
			if settle_kind=="recover":
				if int(v.done_sets)!=prefix or not same_prefix(g):return blocked("Неожиданно изменились результаты при выходе до подхода.")
				route.clear();station=-1
				return ready_for_route(g)
			if int(v.done_sets)!=prefix+1 or int(v.cycle)!=cycle:return blocked("Обычный завершённый подход не зачтён в точной строке программы.")
			if v.phase in ["between","complete"]:
				halt("done","Тренировка завершена. Все фактические подходы этой сессии зачтены.")
				return out
			if not select_next(g):return blocked("Следующая действительная строка отсутствует.")
			return ready_for_route(g)
		_:return blocked("Неизвестный этап автоматической тренировки.")
	return out
