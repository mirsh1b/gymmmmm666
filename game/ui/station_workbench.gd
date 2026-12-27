extends ColorRect
## One preparation screen for existing equipment transactions; never edits a live or scored set.
const Plates=preload("res://plate_load.gd")
const Iron=preload("res://free_weights.gd")
const Readout=preload("res://ui/training_readout.gd")
const PC=preload("res://pc_desktop.gd")
const Club=preload("res://club_ui.gd")
var game:Node
var trigger:=Button.new()
var panel:=PanelContainer.new()
var column:=VBoxContainer.new()
var topic:=Label.new()
var mass:=Label.new()
var detail:=Label.new()
var picker:=HFlowContainer.new()
var adjust:=HBoxContainer.new()
var down:=Button.new()
var up:=Button.new()
var previous:=Button.new()
var close:=Button.new()
var chips:Array[Button]=[]
var weight_kind:=""
var selected_ex:=-1
var fonts:Dictionary={}
func blocked()->bool:
	return not game.mounted or game.active or game.failed or game.dismounting or game.death_time>0.0 or game.sport_meet.locked() or str(game.npc_crowd.duel.get("phase",""))=="player"
func kind()->String:
	if game.exercise==6:return "bench"
	if game.exercise==23:return "ez"
	if Iron.is_dumbbell(game.exercise):return "db"
	if game.exercise==game.Balance.SQUAT:return "squat"
	if game.exercise==29:return "belt"
	if game.exercise<6:return "vest" if game.exercise==1 else "belt"
	return "body"
func setup(session:Node,parent:Control)->void:
	game=session;name="StationWorkbench";hide();color=Color(.03,.045,.054,.91);mouse_filter=Control.MOUSE_FILTER_STOP;parent.add_child(self);set_process(false);set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	trigger.text="Настроить нагрузку";trigger.accessibility_name="Рабочая нагрузка на этом снаряде";trigger.focus_mode=FOCUS_ALL;trigger.add_theme_font_size_override("font_size",17);var list:Node=game.station_heading.get_parent();list.add_child(trigger);list.move_child(trigger,game.station_heading.get_index()+1);trigger.pressed.connect(open)
	add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER);panel.add_child(column)
	var top:=HBoxContainer.new();column.add_child(top);fonts[topic]=18;topic.size_flags_horizontal=Control.SIZE_EXPAND_FILL;topic.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;top.add_child(topic)
	close.text="Готово [Esc]";fonts[close]=15;top.add_child(close);close.pressed.connect(dismiss)
	mass.add_theme_color_override("font_color",Club.TICKET);mass.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;fonts[mass]=23;column.add_child(mass)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;detail.add_theme_color_override("font_color",Club.WATER);fonts[detail]=15;column.add_child(detail)
	column.add_child(picker);column.add_child(adjust)
	for pair in [[down,"−  Меньше",-1],[up,"Больше  +",1]]:
		var button:Button=pair[0];button.text=pair[1];button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;fonts[button]=17;adjust.add_child(button);button.pressed.connect(change.bind(pair[2]))
	previous.text="Снять крайнюю пару";fonts[previous]=16;column.add_child(previous);previous.pressed.connect(remove_pair)
	resized.connect(fit)
func open()->void:
	if not game.session_ready or game.returning_to_menu or blocked() or game.modal_ui_open():return
	weight_kind=kind();selected_ex=game.exercise;populate();show();refresh();fit();set_process(true);close.grab_focus()
func dismiss()->void:
	if not visible:return
	hide();set_process(false);selected_ex=-1
	if trigger.is_inside_tree() and trigger.is_visible_in_tree():trigger.grab_focus()
	game.sync_menu_keys()
func _process(_dt:float)->void:
	if not game.session_ready or game.returning_to_menu or blocked() or selected_ex!=game.exercise:dismiss()
func _input(e:InputEvent)->void:
	if not is_visible_in_tree() or not e is InputEventKey or not e.pressed or e.echo:return
	var overlay:=get_node_or_null("../AthleteDashboard") as Control
	if is_instance_valid(overlay) and overlay.visible:return
	var key:int=e.physical_keycode if e.physical_keycode else e.keycode
	if key in [KEY_ESCAPE,KEY_E]:dismiss();get_viewport().set_input_as_handled()
	elif key in [KEY_KP_ADD,KEY_KP_SUBTRACT]:change(1 if key==KEY_KP_ADD else -1);get_viewport().set_input_as_handled()
