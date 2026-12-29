extends RefCounted
## Profile sheet, pause/settings menus and controller navigation.

const State = preload("res://core/session_state.gd")
const Premium = preload("res://ui/entrance/premium_ui.gd")

static func journal_typing(g: State) -> bool:
	return is_instance_valid(g.record_book) and g.record_book.visible and is_instance_valid(g.record_book.search) and g.record_book.search.has_focus()

# Controller Back only dismisses the active layer. It never accepts a
# purchase/invite, saves, dismounts, or exits the session as a side effect.
static func leave_field_controls(g: State) -> void:
	for control in g.field_pad_controls:
		if not is_instance_valid(control):continue
		if control.has_focus():control.release_focus()
		control.focus_mode=int(control.get_meta("field_focus",Control.FOCUS_NONE))
	g.field_pad_controls.clear()

static func toggle_field_controls(g: State) -> void:
	if g.modal_ui_open():return
	if not g.field_pad_controls.is_empty():g.leave_field_controls();return
	for region in [g.left_panel,g.bottom_panel,g.contact_panel,g.hud_tools]:
		if not is_instance_valid(region) or not region.is_visible_in_tree():continue
		for control in region.find_children("*","BaseButton",true,false):
			if not control.is_visible_in_tree() or control.disabled:continue
			control.set_meta("field_focus",control.focus_mode)
			control.focus_mode=Control.FOCUS_ALL;g.field_pad_controls.append(control)
	for first in [g.bench_plate_select,g.plus,g.effort_button,g.station_button,g.counter_button,g.floor_button]:
		if first in g.field_pad_controls:first.grab_focus();return
	if not g.field_pad_controls.is_empty():g.field_pad_controls[0].grab_focus()

static func controller_back(g: State) -> bool:
	for overlay in [g.campus_shop,g.visual_settings,g.pause_panel,g.record_book,g.npc_dialogue,g.wardrobe_panel,g.physique_studio]:
		if State.UI.dismiss_dropdown(overlay):return true
	if is_instance_valid(g.competition_panel) and g.competition_panel.visible:g.competition_panel.close();return true
	if is_instance_valid(g.campus_shop) and g.campus_shop.visible:g.campus_shop.close()
	elif is_instance_valid(g.character_panel) and g.character_panel.visible:g.close_character_menu()
	elif g.pause_interface_active():
		if not g.pause_busy:
			if g.visual_settings.visible:g.toggle_visual_settings()
			elif g.pause_confirmation.visible:g.cancel_pause_exit()
			else:g.close_pause_menu()
	elif g.wardrobe_open:g.close_wardrobe(false)
	elif is_instance_valid(g.physique_studio) and g.physique_studio.visible:g.physique_studio.close_studio()
	elif g.visual_settings.visible:g.toggle_visual_settings()
	elif g.record_book.visible:g.record_book.hide()
	elif g.npc_dialogue.visible:g.npc_dialogue.close_dialogue()
	elif g.watch_id>=0:g.stop_npc_watch()
	elif not g.field_pad_controls.is_empty():g.leave_field_controls()
	elif g.bag_open and not g.mounted:g.toggle_bag()
	else:return false
	return true

static func cycle_camera(g: State) -> void:
	var mode := g.yard.cycle_camera()
	g.camera_button.text = "Камера [C]: " + mode

static func toggle_audio(g: State) -> void:
	g.courtyard_audio.set_muted(not g.courtyard_audio.muted)
	g.set_meta(State.UI.MUTED_META,g.courtyard_audio.muted)
	g.audio_button.text = "Звук [M]: выкл." if g.courtyard_audio.muted else "Звук [M]: вкл."

# The existing numeric rows remain the authoritative controls. Give their
# real grouping, values and focus states an editorial training-led hierarchy.
static func profile_symbol(parent:Control,key:String,tone:Color,points:float)->TextureRect:
	var icon:=TextureRect.new();parent.add_child(icon);icon.texture=Premium.icon(key)
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE;icon.self_modulate=tone;icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	icon.set_meta("profile_symbol",points);return icon

static func profile_strip(parent:Control,kind:String)->HBoxContainer:
	var panel:=PanelContainer.new();panel.set_meta("profile_strip",kind);panel.mouse_filter=Control.MOUSE_FILTER_IGNORE;parent.add_child(panel)
	var line:=HBoxContainer.new();panel.add_child(line);line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return line

static func character_section(g: State, parent: VBoxContainer,title: String) -> void:
	var row:=profile_strip(parent,"section");var icon:="muscle" if title in ["ТЕЛОСЛОЖЕНИЕ","МЫШЕЧНОЕ РАЗВИТИЕ"] else "strength"
	profile_symbol(row,icon,State.ClubUI.TICKET,19.)
	var heading:=g.label(row,title,19);heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	heading.add_theme_color_override("font_color",State.ClubUI.TICKET)

static func character_number(g: State, row: HBoxContainer,width: int) -> Label:
	var value:=g.label(row,"",18)
	value.custom_minimum_size.x=width
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	return value

