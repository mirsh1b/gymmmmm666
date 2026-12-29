extends RefCounted
## Journal presentation for PracticeCircuit's single persisted, voluntary plan.
## Draft controls are local; only authority actions can persist or credit work.
const NAMES=["A","B","C"]
const MUTED="#c2b9a9"
const GOLD="#d9b677"
const ERROR="#efb6a2"
const AutoView=preload("res://ui/weekly_auto_program_view.gd")

static func auto_available(book:Node)->bool:return not AutoView.snapshot(book).is_empty()
static func open_auto(book:Node)->void:AutoView.open(book)
static func refresh_auto(book:Node)->void:AutoView.refresh(book)

static func available(book:Node)->bool:
	return is_instance_valid(book.practice_circuit) and book.practice_circuit.has_method("weekly_view")

static func recovery_snapshot(profile:Dictionary)->Dictionary:
	var muscle:Variant=profile.get("fatigue",[])
	var grip:Variant=profile.get("grip_fatigue",null)
	var power:Variant=profile.get("power_fatigue",null)
	if not muscle is Array or muscle.size()!=6 or not (grip is int or grip is float) or not (power is int or power is float):return {}
	var worst:=0.
	for v in muscle:
		if not (v is int or v is float) or not is_finite(float(v)):return {}
		worst=maxf(worst,clampf(float(v),0.,100.))
	if not is_finite(float(grip)) or not is_finite(float(power)):return {}
	var result:Dictionary={"muscle":worst,"grip":clampf(float(grip),0.,100.),"power":clampf(float(power),0.,100.)}
	var food:Variant=profile.get("food_kcal",null)
	if (food is int or food is float) and is_finite(float(food)) and float(food)>=0.:result["kcal"]=float(food)
	return result

static func redraw(book:Node,focus_name:String,reset_scroll:bool=false)->void:
	book.render_rows(reset_scroll)
	var c:Control=book.list.find_child(focus_name,true,false) as Control
	if is_instance_valid(c) and c.focus_mode==Control.FOCUS_ALL:
		var restore_focus:=func():
			if is_instance_valid(book) and is_instance_valid(c) and c.is_inside_tree() and c.focus_mode==Control.FOCUS_ALL and book.list.is_ancestor_of(c):c.grab_focus()
		restore_focus.call_deferred()

static func button(book:Node,parent:Node,name:String,title:String,action:Callable,primary:bool=false,access:String="")->Button:
	var b:Button=book.action(parent,title,action,primary)
	b.name=name;b.accessibility_name=title if access.is_empty() else access
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return b

# Keep the journal's fonts and 40px action targets. Only program-specific
# padding and row structure get denser; no global theme or authority change.
static func compact_card(book:Node,parent:Node)->VBoxContainer:
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",book.style(book.CARD,book.LINE,5,4))
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return book.stack(panel,2)

static func effective_width(book:Node)->float:
	return float(book.physical_width)/maxf(1.,float(book.text_preference))

static func split(book:Node,parent:Node,min_width:float,spacing:int=5)->BoxContainer:
	var line:=BoxContainer.new()
	line.set_meta("weekly_breakpoint",min_width)
	line.vertical=effective_width(book)<min_width
	line.add_theme_constant_override("separation",spacing)
	line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(line)
	return line

static func fit_node(n:Node,width:float)->void:
	var line:BoxContainer=n as BoxContainer
	if is_instance_valid(line) and line.has_meta("weekly_breakpoint"):line.vertical=width<float(line.get_meta("weekly_breakpoint"))
	for child in n.get_children():fit_node(child,width)

static func fit_layout(book:Node)->void:
	if is_instance_valid(book.list):fit_node(book.list,effective_width(book))

static func field(book:Node,parent:Node,caption:String)->VBoxContainer:
	var column:VBoxContainer=book.stack(parent,2)
	book.text_label(column,caption,17,MUTED)
	return column

# Keep the already accepted separate Auto screen reachable without spending
# an extra full row in the compact manual program.
static func auto_button(book:Node,parent:Node,enabled:bool)->void:
	if not enabled:return
	var link:Button=button(book,parent,"ProgramAutoOpen","Автотренировка",open_auto.bind(book),false,"Открыть отдельный экран автоматической тренировки")
	link.size_flags_horizontal=Control.SIZE_FILL

static func disabled(b:Button,value:bool,reason:String="")->void:
	b.disabled=value
	b.focus_mode=Control.FOCUS_NONE if value else Control.FOCUS_ALL
	if value and not reason.is_empty():b.tooltip_text=reason

