extends ColorRect
## Read-only career dashboard. Does not award load, modify body data, or end a live set.
const Shape=preload("res://anatomical_physique.gd")
const Composition=preload("res://career_composition.gd")
const Balance=preload("res://training_balance.gd")
const PC=preload("res://pc_desktop.gd")
const Club=preload("res://club_ui.gd")
const Premium=preload("res://ui/entrance/premium_ui.gd")
var game:Node
var panel:=PanelContainer.new()
var body:=VBoxContainer.new()
var title:=Label.new()
var summary:=Label.new()
var tabs:=HBoxContainer.new()
var scroll:=ScrollContainer.new()
var pages:=VBoxContainer.new()
var muscles:=GridContainer.new()
var performance:=VBoxContainer.new()
var table:=GridContainer.new()
var grip:=Label.new()
var body_details:Label
var condition_details:Label
var inspect_action:Button
var activity:=Label.new()
var current_set:=VBoxContainer.new()
var dose_grid:=GridContainer.new()
var dose_heading:Label
var dose_legend:Label
var dose_names:Array[Label]=[]
var dose_values:Array[Label]=[]
var muscle_names:Array[Label]=[]
var muscle_values:Array[Label]=[]
var bars:Array[ProgressBar]=[]
var cells:Array=[]
var fonts:Dictionary={}
var clock:=0.
var back:=Button.new()
var previous_focus:WeakRef
func _label(parent:Control,caption:String,pt:int,tone:=Color.WHITE)->Label:
	var item:=Label.new();item.text=caption;item.add_theme_color_override("font_color",tone);fonts[item]=pt;parent.add_child(item);return item
func setup(session:Node,parent:Control)->void:
	game=session;name="AthleteDashboard";z_index=4;hide();color=Color(.041,.067,.057,.92);mouse_filter=Control.MOUSE_FILTER_STOP
	parent.add_child(self);set_process(false);set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER);panel.add_child(body)
	var top:=HBoxContainer.new();body.add_child(top)
	title.text="Карта атлета";title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;fonts[title]=22;top.add_child(title)
	back.text="Закрыть [Tab]";fonts[back]=15;top.add_child(back);back.pressed.connect(dismiss)
	summary.add_theme_color_override("font_color",Club.WATER);fonts[summary]=15;summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.add_child(summary)
	body.add_child(tabs)
	for t in ["Мышцы","Сила и нагрузка","Текущий подход"]:
		var button:=Button.new();button.text=t;button.icon=Premium.icon(["muscle","strength","dose"][tabs.get_child_count()]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;fonts[button]=15;tabs.add_child(button);button.pressed.connect(show_page.bind(button.get_index()))
	body.add_child(scroll);scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.follow_focus=true;scroll.add_child(pages);pages.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pages.add_child(muscles);muscles.columns=2
	for region in Shape.REGION_NAMES:
		var tile:=PanelContainer.new();tile.add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,5));tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL;muscles.add_child(tile)
		var col:=VBoxContainer.new();tile.add_child(col);var row:=HBoxContainer.new();col.add_child(row)
		var key:=_label(row,region,16);key.size_flags_horizontal=Control.SIZE_EXPAND_FILL;muscle_names.append(key)
		muscle_values.append(_label(row,"",15,Club.TICKET));var bar:=ProgressBar.new();bar.max_value=100;bar.show_percentage=false;col.add_child(bar);bars.append(bar)
	pages.add_child(performance);fonts[grip]=15;grip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;performance.add_child(grip);performance.add_child(table);table.columns=5
	for h in ["Группа","Сила","Выносливость","Утомление","Нагрузка¹"]:_label(table,h,14,Club.WATER)
	for group in session.MUSCLES:
		var row:Array=[];var axis:=_label(table,group,15);axis.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.append(axis)
		for k in 4:row.append(_label(table,"",15))
		cells.append(row)
	var legend:=_label(performance,"¹ Игровая нагрузка последнего завершённого подхода в этом сеансе.",13,Club.WATER);legend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	# Every measurement formerly accessible only by standing on the yard scale.
	# Always real career tissue (including paid height), never the F2 model preview.
	body_details=_label(performance,"",15,Club.TICKET);body_details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	condition_details=_label(performance,"",14,Club.WATER);condition_details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	# Existing finish_set updates this label with the same last-set limiter.
	game.load_label=_label(performance,"Нагрузка последнего подхода",14,Club.WATER);game.load_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	inspect_action=Button.new();fonts[inspect_action]=14;performance.add_child(inspect_action)
	inspect_action.pressed.connect(func():dismiss();game.toggle_model_preview())
	# The current set is read-only and uses exactly the same regional dose as
	# growth_step at finish_set. No speculative permanent growth or kg.
	pages.add_child(current_set)
	dose_heading=_label(current_set,"",15,Club.WATER);dose_heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var dose_caption:=_label(current_set,"Накопленная доза мышцам",15,Club.WATER);dose_caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	current_set.add_child(dose_grid);dose_grid.columns=2
	for region in Shape.REGION_NAMES:
		var dose_tile:=PanelContainer.new();dose_tile.add_theme_stylebox_override("panel",Club.plate(Club.PANEL,Club.LINE,5));dose_tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL;dose_grid.add_child(dose_tile)
		var dose_row:=HBoxContainer.new();dose_tile.add_child(dose_row)
		var dose_key:=_label(dose_row,region,16);dose_key.size_flags_horizontal=Control.SIZE_EXPAND_FILL;dose_names.append(dose_key)
		dose_values.append(_label(dose_row,"0",15,Club.TICKET))
	dose_legend=_label(current_set,"Игровые единицы, не кг и не проценты. Доза за чистые повторы и зачтённые удержания. Постоянные показатели меняются в конце подхода.",13,Club.WATER);dose_legend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	fonts[activity]=13;activity.add_theme_color_override("font_color",Club.WATER);body.add_child(activity)
	resized.connect(fit);show_page(0)