static func build_character_menu(g: State, root: Control) -> void:
	var shade:=ColorRect.new()
	shade.color=Color(.035,.065,.052,.86)
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	g.character_panel=shade
	var shell:=g.panel(shade,Vector4(.5,.5,.5,.5),Vector4.ZERO)
	g.card_shell=shell.get_parent() as PanelContainer
	shell.add_theme_constant_override("separation",7)
	var top:=HBoxContainer.new()
	shell.add_child(top)
	shell.accessibility_name="Карта спортсмена"
	profile_symbol(top,"muscle",State.ClubUI.TICKET,34.)
	g.character_summary=g.label(top,"",27)
	g.character_summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var close:=g.button(top,"Закрыть [Esc]",g.close_character_menu)
	close.add_theme_font_size_override("font_size",18)
	close.custom_minimum_size=Vector2(185,44)
	close.focus_mode=Control.FOCUS_ALL;close.icon=Premium.icon("exit")
	var rule:=ColorRect.new();rule.name="ProfileRule";rule.color=State.ClubUI.TICKET;rule.mouse_filter=Control.MOUSE_FILTER_IGNORE;shell.add_child(rule)
	g.card_buttons=HBoxContainer.new();shell.add_child(g.card_buttons)
	for title in ["Мышечное развитие","Характеристики"]:
		var idx:=g.card_buttons.get_child_count()
		var choice:=g.hud_action(g.card_buttons,title,g.choose_profile_sheet.bind(idx))
		choice.focus_mode=Control.FOCUS_ALL;choice.icon=Premium.icon("muscle" if idx==0 else "strength")
	var list:=g.hud_scroll(shell);g.card_scroll=list.get_parent() as ScrollContainer
	# On a narrow viewport the two cards wrap, while the close action stays put.
	var columns:=g.hud_action_row(list);g.card_columns=columns
	columns.add_theme_constant_override("h_separation",16)
	var stats:=g.panel(columns,Vector4.ZERO,Vector4.ZERO)
	var stats_card:=stats.get_parent() as PanelContainer
	stats_card.custom_minimum_size.x=554
	stats_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stats.add_theme_constant_override("separation",5)
	var details:=VBoxContainer.new()
	details.name="BodyDetails";details.add_theme_constant_override("separation",5);stats.add_child(details)
	g.character_section(details,"ТЕЛОСЛОЖЕНИЕ")
	for name_value in ["Рост","Масса тела","Сила хвата","Выносливость хвата","Взрывная сила"]:
		if g.character_stats.size()==2:
			details.add_child(HSeparator.new())
			g.character_section(details,"ХАРАКТЕРИСТИКИ")
		var line:=profile_strip(details,"value" if g.character_stats.size()%2==0 else "alternate")
		var title:=g.label(line,name_value,18)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var value:=g.character_number(line,154);value.add_theme_color_override("font_color",State.ClubUI.TICKET);g.character_stats.append(value)
	var divider:=HSeparator.new();divider.name="TableDivider";stats.add_child(divider)
	var table:=VBoxContainer.new()
	table.name="PerformanceTable";table.add_theme_constant_override("separation",5);stats.add_child(table)
	g.character_section(table,"СИЛА И ВЫНОСЛИВОСТЬ")
	var head:=profile_strip(table,"header")
	var muscle:=g.label(head,"Группа",16)
	muscle.size_flags_horizontal=Control.SIZE_EXPAND_FILL;muscle.add_theme_color_override("font_color",State.ClubUI.MUTED)
	for heading in ["Сила","Выносливость"]:
		var title:=g.character_number(head,100 if heading=="Сила" else 190)
		title.add_theme_font_size_override("font_size",16)
		title.text=heading;title.add_theme_color_override("font_color",State.ClubUI.TICKET if heading=="Сила" else State.ClubUI.WATER)
	for name_value in State.MUSCLES:
		var line:=profile_strip(table,"value" if g.character_strength.size()%2==0 else "alternate")
		var title:=g.label(line,name_value,18)
		title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var strength:=g.character_number(line,100);strength.add_theme_color_override("font_color",State.ClubUI.TICKET);g.character_strength.append(strength)
		var endurance:=g.character_number(line,190);endurance.add_theme_color_override("font_color",State.ClubUI.WATER);g.character_endurance.append(endurance)
	var growth_list:=g.panel(columns,Vector4.ZERO,Vector4.ZERO)
	var growth_card:=growth_list.get_parent() as PanelContainer
	growth_card.custom_minimum_size.x=638
	growth_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	growth_card.size_flags_stretch_ratio=1.3
	growth_list.add_theme_constant_override("separation",5)
	g.character_section(growth_list,"МЫШЕЧНОЕ РАЗВИТИЕ")
	for muscle_name in State.Physique.REGION_NAMES:
		var line:=profile_strip(growth_list,"value" if g.character_bars.size()%2==0 else "alternate")
		var name_label:=g.label(line,muscle_name,18)
		name_label.custom_minimum_size.x=170
		var bar:=ProgressBar.new()
		bar.max_value=100.0
		bar.show_percentage=false
		bar.custom_minimum_size.y=14
		bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		line.add_child(bar)
		g.character_bars.append(bar)
		var value:=g.character_number(line,104);value.add_theme_color_override("font_color",State.ClubUI.TICKET);g.character_values.append(value)
	growth_list.add_child(HSeparator.new())
	g.profile_sheets.assign([growth_card,stats_card])
	var note:=g.label(growth_list,"100% означает предел развития группы мышц. Сила и выносливость учитываются отдельно.",16)
	note.add_theme_color_override("font_color",State.ClubUI.MUTED)
	shade.resized.connect(g.fit_character_menu,CONNECT_DEFERRED)
	State.UI.attach(shade,close)
	shade.hide()

static func choose_profile_sheet(g: State, idx:int) -> void:
	g.profile_tab=clampi(idx,0,1)
	if is_instance_valid(g.card_scroll):g.card_scroll.scroll_vertical=0
	g.fit_character_menu()

