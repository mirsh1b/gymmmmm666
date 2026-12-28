extends PanelContainer
const Club=preload("res://club_ui.gd")
const Dialogue = preload("res://npc_dialogue.gd")
const Train = preload("res://npc_training.gd")
const Physique=preload("res://anatomical_physique.gd")
const Origins = preload("res://npc_origins.gd")
const RecordData=preload("res://journal/record_data.gd")
const IRON_EXERCISES=[22,23,25]
const IRON_TITLES=["Присед со штангой","Сгибание на скамье Скотта","Тяга гантелей в наклоне"]
var legible_factor:=1.0
var preference:=1.0
var heading: Label
var body_weight: Label
var detail_scroll: ScrollContainer
var content_box: VBoxContainer
var activity: Label
var rows: Array[Label] = []
var bars: Array[ProgressBar] = []
var extra: Label
var iron_details:VBoxContainer
var iron_values:Array[Label]=[]
var cycle_button:Button
var cycle_panel:VBoxContainer
var cycle_next:Label
var cycle_rows:VBoxContainer
var cycle_source:Dictionary={}
var cycle_id:=-1
var drawn_cycle_id:=-2
var drawn_cycle_cursor:=-2
var iron_source:Variant=null
var last_iron_records:Dictionary={}
var iron_drawn:=false
var condition_details:VBoxContainer
var muscle_details:GridContainer
var detail_kind:OptionButton
var region_labels:Array[Label]=[]
var region_source:Dictionary={}
var body_details: VBoxContainer
var detail_button: Button

func make_label(parent: Node,value: String,size: int,color: Color=Color.WHITE) -> Label:
	var item := Label.new()
	item.text=value
	item.mouse_filter=Control.MOUSE_FILTER_IGNORE
	item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size",size)
	item.add_theme_color_override("font_color",color)
	parent.add_child(item)
	return item

func _ready() -> void:
	anchor_left=0.0
	anchor_top=0.0
	offset_left=16
	offset_top=16
	offset_right=408
	add_theme_stylebox_override("panel",Club.plate(Color("#18272cf7"),Club.LINE,12,true))
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	content_box=box
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation",4)
	add_child(box)
	accessibility_name="Спортсмен рядом"
	var name_row:=HBoxContainer.new()
	name_row.add_theme_constant_override("separation",10)
	box.add_child(name_row)
	heading=make_label(name_row,"",23)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body_weight=make_label(name_row,"",19,Club.WATER)
	body_weight.autowrap_mode=TextServer.AUTOWRAP_OFF
	body_weight.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	body_weight.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	activity=make_label(box,"",16,Color("#cadde8"))
	detail_button=Button.new()
	detail_button.text="Показать показатели"
	detail_button.toggle_mode=true
	detail_button.custom_minimum_size.y=36
	detail_button.focus_mode=Control.FOCUS_ALL
	box.add_child(detail_button)
	body_details=VBoxContainer.new()
	body_details.add_theme_constant_override("separation",3)
	body_details.mouse_filter=Control.MOUSE_FILTER_IGNORE
	detail_scroll=ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	detail_scroll.follow_focus=true
	box.add_child(detail_scroll)
	body_details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(body_details)
	body_details.add_child(HSeparator.new())
	detail_kind=OptionButton.new()
	detail_kind.add_item("Развитие мышц")
	detail_kind.add_item("Сила и усталость")
	detail_kind.focus_mode=Control.FOCUS_ALL
	body_details.add_child(detail_kind)
	detail_kind.item_selected.connect(show_detail_kind)
	muscle_details=GridContainer.new()
	body_details.add_child(muscle_details)
	for title in Physique.REGION_NAMES:
		var row:=HBoxContainer.new();row.size_flags_horizontal=Control.SIZE_EXPAND_FILL;muscle_details.add_child(row)
		var heading_cell:=make_label(row,str(title),16,Club.MUTED)
		heading_cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var cell:=make_label(row,"—",16,Club.WATER)
		cell.autowrap_mode=TextServer.AUTOWRAP_OFF
		cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		region_labels.append(cell)
	iron_details=VBoxContainer.new();body_details.add_child(iron_details);iron_details.hide()
	make_label(iron_details,"Самый тяжёлый зачтённый вес",15,Club.MUTED)
	for title in IRON_TITLES:
		make_label(iron_details,str(title),16)
		iron_values.append(make_label(iron_details,"",16,Club.WATER))
	iron_details.add_child(HSeparator.new())
	cycle_button=Button.new();cycle_button.text="Личная программа";cycle_button.toggle_mode=true
	cycle_button.focus_mode=Control.FOCUS_ALL;iron_details.add_child(cycle_button)
	cycle_panel=VBoxContainer.new();iron_details.add_child(cycle_panel);cycle_panel.hide()
	cycle_next=make_label(cycle_panel,"",16,Club.WATER)
	make_label(cycle_panel,"Это цикл, не расписание. Цель, усталость и свободные снаряды влияют на выбор.",15,Club.MUTED)
	cycle_rows=VBoxContainer.new();cycle_panel.add_child(cycle_rows)
	cycle_button.toggled.connect(show_cycle)
	condition_details=VBoxContainer.new();body_details.add_child(condition_details)
	make_label(condition_details,"Сила / выносливость",15,Color("#bed0de"))
	make_label(condition_details,"Полосы показывают усталость",14,Color("#ffb371"))
	for i in range(6):
		rows.append(make_label(condition_details,"",16))
		var bar := ProgressBar.new()
		bar.max_value=100.0
		bar.theme_type_variation = &"DvorFatigue"
		bar.show_percentage=false
		bar.custom_minimum_size.y=6.0
		bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
		condition_details.add_child(bar)
		bars.append(bar)
	body_details.add_child(HSeparator.new())
	extra=make_label(condition_details,"",15,Color("#bfd2e0"))
	body_details.hide();detail_scroll.hide()
	detail_button.toggled.connect(show_details)
	minimum_size_changed.connect(fit_height,CONNECT_DEFERRED)
	body_details.minimum_size_changed.connect(fit_height,CONNECT_DEFERRED)
	if get_parent_control()!=null:get_parent_control().resized.connect(fit_height,CONNECT_DEFERRED)
	else:get_viewport().size_changed.connect(fit_height,CONNECT_DEFERRED)
	hide()