static func picker(book:Node,parent:Node,name:String,caption:String,items:Array,selected:int,callback:Callable)->OptionButton:
	var o:OptionButton=book.choice(parent,items,callback)
	o.name=name;o.accessibility_name=caption;o.set_meta("weekly_choice",true)
	o.custom_minimum_size.x=0.
	o.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	for i in range(o.item_count):o.get_popup().set_item_tooltip(i,o.get_item_text(i))
	if o.item_count>0:
		o.select(clampi(selected,0,o.item_count-1));o.tooltip_text=caption+" · "+o.get_item_text(o.selected)
	o.item_selected.connect(func(i:int):
		if is_instance_valid(o):o.tooltip_text=caption+" · "+o.get_item_text(i))
	return o

static func selection(day:int,book:Node)->void:
	book.weekly_day_choice=clampi(day,0,2)
	book.weekly_editor={};book.weekly_edit_index=-1
	redraw(book,"ProgramSession",true)

static func chosen_template(i:int,book:Node)->void:
	book.weekly_preset_choice=i
	book.weekly_day_choice=0
	redraw(book,"ProgramPreset",true)

static func row_value(book:Node,row:Dictionary)->String:
	return book.value_caption(int(row.ex),float(row.target))

static func weight_caption(book:Node,ex:int,kg:float,grip:int=0,include_grip:bool=true)->String:
	if ex==27:return "%.1f кг · одна гантель"%kg
	if ex==23:return "EZ-гриф %.1f кг · общий вес"%kg
	if ex in [6,22]:return "Штанга %.1f кг · общий вес"%kg
	return book.load_caption(ex,kg,grip,include_grip)

static func load_text(book:Node,row:Dictionary)->String:
	return weight_caption(book,int(row.ex),float(row.kg),int(row.grip))

static func record_caption(book:Node,row:Dictionary)->String:
	var ex:=int(row.ex)
	var value:=0.
	for record in book.by_ex.get(ex,[]):
		if float(record.kg)==float(row.kg) and int(record.grip)==int(row.grip):value=maxf(value,float(record.value))
	return "ЛР (этот вес/хват): "+(book.value_caption(ex,value) if value>0. else "—")

static func career_caption(book:Node,row:Dictionary)->String:
	# Career goals are read-only and separate from the voluntary plan; a
	# recorded best across grips is not represented as a planned-set credit.
	for g in book.goals:
		if int(g.ex)==int(row.ex) and float(g.kg)==float(row.kg) and not bool(g.done):
			return "Цель карьеры: %s · %s/%s%s"%[str(g.title),book.value_caption(int(g.ex),float(g.best)),book.value_caption(int(g.ex),float(g.target)),"" if bool(g.ready) else " · сначала предыдущие цели"]
	return ""

static func mark_caption(book:Node,row:Dictionary)->String:
	var marks:Array=row.get("marks",[])
	var items:Array[String]=[]
	for mark in marks:items.append(book.value_caption(int(row.ex),float(mark)))
	return "; ".join(items)

static func prescription(book:Node,row:Dictionary)->String:
	return "%s · цель %s за подход · %d подх."%[load_text(book,row),row_value(book,row),int(row.sets)]

static func day_caption(day:Dictionary,i:int)->String:
	var base:String="Тренировка "+str(NAMES[i])
	var title:=str(day.get("title", ""))
	if title.is_empty() or title==base or title=="Сессия "+str(NAMES[i]):return base
	return title if title.begins_with(base) else base+" · "+title

static func day_options(days:Array,view:Dictionary={})->Array:
	var options:Array=[]
	for i in range(days.size()):
		var day:Dictionary=days[i]
		var done:=0;var total:=0
		for row in day.rows:
			done+=int(row.get("done_sets",0));total+=int(row.sets)
		var suffix:=""
		if not view.is_empty():
			if done==total and total>0:suffix=" · ✓"
			elif str(view.phase)=="active" and i==int(view.session):suffix=" · сейчас"
			elif str(view.phase)=="between" and i==int(view.session)+1:suffix=" · далее"
		options.append(day_caption(day,i)+suffix)
	return options