static func fit_character_menu(g: State) -> void:
	if not g.is_inside_tree() or not is_instance_valid(g.character_panel) or not g.character_panel.visible or g.profile_sheets.size()!=2:return
	var px:=maxf(.25,g.get_viewport().get_stretch_transform().get_scale().y)
	var f:=clampf(.92/px,1.0,3.8)
	var margin:=clampf(g.character_panel.size.y*px*.027,7,20)/px
	var w:=minf(1180*f,g.character_panel.size.x-margin*2.0)
	var target_h:=612.0+200.0*(float(State.PCSettings.HUD_TEXT[g.hud_text_index])-1.0)
	var h:=minf(target_h*f,g.character_panel.size.y-margin*2.0)
	g.card_shell.offset_left=-w*.5;g.card_shell.offset_right=w*.5;g.card_shell.offset_top=-h*.5;g.card_shell.offset_bottom=h*.5
	var pref:=float(State.PCSettings.HUD_TEXT[g.hud_text_index])
	State.UI.scale_text(g.card_shell,f*pref)
	var compact:=w*px<950*minf(1.10,pref)
	g.card_buttons.visible=compact
	for i in 2:
		var c:PanelContainer=g.profile_sheets[i]
		c.visible=not compact or i==g.profile_tab
		c.custom_minimum_size.x=minf((w-85*f) if compact else (535*f if i==0 else 465*f),w-32*f)
		(g.card_buttons.get_child(i) as Button).theme_type_variation=&"DvorPrimary" if i==g.profile_tab else &""
	# In the tabbed layout, lead with the actual strength table instead of burying its
	# heading below all five body metrics. The metrics stay accessible by scrolling.
	var stats:VBoxContainer=g.profile_sheets[1].get_child(0)
	var leading:Control=stats.get_node("PerformanceTable" if compact else "BodyDetails")
	if leading.get_index()!=0:
		stats.move_child(leading,0);stats.move_child(stats.get_node("TableDivider"),1)
	# Measure at the active font and zoom; never wrap a unit, region name or table heading.
	var name_width:=0.
	for region in g.character_bars:
		var name:=region.get_parent().get_child(0) as Label
		name.autowrap_mode=TextServer.AUTOWRAP_OFF
		name_width=maxf(name_width,ceilf(name.get_theme_font("font").get_string_size(name.text,HORIZONTAL_ALIGNMENT_LEFT,-1,name.get_theme_font_size("font_size")).x)+4.)
	for region in g.character_bars:region.get_parent().get_child(0).custom_minimum_size.x=name_width
	var column_widths:={}
	for cell in g.profile_sheets[1].find_children("*","Label",true,false):
		if cell.text in ["Сила","Выносливость"]:
			cell.autowrap_mode=TextServer.AUTOWRAP_OFF
			var width:=ceilf(cell.get_theme_font("font").get_string_size(cell.text,HORIZONTAL_ALIGNMENT_LEFT,-1,cell.get_theme_font_size("font_size")).x)+6.
			cell.custom_minimum_size.x=width;column_widths[cell.text]=width
	for cell in g.character_strength:
		cell.autowrap_mode=TextServer.AUTOWRAP_OFF;cell.custom_minimum_size.x=float(column_widths.get("Сила",76.))
	for cell in g.character_endurance:
		cell.autowrap_mode=TextServer.AUTOWRAP_OFF;cell.custom_minimum_size.x=float(column_widths.get("Выносливость",160.))
	for cap in g.character_values:
		cap.autowrap_mode=TextServer.AUTOWRAP_OFF
		cap.custom_minimum_size.x=ceilf(cap.get_theme_font("font").get_string_size("100.0%",HORIZONTAL_ALIGNMENT_LEFT,-1,cap.get_theme_font_size("font_size")).x)+4.
	# Row surfaces use no vertical padding, preserving the previous first-view
	# density and line height. Numeric columns do not reflow to fake values.
	for n in g.card_shell.find_children("*","Control",true,false):
		if n.has_meta("profile_symbol"):n.custom_minimum_size=Vector2.ONE*roundi(float(n.get_meta("profile_symbol"))*f*minf(1.12,pref))
		if not n.has_meta("profile_strip"):continue
		var kind:=str(n.get_meta("profile_strip"));var edge:=State.ClubUI.LINE if kind in ["section","header"] else Color(0,0,0,0)
		var bg:=State.ClubUI.INK if kind=="section" else (State.ClubUI.BOARD.lightened(.025) if kind=="alternate" else State.ClubUI.PANEL)
		var row_skin:=Premium.plate(bg,edge,f,0.,6.)
		row_skin.content_margin_left=6.*f;row_skin.content_margin_right=6.*f
		n.add_theme_stylebox_override("panel",row_skin)
		(n.get_child(0) as HBoxContainer).add_theme_constant_override("separation",roundi(6*f))
	for i in g.card_buttons.get_child_count():
		var tab:Button=g.card_buttons.get_child(i);tab.custom_minimum_size.y=41*f;tab.add_theme_constant_override("icon_max_width",roundi(17*f));tab.add_theme_constant_override("h_separation",roundi(6*f))
	for card:PanelContainer in g.profile_sheets:
		card.add_theme_stylebox_override("panel",Premium.plate(State.ClubUI.PANEL,State.ClubUI.LINE,f,6.,10.))
	for bar in g.character_bars:
		bar.custom_minimum_size.y=10*f
		bar.add_theme_stylebox_override("background",Premium.plate(State.ClubUI.INK,State.ClubUI.LINE,f,0.,4.))
		bar.add_theme_stylebox_override("fill",Premium.plate(State.ClubUI.TICKET,State.ClubUI.TICKET,f,0.,4.))
	g.card_columns.add_theme_constant_override("h_separation",roundi(10*f))
	g.card_shell.add_theme_stylebox_override("panel",Premium.plate(State.ClubUI.BOARD,State.ClubUI.LINE,f,9.,12.,true))
	var rule:=g.card_shell.find_child("ProfileRule",true,false) as ColorRect;rule.custom_minimum_size.y=2*f
	var close:=g.character_summary.get_parent().get_child(-1) as Button
	close.custom_minimum_size=Vector2(145,40)*f;close.add_theme_constant_override("icon_max_width",roundi(17*f));close.add_theme_constant_override("h_separation",roundi(6*f))
	# Keep all eight rows above the first scroll boundary at 800/130. The
	# narrower title is semantic, never a smaller font or truncated name.
	var full_title:="Профиль спортсмена   /   "+g.nickname
	g.character_summary.text=full_title;g.character_summary.accessibility_name=full_title
	var title_font:=g.character_summary.get_theme_font("font");var title_points:=g.character_summary.get_theme_font_size("font_size")
	var top:=g.character_summary.get_parent() as HBoxContainer
	var icon:=top.get_child(0) as TextureRect
	var close_width:=close.get_combined_minimum_size().x
	var free_width:=w-18.*f-icon.custom_minimum_size.x-close_width-2.*top.get_theme_constant("separation")
	if title_font.get_string_size(full_title,HORIZONTAL_ALIGNMENT_LEFT,-1,title_points).x>free_width:
		g.character_summary.text="Профиль  /  "+g.nickname
	icon.visible=title_font.get_string_size(g.character_summary.text,HORIZONTAL_ALIGNMENT_LEFT,-1,title_points).x<=free_width

