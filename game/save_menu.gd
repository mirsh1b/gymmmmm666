extends Control
const UI=preload("res://ui_motion.gd")
const Showcase=preload("res://menu_showcase.gd")
signal slot_selected(slot: int,nickname: String)
signal connect_requested(link: String)
signal offline_requested
signal quit_requested
signal host_requested(address: String,port: int)
var local_hosting:=false
var guest_invitation:=""
var host_available:=false
var host_dialog: ConfirmationDialog
var host_address: OptionButton
var host_port: SpinBox
const LocalHost=preload("res://pc_local_host.gd")
var desktop_online:=false
var connection_dialog: ConfirmationDialog
var connection_link: LineEdit
const Slots = preload("res://save_slots.gd")
const Genetics = preload("res://genetics.gd")
const PCPanel=preload("res://desktop_settings_panel.gd")
var settings_dialog: AcceptDialog
var store: Slots = Slots.new()
var cards: VBoxContainer
var showcase: Showcase
var showcase_suspended:=false
var notice: Label
var confirm: ConfirmationDialog
var pending_delete := -1
const NicknameDialog=preload("res://nickname_dialog.gd")
var nickname_dialog: NicknameDialog
var nickname_input: LineEdit
var pending_create_slot := -1

# Original pull-up silhouette for the title; vector geometry scales with
# the desktop canvas and never intercepts input.
class YardMark extends Control:
	func _draw() -> void:
		var color:=Color("#baf36a")
		var ink:=Color("#101b24")
		var center:=size*0.5
		var unit:=minf(size.x,size.y)/100.0
		draw_set_transform(center,0.0,Vector2.ONE*unit)
		draw_colored_polygon(PackedVector2Array([Vector2(-48,-35),Vector2(-34,-48),Vector2(48,-48),Vector2(48,35),Vector2(34,48),Vector2(-48,48)]),color)
		draw_line(Vector2(-36,-25),Vector2(36,-25),ink,6.0,true)
		draw_polyline(PackedVector2Array([Vector2(-27,-24),Vector2(-27,-3),Vector2(-12,5),Vector2(12,5),Vector2(27,-3),Vector2(27,-24)]),ink,8.0,true)
		draw_circle(Vector2(0,-8),9.0,ink,true,-1.0,true)
		draw_colored_polygon(PackedVector2Array([Vector2(-15,3),Vector2(15,3),Vector2(7,28),Vector2(0,34),Vector2(-7,28)]),ink)

var profile_count: Label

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

