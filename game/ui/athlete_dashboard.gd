extends ColorRect
## Read-only career dashboard. Does not award load, modify body data, or end a live set.
const Shape=preload("res://anatomical_physique.gd")
const Composition=preload("res://career_composition.gd")
const Balance=preload("res://training_balance.gd")
const PC=preload("res://pc_desktop.gd")
const Club=preload("res://club_ui.gd")
const Editorial=preload("res://ui/editorial/editorial_ui.gd")
const ATHLETE_ART=preload("res://assets/editorial/athlete_atlas.webp")
const MuscleComparison=preload("res://ui/dashboard_muscle_overview.gd")
const REGION_ART=preload("res://assets/editorial/region_icons.webp")
var game:Node
var panel:=PanelContainer.new()
var layout:HBoxContainer
var art_column:Control
var art_top:VBoxContainer
var art_caption_shell:PanelContainer
var art_title:Label
var art_brand:Label
var art_caption:Label
var metric_strip:HBoxContainer
var metric_values:Array[Label]=[]
var metric_shells:Array[PanelContainer]=[]
var region_icons:Array[TextureRect]=[]
var region_shells:Array[PanelContainer]=[]
var selected_page:=0
var style_unit:=1.
var style_pref:=1.
var body:=VBoxContainer.new()
var title:=Label.new()
var summary:=Label.new()
var tabs:=HBoxContainer.new()
var scroll:=ScrollContainer.new()
var pages:=VBoxContainer.new()
var muscles:=GridContainer.new()
var comparison:MuscleComparison
var _last_nickname: String = ""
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
var dose_caption:Label
var dose_legend:Label
var dose_names:Array[Label]=[]
var dose_values:Array[Label]=[]
var muscle_names:Array[Label]=[]
var muscle_values:Array[Label]=[]
var bars:Array[ProgressBar]=[]
var cells:Array=[]
var fonts:Dictionary={}
var clock:=0.
# Cache only the last *displayed* credited state. The live approach page
# must reflect an earned repetition/hold on the next drawn frame even at
# high FPS, without waiting for the periodic complete-dashboard refresh.
var dose_active:=false
var dose_exercise:=-1
var dose_reps:=-1
var dose_hold_tenths:=-1
var dose_growth:Array=[]
var dose_visual_grip:=-1.0
var back:=Button.new()
var previous_focus:WeakRef
func _label(parent:Control,caption:String,pt:int,tone:=Editorial.PAPER,display:=false)->Label:
	var item:=Label.new();item.text=caption;item.add_theme_color_override("font_color",tone)
	item.set_meta("editorial_display",display);fonts[item]=pt;parent.add_child(item);return item

func _region_icon(parent:Control,index:int)->TextureRect:
	var icon:=TextureRect.new();var atlas:=AtlasTexture.new();atlas.atlas=REGION_ART
	atlas.region=Rect2(float(index%4)*418.,float(index/4)*470.5,418.,470.5);atlas.filter_clip=true
	icon.texture=atlas;icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER;parent.add_child(icon);region_icons.append(icon);return icon

