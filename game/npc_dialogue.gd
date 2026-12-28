extends Control
const Plates=preload("res://plate_load.gd")
## Private, transient match card. Selecting a discipline never starts a set.
const UI=preload("res://ui_motion.gd")
const Club=preload("res://club_ui.gd")
const Train=preload("res://npc_training.gd")
const Origins=preload("res://npc_origins.gd")
const Book=preload("res://record_book.gd")
const MUSCLES=["Спина","Грудь","Плечи","Сгибатели рук","Трицепсы","Кор"]
const SPORTS=[0,4,6]
const NAMES=["Подтягивания","Передний вис","Жим лёжа"]
const RULES=["Один подход на турнике. Побеждает тот, кто сделает больше повторов.","По очереди удерживайте передний вис. Сравниваем время с точностью до 0,1 с.","Одна штанга, одинаковый вес. Побеждает тот, кто сделает больше повторов."]
signal duel_requested(id: int,ex: int,kg: float)
signal shared_requested(id: int,ex: int,kg: float)
signal dialogue_closed(id: int)
var target_id: int = -1
var waiting:=false
var submitting:=false
var selected_ex:=0
var local_records:Callable
var common_weight:Button
var source: Callable
var dialogue_shell: PanelContainer
var heading: Label
var kicker: Label
var rules: Label
var mark: Label
var status_text: Label
var body_scroll: ScrollContainer
var entry_col: VBoxContainer
var weight_row: HBoxContainer
var bench_input: SpinBox
var send: Button
var together: Button
var back: Button
var sports: Array[Button]=[]

func caption(parent: Control,words: String,points: int,tone: Color) -> Label:
	var label:=Label.new()
	label.text=words
	label.add_theme_font_size_override("font_size",points)
	label.add_theme_color_override("font_color",tone)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func action(parent: Control,words: String) -> Button:
	var b:=Button.new()
	b.text=words
	b.focus_mode=Control.FOCUS_ALL
	b.custom_minimum_size.y=42
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var shade:=ColorRect.new()
	shade.color=Color("#081117bd")
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dialogue_shell=PanelContainer.new()
	add_child(dialogue_shell)
	dialogue_shell.add_theme_stylebox_override("panel",Club.plate(Club.BOARD,Club.WATER,18,true))
	var outer:=VBoxContainer.new()
	outer.add_theme_constant_override("separation",10)
	dialogue_shell.add_child(outer)
	Club.folio(outer,"1×1","ЗАЯВКА НА СПОРТИВНЫЙ СТАРТ")
	heading=caption(outer,"",27,Club.PAPER)
	kicker=caption(outer,"",16,Club.MUTED)
	body_scroll=ScrollContainer.new()
	body_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.follow_focus=true
	body_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	outer.add_child(body_scroll)
	entry_col=VBoxContainer.new()
	entry_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	entry_col.add_theme_constant_override("separation",5)
	body_scroll.add_child(entry_col)
	caption(entry_col,"ДИСЦИПЛИНА",15,Club.WATER)
	var group:=ButtonGroup.new()
	for i in range(SPORTS.size()):
		var b:=action(entry_col,"%02d   %s" % [i+1,NAMES[i]])
		b.name="Sport%d"%int(SPORTS[i]);b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode=true;b.button_group=group
		b.pressed.connect(select_sport.bind(int(SPORTS[i])))
		sports.append(b)
	weight_row=HBoxContainer.new();entry_col.add_child(weight_row)
	var weight_title:=caption(weight_row,"Общий вес штанги, кг",17,Club.PAPER)
	weight_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bench_input=SpinBox.new();bench_input.min_value=20;bench_input.max_value=Plates.MAX_TOTAL;bench_input.step=2.5;bench_input.value=50
	bench_input.custom_minimum_size.x=125;weight_row.add_child(bench_input)
	bench_input.value_changed.connect(func(_value:float): refresh_rules())
	rules=caption(entry_col,"",17,Club.PAPER)
	mark=caption(entry_col,"",15,Club.MUTED)
	common_weight=action(entry_col,"Взять общий вес");common_weight.hide()
	common_weight.tooltip_text="Подставить самый тяжёлый общий вес из двух журналов. Приглашение не отправляется."
	common_weight.pressed.connect(apply_common_weight)
	status_text=caption(outer,"",16,Club.TICKET)
	var footer:=HBoxContainer.new();footer.add_theme_constant_override("separation",8);outer.add_child(footer)
	back=action(footer,"Назад");back.tooltip_text="Закрыть без приглашения · Esc";back.pressed.connect(close_dialogue)
	together=action(footer,"Подход вместе");together.tooltip_text="Один снаряд, два реальных подхода по очереди, без турнирной награды.";together.pressed.connect(submit.bind(true))
	send=action(footer,"Вызвать на 1×1");send.theme_type_variation=&"DvorPrimary";send.size_flags_stretch_ratio=1.5;send.pressed.connect(submit)
	dialogue_shell.minimum_size_changed.connect(fit,CONNECT_DEFERRED)
	get_viewport().size_changed.connect(fit,CONNECT_DEFERRED)
	resized.connect(fit);fit();hide();UI.attach(self,back)