func action(parent: Node, title: String, callback: Callable, primary: bool = false, destructive: bool = false) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(166, 56)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 19)
	if primary:
		b.theme_type_variation = &"DvorPrimary"
	elif destructive:
		b.add_theme_color_override("font_color", Color("#ffb8ad"))
		b.add_theme_stylebox_override("normal", style("#342329", "#78474b", 6))
		b.add_theme_stylebox_override("hover", style("#623139", "#ff9d90", 6))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#0c141b")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 64)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 44)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 22)
	margin.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	content.add_child(header)
	var mark:=YardMark.new()
	mark.custom_minimum_size=Vector2(114,114)
	mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
	header.add_child(mark)
	var identity := VBoxContainer.new()
	identity.custom_minimum_size.x = 400
	identity.add_theme_constant_override("separation",0)
	header.add_child(identity)
	text_label(identity, "ДВОР", 65)
	text_label(identity, "УЛИЧНЫЕ ТРЕНИРОВКИ", 18, "#baf36a")
	var head := HFlowContainer.new()
	head.alignment = FlowContainer.ALIGNMENT_END
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_theme_constant_override("h_separation", 12)
	head.add_theme_constant_override("v_separation", 8)
	header.add_child(head)
	if not OS.has_feature("web"):
		action(head,"Настройки ПК",open_pc_settings)
		if desktop_online:
			if local_hosting:
				action(head,"Копировать приглашение",copy_invitation)
				action(head,"Остановить сервер",func(): offline_requested.emit())
			else:
				action(head,"Одиночная игра",func(): offline_requested.emit())
		else:
			if host_available:
				action(head,"Создать сервер",open_host,true)
			action(head,"Подключиться",open_connection)
	action(head, "Выйти из игры", func(): quit_requested.emit())
	content.add_child(HSeparator.new())
	var body:=HBoxContainer.new()
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",24)
	content.add_child(body)
	var profiles:=VBoxContainer.new()
	profiles.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	profiles.size_flags_stretch_ratio=1.10
	profiles.add_theme_constant_override("separation",10)
	body.add_child(profiles)
	var section:=HBoxContainer.new()
	profiles.add_child(section)
	var title:=text_label(section,"Твои спортсмены",36)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	profile_count=text_label(section,"",19,"#baf36a")
	profile_count.autowrap_mode=TextServer.AUTOWRAP_OFF
	profile_count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var mode:="Кооп · локальная копия + сервер" if desktop_online or OS.has_feature("web") else "Локальные сохранения"
	text_label(profiles,mode+"   /   Клавиши 1–4   /   Автосохранение",19,"#b0c5d3")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	profiles.add_child(scroll)
	cards = VBoxContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 16)
	scroll.add_child(cards)
	showcase=Showcase.new()
	showcase.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	showcase.size_flags_stretch_ratio=1.0
	body.add_child(showcase)
	resized.connect(sync_showcase_layout)
	visibility_changed.connect(sync_showcase_layout)
	sync_showcase_layout.call_deferred()
	notice = text_label(content, "", 18, "#c8dae5")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirm = ConfirmationDialog.new()
	confirm.title = "Удаление сохранения"
	confirm.ok_button_text = "Удалить навсегда"
	confirm.cancel_button_text = "Отмена"
	confirm.confirmed.connect(delete_confirmed)
	add_child(confirm)
	var err := store.migrate_legacy()
	UI.prepare_feedback(self)
	refresh()
	if err != OK:
		notice.text = "Старый сейв оставлен без изменений: перенос не выполнен (%s)." % error_string(err)
	elif local_hosting:
		notice.text="Сервер запущен. Скопируй приглашение для друга и выбери сетевой слот. Сетевые сохранения отдельны от одиночных."

# Keep all four save slots usable; the decorative preview yields space when needed.
func sync_showcase_layout() -> void:
	if not is_instance_valid(showcase):
		return
	var wide: bool=size.x>=1160.0
	showcase.visible=wide
	showcase.set_suspended(showcase_suspended or not is_visible_in_tree() or not wide)

func suspend_showcase(value: bool) -> void:
	showcase_suspended=value
	sync_showcase_layout()