func readable(user_scale:float)->void:
	if not is_inside_tree() or not is_instance_valid(detail_scroll):return
	preference=user_scale
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	legible_factor=maxf(1.,.82/px)*user_scale
	preload("res://ui_motion.gd").scale_text(self,legible_factor)
	heading.add_theme_font_size_override("font_size",roundi(19*legible_factor))
	body_weight.add_theme_font_size_override("font_size",roundi(17*legible_factor))
	muscle_details.add_theme_constant_override("h_separation",roundi(10/px));muscle_details.add_theme_constant_override("v_separation",roundi(2/px))
	for number in region_labels:
		number.get_parent().add_theme_constant_override("separation",roundi(2/px))
		number.get_parent().get_child(0).autowrap_mode=TextServer.AUTOWRAP_OFF
	detail_button.custom_minimum_size.y=28./px
	add_theme_stylebox_override("panel",Club.plate(Color("#18272cf7"),Club.LINE,roundi(5./px),true))
	fit_height.call_deferred()

func show_detail_kind(index:int)->void:
	muscle_details.visible=index==0
	condition_details.visible=index==1
	iron_details.visible=index==2 and detail_kind.item_count==3
	if iron_details.visible and body_details.visible:
		refresh_iron_results()
		if cycle_button.button_pressed:refresh_cycle()
	if not muscle_details.visible or not body_details.visible:return
	var values:Array=Physique.region_values(region_source) if not region_source.is_empty() else []
	for i in range(region_labels.size()):
		region_labels[i].text="%.1f%%"%(100.0*float(values[i])/Physique.Balance.MAX_GROWTH) if values.size()==region_labels.size() else "—"

# The record book already validates real exercise IDs, loads and repetitions.
# Rank weight within one exercise, never cross-match someone else's reps.
func refresh_iron_results()->void:
	if not iron_source is Dictionary:
		for cell in iron_values:cell.text="Нет данных"
		last_iron_records={};iron_drawn=false
		return
	if iron_drawn and iron_source==last_iron_records:return
	var best:Dictionary={}
	for row:Dictionary in RecordData.record_rows(iron_source):
		if row.ex in IRON_EXERCISES and (not best.has(row.ex) or float(row.kg)>float(best[row.ex].kg)):
			best[row.ex]=row
	for i in IRON_EXERCISES.size():
		var ex:int=IRON_EXERCISES[i]
		iron_values[i].text=(Dialogue.weight_text(best[ex])+" · "+Dialogue.result_text(ex,best[ex].value)) if best.has(ex) else "Пока нет записи"
	last_iron_records=iron_source.duplicate(true);iron_drawn=true

