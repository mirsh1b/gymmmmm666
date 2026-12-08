extends Control
signal slot_selected(slot: int)
signal join_requested(link: String)
signal local_requested
const DesktopPanel=preload("res://desktop_settings_panel.gd")
const Slots = preload("res://save_slots.gd")
const Genetics = preload("res://genetics.gd")
var store: Slots = Slots.new()
var cards: VBoxContainer
var notice: Label
var confirm: ConfirmationDialog
var pending_delete := -1
var online_mode: bool=false
var mode_button: Button
var source_label: Label
var connect_dialog: ConfirmationDialog
var invite: LineEdit
var settings_dialog: AcceptDialog

func style(bg: String, edge: String, radius: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(bg)
	s.border_color = Color(edge)
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	return s

func text_label(parent: Node, value: String, font_size: int, color: String = "#f4f4f4") -> Label:
	var item := Label.new()
	item.text = value
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", Color(color))
	parent.add_child(item)
	return item

func action(parent: Node, title: String, callback: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(130, 44)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", style("#eeeeee" if primary else "#202020", "#555555", 8))
	b.add_theme_stylebox_override("hover", style("#ffffff" if primary else "#393939", "#aaaaaa", 8))
	b.add_theme_stylebox_override("pressed", style("#bbbbbb" if primary else "#151515", "#aaaaaa", 8))
	if primary:
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(key, Color("#101010"))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#0c0c0c")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 13)
	margin.add_child(content)
	text_label(content, "WORKOUT SIMULATOR  /  ПРОФИЛЬ", 13, "#a0a0a0")
	var head := HBoxContainer.new()
	content.add_child(head)
	var brand := text_label(head, "ДВОР", 44)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not OS.has_feature("web"):
		action(head,"Настройки ПК",open_pc_settings)
		mode_button=action(head,"Сетевая игра",toggle_online)
	action(head, "Выйти из игры", func(): get_tree().quit())
	source_label=text_label(content, "Локальные сохранения" if not OS.has_feature("web") else "Серверные сохранения", 24)
	text_label(content, "Три независимых спортсмена. Прогресс сохраняется автоматически.  Клавиши 1–3 — выбор слота.", 15, "#aaaaaa")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	cards = VBoxContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 10)
	scroll.add_child(cards)
	notice = text_label(content, "", 14, "#bbbbbb")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirm = ConfirmationDialog.new()
	confirm.title = "Удаление сохранения"
	confirm.ok_button_text = "Удалить навсегда"
	confirm.cancel_button_text = "Отмена"
	confirm.confirmed.connect(delete_confirmed)
	add_child(confirm)
	var err := store.migrate_legacy()
	refresh()
	if err != OK:
		notice.text = "Старый сейв оставлен без изменений: перенос не выполнен (%s)." % error_string(err)

func set_online_mode(value: bool) -> void:
	online_mode=value
	if is_instance_valid(mode_button):
		mode_button.text="Локальная игра" if value else "Сетевая игра"
	source_label.text="Серверные сохранения" if value else "Локальные сохранения"

func open_pc_settings() -> void:
	if not is_instance_valid(settings_dialog):
		settings_dialog=AcceptDialog.new()
		settings_dialog.title="Настройки ПК"
		settings_dialog.ok_button_text="Готово"
		add_child(settings_dialog)
		var options:=DesktopPanel.new()
		settings_dialog.add_child(options)
		options.custom_minimum_size=Vector2(465,0)
		options.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_dialog.popup_centered(Vector2i(520,510))

func toggle_online() -> void:
	if cards.process_mode==Node.PROCESS_MODE_DISABLED:
		return
	if online_mode:
		local_requested.emit()
		return
	if not is_instance_valid(connect_dialog):
		connect_dialog=ConfirmationDialog.new()
		connect_dialog.title="Общий двор · ПК"
		connect_dialog.ok_button_text="Подключиться"
		connect_dialog.cancel_button_text="Отмена"
		add_child(connect_dialog)
		invite=LineEdit.new()
		invite.secret=true
		invite.placeholder_text="Приватная ссылка HOST или GUEST"
		invite.custom_minimum_size=Vector2(470,42)
		connect_dialog.add_child(invite)
		connect_dialog.register_text_enter(invite)
		connect_dialog.confirmed.connect(func():
			var link: String=invite.text
			invite.clear()
			join_requested.emit(link))
	invite.clear()
	connect_dialog.popup_centered(Vector2i(520,150))
	invite.grab_focus()

func body_mass(data: Dictionary) -> float:
	var weights := [0.23,0.20,0.15,0.11,0.13,0.18]
	var growth = data.get("growth", [])
	var strength = data.get("strength", [])
	var sum := 0.0
	for i in range(6):
		var value := 0.0
		if growth is Array and growth.size() == 6 and (growth[i] is int or growth[i] is float):
			value = float(growth[i])
		elif strength is Array and strength.size() == 6:
			value = (float(strength[i]) - 30.0) / 110.0
		sum += clampf(value, 0.0, 1.6) * float(weights[i])
	return 50.0 + sum * 50.0

func refresh() -> void:
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	for slot in range(Slots.SLOT_COUNT):
		var data := store.read_slot(slot)
		var present := store.occupied(slot)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", style("#191919" if present else "#121212", "#444444" if present else "#303030"))
		cards.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)
		var number := text_label(row, "%02d" % (slot + 1), 32, "#777777")
		number.custom_minimum_size.x = 62
		number.autowrap_mode = TextServer.AUTOWRAP_OFF
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		if not data.is_empty():
			text_label(info, "Спортсмен %02d" % (slot + 1), 21)
			var seconds := maxi(0, int(data.get("training", 0.0)))
			var duration := "%d ч %02d мин" % [floori(seconds / 3600.0), floori(seconds / 60.0) % 60]
			var records = data.get("records", {})
			var count: int = records.size() if records is Dictionary else 0
			text_label(info, "%d см  ·  %.1f кг  ·  %s тренировок  ·  %d рекордов" % [Genetics.clean(data.get("height_cm")),body_mass(data), duration, count], 14, "#bbbbbb")
			text_label(info, "Сохранено: " + str(data.get("saved_at", "ранее")), 12, "#888888")
			action(row, "Продолжить", select_slot.bind(slot), true)
			action(row, "Удалить", request_delete.bind(slot))
		elif present:
			text_label(info, "Повреждённое сохранение", 21)
			text_label(info, "Загрузка невозможна. Можно удалить этот слот.", 14, "#aaaaaa")
			action(row, "Удалить", request_delete.bind(slot))
		else:
			text_label(info, "Свободный слот", 21, "#bdbdbd")
			text_label(info, "Новый спортсмен · 50 кг · случайный рост (167–195 см)", 14, "#777777")
			action(row, "Создать", select_slot.bind(slot), true)

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not is_instance_valid(cards) or cards.process_mode==Node.PROCESS_MODE_DISABLED or (is_instance_valid(confirm) and confirm.visible) or (is_instance_valid(connect_dialog) and connect_dialog.visible) or (is_instance_valid(settings_dialog) and settings_dialog.visible):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode
		if code>=KEY_1 and code<=KEY_3:
			get_viewport().set_input_as_handled()
			select_slot(code-KEY_1)

func select_slot(slot: int) -> void:
	if store.occupied(slot) and store.read_slot(slot).is_empty():
		notice.text = "Сохранение повреждено."
		refresh()
		return
	slot_selected.emit(slot)

func request_delete(slot: int) -> void:
	pending_delete = slot
	confirm.dialog_text = "Удалить спортсмена %02d?\nВсе рекорды, сила и прогресс этого слота будут потеряны. Другие слоты не изменятся." % (slot + 1)
	confirm.popup_centered(Vector2i(500, 180))

func delete_confirmed() -> void:
	if pending_delete < 0:
		return
	var slot := pending_delete
	pending_delete = -1
	var err := store.delete_slot(slot)
	notice.text = "Слот %02d удалён." % (slot + 1) if err == OK else "Не удалось удалить сохранение: " + error_string(err)
	refresh()