func open_pc_settings() -> void:
	if not is_instance_valid(settings_dialog):
		settings_dialog=AcceptDialog.new()
		settings_dialog.title="Настройки ПК"
		settings_dialog.ok_button_text="Готово"
		add_child(settings_dialog)
		var done:=settings_dialog.get_ok_button()
		done.theme_type_variation=&"DvorPrimary"
		done.custom_minimum_size=Vector2(210,44)
		done.add_theme_font_size_override("font_size",19)
		var scroll:=ScrollContainer.new()
		scroll.custom_minimum_size=Vector2(470,380)
		scroll.follow_focus=true
		scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		settings_dialog.add_child(scroll)
		var options:=PCPanel.new()
		options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		scroll.add_child(options)
	settings_dialog.popup_centered_clamped(Vector2i(790,660),0.9)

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
	var occupied_count:=0
	var first_empty: Button
	for slot in range(Slots.SLOT_COUNT):
		var data := store.read_slot(slot)
		var present := store.occupied(slot)
		var card := PanelContainer.new()
		var occupied := not data.is_empty()
		var surface := style("#1b2b35" if occupied else "#15222c", "#405968" if occupied else "#30424e")
		surface.border_width_left = 5
		surface.border_color = Color("#baf36a" if occupied else ("#ff9d90" if present else "#354957"))
		card.add_theme_stylebox_override("panel", surface)
		card.custom_minimum_size.y = 171
		cards.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)
		var lane:=PanelContainer.new()
		lane.add_theme_stylebox_override("panel",style("#19362e" if occupied else "#0f1b24","#4d7054" if occupied else "#314654",8))
		lane.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		row.add_child(lane)
		var number := text_label(lane, "%02d" % (slot + 1), 38, "#baf36a" if occupied else "#93acbe")
		number.custom_minimum_size = Vector2(63,72)
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.autowrap_mode = TextServer.AUTOWRAP_OFF
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.add_theme_constant_override("separation", 9)
		row.add_child(info)
		if not data.is_empty():
			occupied_count+=1
			var display_name := Slots.clean_nickname(data.get("nickname",""))
			if display_name.is_empty():
				display_name="Игрок %02d" % (slot+1)
			text_label(info, display_name, 26)
			var seconds := maxi(0, int(data.get("training", 0.0)))
			var duration := "%d ч %02d мин" % [floori(seconds / 3600.0), floori(seconds / 60.0) % 60]
			text_label(info, "%d см  ·  %.1f кг  ·  %s тренировок" % [Genetics.clean(data.get("height_cm")),body_mass(data), duration], 18, "#cbdae2")
			text_label(info, "Сохранено: " + str(data.get("saved_at", "ранее")), 16, "#9cb6c5")
			action(row, "Продолжить", select_slot.bind(slot), true)
			action(row, "Удалить", request_delete.bind(slot), false, true)
		elif present:
			text_label(info, "Повреждённое сохранение", 24, "#ffb8ad")
			text_label(info, "Загрузка невозможна. Можно удалить этот слот.", 18, "#b5c7d7")
			action(row, "Удалить", request_delete.bind(slot), false, true)
		else:
			text_label(info, "Свободный слот", 25, "#edf3f7")
			text_label(info, "50 кг на старте  ·  Рост от 167 до 195 см", 19, "#acc2d1")
			var create:=action(row,"Создать",select_slot.bind(slot))
			if first_empty==null:
				first_empty=create
	if occupied_count==0 and first_empty!=null:
		first_empty.theme_type_variation=&"DvorPrimary"
	profile_count.text="Спортсменов: %d / %d" % [occupied_count,Slots.SLOT_COUNT]
	UI.wire_feedback(self)

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not is_instance_valid(cards) or cards.process_mode==Node.PROCESS_MODE_DISABLED or (is_instance_valid(confirm) and confirm.visible) or (is_instance_valid(nickname_dialog) and nickname_dialog.visible) or (is_instance_valid(connection_dialog) and connection_dialog.visible) or (is_instance_valid(host_dialog) and host_dialog.visible) or (is_instance_valid(settings_dialog) and settings_dialog.visible):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode
		if code>=KEY_1 and code<=KEY_4:
			get_viewport().set_input_as_handled()
			select_slot(code-KEY_1)

func select_slot(slot: int) -> void:
	if cards.process_mode==Node.PROCESS_MODE_DISABLED or (is_instance_valid(nickname_dialog) and nickname_dialog.visible) or not store.valid_slot(slot):
		return
	if store.occupied(slot):
		if store.read_slot(slot).is_empty():
			notice.text = "Сохранение повреждено."
			refresh()
			return
		slot_selected.emit(slot,"")
		return
	request_create(slot)

func request_create(slot: int) -> void:
	if cards.process_mode==Node.PROCESS_MODE_DISABLED or not store.valid_slot(slot) or store.occupied(slot):
		return
	if is_instance_valid(nickname_dialog) and nickname_dialog.visible:
		return
	pending_create_slot=slot
	if not is_instance_valid(nickname_dialog):
		nickname_dialog=NicknameDialog.new()
		add_child(nickname_dialog)
		nickname_input=nickname_dialog.input
		nickname_dialog.confirmed.connect(confirm_create)
		nickname_dialog.canceled.connect(cancel_create)
	showcase.set_dialog_open(true)
	nickname_dialog.open(slot)