static func row_panel(book:Node,parent:Node,row:Dictionary,index:int,active:bool=false,with_records:bool=false,draft:bool=false)->VBoxContainer:
	var panel:VBoxContainer=compact_card(book,parent)
	panel.name="ProgramRow%d"%index
	var status:=str(row.get("status","upcoming"))
	var prefix:="%d. "%[index+1]
	if active:
		if status=="done":prefix="✓ "
		elif status=="current":prefix="Сейчас · "
	var top:BoxContainer=split(book,panel,575. if draft else 540.)
	top.name="ProgramRowTop"
	var info:BoxContainer=split(book,top,99999. if draft else 540.,3)
	info.name="ProgramRowInfo"
	var heading:Label=book.text_label(info,prefix+str(book.EXERCISES[int(row.ex)]),19,GOLD if status=="current" or (active and status=="done") else book.PAPER)
	heading.name="ProgramRowTitle"
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.size_flags_stretch_ratio=0.9
	var detail:Label=book.text_label(info,prescription(book,row),17,MUTED)
	detail.name="ProgramRowPrescription"
	detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	detail.size_flags_stretch_ratio=1.1
	if active:
		var done:=int(row.get("done_sets",0))
		var marks:=mark_caption(book,row)
		var value:="Зачтено: %d / %d"%[done,int(row.sets)]
		if not marks.is_empty():value+=" · фактически: "+marks
		var progress:Label=book.text_label(panel,value,17,GOLD if done==int(row.sets) else book.PAPER)
		progress.name="ProgramRowProgress"
	if with_records:
		var facts:=record_caption(book,row)
		var goal:=career_caption(book,row)
		if not goal.is_empty():facts+=" · "+goal
		book.text_label(panel,facts,16,MUTED)
	return panel

static func copy_row(row:Dictionary)->Dictionary:
	return {"ex":int(row.ex),"kg":float(row.kg),"grip":int(row.grip),"target":float(row.target),"sets":int(row.sets)}

static func make_draft(book:Node,template:Dictionary)->void:
	var days:Array=[]
	for day in template.days:
		var rows:Array=[]
		for row in day.rows:rows.append(copy_row(row))
		days.append(rows)
	book.weekly_draft=days;book.weekly_day_choice=0;book.weekly_editor={};book.weekly_edit_index=-1
	redraw(book,"ProgramSession",true)

static func discard_draft(book:Node)->void:
	book.weekly_draft=[];book.weekly_editor={};book.weekly_edit_index=-1;book.weekly_day_choice=0
	redraw(book,"ProgramPreset",true)

static func default_row(book:Node,ex:int,sets:int=2)->Dictionary:
	var loads:Array=book.practice_circuit.weekly_load_options(ex)
	var limits:Dictionary=book.practice_circuit.weekly_target_limits(ex)
	if loads.is_empty() or limits.is_empty():return {}
	return {"ex":ex,"kg":float(loads[0]),"grip":0,"target":float(clampf(6. if bool(limits.timed) else 5.,float(limits.min),float(limits.max))),"sets":clampi(sets,1,4)}

static func edit_row(book:Node,i:int)->void:
	var days:Array=book.weekly_draft
	var rows:Array=days[book.weekly_day_choice]
	if i<0:
		if rows.size()>=6:return
		book.weekly_editor=default_row(book,0)
	else:
		if i>=rows.size():return
		book.weekly_editor=copy_row(rows[i])
	book.weekly_edit_index=i
	redraw(book,"ProgramExercise",true)

static func edit_ex(i:int,book:Node)->void:
	book.weekly_editor=default_row(book,i,int(book.weekly_editor.get("sets",2)))
	redraw(book,"ProgramExercise",true)

static func edit_field(i:int,book:Node,key:String,values:Array,focus_name:String)->void:
	if i<0 or i>=values.size() or book.weekly_editor.is_empty():return
	book.weekly_editor[key]=values[i]
	# The exact-load/horizontal-grip record preview updates immediately.
	if key in ["kg","grip","target"]:redraw(book,focus_name)

static func abandon_editor(book:Node)->void:
	var i:=int(book.weekly_edit_index)
	book.weekly_editor={};book.weekly_edit_index=-1
	redraw(book,"ProgramAdd" if i<0 else "ProgramEdit%d"%i)

static func row_key(row:Dictionary)->String:
	return "%d:%s:%d:%s"%[int(row.ex),str(float(row.kg)),int(row.grip),str(float(row.target))]

static func editor_error(book:Node)->String:
	if not bool(book.practice_circuit.weekly_validate_row(book.weekly_editor)):return "Недопустимая комбинация упражнения, веса или цели."
	var rows:Array=book.weekly_draft[book.weekly_day_choice]
	for i in range(rows.size()):
		if i!=int(book.weekly_edit_index) and row_key(rows[i])==row_key(book.weekly_editor):return "Такая строка уже есть. Увеличьте число подходов в ней или выберите другую цель."
	return ""

static func store_editor(book:Node)->void:
	if not editor_error(book).is_empty():return
	var rows:Array=book.weekly_draft[book.weekly_day_choice]
	var i:=int(book.weekly_edit_index)
	if i<0:
		if rows.size()>=6:return
		i=rows.size();rows.append(copy_row(book.weekly_editor))
	elif i<rows.size():rows[i]=copy_row(book.weekly_editor)
	else:return
	book.weekly_editor={};book.weekly_edit_index=-1
	redraw(book,"ProgramEdit%d"%i)