static func open_character_menu(g: State) -> void:
	if g.mounted or g.death_time>0.0 or g.modal_ui_open():
		return
	var groups: Array=State.Physique.region_values(State.Physique.clean(g.physique,g.growth))
	g.character_summary.text="Профиль спортсмена   /   "+g.nickname
	g.character_stats[0].text="%d см" % g.height_cm
	g.character_stats[1].text="%.1f кг" % g.body_mass()
	g.character_stats[2].text="%.1f" % g.grip_strength
	g.character_stats[3].text="%.1f" % g.grip_endurance
	g.character_stats[4].text=State.power_text(g.explosive_power)
	for i in range(State.MUSCLES.size()):
		g.character_strength[i].text="%.1f" % float(g.strength[i])
		g.character_endurance[i].text="%.1f" % float(g.endurance[i])
	for i in range(groups.size()):
		var pct: float=clampf(float(groups[i])/State.Balance.MAX_GROWTH*100.0,0.0,100.0)
		g.character_bars[i].value=pct
		g.character_values[i].text="%.1f%%" % pct
	g.profile_tab=0;g.character_panel.show()
	g.fit_character_menu()
	g.sync_hud_visibility()

static func close_character_menu(g: State) -> void:
	g.character_panel.hide()
	g.sync_menu_keys()
	g.refresh_hud()

static func add_graphics_option(g: State, parent: VBoxContainer, title: String, key: String, items: Array) -> void:
	var row := BoxContainer.new()
	row.vertical=false
	row.set_meta("graphic_choice_row",true)
	parent.add_child(row)
	var caption := g.label(row,title,20)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var choice := OptionButton.new()
	choice.fit_to_longest_item=false
	choice.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	choice.custom_minimum_size = Vector2(335, 44)
	choice.add_theme_font_size_override("font_size", 19)
	for item in items:
		choice.add_item(str(item))
	row.add_child(choice)
	g.graphics_options[key] = choice
	choice.item_selected.connect(g.change_graphics_option.bind(key))

static func apply_desktop_settings(g: State, values: Dictionary) -> void:
	g.hud_text_index=clampi(int(values.get("hud_text",0)),0,State.PCSettings.HUD_TEXT.size()-1)
	g.apply_hud_text_scale()
	if not is_instance_valid(g.yard):
		return
	g.yard.mouse_sensitivity=float(State.PCSettings.SENSITIVITY[int(values.sensitivity)])
	g.yard.camera_fov=float(State.PCSettings.FOV[int(values.fov)])
	g.yard.invert_vertical=int(values.invert)!=0
	g.yard.weather.window_mode=int(values.window)
	g.yard.weather.vsync_mode=int(values.vsync)
	g.yard.weather.fps_index=int(values.fps)

static func apply_hud_text_scale(g: State) -> void:
	if not g.is_inside_tree() or not is_instance_valid(g.hud_root) or not g.hud_root.is_inside_tree():
		return
	# Scale from original metadata instead of accumulating rounding errors.
	var factor: float=float(State.PCSettings.HUD_TEXT[g.hud_text_index])
	for item in [g.left_panel,g.readiness_panel,g.bottom_panel,g.hud_tools,g.contact_panel,g.duel_panel,g.record_popup,g.invitation_panel,g.npc_info]:
		if is_instance_valid(item):
			State.UI.scale_text(item,factor)
			if item==g.npc_info:g.npc_info.readable(factor)
	g.fit_character_menu()
	if is_instance_valid(g.wardrobe_panel) and g.wardrobe_open:preload("res://ui/wardrobe_density.gd").fit(g)
	if is_instance_valid(g.pause_panel) and g.pause_panel.visible:preload("res://ui/modal_density.gd").pause(g)
	if is_instance_valid(g.visual_settings) and g.visual_settings.visible:preload("res://ui/modal_density.gd").settings(g)

	# Key cues are read during movement, unlike a passive wallet/history.
	# Retain the player's 100/115/130% preference, but make the nominal
	# numbers physically readable on the shipping 85%-stretch canvas.
	var axes:=g.get_viewport().get_stretch_transform().get_scale()
	var density:=clampf(.78/maxf(.25,minf(axes.x,axes.y)),1.0,2.4)
	if is_instance_valid(g.training_header):
		for cue in [g.training_header,g.status,g.effort_controls,g.active_set_actions,g.fatigue_title,g.reserve_title,g.readiness_timing]:
			if is_instance_valid(cue):State.UI.scale_text(cue,density*factor)
	preload("res://ui/editorial/field_hud.gd").fit(g,maxf(.25,axes.y),factor)
	if g.hud_root.has_meta(&"dvor_field_style_v2"):g.hud_root.remove_meta(&"dvor_field_style_v2")
	var field=preload("res://ui/editorial/training_field.gd")
	field.geometry(g,maxf(.25,axes.y))
	field.fit(g,maxf(.25,axes.y),factor)