var applied_density:float=-1.0

func size_metrics(node:Control, factor:float)->void:
	# Scale actual metrics, not Control.scale: magnifying a rasterized small
	# font makes Russian text blurry on the 800px and 1280px Windows presets.
	if not node.has_meta("match_base_min"):
		node.set_meta("match_base_min",node.custom_minimum_size)
	node.custom_minimum_size=(Vector2(node.get_meta("match_base_min"))*factor).round()
	if node is Label or node is Button or node is LineEdit:
		if not node.has_meta("match_base_text"):node.set_meta("match_base_text",node.get_theme_font_size("font_size"))
		node.add_theme_font_size_override("font_size",roundi(float(node.get_meta("match_base_text"))*factor))
	if node is BoxContainer:
		if not node.has_meta("match_base_gap"):node.set_meta("match_base_gap",node.get_theme_constant("separation"))
		node.add_theme_constant_override("separation",roundi(float(node.get_meta("match_base_gap"))*factor))
	for child in node.get_children():
		if child is Control:size_metrics(child,factor)

func fit() -> void:
	if not is_instance_valid(dialogue_shell):return
	# A fixed logical card becomes 241 px wide in a real 800 px window.
	# Keep controls readable without scaling the 3D world or the rest of the HUD.
	if not is_inside_tree() or not is_instance_valid(get_viewport()):return
	var axes:=get_viewport().get_stretch_transform().get_scale()
	var pixels:=maxf(0.25,minf(axes.x,axes.y))
	var zoom:=clampf(0.90/pixels,1.0,3.6)
	var pad:=clampf((minf(size.x,size.y)*pixels-450.0)*.06+7.0,7.0,24.0)/pixels
	if not is_equal_approx(zoom,applied_density):
		applied_density=zoom
		size_metrics(dialogue_shell,zoom)
		size_metrics(bench_input.get_line_edit(),zoom)
		dialogue_shell.add_theme_stylebox_override("panel",Club.plate(Club.BOARD,Club.WATER,roundi(18*zoom),true))
	var extent:=Vector2(minf(680*zoom,maxf(1,size.x-2*pad)),minf(505*zoom,maxf(1,size.y-2*pad)))
	dialogue_shell.size=extent
	dialogue_shell.position=((size-extent)*.5).floor()

func open_for(id:int,provider:Callable,awaiting:bool=false,own_book:Callable=Callable()) -> void:
	if target_id>=0:close_dialogue()
	if id<0 or not provider.is_valid():return
	var data:Dictionary=provider.call()
	if data.is_empty() or not data.get("profile") is Dictionary:return
	target_id=id;source=provider;local_records=own_book;waiting=awaiting;submitting=false;selected_ex=0
	heading.text=Origins.display_name(data.profile,id)
	kicker.text="Сначала подход соперника, затем твой. Один и тот же снаряд для обоих."
	bench_input.value=50;body_scroll.scroll_vertical=0;show();present();fit.call_deferred()

func confirm_ready() -> void:
	if visible and waiting:
		waiting=false;present();sports[SPORTS.find(selected_ex)].grab_focus()

func present() -> void:
	for i in range(sports.size()):
		sports[i].disabled=waiting or submitting
		sports[i].set_pressed_no_signal(SPORTS[i]==selected_ex)
	send.disabled=waiting or submitting
	together.disabled=waiting or submitting
	bench_input.editable=not waiting and not submitting
	status_text.visible=waiting or submitting
	status_text.text="Проверяем, свободен ли соперник…" if waiting else ("Приглашение отправляется…" if submitting else "")
	refresh_rules()

func select_sport(ex:int) -> void:
	if waiting or submitting or not visible or ex not in SPORTS:return
	selected_ex=ex;present()

func refresh_rules() -> void:
	if not is_instance_valid(mark):return
	var idx:=SPORTS.find(selected_ex)
	if idx<0:return
	weight_row.visible=selected_ex==6
	rules.text=RULES[idx]
	common_weight.visible=selected_ex==6 and source.is_valid() and local_records.is_valid()
	if not source.is_valid():mark.text="";return
	var opponent:=opponent_profile()
	if opponent.is_empty():
		common_weight.hide();mark.text="Данные соперника недоступны.";return
	var theirs:Variant=opponent.get("records")
	var peer:=marks_for(theirs,selected_ex)
	var kg:float=bench_input.value if selected_ex==6 else 0.0
	var key:=roundi(kg*2.0)
	var other:=mark_at(peer,key,theirs is Dictionary)
	if not local_records.is_valid():
		mark.text="Личный результат соперника в этих условиях: "+other;return
	var mine_raw:Variant=local_records.call()
	var mine:=marks_for(mine_raw,selected_ex)
	mark.text="В этих условиях\nВы: %s  ·  Соперник: %s"%[mark_at(mine,key,mine_raw is Dictionary),other]
	if selected_ex!=6:return
	var common:=shared_bar(mine,peer)
	common_weight.disabled=waiting or submitting or common<0
	common_weight.text="Взять общий вес: %s кг"%String.num(common*.5,1).trim_suffix(".0").replace(".",",") if common>=0 else "Нет общего веса с записью"