static func move_row(book:Node,i:int,delta:int)->void:
	var rows:Array=book.weekly_draft[book.weekly_day_choice]
	var j:=i+delta
	if i<0 or j<0 or i>=rows.size() or j>=rows.size():return
	var prior:Dictionary=rows[j];rows[j]=rows[i];rows[i]=prior
	redraw(book,"ProgramEdit%d"%j)

static func remove_row(book:Node,i:int)->void:
	var rows:Array=book.weekly_draft[book.weekly_day_choice]
	if rows.size()<=1 or i<0 or i>=rows.size():return
	rows.remove_at(i)
	redraw(book,"ProgramEdit%d"%mini(i,rows.size()-1))

static func draft_error(book:Node)->String:
	if book.weekly_draft.size()!=3:return "Нужны три тренировки A/B/C."
	for i in range(3):
		var rows:Variant=book.weekly_draft[i]
		if not rows is Array or rows.size()<1 or rows.size()>6:return "Сессия %s: нужно 1–6 упражнений."%NAMES[i]
		var seen:Dictionary={}
		for row in rows:
			if not bool(book.practice_circuit.weekly_validate_row(row)):return "Сессия %s: проверьте параметры упражнения."%NAMES[i]
			var key:=row_key(row)
			if seen.has(key):return "Сессия %s: объедините одинаковые строки в подходы (до 4)."%NAMES[i]
			seen[key]=true
	return ""

static func draft_valid(book:Node)->bool:
	return draft_error(book).is_empty()

static func start(book:Node,id:String,custom:bool=false)->void:
	var ok:=false
	if custom:
		if not draft_valid(book):return
		ok=bool(book.practice_circuit.begin_custom_week(book.weekly_draft.duplicate(true)))
	else:ok=bool(book.practice_circuit.begin_week(id))
	if ok:
		book.weekly_draft=[];book.weekly_editor={};book.weekly_edit_index=-1;book.weekly_day_choice=0
		book.weekly_show_previous=false;book.weekly_show_next=false
	redraw(book,"ProgramSession" if ok else "ProgramStart",ok)

static func next_session(book:Node)->void:
	var ok:bool=book.practice_circuit.begin_next_session()
	if ok:book.weekly_day_choice=int(book.practice_circuit.weekly_view().session);book.weekly_confirm=""
	redraw(book,"ProgramSession" if ok else "ProgramNextSession",ok)

static func next_cycle(book:Node,progress:bool)->void:
	var ok:bool=book.practice_circuit.begin_next_cycle(progress)
	if ok:book.weekly_day_choice=0;book.weekly_show_next=false;book.weekly_show_previous=false;book.weekly_confirm=""
	redraw(book,"ProgramSession" if ok else ("ProgramNextCycle" if progress else "ProgramRepeat"),ok)

static func ask_confirm(book:Node,kind:String)->void:
	book.weekly_confirm=kind
	redraw(book,"ProgramConfirmNo")

static func dismiss_confirm(book:Node)->void:
	var kind:=str(book.weekly_confirm)
	book.weekly_confirm=""
	redraw(book,"ProgramRestart" if kind=="restart" else "ProgramCancel")

static func confirm(book:Node)->void:
	var kind:=str(book.weekly_confirm)
	var ok:=false
	if kind=="restart":ok=bool(book.practice_circuit.restart_week())
	elif kind=="cancel":ok=bool(book.practice_circuit.cancel_week())
	if ok:
		book.weekly_confirm="";book.weekly_day_choice=0;book.weekly_show_previous=false;book.weekly_show_next=false
	redraw(book,("ProgramPreset" if kind=="cancel" else "ProgramSession") if ok else "ProgramConfirmYes",ok)

static func toggle_history(book:Node)->void:
	book.weekly_show_previous=not book.weekly_show_previous
	redraw(book,"ProgramHistoryToggle")

static func toggle_next(book:Node)->void:
	book.weekly_show_next=not book.weekly_show_next
	redraw(book,"ProgramNextToggle")

