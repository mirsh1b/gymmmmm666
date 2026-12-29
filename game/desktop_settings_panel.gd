extends VBoxContainer
const PC=preload("res://pc_desktop.gd")
const E=preload("res://ui/editorial/editorial_ui.gd")
const S=preload("res://ui/editorial/settings_visual.gd")
const ART=preload("res://assets/editorial/desktop_control.webp")
signal changed(values: Dictionary)
var settings_path:String=PC.SETTINGS
var values: Dictionary={}
var fields: Dictionary={}
var rows:Array[BoxContainer]=[]
var sections:Array[PanelContainer]=[]
var headings:Array[Label]=[]
var volume: HSlider
var volume_caption: Label
var note: Label
var bank: VBoxContainer
var hero:PanelContainer
var hero_art:TextureRect
var hero_title:Label
var hero_kicker:Label
var hero_readout:Label
var reset:Button
var layout_width_limit:=0.0
func _ready() -> void:
	add_to_group("desktop_settings_panels")
	name="DesktopControlCenter"
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	build_hero()
	section("01","ЭКРАН")
	add_option("Режим окна","window",["Оконный","Безрамочный полный экран","Эксклюзивный полный экран","Развёрнутый"])
	add_option("Разрешение окна","resolution",PC.resolution_labels())
	add_option("Вертикальная синхронизация","vsync",["Выкл.","Вкл."])
	add_option("Лимит FPS","fps",PC.fps_labels())
	section("02","КАМЕРА И УПРАВЛЕНИЕ")
	add_option("Чувствительность мыши","sensitivity",["45%","70%","100%","135%","180%","240%"])
	add_option("Угол обзора камеры","fov",["48°","52°","60°","68°","76°"])
	add_option("Инверсия по вертикали","invert",["Обычная","Инверсия"])
	section("03","ЧИТАЕМОСТЬ И ЗВУК")
	add_option("Размер текста HUD","hud_text",["115% · стандарт","100% · компактный","130% · крупный"])
	var row:=BoxContainer.new();rows.append(row);bank.add_child(row)
	volume_caption=make_caption(row,"")
	volume=HSlider.new()
	volume.focus_mode=Control.FOCUS_ALL;volume.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	volume.min_value=0;volume.max_value=100;volume.step=1
	row.add_child(volume);volume.value_changed.connect(func(value: float): change(int(value),"volume"))
	note=make_caption(self,"")
	reset=Button.new();reset.text="Сбросить параметры ПК";reset.focus_mode=Control.FOCUS_ALL
	reset.pressed.connect(reset_settings);add_child(reset)
	resized.connect(queue_fit);get_viewport().size_changed.connect(queue_fit)
	refresh()
func queue_fit()->void:fit.call_deferred()
func make_caption(parent:Control,text:String)->Label:
	var label:=Label.new();label.text=text;label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(label);return label
func build_hero()->void:
	hero=PanelContainer.new();hero.name="CalibrationHeader";add_child(hero)
	var strip:=HBoxContainer.new();hero.add_child(strip)
	var left:=VBoxContainer.new();left.size_flags_horizontal=Control.SIZE_EXPAND_FILL;strip.add_child(left)
	hero_kicker=make_caption(left,"ДВОР  /  КАЛИБРОВКА ПК")
	hero_title=make_caption(left,"Точная настройка")
	hero_readout=make_caption(left,"")
	hero_art=TextureRect.new();hero_art.name="OriginalSettingsArt";hero_art.texture=ART
	hero_art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;hero_art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	hero_art.mouse_filter=Control.MOUSE_FILTER_IGNORE;hero_art.clip_contents=true;strip.add_child(hero_art)
func section(code: String,title: String) -> void:
	var panel:=PanelContainer.new();sections.append(panel);add_child(panel)
	bank=VBoxContainer.new();panel.add_child(bank)
	headings.append(make_caption(bank,code+"  /  "+title))
func add_option(title: String,key: String,items: Array) -> void:
	var row:=BoxContainer.new();row.name="Setting_"+key;rows.append(row);bank.add_child(row)
	make_caption(row,title)
	var choice:=OptionButton.new();choice.name="Value_"+key
	choice.fit_to_longest_item=false;choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	choice.focus_mode=Control.FOCUS_ALL;choice.accessibility_name=title
	for item in items:choice.add_item(str(item))
	row.add_child(choice);fields[key]=choice;choice.item_selected.connect(change.bind(key))
func set_layout_width_limit(limit:float)->void:
	layout_width_limit=maxf(0.,limit);fit()