func show_page(index:int)->void:
	muscles.visible=index==0;performance.visible=index==1;current_set.visible=index==2;scroll.scroll_vertical=0
	if index==2:refresh_current_set()
	for i in tabs.get_child_count():tabs.get_child(i).theme_type_variation=&"DvorPrimary" if i==index else &""
func fit()->void:
	if not is_inside_tree() or not visible:return
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y);var pref:=float(PC.HUD_TEXT[game.hud_text_index]);var available:=size*px
	var extent:=Vector2(minf(900.,available.x-20.),minf(530.,available.y-16.))/px;panel.offset_left=-extent.x/2;panel.offset_top=-extent.y/2;panel.offset_right=extent.x/2;panel.offset_bottom=extent.y/2
	panel.add_theme_stylebox_override("panel",Club.plate(Club.BOARD,Club.LINE,roundi(10./px),true))
	for item in fonts:item.add_theme_font_size_override("font_size",roundi(float(fonts[item])*pref/px))
	for tab:Button in tabs.get_children():tab.add_theme_constant_override("icon_max_width",roundi(13.*pref/px));tab.add_theme_constant_override("h_separation",roundi(5./px))
	body.add_theme_constant_override("separation",roundi(5./px));muscles.add_theme_constant_override("h_separation",roundi(8./px));muscles.add_theme_constant_override("v_separation",roundi(5./px));table.add_theme_constant_override("h_separation",roundi(8./px));table.add_theme_constant_override("v_separation",roundi(4./px))
	dose_grid.add_theme_constant_override("h_separation",roundi(8./px));dose_grid.add_theme_constant_override("v_separation",roundi(5./px));current_set.add_theme_constant_override("separation",roundi(5./px))
	for b in bars:b.custom_minimum_size.y=5./px