static func render_editor(book:Node,parent:Node,has_auto:bool)->void:
	var row:Dictionary=book.weekly_editor
	var box:VBoxContainer=compact_card(book,parent)
	box.name="ProgramEditor"
	book.text_label(box,"Новое упражнение" if book.weekly_edit_index<0 else "Изменить упражнение %d"%(book.weekly_edit_index+1),22,GOLD)
	var exercise:VBoxContainer=field(book,box,"Упражнение")
	var names:Array=book.practice_circuit.weekly_exercises()
	picker(book,exercise,"ProgramExercise","Упражнение",names,int(row.ex),edit_ex.bind(book))
	var weight_grip:BoxContainer=split(book,box,540.)
	var load_column:VBoxContainer=field(book,weight_grip,"Рабочий вес")
	var loads:Array=book.practice_circuit.weekly_load_options(int(row.ex));var load_names:Array=[]
	for kg in loads:load_names.append(weight_caption(book,int(row.ex),float(kg),0,false))
	picker(book,load_column,"ProgramLoad","Точный рабочий вес",load_names,loads.find(float(row.kg)),edit_field.bind(book,"kg",loads,"ProgramLoad"))
	var grips:Array=book.practice_circuit.weekly_grip_options(int(row.ex))
	if grips.size()>1:
		var grip_column:VBoxContainer=field(book,weight_grip,"Хват")
		var ids:Array=[]
		for j in range(grips.size()):ids.append(j)
		picker(book,grip_column,"ProgramGrip","Хват",grips,int(row.grip),edit_field.bind(book,"grip",ids,"ProgramGrip"))
	var limits:Dictionary=book.practice_circuit.weekly_target_limits(int(row.ex))
	var target_sets:BoxContainer=split(book,box,540.)
	var target_caption:="Цель: секунды удержания за подход" if bool(limits.timed) else "Цель: чистые повторы за подход"
	var target_column:VBoxContainer=field(book,target_sets,target_caption)
	var targets:Array=[];var target_names:Array=[]
	for value in range(int(limits.min),int(limits.max)+1,int(limits.step)):
		targets.append(float(value));target_names.append(book.value_caption(int(row.ex),float(value)))
	picker(book,target_column,"ProgramTarget",target_caption,target_names,targets.find(float(row.target)),edit_field.bind(book,"target",targets,"ProgramTarget"))
	var sets_column:VBoxContainer=field(book,target_sets,"Количество подходов")
	picker(book,sets_column,"ProgramSets","Количество подходов",["1 подход","2 подхода","3 подхода","4 подхода"],int(row.sets)-1,edit_field.bind(book,"sets",[1,2,3,4],"ProgramSets"))
	var facts:=record_caption(book,row)
	var goal:=career_caption(book,row)
	if not goal.is_empty():facts+=" · "+goal
	book.text_label(box,facts,17,MUTED)
	book.text_label(box,"Допустимый вес не значит, что он уже посилен. Разрешения упражнения и правила снаряда сохраняются.",16,MUTED)
	var issue:=editor_error(book)
	if not issue.is_empty():
		var warn:Label=book.text_label(box,issue,17,ERROR);warn.name="ProgramEditorError"
	var actions:BoxContainer=split(book,box,590.)
	var save:Button=button(book,actions,"ProgramSaveRow","Сохранить строку",store_editor.bind(book),true,"Сохранить строку в черновик")
	disabled(save,not issue.is_empty(),issue)
	button(book,actions,"ProgramAbortEdit","Назад без изменений",abandon_editor.bind(book))
	auto_button(book,actions,has_auto)

static func render_draft(book:Node,parent:Node,quick_active:bool,has_auto:bool)->void:
	book.text_label(parent,"Черновик A/B/C · 1–6 упражнений",22,GOLD)
	book.text_label(parent,"Не сохранён · закроете дневник — черновик исчезнет.",17,MUTED)
	if not book.weekly_editor.is_empty():
		render_editor(book,parent,has_auto)
		return
	var options:Array=[]
	for i in range(3):options.append("Тренировка %s · упражнений: %d"%[NAMES[i],book.weekly_draft[i].size()])
	var rows:Array=book.weekly_draft[book.weekly_day_choice]
	var pick:BoxContainer=split(book,parent,540.)
	picker(book,pick,"ProgramSession","Редактируемая тренировка",options,int(book.weekly_day_choice),selection.bind(book))
	var add:Button=button(book,pick,"ProgramAdd","+ Упражнение",edit_row.bind(book,-1),false,"Добавить упражнение")
	disabled(add,rows.size()>=6,"Не больше шести упражнений в тренировке")
	var issue:=draft_error(book)
	if not issue.is_empty():
		var warn:Label=book.text_label(parent,issue,17,ERROR);warn.name="ProgramDraftError"
	var start_actions:BoxContainer=split(book,parent,540.)
	var go:Button=button(book,start_actions,"ProgramStart","Начать план",start.bind(book,"",true),true,"Начать свою программу")
	disabled(go,quick_active or not issue.is_empty(),"Завершите или отмените личный круг" if quick_active else issue)
	button(book,start_actions,"ProgramDiscard","Отменить черновик",discard_draft.bind(book))
	auto_button(book,start_actions,has_auto)
	for i in range(rows.size()):
		var panel:VBoxContainer=row_panel(book,parent,rows[i],i,false,false,true)
		var top:BoxContainer=panel.get_node("ProgramRowTop") as BoxContainer
		var actions:=HBoxContainer.new();top.add_child(actions);actions.add_theme_constant_override("separation",4)
		actions.size_flags_horizontal=Control.SIZE_FILL
		button(book,actions,"ProgramEdit%d"%i,"Изменить",edit_row.bind(book,i),false,"Изменить упражнение %d"%(i+1))
		var up:Button=button(book,actions,"ProgramUp%d"%i,"↑",move_row.bind(book,i,-1),false,"Переместить упражнение %d вверх"%(i+1))
		up.size_flags_horizontal=Control.SIZE_FILL;up.custom_minimum_size.x=42;disabled(up,i==0)
		var down:Button=button(book,actions,"ProgramDown%d"%i,"↓",move_row.bind(book,i,1),false,"Переместить упражнение %d вниз"%(i+1))
		down.size_flags_horizontal=Control.SIZE_FILL;down.custom_minimum_size.x=42;disabled(down,i==rows.size()-1)
		var remove:Button=button(book,actions,"ProgramRemove%d"%i,"Удалить",remove_row.bind(book,i),false,"Удалить упражнение %d"%(i+1))
		remove.size_flags_horizontal=Control.SIZE_FILL;disabled(remove,rows.size()<=1,"В тренировке должно оставаться хотя бы одно упражнение")