static func sync_graphics_ui(g: State) -> void:
	var w = g.yard.weather
	g.quality_select.select(4 if w.custom_quality else w.quality)
	for key in g.graphics_options:
		var selected: int = 0
		match key:
			"skin": selected = w.skin_detail
			"shadows": selected = w.shadow_quality
			"aa": selected = w.aa_quality
			"effects": selected = w.effects_quality
			"scale": selected = w.scale_index
			"veins": selected = int(w.show_veins)
			"npc_pose": selected=w.npc_pose_quality
			"physics": selected=w.physics_index
		(g.graphics_options[key] as OptionButton).select(selected)
	g.graphics_info.text = "Рендер: "+("Forward+ · ПК" if w.native_advanced else "Compatibility · резерв / веб") + " · %d%% 3D · %d FPS" % [roundi(float(w.SCALE_VALUES[w.scale_index])*100.0),Engine.get_frames_per_second()]
	g.graphics_info.text+=" · физика %d Гц" % Engine.physics_ticks_per_second
	if State.PCSettings.native_display():
		var limit: String="нет" if Engine.max_fps==0 else str(Engine.max_fps)
		var refresh: float=DisplayServer.screen_get_refresh_rate()
		g.graphics_info.text+="\nVSync: %s · лимит FPS: %s · экран: %.0f Гц" % ["выкл." if DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_DISABLED else "вкл.",limit,refresh]
		var threaded: int=0
		if is_instance_valid(g.npc_crowd):
			for resident in g.npc_crowd.actors:
				if is_instance_valid(resident) and resident.actor.anatomical_model.parallel_tissue:
					threaded+=1
		g.graphics_info.text+="\nCPU: %d логических потоков · NPC muscle workers: %d" % [OS.get_processor_count(),threaded]
		g.graphics_info.text+=" · геометрия: "+("пул потоков" if preload("res://body_mesh_workers.gd").enabled() else "1 поток")
		g.graphics_info.text+="\nIK: %s · ИИ (движение/вес): %s" % ["пул потоков" if preload("res://body_pose_solver.gd").enabled() else "1 поток","пул потоков" if preload("res://npc_ai_workers.gd").enabled() else "1 поток"]
	# Sample the engine monitors only while opening/refreshing graphics settings.
	# These are process/physics times, not GPU frame times.
	g.graphics_info.text+="\nCPU process %.2f мс · физика %.2f мс" % [1000.0*Performance.get_monitor(Performance.TIME_PROCESS),1000.0*Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)]
	g.graphics_info.text+="\nDraw calls: %d · примитивы: %d · видеопамять: %.0f МиБ" % [int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0]

static func pause_interface_active(g: State) -> bool:
	return (is_instance_valid(g.pause_panel) and g.pause_panel.visible) or g.pause_settings_return

static func sync_menu_keys(g: State) -> void:
	g.last_e=Input.is_physical_key_pressed(KEY_E)
	g.last_f=Input.is_physical_key_pressed(KEY_F)
	g.last_f2=Input.is_physical_key_pressed(KEY_F2)
	g.last_j=Input.is_physical_key_pressed(KEY_J)
	g.last_t=Input.is_physical_key_pressed(KEY_T)
	g.previous_control=Input.is_physical_key_pressed(KEY_SHIFT)
	g.effort_touch=false
	g.control_touch=false

static func build_pause_menu(g: State, root: Control) -> void:
	g.pause_panel=ColorRect.new()
	g.pause_panel.name="PauseMenu"
	root.add_child(g.pause_panel)
	g.pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(g.pause_panel as ColorRect).color=Color(0.0,0.0,0.0,0.72)
	g.pause_panel.mouse_filter=Control.MOUSE_FILTER_STOP
	var center:=CenterContainer.new()
	g.pause_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var content:=g.panel(center,Vector4.ZERO,Vector4.ZERO)
	(content.get_parent() as Control).custom_minimum_size.x=580
	content.name="PauseContent"
	content.add_theme_constant_override("separation",5)
	g.label(content,"Пауза",26)
	content.add_child(HSeparator.new())
	g.pause_actions=VBoxContainer.new()
	g.pause_actions.add_theme_constant_override("separation",4)
	content.add_child(g.pause_actions)
	g.pause_resume=g.hud_action(g.pause_actions,"Продолжить игру   [Esc]",g.close_pause_menu,true)
	g.hud_action(g.pause_actions,"Настройки",g.open_pause_settings)
	var athletes_row:=HBoxContainer.new()
	g.pause_actions.add_child(athletes_row)
	g.pause_journal_button=g.hud_action(athletes_row,"Дневник",g.open_pause_child.bind(true))
	g.pause_profile_button=g.hud_action(athletes_row,"Персонаж",g.open_pause_child.bind(false))
	g.pause_bag_button=g.hud_action(athletes_row,"Рюкзак",g.open_bag_from_pause)
	g.pause_actions.add_child(HSeparator.new())
	g.pause_save_button=g.hud_action(g.pause_actions,"Сохранить прогресс",g.save_from_pause)
	g.hud_action(g.pause_actions,"Выбрать персонажа",g.request_pause_exit.bind("characters"))
	if not OS.has_feature("web"):
		g.hud_action(g.pause_actions,"Выйти из игры",g.request_pause_exit.bind("quit"))
	for item in g.pause_actions.get_children():
		if not item is Button:
			continue
		(item as Button).custom_minimum_size.y=58 if item==g.pause_resume else 50
		(item as Button).add_theme_font_size_override("font_size",22 if item==g.pause_resume else 20)
	g.pause_confirmation=VBoxContainer.new()
	g.pause_confirmation.add_theme_constant_override("separation",14)
	content.add_child(g.pause_confirmation)
	g.pause_exit_text=g.label(g.pause_confirmation,"",21)
	g.pause_exit_text.custom_minimum_size.x=510
	g.pause_cancel_exit=g.hud_action(g.pause_confirmation,"Остаться в игре   [Esc]",g.cancel_pause_exit,true)
	g.pause_confirm_exit=g.hud_action(g.pause_confirmation,"Сохранить и выйти",g.confirm_pause_exit)
	g.pause_cancel_exit.custom_minimum_size.y=54
	g.pause_confirm_exit.custom_minimum_size.y=50
	g.pause_confirmation.hide()
	g.pause_notice=g.label(content,"",17)
	g.pause_notice.custom_minimum_size.x=510
	g.pause_notice.modulate=Color("#c5dbe8")
	State.UI.enable_menu_focus(g.pause_panel)
	g.pause_panel.hide()
	State.UI.attach(g.pause_panel,g.pause_resume)

