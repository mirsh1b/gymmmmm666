extends VBoxContainer
const PC=preload("res://pc_desktop.gd")
signal changed(values: Dictionary)
var values: Dictionary={}
var fields: Dictionary={}
var volume: HSlider
var note: Label
func _ready() -> void:
	add_to_group("desktop_settings_panels")
	add_theme_constant_override("separation",8)
	add_option("Режим окна","window",["Оконный","Безрамочный полный экран","Эксклюзивный полный экран","Развёрнутый"])
	add_option("Разрешение окна","resolution",PC.resolution_labels())
	add_option("Вертикальная синхронизация","vsync",["Выкл.","Вкл."])
	add_option("Лимит FPS","fps",["Без ограничения","60","120","144","165","240"])
	add_option("Чувствительность мыши","sensitivity",["45%","70%","100%","135%","180%","240%"])
	add_option("Угол обзора камеры","fov",["48°","52°","60°","68°","76°"])
	add_option("Инверсия по вертикали","invert",["Обычная","Инверсия"])
	add_option("Размер текста HUD","hud_text",["115% · стандарт","100% · компактный","130% · крупный"])
	var row:=HBoxContainer.new()
	add_child(row)
	var title:=Label.new()
	title.text="Общая громкость"
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(title)
	volume=HSlider.new()
	volume.min_value=0
	volume.max_value=100
	volume.step=1
	volume.custom_minimum_size=Vector2(210,30)
	row.add_child(volume)
	volume.value_changed.connect(func(value: float): change(int(value),"volume"))
	note=Label.new()
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size",12)
	add_child(note)
	var reset:=Button.new()
	reset.text="Сбросить параметры ПК"
	reset.custom_minimum_size.y=34
	reset.pressed.connect(reset_settings)
	add_child(reset)
	refresh()
func add_option(title: String,key: String,items: Array) -> void:
	var row:=HBoxContainer.new()
	add_child(row)
	var caption:=Label.new()
	caption.text=title
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var choice:=OptionButton.new()
	choice.fit_to_longest_item=false
	choice.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	choice.custom_minimum_size=Vector2(210,34)
	for item in items:
		choice.add_item(str(item))
	row.add_child(choice)
	fields[key]=choice
	choice.item_selected.connect(change.bind(key))
func refresh() -> void:
	values=PC.load_values()
	for key in fields:
		(fields[key] as OptionButton).select(int(values[key]))
	volume.set_value_no_signal(float(values.volume))
	sync_resolution_control()
	note.text=display_note()

func sync_resolution_control() -> void:
	var choice: OptionButton=fields["resolution"]
	choice.disabled=int(values.window)!=0
	choice.tooltip_text="Выбери оконный режим, чтобы изменить разрешение." if choice.disabled else "Размер игрового окна; большие варианты подгоняются под рабочую область монитора."

func display_note() -> String:
	var shortcut_hint: String="Размер текста HUD: %d%% · Alt+Enter / F11 — полный экран · F10 — VSync." % roundi(float(PC.HUD_TEXT[int(values.hud_text)])*100.0)
	if int(values.window)!=0:
		return "Размер окна сохранён. Полноэкранный и развёрнутый режимы используют размер экрана.\n"+shortcut_hint
	if PC.native_display():
		var screen: Rect2i=DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		var wanted: Vector2i=PC.RESOLUTIONS[int(values.resolution)]
		var actual:=PC.window_size_for(int(values.resolution),screen.size)
		if actual!=wanted:
			return "Под размер монитора: %d × %d.\n"%[actual.x,actual.y]+shortcut_hint
	return shortcut_hint
func change(value: int,key: String) -> void:
	values=PC.load_values()
	if key=="resolution" and int(values.window)!=0:
		refresh()
		return
	values[key]=value
	values=PC.clean(values)
	PC.apply_values(values,key in ["window","resolution"])
	var err:=PC.save_values(values)
	sync_resolution_control()
	note.text=display_note() if err==OK else "Применено, но файл настроек не записан."
	changed.emit(values.duplicate())
func reset_settings() -> void:
	values=PC.DEFAULTS.duplicate()
	PC.apply_values(values)
	PC.save_values(values)
	refresh()
	changed.emit(values.duplicate())