static func render_picker(book:Node,parent:Node,quick_active:bool,has_auto:bool)->void:
	var templates:Array=book.practice_circuit.weekly_templates()
	if templates.is_empty():
		book.text_label(parent,"Нет доступных программ.",19,MUTED)
		auto_button(book,parent,has_auto)
		return
	var i:=clampi(int(book.weekly_preset_choice),0,templates.size()-1)
	var selected:Dictionary=templates[i]
	var titles:Array=[]
	for item in templates:titles.append(str(item.title))
	var selectors:BoxContainer=split(book,parent,540.)
	picker(book,selectors,"ProgramPreset","Шаблон программы",titles,i,chosen_template.bind(book))
	var session_picker:OptionButton=picker(book,selectors,"ProgramSession","Просмотр тренировки",day_options(selected.days),int(book.weekly_day_choice),selection.bind(book))
	var actions:BoxContainer=split(book,parent,540.)
	var go:Button=button(book,actions,"ProgramStart","Начать цикл",start.bind(book,str(selected.id),false),true)
	disabled(go,quick_active,"Завершите или отмените личный круг")
	var custom:Button=button(book,actions,"ProgramCustomize","Настроить под себя",make_draft.bind(book,selected))
	auto_button(book,actions,has_auto)
	# The final rail may be horizontal even at 130%. Its controls have no
	# interactive rows below; keep controller Down traversable across the
	# final rail and back to the session selection, without hiding any action.
	var auto:Button=actions.find_child("ProgramAutoOpen",true,false) as Button
	go.focus_neighbor_bottom=go.get_path_to(custom)
	if is_instance_valid(auto):
		custom.focus_neighbor_bottom=custom.get_path_to(auto)
		auto.focus_neighbor_bottom=auto.get_path_to(session_picker)
	else:custom.focus_neighbor_bottom=custom.get_path_to(session_picker)
	book.text_label(parent,str(selected.detail),17,MUTED)
	var rows:Array=selected.days[clampi(int(book.weekly_day_choice),0,2)].rows
	for j in range(rows.size()):row_panel(book,parent,rows[j],j,false,true)

static func render_recovery(book:Node,parent:Node)->void:
	if book.weekly_recovery.is_empty():return
	var r:Dictionary=book.weekly_recovery
	var facts:BoxContainer=split(book,parent,850.,4)
	var l:Label=book.text_label(facts,"При открытии: макс. усталость мышечной группы %.0f%% · хват %.0f%% · взрывная %.0f%%"%[r.muscle,r.grip,r.power],16,MUTED)
	l.name="ProgramRecovery"
	l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;l.size_flags_stretch_ratio=2.2
	if r.has("kcal"):
		var kcal:Label=book.text_label(facts,"Запас питания при открытии: %.0f ккал"%float(r.kcal),17,MUTED);kcal.name="ProgramFood"
		kcal.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	book.text_label(parent,"Отдых по самочувствию; показатели не ограничивают запуск.",16,MUTED)