static func open_pause_child(g: State, journal:bool) -> void:
	if g.pause_busy or not g.pause_panel.visible or not g.journal_available():return
	g.close_pause_menu()
	g.pause_child=g.record_book if journal else g.character_panel
	if journal:g.open_journal(State.RecordBook.OVERVIEW)
	else:g.open_character_menu()
	if not g.pause_child.visible:g.pause_child=null

static func restore_pause_parent(g: State, child:Control) -> void:
	if not g.is_inside_tree() or g.is_queued_for_deletion() or g.pause_child!=child or child.visible:return
	g.pause_child=null
	if g.session_ready and not g.returning_to_menu:g.open_pause_menu.call_deferred()

static func open_pause_menu(g: State) -> void:
	if g.returning_to_menu or g.pause_busy or g.pause_interface_active():
		return
	g.net_walk_speed=0.0
	g.sync_menu_keys()
	if not g.mounted and g.death_time<=0.0 and g.slip_time<=0.0:
		g.athlete.walk(0.0,0.0,g.growth)
	g.pause_exit_kind=""
	g.pause_confirmation.hide()
	g.pause_actions.show()
	g.pause_save_button.disabled=false
	g.pause_journal_button.disabled=not g.journal_available()
	g.pause_profile_button.disabled=g.pause_journal_button.disabled
	g.pause_bag_button.disabled=g.pause_journal_button.disabled
	g.pause_notice.text="Esc / B — назад. Select — кнопки снаряда."+(" В сети время идёт." if is_instance_valid(g.online_connection) else "")
	g.pause_panel.show()
	preload("res://ui/modal_density.gd").pause(g)
	g.sync_hud_visibility()

static func close_pause_menu(g: State) -> void:
	if g.pause_busy or g.returning_to_menu:
		return
	g.pause_panel.hide()
	g.pause_exit_kind=""
	g.sync_menu_keys()
	g.sync_hud_visibility()

static func open_pause_settings(g: State) -> void:
	if g.pause_busy:
		return
	g.pause_settings_return=true
	g.pause_panel.hide()
	g.toggle_visual_settings()

static func request_pause_exit(g: State, kind: String) -> void:
	if g.pause_busy or g.returning_to_menu or kind not in ["characters","quit"]:
		return
	g.pause_exit_kind=kind
	g.pause_exit_text.text="Сохранить прогресс и выйти к выбору персонажа?" if kind=="characters" else "Сохранить прогресс и закрыть игру?"
	g.pause_actions.hide()
	g.pause_confirmation.show()
	g.pause_cancel_exit.grab_focus()

static func cancel_pause_exit(g: State) -> void:
	if g.pause_busy:
		return
	g.pause_exit_kind=""
	g.pause_confirmation.hide()
	g.pause_actions.show()
	g.pause_resume.grab_focus()

static func pause_exit_failed(g: State, reason: String) -> void:
	if not is_instance_valid(g.pause_panel) or not g.pause_panel.visible:
		return
	g.pause_busy=false
	g.pause_confirm_exit.disabled=false
	g.pause_cancel_exit.disabled=false
	g.pause_notice.text=reason
	g.pause_cancel_exit.grab_focus()

static func confirm_pause_exit(g: State) -> void:
	if g.pause_busy or g.returning_to_menu or not g.pause_confirmation.visible or g.pause_exit_kind.is_empty():
		return
	g.pause_busy=true
	g.pause_confirm_exit.disabled=true
	g.pause_cancel_exit.disabled=true
	if g.pause_exit_kind=="quit":
		g.quit_requested.emit()
	else:
		await g.leave_to_menu()

static func save_from_pause(g: State) -> void:
	if g.pause_busy or g.returning_to_menu:
		return
	g.pause_busy=true
	g.pause_save_button.disabled=true
	var revision: int=g.online_connection.save_error_revision if is_instance_valid(g.online_connection) else 0
	if not g.save_game():
		g.pause_notice.text=g.message
	elif is_instance_valid(g.online_connection):
		g.pause_notice.text="Ожидаем подтверждения сохранения…"
		if await g.save_store.wait_for_saves(revision):
			g.pause_notice.text="Локальная копия сохранена. Синхронизация ожидает подключения." if g.save_store.has_pending_local_backups() else "Прогресс сохранён локально и подтверждён сервером."
		else:
			g.pause_notice.text="Не удалось сохранить локальную копию."
	else:
		g.pause_notice.text="Прогресс сохранён. Незавершённый подход остаётся в игре."
	g.pause_busy=false
	g.pause_save_button.disabled=false