func _art(parent:Control)->void:
	# Original ImageGen editorial art, not a live depiction of this profile.
	# Every actual body measurement remains in the real data panel alongside.
	art_column=Control.new();art_column.clip_contents=true;parent.add_child(art_column)
	var portrait:=TextureRect.new();portrait.texture=ATHLETE_ART;portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED;portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
	art_column.add_child(portrait);portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_top=VBoxContainer.new();art_column.add_child(art_top);art_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	art_top.offset_left=14.;art_top.offset_right=-14.;art_top.offset_top=14.
	art_brand=_label(art_top,"ДВОР  /  WORKOUT",15,Editorial.PAPER,true)
	art_title=_label(art_top,"КАРТА\nАТЛЕТА",46,Editorial.PAPER,true)
	# A dark backing for the static-art disclaimer retains contrast on the photo.
	art_caption_shell=PanelContainer.new();art_column.add_child(art_caption_shell);art_caption_shell.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	art_caption_shell.offset_left=0.;art_caption_shell.offset_right=0.;art_caption_shell.offset_top=-68.;art_caption_shell.offset_bottom=0.
	art_caption_shell.add_theme_stylebox_override("panel",Editorial.plate(Color(.04,.04,.05,.91),Color(0,0,0,0),1.,8.))
	art_caption=_label(art_caption_shell,"АНАТОМИЧЕСКИЙ АТЛАС\nИллюстрация · не текущая внешность",13,Editorial.PAPER)
	art_caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func setup(session:Node,parent:Control)->void:
	game=session;name="AthleteDashboard";z_index=4;hide();color=Color(.012,.012,.017,.93);mouse_filter=Control.MOUSE_FILTER_STOP
	parent.add_child(self);set_process(false);set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	layout=HBoxContainer.new();panel.add_child(layout);_art(layout)
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL;layout.add_child(body)
	var top:=HBoxContainer.new();body.add_child(top)
	title.text="Карта атлета";title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;title.resized.connect(_fit_title)
	title.set_meta("editorial_display",true);fonts[title]=27;top.add_child(title)
	back.text="Закрыть [Tab]";fonts[back]=15;Editorial.mark_button(back,"card","back");top.add_child(back);back.pressed.connect(dismiss)
	summary.add_theme_color_override("font_color",Editorial.PAPER);fonts[summary]=15;summary.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;body.add_child(summary)
	metric_strip=HBoxContainer.new();body.add_child(metric_strip)
	for heading in ["РОСТ","МАССА","ЖИР","ККАЛ"]:
		var shell:=PanelContainer.new();shell.size_flags_horizontal=Control.SIZE_EXPAND_FILL;metric_strip.add_child(shell);metric_shells.append(shell)
		var col:=VBoxContainer.new();col.add_theme_constant_override("separation",0);shell.add_child(col)
		_label(col,heading,12,Editorial.MUTED,true)
		metric_values.append(_label(col,"",22,Editorial.PAPER,true))
	body.add_child(tabs)
	for t in ["Мышцы","Сила и нагрузка","Текущий подход"]:
		var button:=Button.new();button.text=t;button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;fonts[button]=15
		Editorial.mark_button(button,"card",["muscle","strength","dose"][tabs.get_child_count()])
		button.tooltip_text=t+" · Ctrl+PgUp / Ctrl+PgDn или LB / RB: сменить вкладку"
		tabs.add_child(button);button.pressed.connect(show_page.bind(button.get_index()))
	body.add_child(scroll);scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.follow_focus=true;scroll.add_child(pages);pages.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pages.add_child(muscles);muscles.columns=2
	for i:int in Shape.REGION_NAMES.size():
		var tile:=PanelContainer.new();tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL;muscles.add_child(tile);region_shells.append(tile)
		var row:=HBoxContainer.new();tile.add_child(row);_region_icon(row,i)
		var key:=_label(row,Shape.REGION_NAMES[i],16);key.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;muscle_names.append(key)
		var bar:=ProgressBar.new();bar.max_value=100;bar.show_percentage=false;bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		row.add_child(bar);bars.append(bar)
		var value:=_label(row,"",15,Editorial.PAPER,true);value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;value.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;muscle_values.append(value)
	comparison=MuscleComparison.new();pages.add_child(comparison);pages.move_child(comparison,0)
	comparison.setup(muscles,muscle_names,muscle_values)
	pages.add_child(performance);fonts[grip]=15;grip.add_theme_color_override("font_color",Editorial.PAPER);grip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;performance.add_child(grip);performance.add_child(table);table.columns=5
	for h in ["Группа","Сила","Выносливость","Утомление","Нагрузка¹"]:_label(table,h,14,Editorial.MUTED,true)
	for group in session.MUSCLES:
		var row:Array=[];var axis:=_label(table,group,15);axis.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.append(axis)
		for k in 4:row.append(_label(table,"",15))
		cells.append(row)
	var legend:=_label(performance,"¹ Игровая нагрузка последнего завершённого подхода в этом сеансе.",13,Editorial.MUTED);legend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	body_details=_label(performance,"",15,Editorial.PAPER);body_details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	condition_details=_label(performance,"",14,Editorial.MUTED);condition_details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	game.load_label=_label(performance,"Нагрузка последнего подхода",14,Editorial.MUTED);game.load_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	inspect_action=Button.new();fonts[inspect_action]=14;Editorial.mark_button(inspect_action,"card","muscle");performance.add_child(inspect_action)
	inspect_action.pressed.connect(func():dismiss();game.toggle_model_preview())
	pages.add_child(current_set)
	dose_heading=_label(current_set,"",17,Editorial.PAPER,true);dose_heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dose_caption=_label(current_set,"Накопленная доза мышцам",14,Editorial.MUTED);dose_caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	current_set.add_child(dose_grid);dose_grid.columns=2
	for i:int in Shape.REGION_NAMES.size():
		var dose_tile:=PanelContainer.new();dose_tile.size_flags_horizontal=Control.SIZE_EXPAND_FILL;dose_grid.add_child(dose_tile);region_shells.append(dose_tile)
		var dose_row:=HBoxContainer.new();dose_tile.add_child(dose_row);_region_icon(dose_row,i)
		var dose_key:=_label(dose_row,Shape.REGION_NAMES[i],16);dose_key.size_flags_horizontal=Control.SIZE_EXPAND_FILL;dose_key.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;dose_names.append(dose_key)
		var dose_value:=_label(dose_row,"0",15,Editorial.PAPER,true);dose_value.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;dose_values.append(dose_value)
	dose_legend=_label(current_set,"Игровые единицы, не кг и не проценты. Доза за чистые повторы и зачтённые удержания. Постоянные показатели меняются в конце подхода.",13,Editorial.MUTED);dose_legend.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	activity.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;fonts[activity]=13;activity.add_theme_color_override("font_color",Editorial.MUTED);body.add_child(activity)
	resized.connect(fit);show_page(0)