func refresh()->void:
	var c:=Composition.stats(game.composition_v1,game.height_cm,game.growth,game.physique,float(game.local_pump.max()),game.Composition.conditioning(game.strength,game.endurance));var regions:Array=c.regions
	title.text="Карта атлета  /  "+game.nickname
	summary.text="%d см   ·   %.1f кг   ·   жир %.1f%%   ·   %d ккал"%[game.height_cm,game.body_mass(),c.fat_percent,roundi(game.nutrition.kcal)]
	body_details.text="Мышцы %.1f кг   ·   жир %.1f кг   ·   игровая форма %.0f%%   ·   падения %d"%[c.muscle_kg,c.fat_kg,100.0*c.fitness,game.deaths]
	condition_details.text="Игровые индексы: рельеф %d%%   ·   венозность %d%%   ·   памп %d%%"%[roundi(100.*c.definition),roundi(100.*c.vascularity),roundi(100.*c.pump)]
	inspect_action.text="Следующая стадия [F2]" if game.preview_stage>=0 else "Осмотреть модель [F2]"
	inspect_action.disabled=game.mounted or game.watch_id>=0 or game.death_time>0. or game.slip_time>0.
	for i in muscle_values.size():
		var pct:=clampf(100.*float(regions[i])/Balance.MAX_GROWTH,0.,100.);muscle_values[i].text="%.1f%%"%pct;bars[i].value=pct
	grip.text="Хват %.1f   ·   Выносливость хвата %.1f   ·   Утомление хвата %.0f%%   ·   Взрывность %.1f"%[game.grip_strength,game.grip_endurance,game.grip_fatigue,game.explosive_power]
	for i in cells.size():
		cells[i][1].text="%.1f"%game.strength[i];cells[i][2].text="%.1f"%game.endurance[i];cells[i][3].text="%.0f%%"%game.fatigue[i];cells[i][4].text="%.2f"%game.last_load[i]
	activity.text="Подход продолжается  ·  Tab / Esc: назад" if game.active else "Tab / Esc: назад"
	if current_set.visible:refresh_current_set()
func dose_text(amount:float)->String:
	if amount<=0.:return "0"
	if amount<.001:return "<0,001"
	return ("%.3f"%amount).replace(".",",")
func refresh_current_set()->void:
	var earned:Array=[0.,0.,0.,0.,0.,0.,0.,0.]
	if game.active:
		# Keep cumulative regional stimulus, not the uncredited pending dose.
		earned=Shape.region_doses(game.earned_growth,game.earned_visual_grip,game.exercise,game.grip)
		if game.exercise==9 or game.exercise in Balance.STATICS:
			dose_heading.text="%s  ·  Текущее зачтённое удержание: %.1f с"%[game.NAMES[game.exercise],game.credited_hold]
		else:dose_heading.text="%s  ·  Чистых повторов: %d"%[game.NAMES[game.exercise],game.reps]
	else:dose_heading.text="Нет активного подхода"
	for i in dose_values.size():
		dose_values[i].text=dose_text(float(earned[i]))
		dose_values[i].accessibility_name=Shape.REGION_NAMES[i]+": "+dose_values[i].text+" игровых единиц"
func reveal()->void:
	if visible or not game.session_ready or game.returning_to_menu:return
	var owner:=get_viewport().gui_get_focus_owner();previous_focus=weakref(owner) if owner else null
	show();show_page(0);refresh();fit();clock=0.;set_process(true)
func dismiss()->void:
	if not visible:return
	hide();set_process(false)
	var owner:Control=previous_focus.get_ref() if previous_focus else null
	if is_instance_valid(owner) and owner.is_visible_in_tree() and owner.focus_mode!=FOCUS_NONE:owner.grab_focus()
	previous_focus=null
func _process(dt:float)->void:
	if not is_instance_valid(game) or game.returning_to_menu or not game.session_ready or game.modal_ui_open():dismiss();return
	clock+=dt
	if clock>=.2:clock=0.;refresh()
func handle(event:InputEvent)->bool:
	if not event is InputEventKey or not event.pressed or event.echo:return false
	var key:int=event.physical_keycode if event.physical_keycode else event.keycode
	if visible and key in [KEY_ESCAPE,KEY_TAB]:dismiss();return true
	if visible:return false
	if key!=KEY_TAB or event.is_command_or_control_pressed() or event.alt_pressed or event.shift_pressed:return false
	var typing:=get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit
	# Text fields and already-open modal dialogs retain their keyboard focus traversal.
	if typing or game.modal_ui_open():return false
	reveal();return true