func confirm_create() -> void:
	if pending_create_slot<0 or not Slots.valid_nickname(nickname_input.text.strip_edges()):
		notice.text="Ник должен содержать от 2 до 18 символов."
		nickname_dialog.submitting=false
		nickname_dialog.validate(nickname_input.text)
		nickname_input.grab_focus.call_deferred()
		return
	var slot:=pending_create_slot
	var cleaned := Slots.clean_nickname(nickname_input.text)
	pending_create_slot=-1
	nickname_dialog.hide()
	nickname_input.clear()
	showcase.set_dialog_open(false)
	slot_selected.emit(slot,cleaned)

func cancel_create() -> void:
	pending_create_slot=-1
	if is_instance_valid(nickname_input):
		nickname_input.clear()
	showcase.set_dialog_open(false)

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

func open_connection() -> void:
	if cards.process_mode==Node.PROCESS_MODE_DISABLED:
		return
	if is_instance_valid(connection_dialog):
		connection_dialog.popup_centered(Vector2i(640,280))
		return
	connection_dialog=ConfirmationDialog.new()
	connection_dialog.title="Кооператив · нативный ПК"
	connection_dialog.ok_button_text="Подключиться"
	connection_dialog.cancel_button_text="Отмена"
	var content:=VBoxContainer.new()
	connection_dialog.add_child(content)
	text_label(content,"Вставь приглашение от хозяина.\nОба компьютера должны быть в одной сети Radmin VPN.\nСохранения хранятся на сервере и локально на обоих ПК.",14).autowrap_mode=TextServer.AUTOWRAP_OFF
	connection_link=LineEdit.new()
	connection_link.placeholder_text="http://26.x.x.x:8765/#key=..."
	connection_link.secret=true
	content.add_child(connection_link)
	action(content,"Подключиться",func(): connection_dialog.hide(); connection_dialog.confirmed.emit(),true)
	connection_link.text_submitted.connect(func(_value: String): connection_dialog.hide(); connection_dialog.confirmed.emit())
	connection_dialog.confirmed.connect(func():
		var value:String=connection_link.text
		connection_link.clear()
		connect_requested.emit(value))
	connection_dialog.canceled.connect(func(): connection_link.clear())
	add_child(connection_dialog)
	connection_dialog.popup_centered(Vector2i(640,280))

func copy_invitation() -> void:
	if not guest_invitation.is_empty():
		DisplayServer.clipboard_set(guest_invitation)
		notice.text="Приглашение гостя скопировано. Отправь только его другу; ключ хозяина не передаётся."

func open_host() -> void:
	if cards.process_mode==Node.PROCESS_MODE_DISABLED:
		return
	if is_instance_valid(host_dialog):
		host_dialog.queue_free()
	host_dialog=ConfirmationDialog.new()
	host_dialog.title="Создать сервер · LAN / Radmin VPN"
	host_dialog.ok_button_text="Запустить"
	host_dialog.cancel_button_text="Отмена"
	var content:=VBoxContainer.new()
	host_dialog.add_child(content)
	text_label(content,"Подключись к общей сети Radmin VPN.\nВыбери свой IPv4 (обычно 26.x.x.x).",15).autowrap_mode=TextServer.AUTOWRAP_OFF
	host_address=OptionButton.new()
	for address in LocalHost.addresses():
		host_address.add_item(address+(" · Radmin VPN" if address.begins_with("26.") else (" · только этот ПК" if address=="127.0.0.1" else " · LAN / VPN")))
		host_address.set_item_metadata(host_address.item_count-1,address)
	content.add_child(host_address)
	text_label(content,"TCP-порт",14)
	host_port=SpinBox.new()
	host_port.min_value=1024
	host_port.max_value=65535
	host_port.value=LocalHost.PORT
	content.add_child(host_port)
	var launch:=action(content,"Запустить сервер",func(): host_dialog.hide(); host_dialog.confirmed.emit(),true)
	text_label(content,"Разреши DvorServer.exe только для нужной сети.\nНе открывай порт в Интернет.",14,"#aaaaaa").autowrap_mode=TextServer.AUTOWRAP_OFF
	host_dialog.confirmed.connect(func(): host_requested.emit(str(host_address.get_item_metadata(host_address.selected)),int(host_port.value)))
	add_child(host_dialog)
	host_dialog.popup_centered(Vector2i(640,320))
	launch.grab_focus()