func style_tabs()->void:
	for i:int in tabs.get_child_count():
		var tab:Button=tabs.get_child(i)
		Editorial.mark_button(tab,"primary" if i==selected_page else "card",["muscle","strength","dose"][i])
		Editorial.fit_button(tab,style_unit,style_pref)
		tab.add_theme_font_size_override("font_size",roundi(15.*style_pref*style_unit))
		tab.add_theme_constant_override("icon_max_width",roundi(15.*style_pref*style_unit))

func show_page(index:int)->void:
	selected_page=index;comparison.visible=index==0;muscles.visible=index==0;performance.visible=index==1;current_set.visible=index==2;scroll.scroll_vertical=0
	if index==2:refresh_current_set()
	_update_navigation_hint()
	style_tabs()

func fit()->void:
	if not is_inside_tree() or not visible:return
	var px:=maxf(.01,get_viewport().get_stretch_transform().get_scale().y);var pref:=float(PC.HUD_TEXT[game.hud_text_index]);var available:=size*px
	style_unit=1./px;style_pref=pref
	var wide:=available.x>=1000. and available.y>=550.
	var roomy:=wide and available.x>=1150. and available.y>=640.
	var max_height:=roundf(600.+190.*(pref-1.)) if wide else 570.
	var extent:=Vector2(minf(1480. if wide else 940.,available.x-20.),minf(max_height,available.y-16.))/px
	panel.offset_left=-extent.x/2;panel.offset_top=-extent.y/2;panel.offset_right=extent.x/2;panel.offset_bottom=extent.y/2
	panel.add_theme_stylebox_override("panel",Editorial.plate(Color(.055,.055,.064,.985),Editorial.LINE,style_unit,10.))
	layout.add_theme_constant_override("separation",roundi(13./px));art_column.visible=wide
	art_column.custom_minimum_size.x=minf(440.,extent.x*px*(.29 if available.x<1150. else .33))/px
	art_top.offset_left=14./px;art_top.offset_right=-14./px;art_top.offset_top=14./px
	art_caption_shell.offset_top=-maxf(76.,80.*pref)/px;art_caption_shell.offset_bottom=0.
	art_caption_shell.add_theme_stylebox_override("panel",Editorial.plate(Color(.04,.04,.05,.92),Color(0,0,0,0),style_unit,8.))
	art_title.add_theme_font_size_override("font_size",roundi(clampf(available.y*.065,34.,62.)/px))
	dose_caption.visible=available.y>=500.
	summary.visible=not wide;metric_strip.visible=wide;metric_strip.add_theme_constant_override("separation",roundi(5./px))
	for shell in metric_shells:shell.add_theme_stylebox_override("panel",Editorial.plate(Color("#202124"),Editorial.LINE,style_unit,7.))
	for item:Control in fonts:
		if item is Label:Editorial.label(item,float(fonts[item]),style_unit,pref)
		elif item is Button:Editorial.fit_button(item,style_unit,pref);item.add_theme_font_size_override("font_size",roundi(float(fonts[item])*pref/px))
	art_title.add_theme_font_size_override("font_size",roundi(clampf(available.y*.065,34.,62.)/px))
	style_tabs()
	_fit_title()
	comparison.fit(style_unit,pref,roomy)
	pages.add_theme_constant_override("separation",roundi(5./px))
	body.add_theme_constant_override("separation",roundi(6./px));muscles.columns=2;dose_grid.columns=2
	muscles.add_theme_constant_override("h_separation",roundi(8./px));muscles.add_theme_constant_override("v_separation",roundi(4./px))
	table.add_theme_constant_override("h_separation",roundi(10./px));table.add_theme_constant_override("v_separation",roundi(4./px))
	dose_grid.add_theme_constant_override("h_separation",roundi(8./px));dose_grid.add_theme_constant_override("v_separation",roundi(3./px));current_set.add_theme_constant_override("separation",roundi(4./px))
	for i:int in region_icons.size():
		var icon:=region_icons[i];var icon_size:=(31. if roomy else 24.) if i<8 else (28. if wide else 20.)
		icon.custom_minimum_size=Vector2.ONE*icon_size*pref/px
	for i:int in region_shells.size():
		var shell:=region_shells[i]
		if i>=8:shell.add_theme_stylebox_override("panel",Editorial.plate(Color("#202124"),Color("#3a3b3e"),style_unit,2.))
		shell.get_child(0).add_theme_constant_override("separation",roundi(6./px))
	for l in muscle_names:l.custom_minimum_size.x=(120. if roomy else 99.)*pref/px
	for l in muscle_values:l.custom_minimum_size.x=58.*pref/px
	for b in bars:
		b.custom_minimum_size=Vector2(45.,6.)*pref/px
		b.add_theme_stylebox_override("background",Editorial.plate(Color("#44454a"),Color(0,0,0,0),style_unit,0.))
		b.add_theme_stylebox_override("fill",Editorial.plate(Editorial.ACID,Color(0,0,0,0),style_unit,0.))