# Read only the saved program pointer; choosing a workout would advance the sim.
func cycle_integer(raw:Variant)->int:
	if raw is int:return raw if raw>=0 else -1
	if raw is float and is_finite(raw) and raw>=0.0 and raw<9007199254740992.0 and raw==floorf(raw):return int(raw)
	return -1

func show_cycle(expanded:bool)->void:
	cycle_panel.visible=expanded
	if expanded:refresh_cycle()
	fit_height.call_deferred()

func refresh_cycle()->void:
	var cursor:=cycle_integer(cycle_source.get("cursor"))
	if drawn_cycle_id==cycle_id and drawn_cycle_cursor==cursor:return
	var plan:Array=Origins.plan(cycle_source) if cycle_id>=0 else []
	for ex in plan:
		if not ex is int or ex<0 or ex>=RecordData.EXERCISES.size():
			plan=[];break
	if drawn_cycle_id!=cycle_id:
		for row in cycle_rows.get_children():
			cycle_rows.remove_child(row);row.queue_free()
		for i in plan.size():
			var exercise:int=plan[i]
			make_label(cycle_rows,"%d. %s"%[i+1,RecordData.EXERCISES[exercise]],16)
	drawn_cycle_id=cycle_id;drawn_cycle_cursor=cursor
	if plan.is_empty():cycle_next.text="Личная программа неизвестна"
	elif cursor<0:cycle_next.text="Позиция в цикле неизвестна"
	else:
		var step:=cursor%plan.size()
		cycle_next.text="Следующий пункт цикла · %d/%d: %s"%[step+1,plan.size(),RecordData.EXERCISES[plan[step]]]

func set_cycle_subject(profile:Dictionary,id:Variant)->void:
	if not is_instance_valid(cycle_button):return
	var slot:=cycle_integer(id)
	cycle_id=slot if slot>=0 and slot<Origins.ROSTER.size() and slot==cycle_integer(profile.get("origin_slot")) else -1
	cycle_source=profile if cycle_id>=0 else {}
	if profile.is_empty():
		if cycle_button.button_pressed:
			cycle_button.set_pressed_no_signal(false);cycle_panel.hide()
		if drawn_cycle_id!=-1:refresh_cycle()

func set_record_subject(player:bool,raw:Variant)->void:
	if not is_instance_valid(detail_kind):return
	if player:
		if detail_kind.item_count==2 and iron_source==null and not iron_drawn:return
		if detail_kind.item_count==3:
			if detail_kind.selected==2:detail_kind.select(1)
			detail_kind.remove_item(2)
		iron_source=null;last_iron_records={};iron_drawn=false
		for cell in iron_values:cell.text=""
		iron_details.hide()
	else:
		if detail_kind.item_count==2:detail_kind.add_item("Результаты в зале")
		iron_source=raw

func show_details(value:bool)->void:
	body_details.visible=value
	detail_scroll.visible=value
	detail_scroll.scroll_vertical=0
	if value:show_detail_kind(detail_kind.selected)
	detail_button.text="Скрыть показатели" if value else "Показать показатели"
	fit_height.call_deferred()