static func render_confirm(book:Node,parent:Node)->void:
	var c:VBoxContainer=compact_card(book,parent)
	var restart:bool=book.weekly_confirm=="restart"
	book.text_label(c,"Начать этот цикл заново?" if restart else "Отменить выбранную программу?",21,GOLD)
	book.text_label(c,"Отметки текущего цикла сбросятся, но сам план сохранится." if restart else "Сохранённая программа и её отметки будут удалены.",17,MUTED)
	book.text_label(c,"Обычные подходы, рекорды, деньги и развитие сохранятся.",17,MUTED)
	var actions:BoxContainer=split(book,c,650.)
	button(book,actions,"ProgramConfirmNo","Нет, оставить",dismiss_confirm.bind(book),true)
	button(book,actions,"ProgramConfirmYes","Да, начать заново" if restart else "Да, отменить программу",confirm.bind(book))

# Current prescription and earned record remain available even while previewing
# another day. Put noninteractive explanatory details after the useful rows,
# not in front of them, so 800x600/130% can still show real active exercises.
static func render_active_review(book:Node,parent:Node,view:Dictionary)->void:
	var top:VBoxContainer=compact_card(book,parent)
	var current:Dictionary=view.current
	var session:=clampi(int(view.session),0,2)
	if not current.is_empty():
		var heading:Label=book.text_label(top,"Текущий подход: "+prescription(book,current),17)
		heading.name="ProgramCurrentPrescription"
		var facts:=record_caption(book,current)
		var goal:=career_caption(book,current)
		if not goal.is_empty():facts+=" · "+goal
		var record:Label=book.text_label(top,facts,16,MUTED)
		record.name="ProgramCurrentRecord"
		var next_row:int=int(current.row)
		var active_day:Dictionary=view.days[session]
		var following:="Последнее упражнение цикла"
		if next_row+1<active_day.rows.size():following="После подходов: "+str(book.EXERCISES[int(active_day.rows[next_row+1].ex)])
		elif session<2:following="После подходов: тренировка %s (начинается вручную)"%NAMES[session+1]
		var next_label:Label=book.text_label(top,following,17,MUTED)
		next_label.name="ProgramNextExercise"
	var rules:Label=book.text_label(top,"Только завершённые чистые подходы с точными весом и хватом. Недобор, срыв, незавершённый подход, другой вес или соревнование не засчитываются.",16,MUTED)
	rules.name="ProgramCreditRule"
	render_recovery(book,top)