# The athlete name takes priority over a repeated section title.
# A very wide valid name may wrap, but we never replace it with an ellipsis.
func _fit_title()->void:
	if not is_instance_valid(game):return
	_last_nickname=game.nickname
	var full:="Карта атлета  /  "+_last_nickname
	title.accessibility_name=full
	title.tooltip_text=full
	var face:=title.get_theme_font("font")
	var points:=title.get_theme_font_size("font_size")
	for candidate:String in [full,"Карта  /  "+_last_nickname,_last_nickname]:
		if candidate==_last_nickname or face.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x<=title.size.x:
			if title.text!=candidate:title.text=candidate
			return

func refresh()->void:
	var c:=Composition.stats(game.composition_v1,game.height_cm,game.growth,game.physique,float(game.local_pump.max()),game.Composition.conditioning(game.strength,game.endurance));var regions:Array=c.regions
	if _last_nickname!=game.nickname:_fit_title()
	refresh_vitals(c)
	body_details.text="Мышцы %.1f кг   ·   жир %.1f кг   ·   игровая форма %.0f%%   ·   падения %d"%[c.muscle_kg,c.fat_kg,100.0*c.fitness,game.deaths]
	condition_details.text="Игровые индексы: рельеф %d%%   ·   венозность %d%%   ·   памп %d%%"%[roundi(100.*c.definition),roundi(100.*c.vascularity),roundi(100.*c.pump)]
	inspect_action.text="Следующая стадия [F2]" if game.preview_stage>=0 else "Осмотреть модель [F2]"
	inspect_action.disabled=game.mounted or game.watch_id>=0 or game.death_time>0. or game.slip_time>0.
	for i in muscle_values.size():
		var pct:=clampf(100.*float(regions[i])/Balance.MAX_GROWTH,0.,100.);muscle_values[i].text="%.1f%%"%pct;bars[i].value=pct
	comparison.refresh()
	grip.text="Хват %.1f   ·   Выносливость хвата %.1f   ·   Утомление хвата %.0f%%   ·   Взрывность %.1f"%[game.grip_strength,game.grip_endurance,game.grip_fatigue,game.explosive_power]
	for i in cells.size():
		cells[i][1].text="%.1f"%game.strength[i];cells[i][2].text="%.1f"%game.endurance[i];cells[i][3].text="%.0f%%"%game.fatigue[i];cells[i][4].text="%.2f"%game.last_load[i]
	_update_navigation_hint()
	if current_set.visible:refresh_current_set()