func fit()->void:
	if not is_inside_tree() or not is_instance_valid(reset):return
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	# An embedded Window is rasterized through root canvas stretch even
	# though its own viewport advertises scale 1. Measure the actual client.
	if get_viewport()!=get_tree().root and get_tree().root.gui_embed_subwindows:
		px=maxf(.25,px*get_tree().root.get_stretch_transform().get_scale().y)
	var u:=1./px
	var pref:=float(PC.HUD_TEXT[int(values.get("hud_text",0))])
	# On live resize, a parent Container can retain the previous oversized
	# minimum. Use the intended viewport width as an independent upper bound
	# so it can shrink again instead of measuring its own expansion.
	var available:=maxf(0.,size.x-24.*u)
	if layout_width_limit>0.:available=minf(available,maxf(0.,layout_width_limit-12.*u))
	var compact:=get_tree().root.get_visible_rect().size.y*get_tree().root.get_stretch_transform().get_scale().y<650.
	add_theme_constant_override("separation",roundi((4. if compact else 7.)*u))
	hero.add_theme_stylebox_override("panel",E.plate(S.DARK,S.BRONZE,u,3. if compact else 9.,true))
	S.face(hero_kicker,12.,u,pref,S.BRONZE,true)
	S.face(hero_title,21.,u,pref,E.PAPER,true)
	hero_kicker.visible=not compact;hero_title.visible=not compact
	S.face(hero_readout,13.,u,pref,E.MUTED)
	hero_art.custom_minimum_size=Vector2(clampf(size.x*px*.30,90.,200.)*u,(48. if compact else 75.)*u)
	hero_art.visible=not compact and size.x*px>=345.
	for i in sections.size():
		var panel:=sections[i]
		panel.add_theme_stylebox_override("panel",E.plate(S.PANEL,S.LINE,u,6. if compact else 10.))
		(panel.get_child(0) as VBoxContainer).add_theme_constant_override("separation",roundi((3. if compact else 6.)*u))
		S.face(headings[i],14.,u,pref,S.BRONZE,true)
	for row in rows:
		var caption:=row.get_child(0) as Label
		S.face(caption,14.,u,pref)
		var control:=row.get_child(1) as Control
		var w:=0.
		if control is OptionButton:
			S.option(control,u,pref)
			for i in control.item_count:
				w=maxf(w,control.get_theme_font("font").get_string_size(control.get_item_text(i),HORIZONTAL_ALIGNMENT_LEFT,-1,control.get_theme_font_size("font_size")).x)
			var arrow:=control.get_theme_icon("arrow")
			w+=control.get_theme_stylebox("normal").get_minimum_size().x+control.get_theme_constant("arrow_margin")+8.*u+(arrow.get_width() if arrow!=null else 0.)
		else:
			w=140.*u
			control.custom_minimum_size.y=34.*u
			var rail:=E.plate(S.DARK,S.LINE,u,0.)
			rail.content_margin_top=3.*u;rail.content_margin_bottom=3.*u
			var filled:=E.plate(S.BRONZE,S.BRONZE,u,0.)
			filled.content_margin_top=3.*u;filled.content_margin_bottom=3.*u
			control.add_theme_stylebox_override("slider",rail);control.add_theme_stylebox_override("grabber_area",filled)
			control.add_theme_stylebox_override("grabber_area_highlight",filled)
		var label_w:=caption.get_theme_font("font").get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,caption.get_theme_font_size("font_size")).x
		row.vertical=label_w+w+18.*u>available
		row.add_theme_constant_override("separation",roundi((3. if row.vertical else 10.)*u))
		control.custom_minimum_size.x=minf(ceilf(w),available)
		caption.custom_minimum_size.x=0.
		control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	S.face(note,13.,u,pref,E.MUTED)
	E.mark_button(reset,"card","gear");E.fit_button(reset,u,pref)
func refresh() -> void:
	values=PC.load_values(settings_path)
	for key in fields:(fields[key] as OptionButton).select(int(values[key]))
	volume.set_value_no_signal(float(values.volume))
	update_readout()
	sync_resolution_control()
	note.text=display_note();queue_fit()
func update_readout()->void:
	volume_caption.text="Общая громкость   %d%%" % int(values.volume)
	var cap:int=PC.FPS[int(values.fps)]
	hero_readout.text=("FPS: без ограничения" if cap==0 else "%d FPS"%cap)+"  ·  HUD %d%%"%roundi(float(PC.HUD_TEXT[int(values.hud_text)])*100.)
func sync_resolution_control() -> void:
	var choice: OptionButton=fields["resolution"]
	choice.disabled=int(values.window)!=0
	choice.tooltip_text="Выбери оконный режим, чтобы изменить разрешение." if choice.disabled else "Размер игрового окна; большие варианты подгоняются под рабочую область монитора."
func display_note() -> String:
	var shortcut_hint: String="Размер текста HUD: %d%% · Alt+Enter / F11 — полный экран · F10 — VSync." % roundi(float(PC.HUD_TEXT[int(values.hud_text)])*100.0)
	if int(values.window)!=0:return "Размер окна сохранён. Полноэкранный и развёрнутый режимы используют размер экрана.\n"+shortcut_hint
	if PC.native_display():
		var screen: Rect2i=DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var wanted: Vector2i=PC.RESOLUTIONS[int(values.resolution)]
		var actual:=PC.window_size_for(int(values.resolution),screen.size)
		if actual!=wanted:return "Под размер монитора: %d × %d.\n"%[actual.x,actual.y]+shortcut_hint
	return shortcut_hint
func change(value: int,key: String) -> void:
	values=PC.load_values(settings_path)
	if key=="resolution" and int(values.window)!=0:refresh();return
	values[key]=value;values=PC.clean(values)
	PC.apply_values(values,key in ["window","resolution"])
	var err:=PC.save_values(values,settings_path)
	update_readout();sync_resolution_control()
	note.text=display_note() if err==OK else "Применено, но файл настроек не записан."
	queue_fit();changed.emit(values.duplicate())
func reset_settings() -> void:
	values=PC.DEFAULTS.duplicate()
	PC.apply_values(values)
	PC.save_values(values,settings_path)
	refresh()
	changed.emit(values.duplicate())