# An exact-condition lookup of earned repetitions/hold time. The journal
# validates encoding and grip; reject damaged older bench weights and reps.
static func marks_for(raw:Variant,ex:int)->Dictionary:
	var values:Dictionary={}
	if not raw is Dictionary:return values
	for row in Book.record_rows(raw):
		if row.ex!=ex or row.grip!=0:continue
		if ex==6 and not Plates.representable(row.kg):continue
		if ex!=6 and row.kg!=0.0:continue
		if row.value>=9007199254740992.0 or (ex!=4 and row.value!=floorf(row.value)):continue
		values[roundi(float(row.kg)*2.0)]=row.value
	return values

func mark_at(table:Dictionary,key:int,known:bool)->String:
	if not known:return "нет данных"
	return result_text(selected_ex,table[key]) if table.has(key) else "пока нет записи"

static func shared_bar(left:Dictionary,right:Dictionary)->int:
	var best:=-1
	for key:int in left:
		if key>best and right.has(key):best=key
	return best

func opponent_profile()->Dictionary:
	if not source.is_valid():return {}
	var data:Variant=source.call()
	if not data is Dictionary or data.get("id",target_id)!=target_id or not data.get("profile") is Dictionary:return {}
	return data.profile

func apply_common_weight()->void:
	if not visible or waiting or submitting or selected_ex!=6 or not source.is_valid() or not local_records.is_valid():return
	# Re-read on activation: a stale button must never reuse another resident's mark.
	var opponent:=opponent_profile()
	if opponent.is_empty():refresh_rules();return
	var common:=shared_bar(marks_for(local_records.call(),6),marks_for(opponent.get("records"),6))
	if common>=0:bench_input.value=common*0.5
	refresh_rules()

func submit(shared:bool=false) -> void:
	if not visible or waiting or submitting or target_id<0 or selected_ex not in SPORTS:return
	if not source.is_valid() or (source.call() as Dictionary).is_empty():close_dialogue();return
	if selected_ex==6 and bench_input.get_line_edit().has_focus():bench_input.apply()
	var weight:=bench_input.value if selected_ex==6 else 0.0
	if selected_ex==6 and not Plates.representable(weight):
		show_error("Такой вес не помещается на гриф. Выбери соседнее достижимое значение.");return
	submitting=true;present()
	if shared:shared_requested.emit(target_id,selected_ex,weight)
	else:duel_requested.emit(target_id,selected_ex,weight)

func show_error(message:String) -> void:
	if not visible:return
	submitting=false;present();status_text.text=message;status_text.show()

func close_dialogue() -> void:
	var previous:=target_id;target_id=-1;waiting=false;submitting=false;source=Callable();local_records=Callable();common_weight.hide();mark.text="";hide()
	if previous>=0:dialogue_closed.emit(previous)

static func weight_text(row: Dictionary) -> String:
	var kg := float(row.kg)
	var ex := int(row.ex)
	if ex>=22 and ex<=27:
		if not Train.actual_load(ex,kg):return "вес неизвестен"
		var mass_text:=str(roundi(kg)) if is_equal_approx(kg,roundf(kg)) else String.num(kg,1).replace(".",",")
		return mass_text+(" кг на гантель" if ex>=24 else " кг всего")
	var detail := "%.1f кг" % kg if ex==6 else ("свой вес" if kg==0.0 else "+%.1f кг" % kg)
	if ex==0:
		detail+=" · "+str(Book.GRIPS[int(row.grip)])
	return detail

static func result_text(ex: int,value: float) -> String:
	return "%.1f с" % (floorf(value*10.0)/10.0) if Train.is_hold(ex) else "%d повт." % floori(value)

static func activity(state: Array) -> String:
	if state.size()!=19:
		return "отдых"
	if int(state[11])==1:
		return "восстанавливается после неудачи"
	if int(state[4])==1:
		var ex := clampi(int(state[5]),0,Book.EXERCISES.size()-1)
		return str(Book.EXERCISES[ex])+" · "+weight_text({"ex":ex,"kg":float(state[9]),"grip":int(state[10])})
	return "идёт к снаряду" if float(state[16])>0.1 else "отдыхает"
