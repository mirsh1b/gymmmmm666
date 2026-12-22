extends RefCounted
## Real save-slot actions. Never overwrites or guesses a corrupted slot.
const Progress=preload("res://progression.gd")
const Slots=preload("res://save_slots.gd")
const UI=preload("res://ui_motion.gd")
static func slots(store)->Dictionary:
	var latest:=-1;var stamp:="";var earliest_empty:=-1;var valid:Array=[]
	for i in range(Slots.SLOT_COUNT):
		var data:Dictionary=store.read_slot(i)
		if not data.is_empty():
			valid.append(i)
			var s:=str(data.get("saved_at",""))
			if latest<0 or s>stamp:latest=i;stamp=s
		elif earliest_empty<0 and not store.occupied(i):earliest_empty=i
	return {"latest":latest,"empty":earliest_empty,"valid":valid}
static func add_actions(menu,parent:Control)->void:
	var resume:Button=menu.action(parent,"Продолжить",func():
		var s:Dictionary=menu.get_meta("dvor_slot_index",{})
		if s.latest>=0:menu.select_slot(s.latest), true)
	resume.name="ResumeCareer"
	var create:Button=menu.action(parent,"Новая игра",func():
		var s:Dictionary=menu.get_meta("dvor_slot_index",{})
		if s.empty>=0:menu.select_slot(s.empty)
		else:menu.notice.text="Все четыре слота заняты. Для нового спортсмена нужен свободный слот.")
	create.name="NewCareer"
	var load_slot:Button=menu.action(parent,"Загрузить",func():
		menu.slot_scroll.ensure_control_visible(menu.cards)
		if is_instance_valid(menu.landing_action):menu.landing_action.grab_focus()
		menu.notice.text="Выбери спортсмена ниже. Клавиши 1–4 тоже работают.")
	load_slot.name="BrowseCareers"
	menu.action(parent,"Достижения",func():open_info(menu,true))
	menu.action(parent,"Авторы",func():open_info(menu,false))
static func refresh(menu,s:Dictionary)->void:
	var b:Button=menu.find_child("ResumeCareer",true,false)
	if b:b.disabled=s.latest<0;b.tooltip_text="Последний сохранённый спортсмен" if not b.disabled else "Сначала создай спортсмена"
	var create:Button=menu.find_child("NewCareer",true,false)
	if create:create.disabled=s.empty<0;create.tooltip_text="Нет свободного слота" if create.disabled else "Создать спортсмена в свободном слоте"
	var load_slot:Button=menu.find_child("BrowseCareers",true,false)
	if load_slot:load_slot.disabled=s.valid.is_empty()
static func open_info(menu,achievements:bool)->void:
	var dialog:=AcceptDialog.new()
	dialog.title="Достижения спортсменов" if achievements else "Авторы и материалы"
	dialog.ok_button_text="Назад";menu.add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free)
	if achievements:
		var rows:=PackedStringArray()
		for i in slots(menu.store).valid:
			var p:Dictionary=menu.store.read_slot(i)
			var goals:=Progress.completed(p.get("records",{}))
			var count:=0
			for done in goals.values():
				if bool(done):count+=1
			rows.append("%s   ·   %d/%d целей"%( [p.get("nickname","Спортсмен %d"%(i+1)),count,Progress.PRIORITY.size()] ))
		dialog.dialog_text="\n".join(rows) if not rows.is_empty() else "Личные достижения появятся после первого сохранённого подхода."
	else:
		dialog.dialog_text="ДВОР · симулятор уличной тренировки\n\nДвижок: Godot Engine (MIT).\nОснова анатомической модели: MakeHuman (CC0).\nПолные сведения об игровых ресурсах находятся в документации проекта."
	dialog.popup_centered_clamped(Vector2i(530,250),.9)