static func render_active(book:Node,parent:Node,view:Dictionary,has_auto:bool)->void:
	var phase:=str(view.phase)
	var session:=clampi(int(view.session),0,2)
	var top:VBoxContainer=compact_card(book,parent)
	top.name="ProgramStatus"
	var status_header:BoxContainer=split(book,top,540.)
	var plan_heading:Label=book.text_label(status_header,"%s · цикл %d"%[str(view.title),int(view.cycle)],23,GOLD)
	plan_heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var total:=int(view.total_sets);var done:=int(view.done_sets)
	var progress_host:BoxContainer=status_header
	if phase=="active":
		# The active heading stays readable at 800/130 without a third
		# column that forces both title and progress to wrap. The Auto link
		# shares the following real day-picker rail; it is still above rows.
		progress_host=book.stack(status_header,1)
		progress_host.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var progress:Label=book.text_label(progress_host,"Зачтённые подходы: %d / %d"%[done,total],20)
	progress.name="ProgramCycleProgress"
	progress.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if phase!="active":auto_button(book,status_header,has_auto)
	var bar:=ProgressBar.new();bar.name="ProgramProgressBar";bar.max_value=maxi(1,total);bar.value=done;bar.show_percentage=false;bar.custom_minimum_size.y=12;bar.accessibility_name="Подходы цикла";bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if phase=="active":progress_host.add_child(bar)
	else:top.add_child(bar)
	if phase=="active":
		var now:BoxContainer=split(book,top,540.,4)
		var session_label:Label=book.text_label(now,"Тренировка %s · %d / %d подх."%[NAMES[session],int(view.session_done_sets),int(view.session_total_sets)],18,GOLD)
		session_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;session_label.size_flags_stretch_ratio=1.0
		var current:Dictionary=view.current
		if not current.is_empty():
			var heading:Label=book.text_label(now,"Сейчас: %s · подход %d из %d"%[str(book.EXERCISES[int(current.ex)]),int(current.done_sets)+1,int(current.sets)],20)
			heading.name="ProgramCurrent";heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.size_flags_stretch_ratio=2.0
			# When browsing a different day the active prescription is not
			# duplicated in the visible rows; keep it at the top in that case.
			if int(book.weekly_day_choice)!=session:book.text_label(top,prescription(book,current),17)
	elif phase=="between":
		book.text_label(top,"Тренировка %s завершена. Далее — %s."%[NAMES[session],NAMES[session+1]],21,GOLD)
		book.text_label(top,"Переход не привязан к календарю. Восстановитесь и начните следующую тренировку сами.",17,MUTED)
		if book.weekly_confirm.is_empty():button(book,top,"ProgramNextSession","Начать тренировку %s"%NAMES[session+1],next_session.bind(book),true)
	else:
		book.text_label(top,"Цикл завершён · все три тренировки",21,GOLD)
		book.text_label(top,"Обычные подходы уже учтены в карьере. Отдельных наград и автоматической смены веса нет.",17,MUTED)
		if book.weekly_confirm.is_empty():
			var cycle_actions:BoxContainer=split(book,top,650.)
			button(book,cycle_actions,"ProgramNextCycle","Новый цикл по рекомендации",next_cycle.bind(book,true),true)
			button(book,cycle_actions,"ProgramRepeat","Повторить прежний план",next_cycle.bind(book,false))
	if phase!="active":render_recovery(book,top)
	if not book.weekly_confirm.is_empty():
		if phase=="active":auto_button(book,top,has_auto)
		render_confirm(book,parent)
		if phase=="active":render_active_review(book,parent,view)
		return
	var days:Array=view.days
	var day_picker_host:Node=parent
	if phase=="active":day_picker_host=split(book,parent,470.)
	var day_picker:OptionButton=picker(book,day_picker_host,"ProgramSession","Тренировка для просмотра",day_options(days,view),int(book.weekly_day_choice),selection.bind(book))
	day_picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if phase=="active":auto_button(book,day_picker_host,has_auto)
	var which:=clampi(int(book.weekly_day_choice),0,2)
	var day:Dictionary=days[which]
	for i in range(day.rows.size()):row_panel(book,parent,day.rows[i],i,true)
	if phase=="active":render_active_review(book,parent,view)
	var previous:Dictionary=view.get("previous",{})
	if not previous.is_empty():
		button(book,parent,"ProgramHistoryToggle","Скрыть прошлый цикл" if book.weekly_show_previous else "Прошлый цикл · результаты",toggle_history.bind(book))
		if book.weekly_show_previous:
			var prev:Dictionary=previous.days[which]
			book.text_label(parent,"Цикл %d · тренировка %s · фактические подходы"%[int(previous.cycle),NAMES[which]],20,GOLD)
			for i in range(prev.rows.size()):row_panel(book,parent,prev.rows[i],i,true)
	var advice:Array=view.get("next_days",[])
	if phase=="complete" and advice.size()==3:
		button(book,parent,"ProgramNextToggle","Скрыть рекомендацию" if book.weekly_show_next else "Рекомендация на следующий цикл",toggle_next.bind(book))
		if book.weekly_show_next:
			book.text_label(parent,"Предложение · тренировка %s · не назначено автоматически"%NAMES[which],20,GOLD)
			for i in range(advice[which].rows.size()):row_panel(book,parent,advice[which].rows[i],i)
	var finish_actions:BoxContainer=split(book,parent,590.)
	if phase!="complete":button(book,finish_actions,"ProgramRestart","Начать цикл заново",ask_confirm.bind(book,"restart"))
	button(book,finish_actions,"ProgramCancel","Отменить программу",ask_confirm.bind(book,"cancel"))

static func render(book:Node,parent:Node)->void:
	book.summary.text="Сессии A/B/C · без наград и бонусов · вес выбираете на снаряде"
	if not available(book):book.text_label(parent,"Личная программа доступна в активной карьере.",19,MUTED);return
	var view:Dictionary=book.practice_circuit.weekly_view()
	var auto:Dictionary=AutoView.snapshot(book)
	if book.weekly_auto_menu and not auto.is_empty():
		AutoView.render(book,parent,view,auto)
		return
	book.weekly_auto_menu=false
	var has_auto:bool=not auto.is_empty()
	if not str(view.get("error","")).is_empty():
		# Also above the scroller: feedback stays visible if an action fails
		# while focus is on a button at the bottom of a long session.
		book.summary.text=str(view.error)
		var e:Label=book.text_label(parent,str(view.error),18,ERROR);e.name="ProgramError"
	if str(view.phase)!="none":
		render_active(book,parent,view,has_auto)
		return
	var quick_active:bool=book.practice_circuit.active()
	if quick_active:
		book.text_label(parent,"Сначала завершите или отмените действующий личный круг.",18,GOLD)
		button(book,parent,"ProgramQuickLink","Открыть личный круг",book.select_page.bind(book.OVERVIEW))
	if not book.weekly_draft.is_empty():render_draft(book,parent,quick_active,has_auto)
	else:render_picker(book,parent,quick_active,has_auto)
	render_recovery(book,parent)
