extends VBoxContainer
const ClubUI=preload("res://club_ui.gd")
const PC=preload("res://pc_desktop.gd")
signal changed(values: Dictionary)
var values: Dictionary={}
var fields: Dictionary={}
var volume: HSlider
var volume_caption: Label
var note: Label
var bank: VBoxContainer
func _ready() -> void:
	add_to_group("desktop_settings_panels")
	add_theme_constant_override("separation",8)
	section("01","ЭКРАН")
	add_option("Режим окна","window",["Оконный","Безрамочный полный экран","Эксклюзивный полный экран","Развёрнутый"])
	add_option("Разрешение окна","resolution",PC.resolution_labels())
	add_option("Вертикальная синхронизация","vsync",["Выкл.","Вкл."])
	add_option("Лимит FPS","fps",["Без ограничения","60","120","144","165","240"])
	section("02","КАМЕРА И УПРАВЛЕНИЕ")
	add_option("Чувствительность мыши","sensitivity",["45%","70%","100%","135%","180%","240%"])
	add_option("Угол обзора камеры","fov",["48°","52°","60°","68°","76°"])
	add_option("Инверсия по вертикали","invert",["Обычная","Инверсия"])
	section("03","ДОСТУПНОСТЬ И ЗВУК")
	add_option("Анимация интерфейса","ui_reduced_motion",["Плавная","Уменьшить движение"])
	add_option("Контраст текста","ui_contrast",["Обычный","Повышенный"])
	add_option("Игровой HUD · F8","hide_world_hud",["Показывать","Скрыть"])
	add_option("Размер текста HUD","hud_text",["115% · стандарт","100% · компактный","130% · крупный"])
	var row:=HBoxContainer.new()
	bank.add_child(row)
	volume_caption=Label.new()
	volume_caption.add_theme_font_size_override("font_size",20)
	volume_caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(volume_caption)
	volume=HSlider.new()
	volume.min_value=0
	volume.max_value=100
	volume.step=1
	volume.custom_minimum_size=Vector2(240,40)
	row.add_child(volume)
	volume.value_changed.connect(func(value: float): change(int(value),"volume"))
	note=Label.new()
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size",17)
	note.add_theme_color_override("font_color",Color("#bbd0dc"))
	add_child(note)
	var reset:=Button.new()
	reset.text="Сбросить параметры ПК"
	reset.custom_minimum_size.y=44
	reset.add_theme_font_size_override("font_size",18)
	reset.pressed.connect(reset_settings)
	add_child(reset)
	refresh()
func section(code: String,title: String) -> void:
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",ClubUI.plate(ClubUI.PANEL,ClubUI.LINE,10))
	add_child(panel)
	bank=VBoxContainer.new()
	bank.add_theme_constant_override("separation",8)
	panel.add_child(bank)
	ClubUI.folio(bank,code,title)

func add_option(title: String,key: String,items: Array) -> void:
	var row:=HBoxContainer.new()
	bank.add_child(row)
	var caption:=Label.new()
	caption.text=title
	caption.add_theme_font_size_override("font_size",20)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var choice:=OptionButton.new()
	choice.fit_to_longest_item=false
	choice.add_theme_font_size_override("font_size",19)
	choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	choice.custom_minimum_size=Vector2(290,44)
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
	volume_caption.text="Общая громкость   %d%%" % int(values.volume)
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
	volume_caption.text="Общая громкость   %d%%" % int(values.volume)
	sync_resolution_control()
	note.text=display_note() if err==OK else "Применено, но файл настроек не записан."
	preload("res://ui/accessibility.gd").use_settings(values)
	changed.emit(values.duplicate())
func reset_settings() -> void:
	values=PC.DEFAULTS.duplicate()
	PC.apply_values(values)
	PC.save_values(values)
	refresh()
	preload("res://ui/accessibility.gd").use_settings(values)
	changed.emit(values.duplicate())
