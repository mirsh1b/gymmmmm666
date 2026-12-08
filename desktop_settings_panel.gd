extends VBoxContainer
const Prefs=preload("res://desktop_prefs.gd")
var values: Dictionary={}
var fields: Dictionary={}
var notice: Label
var volume: HSlider
signal preferences_changed(values: Dictionary)
func _ready() -> void:
	add_to_group("desktop_settings_panels")
	add_theme_constant_override("separation",8)
	values=Prefs.load_settings()
	add_option("Режим экрана","mode",["Оконный","Безрамочный полный экран","Эксклюзивный полный экран","Развёрнутый"])
	add_option("Размер окна","resolution",["1280 × 720","1600 × 900","1920 × 1080","2560 × 1440","3840 × 2160"])
	add_option("Вертикальная синхронизация","vsync",["Выкл.","Вкл."])
	add_option("Ограничение FPS","fps",["Без ограничения","60","120","144","165","240","90"])
	add_option("Чувствительность мыши","sensitivity",["45%","70%","100%","135%","180%","240%"])
	add_option("Угол обзора камеры","fov",["48°","52°","60°","68°","76°"])
	add_option("Инверсия по вертикали","invert",["Обычная","Инверсия"])
	var line:=HBoxContainer.new()
	add_child(line)
	var title:=Label.new()
	title.text="Общая громкость"
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.add_child(title)
	volume=HSlider.new()
	volume.min_value=0
	volume.max_value=100
	volume.step=1
	volume.custom_minimum_size.x=145
	line.add_child(volume)
	volume.value_changed.connect(func(value: float): change(int(value),"volume"))
	notice=Label.new()
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_font_size_override("font_size",12)
	add_child(notice)
	var reset:=Button.new()
	reset.text="Сбросить настройки ПК"
	reset.pressed.connect(reset_settings)
	add_child(reset)
	refresh()
func add_option(title: String,key: String,items: Array) -> void:
	var line:=HBoxContainer.new()
	add_child(line)
	var label:=Label.new()
	label.text=title
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var option:=OptionButton.new()
	option.fit_to_longest_item=false
	option.custom_minimum_size=Vector2(210,32)
	for item in items:
		option.add_item(str(item))
	line.add_child(option)
	fields[key]=option
	option.item_selected.connect(change.bind(key))
func refresh() -> void:
	values=Prefs.load_settings()
	for key in fields:
		(fields[key] as OptionButton).select(int(values[key]))
	volume.set_value_no_signal(float(values.volume))
	(fields.resolution as OptionButton).disabled=int(values.mode)!=0
	notice.text="F11 — полноэкранный режим. Размер окна ограничен рабочей областью монитора."
func change(value: int,key: String) -> void:
	values[key]=value
	values=Prefs.clean(values)
	Prefs.apply(values,get_tree().root,key in ["mode","resolution"])
	var err:=Prefs.save_settings(values)
	(fields.resolution as OptionButton).disabled=int(values.mode)!=0
	notice.text="Сохранено. F11 — полноэкранный режим." if err==OK else "Применено, но файл настроек не записан."
	preferences_changed.emit(values.duplicate())
func reset_settings() -> void:
	values=Prefs.DEFAULTS.duplicate()
	Prefs.apply(values,get_tree().root)
	Prefs.save_settings(values)
	refresh()
	preferences_changed.emit(values.duplicate())