# Every section owns its scroll and keyboard focus path. The section strip,
# local/online scope notice and exit stay visible for every resolution.
static func settings_section(g: State, pages: TabContainer, tab_title: String, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.follow_focus=true
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	pages.add_child(scroll)
	pages.set_tab_title(pages.get_tab_count()-1,tab_title)
	var content := VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",12)
	scroll.add_child(content)
	var heading := g.label(content,title,21)
	heading.add_theme_color_override("font_color",State.ClubUI.TICKET)
	return content

static func build_visual_settings(g: State, root: Control) -> void:
	g.visual_settings = ColorRect.new()
	root.add_child(g.visual_settings)
	g.visual_settings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(g.visual_settings as ColorRect).color = Color(0.01,0.03,0.04,0.69)
	g.visual_settings.mouse_filter = Control.MOUSE_FILTER_STOP
	var content := g.panel(g.visual_settings,Vector4(0.19,0.07,0.81,0.93),Vector4.ZERO)
	content.name="SettingsContent"
	content.add_theme_constant_override("separation",5)
	g.label(content,"Настройки",31)
	var pages := TabContainer.new()
	pages.name="SettingsPages"
	pages.size_flags_vertical=Control.SIZE_EXPAND_FILL
	pages.add_theme_font_size_override("font_size",21)
	pages.get_tab_bar().focus_mode=Control.FOCUS_ALL
	content.add_child(pages)
	var options: VBoxContainer
	if not OS.has_feature("web"):
		options=g.settings_section(pages,"Экран и звук","ЭКРАН, УПРАВЛЕНИЕ И ЗВУК")
		g.pc_panel=State.PCPanel.new()
		options.add_child(g.pc_panel)
		g.pc_panel.changed.connect(g.apply_desktop_settings)
	options=g.settings_section(pages,"Движение","ПОХОДКА ПЕРСОНАЖА")
	g.walk_style_select=OptionButton.new()
	for name_value in State.WalkStyle.NAMES:
		g.walk_style_select.add_item(name_value)
	options.add_child(g.walk_style_select)
	g.walk_style_select.select(g.walk_style_id)
	g.walk_style_description=g.label(options,State.WalkStyle.DESCRIPTION[g.walk_style_id],18)
	g.walk_style_description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	g.walk_style_select.item_selected.connect(g.change_walk_style)
	g.label(options,"100STYLE · Ian Mason · CC BY 4.0",17)
	g.label(options,"СТИЛЬ БЕГА",20)
	g.run_style_select=OptionButton.new()
	for name_value in State.RunStyle.NAMES:
		g.run_style_select.add_item(name_value)
	options.add_child(g.run_style_select)
	g.run_style_select.select(g.run_style_id)
	g.run_style_description=g.label(options,State.RunStyle.DESCRIPTIONS[g.run_style_id],18)
	g.run_style_description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	g.run_style_select.item_selected.connect(g.change_run_style)
	g.gait_preview_button=g.hud_action(options,"Показать предпросмотр походки",g.toggle_gait_preview)
	var preview_slot:=VBoxContainer.new()
	preview_slot.name="WalkPreviewSlot"
	options.add_child(preview_slot)
	options=g.settings_section(pages,"Графика","КАЧЕСТВО ГРАФИКИ")
	if not OS.has_feature("web"):
		g.label(options,"ПК: F11 — полноэкранный режим · F10 — VSync вкл./выкл.",18)
	g.quality_select = OptionButton.new()
	for name_value in ["Низкая · FPS","Средняя · баланс","Высокая · качество","Ультра · максимум","Пользовательская"]:
		g.quality_select.add_item(name_value)
	g.quality_select.set_item_disabled(4,true)
	options.add_child(g.quality_select)
	g.quality_select.item_selected.connect(g.change_visual_quality)
	g.add_graphics_option(options,"Рельеф тела","skin",["Без деталей","Базовый","Рельеф + нормали","Максимум + микрокожа"])
	g.add_graphics_option(options,"Сосудистость","veins",["Выключена","Включена"])
	if not OS.has_feature("web"):
		g.add_graphics_option(options,"Анимации всех NPC","npc_pose",["Дистанционное качество","Полная частота · все спортсмены"])
	g.add_graphics_option(options,"Тени","shadows",["Выкл.","Средние","Высокие","Ультра"])
	g.add_graphics_option(options,"Сглаживание","aa",["Выкл.","MSAA 2×","MSAA 4×","TAA · ПК","MSAA 8× · ПК"])
	g.add_graphics_option(options,"Освещение и отражения","effects",["Базовое","Контактные тени","HDR + AO","Ультра · SSIL / SSR"])
	if not g.yard.weather.native_advanced:
		(g.graphics_options["aa"] as OptionButton).set_item_disabled(3,true)
		(g.graphics_options["aa"] as OptionButton).set_item_disabled(4,true)
		for index in range(1,4):
			(g.graphics_options["effects"] as OptionButton).set_item_disabled(index,true)
		g.label(options,"Расширенное освещение доступно в Forward+ на ПК.",17)
	g.add_graphics_option(options,"Масштаб рендера 3D","scale",["75%","85%","100%","115%"] if OS.has_feature("web") else g.yard.weather.SCALE_LABELS)
	if not OS.has_feature("web"):
		g.label(options,"Для слабого ПК: низкий пресет, 50–67% 3D, физика 60 Гц. Интерфейс остаётся чётким.",17)
	if not OS.has_feature("web"):
		g.label(options,"ЧАСТОТА СИМУЛЯЦИИ",20)
		g.add_graphics_option(options,"Частота управления и физики","physics",["60 Гц","120 Гц · ПК"])
	options=g.settings_section(pages,"Погода и время","ВРЕМЯ СУТОК · общее" if is_instance_valid(g.online_connection) and g.online_connection.shared_time_supported else "ВРЕМЯ СУТОК")
	g.time_select=OptionButton.new()
	for name_value in g.yard.weather.TIME_NAMES:
		g.time_select.add_item(name_value)
	options.add_child(g.time_select)
	g.time_select.select(g.yard.weather.time_mode)
	g.time_select.item_selected.connect(g.change_time_mode)
	g.label(options,"ПОГОДА · общая" if is_instance_valid(g.online_connection) else "ПОГОДА",20)
	g.weather_select = OptionButton.new()
	for name_value in g.yard.weather.WEATHER_NAMES:
		g.weather_select.add_item(name_value)
	options.add_child(g.weather_select)
	g.weather_select.select(g.yard.weather.climate.selection)
	g.weather_select.item_selected.connect(g.change_weather)
	if is_instance_valid(g.online_connection):
		g.label(options,"Погодой во дворе управляет сервер. После выбора дождись его подтверждения.",18)
	else:
		g.label(options,"Погода и время суток меняются сразу. Для смены дня и ночи выбери автоматический режим.",18)
	options=g.settings_section(pages,"Двор","СПОРТСМЕНЫ В РАЙОНЕ")
	var count_panel:=preload("res://npc_count_panel.gd").new()
	count_panel.name="YardPopulation"
	count_panel.setup(Callable(g,&"npc_count_settings"),Callable(g,&"request_npc_count"))
	options.add_child(count_panel)
	for choice in [g.walk_style_select,g.run_style_select,g.quality_select,g.time_select,g.weather_select]:
		choice.custom_minimum_size.y=44
		choice.add_theme_font_size_override("font_size",19)
	options=g.settings_section(pages,"Система","СИСТЕМА   /   ДАННЫЕ РЕНДЕРА")
	g.graphics_info = g.label(options,"",19)
	options.add_child(HSeparator.new())
	g.label(options,"Это снимок показателей, не график в реальном времени. Время обработки и физики относится к CPU, а не к видеокарте.",18)
	g.hud_action(options,"Обновить показатели",g.sync_graphics_ui)
	content.add_child(HSeparator.new())
	g.visual_notice = g.label(content,"Погода и время общие, качество графики локальное." if is_instance_valid(g.online_connection) and g.online_connection.shared_time_supported else "Графика локальная. Настройки применяются сразу.",18)
	var close_settings:=g.hud_action(content,"Назад [F3 / Esc]",g.toggle_visual_settings,true)
	close_settings.custom_minimum_size.y=48
	State.UI.enable_menu_focus(g.visual_settings)
	g.sync_graphics_ui()
	g.visual_settings.hide()
	State.UI.attach(g.visual_settings,close_settings)

static func change_walk_style(g: State, value: int) -> void:
	g.walk_style_id=State.WalkStyle.clean(value)
	g.athlete.set_walk_style(g.walk_style_id)
	g.walk_style_description.text=State.WalkStyle.DESCRIPTION[g.walk_style_id]
	if is_instance_valid(g.walk_style_preview):
		g.walk_style_preview.configure(g.walk_style_id,g.growth,g.hairstyle,g.outfit)
		g.walk_style_preview.athlete.set_run_style(g.run_style_id)
		g.walk_style_preview.running=false
	g.save_game()

static func change_run_style(g: State, value: int) -> void:
	g.run_style_id=State.RunStyle.clean(value)
	g.athlete.set_run_style(g.run_style_id)
	g.run_style_description.text=State.RunStyle.DESCRIPTIONS[g.run_style_id]
	if is_instance_valid(g.walk_style_preview):
		g.walk_style_preview.athlete.set_run_style(g.run_style_id)
		g.walk_style_preview.running=true
	g.save_game()

static func toggle_gait_preview(g: State) -> void:
	if not is_instance_valid(g.walk_style_preview):
		var slot: Node=g.visual_settings.find_child("WalkPreviewSlot",true,false)
		if slot==null:
			return
		g.walk_style_preview=State.WalkPreview.new()
		slot.add_child(g.walk_style_preview)
		g.walk_style_preview.configure(g.walk_style_id,g.growth,g.hairstyle,g.outfit)
		g.walk_style_preview.athlete.set_run_style(g.run_style_id)
		g.gait_preview_button.text="Переключить: бег / ходьба"
		return
	g.walk_style_preview.running=not g.walk_style_preview.running

static func toggle_visual_settings(g: State) -> void:
	if g.visual_settings.visible:
		g.visual_settings.hide()
		if is_instance_valid(g.walk_style_preview):
			g.walk_style_preview.queue_free()
			g.walk_style_preview=null
		g.gait_preview_button.text="Показать предпросмотр походки"
		if g.pause_settings_return:
			g.pause_settings_return=false
			g.pause_panel.show()
		g.sync_hud_visibility()
		return
	if not g.pause_settings_return and (g.wardrobe_open or g.mounted or g.death_time > 0.0 or g.slip_time > 0.0 or g.npc_dialogue.visible or g.watch_id >= 0):
		g.message = "Настройки доступны вне подхода."
		g.refresh_hud()
		return
	g.record_book.hide()
	g.net_walk_speed=0.0
	if not g.mounted and g.death_time<=0.0 and g.slip_time<=0.0:
		g.athlete.walk(0.0,0.0,g.growth)
	g.visual_settings.show()
	preload("res://ui/modal_density.gd").settings(g)
	if is_instance_valid(g.pc_panel):
		g.pc_panel.refresh()

static func request_world_weather(g: State, data: Dictionary) -> void:
	# Show only confirmed server values, including while reconnecting.
	if is_instance_valid(g.weather_select):
		g.weather_select.select(g.yard.weather.climate.selection)
	if is_instance_valid(g.time_select):
		g.time_select.select(g.yard.weather.time_mode)
	var ok: bool=g.online_connection.ready_online and g.online_connection.send(data)==OK
	if is_instance_valid(g.visual_notice):
		g.visual_notice.text="Запрос отправлен. Погода и время общие." if ok else "Сервер недоступен."

static func change_time_mode(g: State, value: int) -> void:
	if is_instance_valid(g.online_connection) and g.online_connection.shared_time_supported:
		g.request_world_weather({"type":"weather","time_mode":value})
		return
	g.yard.weather.set_time_mode(value)
	g.save_visual_preferences()

static func change_weather(g: State, value: int) -> void:
	if is_instance_valid(g.online_connection):
		g.request_world_weather({"type":"weather","mode":value})
		return
	g.yard.weather.set_weather(value)
	g.save_visual_preferences()

static func change_visual_quality(g: State, value: int) -> void:
	if value>=4:
		return
	g.yard.weather.set_quality(value)
	g.sync_graphics_ui()
	g.save_visual_preferences()

static func change_graphics_option(g: State, value: int, key: String) -> void:
	g.yard.weather.set_graphics_option(key,value)
	g.sync_graphics_ui()
	g.save_visual_preferences()

static func save_visual_preferences(g: State) -> void:
	var err := g.yard.weather.save_preferences(not is_instance_valid(g.online_connection))
	g.visual_notice.text = "Настройки сохранены." if err == OK else "Применено, но сохранить настройки не удалось."