func populate()->void:
	# Fixed for the whole open session; a click never rebuilds the picker or steals its focus.
	for old in chips:fonts.erase(old);picker.remove_child(old);old.queue_free()
	chips.clear()
	if weight_kind not in ["bench","ez","squat"]:return
	var values:Array=Iron.SCOTT_VALUES if weight_kind=="ez" else Plates.VALUES
	for ix in values.size():
		var b:=Button.new();b.text="2 × "+Readout.kg(values[ix]);b.tooltip_text="Надеть пару: два диска по %s кг"%Readout.kg(values[ix]);b.accessibility_name=b.tooltip_text;fonts[b]=15;picker.add_child(b);chips.append(b);b.pressed.connect(add_pair.bind(ix))
func change(direction:int)->void:
	if not visible or blocked() or selected_ex!=game.exercise or weight_kind in ["bench","ez","body"]:return
	var original:Button=game.plus if direction>0 else game.minus
	if original.disabled or not original.is_visible_in_tree():return
	original.pressed.emit();refresh()
func add_pair(ix:int)->void:
	if not visible or blocked() or selected_ex!=game.exercise or ix<0 or ix>=chips.size() or chips[ix].disabled:return
	game.bench_plate_select.select(ix);game.refresh_hud()
	if not game.bench_add.disabled:game.bench_add.pressed.emit()
	refresh()
func remove_pair()->void:
	if not visible or blocked() or selected_ex!=game.exercise or game.bench_remove.disabled:return
	game.bench_remove.pressed.emit();refresh()
func refresh()->void:
	topic.text=game.NAMES[game.exercise];topic.tooltip_text=topic.text
	var bar:=weight_kind in ["bench","ez","squat"]
	picker.visible=bar;previous.visible=bar;adjust.visible=(not bar and weight_kind!="body") or weight_kind=="squat"
	var amount:String=Readout.kg(game.mass)
	match weight_kind:
		"bench","ez","squat":
			var ez:=weight_kind=="ez";var stack:Array=game.scott_stack if ez else (game.squat_stack if weight_kind=="squat" else game.bench_stack);var available:Array=Iron.SCOTT_VALUES if ez else Plates.VALUES
			mass.text="%s кг  ·  штанга целиком"%amount
			var room:="%d/%d пар"%[stack.size(),Iron.SCOTT_PAIRS] if ez else "%d/%d мм"%[Plates.used_mm(stack),Plates.SLEEVE_MM]
			detail.text="Гриф %s кг   ·   %s   ·   достижимо до %s кг\nНажми номинал, чтобы надеть по диску с каждой стороны."%[Readout.kg(Iron.SCOTT_BAR if ez else Plates.BAR),room,Readout.kg(Iron.SCOTT_MAX if ez else Plates.MAX_TOTAL)]
			for i in chips.size():chips[i].disabled=blocked() or not (Iron.can_add_scott(stack,available[i]) if ez else Plates.can_add(stack,available[i]))
			previous.disabled=blocked() or stack.is_empty();previous.text="Снять крайнюю пару → %s кг"%Readout.kg(game.mass-2.*float(stack.back())) if not stack.is_empty() else "Крайних дисков нет"
		"db":
			mass.text="%s кг  ·  одна гантель"%amount;detail.text="%d номиналов от %s до %s кг. Вес указан за одну гантель, не за пару."%[Iron.DB_LOADS.size(),Readout.kg(Iron.DB_LOADS.front()),Readout.kg(Iron.DB_LOADS.back())]
		"belt","vest":
			mass.text="+%s кг  ·  %s"%[amount,"жилет" if weight_kind=="vest" else "дополнительный груз"];detail.text="Сверх массы тела. Шаг 2,5 кг, предел +%s кг."%Readout.kg(game.Balance.max_weight(game.exercise)) if game.weight_available() or game.exercise==29 else "Нагрузка пока закрыта: сначала освой упражнение без веса."
		_:mass.text="Собственный вес";detail.text="У этого упражнения нет регулируемого отягощения."
	down.disabled=game.minus.disabled or blocked();up.disabled=game.plus.disabled or blocked()
func fit()->void:
	if not visible or not is_inside_tree():return
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y);var pref:=float(PC.HUD_TEXT[game.hud_text_index]);var content_h:float=(320. if weight_kind=="squat" else (272. if weight_kind in ["bench","ez"] else (175. if weight_kind=="body" else 203.))) * pref
	var extent:=Vector2(minf(610.,size.x*px-18.),minf(content_h,size.y*px-14.))/px
	panel.offset_left=-extent.x/2;panel.offset_right=extent.x/2;panel.offset_top=-extent.y/2;panel.offset_bottom=extent.y/2
	panel.add_theme_stylebox_override("panel",Club.plate(Club.BOARD,Club.LINE,roundi(11./px),true));column.add_theme_constant_override("separation",roundi(7./px))
	for item in fonts:item.add_theme_font_size_override("font_size",roundi(float(fonts[item])*pref/px))
	for b in chips:b.custom_minimum_size=Vector2(70.*pref,29.*pref)/px