func _update_navigation_hint()->void:
	activity.text=("Подход продолжается  ·  " if game.active else "")+"Tab / Esc / B: назад  ·  LB / RB: вкладки"
	if muscles.visible:activity.text+="  ·  F6 / Y: порядок групп"
	activity.tooltip_text="Клавиатура: Ctrl+PgUp / Ctrl+PgDn — вкладки, F6 — порядок групп. Геймпад: LB / RB — вкладки, Y — порядок групп, B — назад."
func refresh_vitals(c:Dictionary)->void:
	summary.text="%d см   ·   %.1f кг   ·   жир %.1f%%   ·   %d ккал"%[game.height_cm,game.body_mass(),c.fat_percent,roundi(game.nutrition.kcal)]
	metric_values[0].text="%d см"%game.height_cm;metric_values[1].text="%.1f кг"%game.body_mass()
	metric_values[2].text="%.1f%%"%c.fat_percent;metric_values[3].text=str(roundi(game.nutrition.kcal))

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
	dose_active=game.active;dose_exercise=game.exercise;dose_reps=game.reps
	dose_hold_tenths=roundi(game.credited_hold*10.)
	dose_growth=game.earned_growth.duplicate();dose_visual_grip=game.earned_visual_grip

func credited_display_changed()->bool:
	return game.active!=dose_active or game.exercise!=dose_exercise or game.reps!=dose_reps or roundi(game.credited_hold*10.)!=dose_hold_tenths or game.earned_growth!=dose_growth or game.earned_visual_grip!=dose_visual_grip

func reveal()->void:
	if visible or not game.session_ready or game.returning_to_menu:return
	var owner:=get_viewport().gui_get_focus_owner();previous_focus=weakref(owner) if owner else null
	show();comparison.set_order(false);show_page(0);refresh();fit();clock=0.;set_process(true)
func dismiss()->void:
	if not visible:return
	hide();set_process(false)
	var owner:Control=previous_focus.get_ref() if previous_focus else null
	if is_instance_valid(owner) and owner.is_visible_in_tree() and owner.focus_mode!=FOCUS_NONE:owner.grab_focus()
	previous_focus=null
func _process(dt:float)->void:
	if not is_instance_valid(game) or game.returning_to_menu or not game.session_ready or game.modal_ui_open():dismiss();return
	if current_set.visible and credited_display_changed():
		refresh_current_set()
		# The real credited unit can also consume calories. Keep the four
		# vitals current at the same event; all other periodic stats stay .2s.
		refresh_vitals(Composition.stats(game.composition_v1,game.height_cm,game.growth,game.physique,float(game.local_pump.max()),game.Composition.conditioning(game.strength,game.endurance)))
	clock+=dt
	if clock>=.2:clock=0.;refresh()
func handle(event:InputEvent)->bool:
	if visible and event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_B:
				dismiss();return true
			JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER:
				show_page(posmod(selected_page+(-1 if event.button_index==JOY_BUTTON_LEFT_SHOULDER else 1),tabs.get_child_count()));return true
			JOY_BUTTON_Y:
				if muscles.visible:
					comparison.set_order(not comparison.lagging.button_pressed);return true
	if not event is InputEventKey or not event.pressed or event.echo:return false
	var key:int=event.physical_keycode if event.physical_keycode else event.keycode
	if visible and event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed and key in [KEY_PAGEUP,KEY_PAGEDOWN]:
		show_page(posmod(selected_page+(-1 if key==KEY_PAGEUP else 1),tabs.get_child_count()));return true
	if visible and muscles.visible and key==KEY_F6 and not event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed:
		comparison.set_order(not comparison.lagging.button_pressed);return true
	if visible and key in [KEY_ESCAPE,KEY_TAB]:dismiss();return true
	if visible:return false
	if key!=KEY_TAB or event.is_command_or_control_pressed() or event.alt_pressed or event.shift_pressed:return false
	var typing:=get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit
	# Text fields and already-open modal dialogs retain their keyboard focus traversal.
	if typing or game.modal_ui_open():return false
	reveal();return true
