extends RefCounted
## Separate opt-in automatic workout screen; all movement and credit remain in
## the bound PracticeCircuit executor. This view only reads and invokes the
## approved Start/Stop callbacks, never any station, economy or set state.
const Guide=preload("res://ui/walking_guidance.gd")
const Layout=preload("res://station_layout.gd")
const PHASES={
	"idle":"Ручное управление",
	"queued":"Ожидание закрытия дневника",
	"recover":"Восстановление",
	"seek":"Поиск свободного снаряда",
	"approach":"Подход к снаряду",
	"mount":"Занятие снаряда",
	"configure":"Подготовка веса и хвата",
	"perform":"Выполнение подхода",
	"settle":"Завершение подхода",
	"next":"Следующее упражнение",
	"done":"Тренировка завершена",
	"stopped":"Авто остановлено",
	"blocked":"Авто приостановлено"
}

static func snapshot(book:Node)->Dictionary:
	if not is_instance_valid(book.practice_circuit):return {}
	var circuit:RefCounted=book.practice_circuit
	if not circuit.has_method("auto_view") or not circuit.has_method("auto_start") or not circuit.has_method("auto_stop"):return {}
	var raw:Variant=circuit.auto_view()
	# The unbound adapter deliberately returns an empty dictionary. Never
	# advertise automation in the manual-only build or standalone diary.
	return raw if raw is Dictionary and not raw.is_empty() else {}

static func control(book:Node,name:String)->Control:
	return book.list.find_child(name,true,false) as Control

static func focus(book:Node,name:String)->void:
	var c:Control=control(book,name)
	if not is_instance_valid(c) or c.focus_mode!=Control.FOCUS_ALL:c=control(book,"AutoBack")
	if not is_instance_valid(c) or c.focus_mode!=Control.FOCUS_ALL:c=control(book,"ProgramSession")
	if is_instance_valid(c) and c.focus_mode==Control.FOCUS_ALL:c.call_deferred("grab_focus")

static func redraw(book:Node,name:String,reset:bool=false)->void:
	book.render_rows(reset)
	focus(book,name)

static func open(book:Node)->void:
	if snapshot(book).is_empty():return
	book.weekly_auto_menu=true
	book.weekly_confirm=""
	if book.page!=book.PROGRAM:
		book.select_page(book.PROGRAM)
		focus(book,"AutoBack")
	else:redraw(book,"AutoBack",true)

static func close(book:Node)->void:
	book.weekly_auto_menu=false;book.weekly_auto_stamp=""
	redraw(book,"ProgramAutoOpen",true)

static func action(book:Node,parent:Node,name:String,title:String,callback:Callable,primary:bool=false)->Button:
	var b:Button=book.action(parent,title,callback,primary)
	b.name=name;b.accessibility_name=title;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return b

static func begin(book:Node)->void:
	var auto:Dictionary=snapshot(book)
	var plan:Dictionary=book.practice_circuit.weekly_view()
	if auto.is_empty() or bool(auto.get("active",false)) or str(plan.phase)!="active":return
	var ok:bool=book.practice_circuit.auto_start()
	redraw(book,"AutoExitJournal" if ok else "AutoStart")

static func stop(book:Node)->void:
	var state:Dictionary=snapshot(book)
	if state.is_empty() or not bool(state.get("active",false)):return
	book.practice_circuit.auto_stop()
	redraw(book,"AutoStart")

static func phase_text(state:Dictionary)->String:
	var phase:String=str(state.get("phase",""))
	return str(PHASES.get(phase,str(state.get("detail","Состояние не определено"))))

static func elapsed_caption(state:Dictionary)->String:
	var value:Variant=state.get("elapsed",null)
	if not bool(state.get("active",false)) or not (value is int or value is float) or not is_finite(float(value)) or float(value)<0.:return ""
	return "В текущей фазе: %.1f с игрового времени"%float(value)

static func bind_text(book:Node,parent:Node,name:String,value:String,size:int,color:String)->Label:
	var label:Label=book.text_label(parent,value,size,color)
	label.name=name;label.visible=not value.is_empty()
	return label

