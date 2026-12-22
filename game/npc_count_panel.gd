extends PanelContainer
## Pause > Settings > Yard. Drafts never masquerade as an applied population.
const Club=preload("res://club_ui.gd")
var read_state:Callable
var apply_count:Callable
var current_label:Label
var chosen_label:Label
var note:Label
var slider:HSlider
var minus_one:Button
var plus_one:Button
var apply_button:Button
var dirty:=false
var syncing:=false
var elapsed:=0.0
var last_state:Dictionary={}
var feedback:=""
var metrics_density:float=-1.0
var body:VBoxContainer
var folio:HBoxContainer

func setup(reader:Callable,writer:Callable)->void:
	read_state=reader
	apply_count=writer
	if is_node_ready():refresh(true)

func text(parent:Control,words:String,points:int,tone:Color)->Label:
	var item:=Label.new()
	item.text=words
	item.add_theme_font_size_override("font_size",points)
	item.add_theme_color_override("font_color",tone)
	item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item

func _ready()->void:
	add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,16,true))
	body=VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	add_child(body)
	folio=Club.folio(body,"NPC","НАСЕЛЕНИЕ ДВОРА")
	current_label=text(body,"",24,Club.PAPER)
	chosen_label=text(body,"",18,Club.WATER)
	slider=HSlider.new()
	slider.name="NpcCountSlider"
	slider.step=1
	slider.custom_minimum_size.y=42
	slider.focus_mode=Control.FOCUS_ALL
	slider.tooltip_text="Число спортсменов во дворе. Стрелки меняют значение по одному."
	var adjust:=HBoxContainer.new()
	adjust.add_theme_constant_override("separation",10)
	body.add_child(adjust)
	minus_one=one_step(adjust,"−",-1)
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.accessibility_name="Число спортсменов"
	adjust.add_child(slider)
	plus_one=one_step(adjust,"+",1)
	slider.value_changed.connect(change_draft)
	apply_button=Button.new()
	apply_button.name="ApplyNpcCount"
	apply_button.text="Применить"
	apply_button.custom_minimum_size.y=44
	apply_button.theme_type_variation=&"DvorPrimary"
	apply_button.focus_mode=Control.FOCUS_ALL
	body.add_child(apply_button)
	apply_button.pressed.connect(apply_draft)
	note=text(body,"",16,Club.MUTED)
	get_viewport().size_changed.connect(fit_density,CONNECT_DEFERRED)
	visibility_changed.connect(sync_visibility)
	fit_density()
	sync_visibility()

func one_step(row:HBoxContainer,symbol:String,delta:int)->Button:
	var b:=Button.new()
	b.text=symbol;b.focus_mode=Control.FOCUS_ALL
	b.accessibility_name="На одного меньше" if delta<0 else "На одного больше"
	b.tooltip_text=b.accessibility_name
	row.add_child(b)
	b.pressed.connect(func():
		if slider.editable:slider.value=clampi(roundi(slider.value)+delta,int(slider.min_value),int(slider.max_value)))
	return b

func fit_density()->void:
	if not is_instance_valid(note):return
	if not is_inside_tree() or not is_instance_valid(get_viewport()):return
	var axes:=get_viewport().get_stretch_transform().get_scale()
	var factor:=clampf(.90/maxf(.25,minf(axes.x,axes.y)),1.0,3.6)
	if is_equal_approx(factor,metrics_density):return
	metrics_density=factor
	# Use actual font metrics instead of scaling a rendered texture. At the
	# default 85% desktop canvas a nominal 16pt note can otherwise be 6-9px.
	for spec in [[current_label,24],[chosen_label,18],[note,16],[apply_button,17]]:
		spec[0].add_theme_font_size_override("font_size",roundi(spec[1]*factor))
	for tag in folio.find_children("*","Label",true,false):
		tag.add_theme_font_size_override("font_size",roundi(15*factor))
	body.add_theme_constant_override("separation",roundi(10*factor))
	slider.custom_minimum_size.y=roundf(42*factor)
	for control in [minus_one,plus_one]:
		control.custom_minimum_size=Vector2(42,42)*factor
		control.add_theme_font_size_override("font_size",roundi(23*factor))
	apply_button.custom_minimum_size.y=roundf(44*factor)
	add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,roundi(16*factor),true))

func sync_visibility()->void:
	set_process(is_visible_in_tree())
	if is_visible_in_tree():
		fit_density()
		refresh(true)

func _process(dt:float)->void:
	elapsed+=dt
	if elapsed>=0.35:
		elapsed=0.0
		refresh()

func refresh(reset:bool=false)->void:
	var state:Dictionary={}
	if read_state.is_valid():
		var raw:Variant=read_state.call()
		if raw is Dictionary:state=raw
	if reset:
		dirty=false
		feedback=""
	if not reset and state==last_state:return
	if not reset and state!=last_state:feedback=""
	last_state=state.duplicate()
	if not (state.has("min") and state.has("max") and state.has("current")):
		slider.editable=false; minus_one.disabled=true; plus_one.disabled=true; apply_button.disabled=true
		current_label.text="Данные о спортсменах пока недоступны"
		chosen_label.text="";note.text=""
		return
	var lo:=int(state.min);var hi:=maxi(lo,int(state.max));var actual:=int(state.current)
	var writable:=bool(state.get("editable",false)) and apply_count.is_valid()
	syncing=true
	slider.min_value=lo;slider.max_value=hi;slider.editable=writable
	current_label.text="Сейчас во дворе: %d"%actual
	var pending:=int(state.get("pending",-1))
	if not writable or not dirty or int(slider.value)==(pending if pending>=lo else actual):
		dirty=false
		slider.set_value_no_signal(clampi(pending if pending>=lo and pending!=actual else actual,lo,hi))
	syncing=false
	update_view()

func change_draft(_number:float)->void:
	if syncing:return
	dirty=true; feedback=""
	update_view()

func update_view()->void:
	if last_state.is_empty():return
	var wanted:=roundi(slider.value);var actual:=int(last_state.get("current",0));var pending:=int(last_state.get("pending",-1))
	minus_one.disabled=not slider.editable or wanted<=int(slider.min_value)
	plus_one.disabled=not slider.editable or wanted>=int(slider.max_value)
	chosen_label.text="Выбрано: %d   ·   Диапазон: %d–%d"%[wanted,int(slider.min_value),int(slider.max_value)]
	# When a busy athlete protects a pending reduction, selecting the
	# current (larger) population must be able to cancel that target.
	apply_button.disabled=not slider.editable or wanted==(pending if pending>=int(slider.min_value) else actual)
	if not slider.editable:
		note.text=str(last_state.get("reason","Число спортсменов задаёт хозяин двора."))
	elif pending>=int(slider.min_value) and pending!=actual:
		note.text="Запрошено: %d. Сейчас во дворе по-прежнему %d."%[pending,actual]
	elif not feedback.is_empty():note.text=feedback
	else:note.text="Изменение применяется здесь, без перезапуска игры."

func apply_draft()->void:
	if apply_button.disabled or not apply_count.is_valid():return
	var requested:=roundi(slider.value)
	var accepted:bool=bool(apply_count.call(requested))
	refresh(true)
	var actual:=int(last_state.get("current",-1))
	if accepted and actual==requested:feedback="Применено: %d."%actual
	elif int(last_state.get("pending",-1))!=requested:
		feedback=str(last_state.get("reason","Не удалось изменить число спортсменов сейчас."))
	update_view()