func fit_height()->void:
	# A deferred resize can run after the whole HUD is detached on return to slots.
	if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(detail_scroll):return
	var surface:=get_parent_control()
	if surface==null:return
	# A no-wrap numeric column reserves the actual font width after HUD text scaling.
	for cell in region_labels:
		var width:=ceilf(cell.get_theme_font("font").get_string_size("100.0%",HORIZONTAL_ALIGNMENT_LEFT,-1,cell.get_theme_font_size("font_size")).x)+6.
		if not is_equal_approx(cell.custom_minimum_size.x,width):cell.custom_minimum_size.x=width
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	var need:=0.
	for number in region_labels:
		var name:=number.get_parent().get_child(0) as Label
		var letters:=name.get_theme_font("font").get_string_size(name.text,HORIZONTAL_ALIGNMENT_LEFT,-1,name.get_theme_font_size("font_size")).x
		need=maxf(need,(letters+number.custom_minimum_size.x)*px+3.)
	var budget:=minf(366.,surface.size.x*px*.46)
	var desired_pair:=ceili(need*2.0+25.0)
	var paired:=body_details.visible and muscle_details.visible and desired_pair<=budget
	muscle_details.columns=2 if paired else 1
	var physical_width:=float(desired_pair) if paired else minf(224.+44.*(preference-1.),budget)
	size.x=maxf(120.,minf(physical_width/px,surface.size.x-position.x-12.))
	if detail_scroll.visible:
		var ceiling:=surface.size.y-12.
		var left:=position.x;var right:=position.x+size.x
		for other in surface.get_children():
			if other==self or not other is Control or not other.is_visible_in_tree():continue
			var rect:Rect2=other.get_rect()
			if rect.position.y>position.y+120. and rect.position.x<right and rect.end.x>left:
				ceiling=minf(ceiling,rect.position.y-8.)
		var shell:=maxf(0.,get_combined_minimum_size().y-detail_scroll.custom_minimum_size.y)
		var room:=clampf(ceiling-position.y-shell,36.,maxf(36.,surface.size.y*.61))
		var wanted:=minf(body_details.get_combined_minimum_size().y,room)
		if not is_equal_approx(detail_scroll.custom_minimum_size.y,wanted):detail_scroll.custom_minimum_size.y=wanted
	size.y=get_combined_minimum_size().y

func render_player(profile: Dictionary,state: Array,role: String,packet:Variant=[]) -> void:
	var slot := 0 if role=="host" else 1
	render({"profile":profile,"state":state,"id":slot,"player":true,"physique_packet":packet},false)

func render(data: Dictionary,watching: bool) -> void:
	var profile_value: Variant=data.get("profile",{})
	var state_value: Variant=data.get("state",[])
	if data.is_empty() or not profile_value is Dictionary or not state_value is Array or state_value.size()!=19:
		set_record_subject(true,null)
		set_cycle_subject({},null)
		hide()
		return
	var p: Dictionary=profile_value
	var s: Array=state_value
	# A missing remote appearance packet is unknown, not zero development.
	# Show no invented estimate from six distinct strength/legacy channels.
	var look:Variant=p.get("physique",{})
	var packet:Variant=data.get("physique_packet",[])
	if packet is Array and packet.size()==25:look={"groups":packet.slice(2,18)}
	region_source=look if look is Dictionary and look.get("groups") is Array and look.groups.size()==16 else {}
	var player:bool=bool(data.get("player",false))
	set_record_subject(player,p.get("records"))
	set_cycle_subject({} if player else p,null if player else data.get("id"))
	var disabled:=region_source.is_empty()
	detail_kind.set_item_disabled(0,disabled)
	if disabled and detail_kind.selected==0:detail_kind.select(1)
	if body_details.visible:show_detail_kind(detail_kind.selected)
	var display_name: String=str(p.get("nickname","")).strip_edges() if player else Origins.display_name(p)
	if display_name.is_empty():
		display_name="Игрок" if player else "Спортсмен"
	var style_id:=clampi(int(p.get("style",0)),0,Train.STYLES.size()-1)
	heading.text=display_name
	body_weight.text="%.1f кг" % Train.mass(p)
	activity.text=str(p.get("role",Train.STYLES[style_id]))+" · %d см\n"%int(p.get("height_cm",178))+Dialogue.activity(s)
	for i in range(6):
		rows[i].text="%s %d / %d" % [Dialogue.MUSCLES[i],roundi(float(p.strength[i])),roundi(float(p.endurance[i]))]
		bars[i].value=float(p.fatigue[i])
	var current := ""
	if s.size()==19 and int(s[4])==1:
		var ex := int(s[5])
		var mastery: Array=p.get("mastery",[])
		var value := float(s[18]) if Train.is_hold(ex) else float(s[17])
		current="\nПодход: "+Dialogue.result_text(ex,value)
		if ex>=0 and ex<mastery.size():
			current+=" · мастерство %.0f%%" % float(mastery[ex])
	var hint: String="Данные друга обновляются онлайн." if player else ("V / Esc — вернуться к себе" if watching else "G — вызов 1×1 · V — наблюдать")
	extra.text="Хват %.0f / %.0f · взрыв %.0f\nУсталость хвата %.0f%% · падения %d%s\n%s" % [float(p.get("grip",0.0)),float(p.get("grip_endurance",0.0)),float(p.get("power",0.0)),float(p.get("grip_fatigue",0.0)),int(p.get("deaths",0)),current,hint]
	show()