static func body(book:Node,parent:Node,plan:Dictionary,state:Dictionary)->void:
	var active:bool=bool(state.get("active",false))
	var phase:String=str(state.get("phase",""))
	var box:VBoxContainer=book.card(parent)
	box.name="AutoStatusCard"
	bind_text(book,box,"AutoMode","Автоматическое выполнение" if active else "Ручной режим",23,book.GOLD)
	bind_text(book,box,"AutoStatus",phase_text(state),21,book.PAPER)
	bind_text(book,box,"AutoDetail",str(state.get("detail","")),18,book.MUTED)
	bind_text(book,box,"AutoError",str(state.get("error","")),18,"#efb6a2")
	bind_text(book,box,"AutoElapsed",elapsed_caption(state),17,book.MUTED)
	var station:int=int(state.get("station",-1))
	if Layout.station_type(station)>=0:
		bind_text(book,box,"AutoStation","Назначенный снаряд: "+Guide.station_name(station),18,book.PAPER)
	var d:int=int(state.get("day",-1));var row:int=int(state.get("row",-1));var set_index:int=int(state.get("set_index",0))
	var days:Array=plan.get("days",[])
	if active and d>=0 and d<days.size() and row>=0 and row<days[d].rows.size():
		var target:Dictionary=days[d].rows[row]
		bind_text(book,box,"AutoExecutorTarget","Цель исполнителя: %s · подход %d из %d"%[str(book.EXERCISES[int(target.ex)]),set_index,int(target.sets)],19,book.GOLD)
		book.text_label(box,book.WeeklyProgramView.prescription(book,target),17,book.MUTED)
	if str(plan.phase)!="none":
		bind_text(book,box,"AutoCanonicalProgress","Зачтено в программе: %d / %d подходов"%[int(plan.done_sets),int(plan.total_sets)],20,book.PAPER)
		var bar:=ProgressBar.new();bar.max_value=maxi(1,int(plan.total_sets));bar.value=int(plan.done_sets);bar.show_percentage=false;bar.custom_minimum_size.y=12;bar.accessibility_name="Зачтённые подходы программы";bar.mouse_filter=Control.MOUSE_FILTER_IGNORE;box.add_child(bar)
		var current:Dictionary=plan.current
		if not current.is_empty():
			bind_text(book,box,"AutoCurrent","Сейчас по плану: %s · подход %d из %d"%[str(book.EXERCISES[int(current.ex)]),int(current.done_sets)+1,int(current.sets)],18,book.PAPER)
			book.text_label(box,book.WeeklyProgramView.prescription(book,current),17,book.MUTED)
			var marks:String=book.WeeklyProgramView.mark_caption(book,current)
			if not marks.is_empty():book.text_label(box,"Фактически зачтено: "+marks,17,book.MUTED)
	if active:
		if phase=="queued":book.text_label(box,"Авто начнётся только после закрытия дневника.",18,book.GOLD)
		else:book.text_label(box,"Движение и подходы не выполняются, пока открыт дневник.",17,book.MUTED)
		action(book,box,"AutoExitJournal","Закрыть дневник и продолжить",book.hide,true)
		action(book,box,"AutoStop","Остановить авто · вернуться к ручному",stop.bind(book))
	else:
		var b:Button=action(book,box,"AutoStart","Запустить автоматическую тренировку",begin.bind(book),true)
		b.disabled=str(plan.phase)!="active"
		b.focus_mode=Control.FOCUS_NONE if b.disabled else Control.FOCUS_ALL
		if b.disabled:
			b.tooltip_text="Сначала запустите текущую тренировку личной программы"
			book.text_label(box,b.tooltip_text,17,book.MUTED)
	if not book.weekly_recovery.is_empty():
		var r:Dictionary=book.weekly_recovery
		bind_text(book,box,"AutoRecovery","При открытии дневника: макс. усталость мышечной группы %.0f%% · хват %.0f%% · взрывная %.0f%%"%[r.muscle,r.grip,r.power],16,book.MUTED)
		if r.has("kcal"):bind_text(book,box,"AutoFood","Запас питания при открытии: %.0f ккал"%float(r.kcal),17,book.MUTED)
	book.text_label(parent,"Авто выполняет только текущую личную тренировку. Ручной ввод возвращает управление; остановка не отменяет уже зачтённые подходы. Следующая тренировка запускается отдельно. Турниры, дуэли и покупки не запускаются автоматически.",17,book.MUTED)

static func stamp(plan:Dictionary,state:Dictionary)->String:
	return JSON.stringify([state.get("active",false),state.get("phase",""),state.get("day",-1),state.get("row",-1),state.get("set_index",0),state.get("station",-1),plan.get("phase","none"),plan.get("done_sets",0),plan.get("total_sets",0),plan.get("current",{})])

static func render(book:Node,parent:Node,plan:Dictionary,state:Dictionary)->void:
	book.summary.text="Автоматическая тренировка · отдельный режим"
	book.page_title.text="Автотренировка"
	action(book,parent,"AutoBack","Назад к личной программе",close.bind(book))
	body(book,parent,plan,state)
	book.weekly_auto_stamp=stamp(plan,state)

static func refresh(book:Node)->void:
	var state:Dictionary=snapshot(book)
	if state.is_empty():close(book);return
	var plan:Dictionary=book.practice_circuit.weekly_view()
	if stamp(plan,state)!=book.weekly_auto_stamp:
		var owner:Control=book.get_viewport().gui_get_focus_owner()
		var name:String=str(owner.name) if is_instance_valid(owner) and book.list.is_ancestor_of(owner) else "AutoBack"
		redraw(book,name)
		return
	# Live executor fields may change without changing the controls. Update
	# only existing label contents, never rebuild while the user is focusing.
	for pair in [["AutoStatus",phase_text(state)],["AutoDetail",str(state.get("detail",""))],["AutoError",str(state.get("error",""))],["AutoElapsed",elapsed_caption(state)]]:
		var label:Label=control(book,str(pair[0])) as Label
		if is_instance_valid(label):
			label.text=str(pair[1]);label.visible=not label.text.is_empty()
