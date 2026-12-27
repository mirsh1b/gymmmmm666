extends Control
const ClubUI=preload("res://club_ui.gd")
const UI=preload("res://ui_motion.gd")
const Showcase=preload("res://menu_showcase.gd")
const Premium=preload("res://ui/entrance/premium_ui.gd")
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
var cards: GridContainer
var slot_scroll: ScrollContainer
var menu_margin: MarginContainer
var showcase: Showcase
var showcase_suspended:=false
var notice: Label
var confirm: ConfirmationDialog
var pending_delete := -1
const NicknameDialog=preload("res://nickname_dialog.gd")
var nickname_dialog: NicknameDialog
var nickname_input: LineEdit
var pending_create_slot := -1

# Entrance composition and its physical-pixel layout only. The save and
# connection signals below remain owned by the original Startup controller.
var landing_action:Button
var profile_count:Label
var brand_mark:TextureRect
var front_root:VBoxContainer
var front_header:HBoxContainer
var front_services:PanelContainer
var front_services_flow:HFlowContainer
var front_body:HBoxContainer
var front_profiles:VBoxContainer
var front_unit:=1.0
var front_density:=1.0

func text_label(parent: Node, value: String, font_size: int, color: String = "#f4f4f4") -> Label:
	var item := Label.new()
	item.text = value
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", Color(color))
	parent.add_child(item)
	return item

func front_label(parent:Node,value:String,points:int,color:Color=Premium.PAPER)->Label:
	var item:=Label.new();item.text=value;item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	item.set_meta("premium_font",float(points));item.add_theme_color_override("font_color",color);parent.add_child(item)
	item.add_theme_font_size_override("font_size",roundi(points*front_unit*front_density));return item

func action(parent:Node,title:String,callback:Callable,primary:bool=false,destructive:bool=false)->Button:
	var b:=Button.new();b.text=title;b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	Premium.mark_button(b,primary,destructive);Premium.fit_button(b,front_unit,front_density)
	b.pressed.connect(callback);parent.add_child(b);return b

func _ready() -> void:
	ClubUI.prepare_navigation()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop:=Premium.Backdrop.new();add_child(backdrop);backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_margin=MarginContainer.new();add_child(menu_margin);menu_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	front_root=VBoxContainer.new();menu_margin.add_child(front_root)
	front_header=HBoxContainer.new();front_root.add_child(front_header)
	brand_mark=TextureRect.new();brand_mark.texture=preload("res://ui/entrance/club_badge.svg");brand_mark.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;brand_mark.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;brand_mark.mouse_filter=Control.MOUSE_FILTER_IGNORE;brand_mark.size_flags_vertical=Control.SIZE_SHRINK_CENTER;front_header.add_child(brand_mark)
	var identity:=VBoxContainer.new();identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL;identity.add_theme_constant_override("separation",0);front_header.add_child(identity)
	var eyebrow:=front_label(identity,"КЛУБ УЛИЧНОЙ ТРЕНИРОВКИ",12,Premium.TEAL);eyebrow.autowrap_mode=TextServer.AUTOWRAP_OFF
	var wordmark:=front_label(identity,"ДВОР",37,Premium.PAPER);wordmark.autowrap_mode=TextServer.AUTOWRAP_OFF
	var motto:=front_label(identity,"Твоя площадка. Твоя карьера.",15,Premium.MUTED)
	var mode_badge:=front_label(front_header,"КООП · LAN" if desktop_online or OS.has_feature("web") else "ОДИНОЧНАЯ ИГРА",13,Premium.GOLD);mode_badge.autowrap_mode=TextServer.AUTOWRAP_OFF;mode_badge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	front_services=PanelContainer.new();front_root.add_child(front_services)
	front_services_flow=HFlowContainer.new();front_services.add_child(front_services_flow)
	if not OS.has_feature("web"):
		action(front_services_flow,"Настройки ПК",open_pc_settings)
		if desktop_online:
			if local_hosting:
				action(front_services_flow,"Копировать приглашение",copy_invitation)
				action(front_services_flow,"Остановить сервер",func():offline_requested.emit())
			else:action(front_services_flow,"Одиночная игра",func():offline_requested.emit())
		else:
			if host_available:action(front_services_flow,"Создать сервер",open_host)
			action(front_services_flow,"Подключиться",open_connection)
	action(front_services_flow,"Выйти из игры",func():quit_requested.emit())
	front_body=HBoxContainer.new();front_body.size_flags_vertical=Control.SIZE_EXPAND_FILL;front_root.add_child(front_body)
	front_profiles=VBoxContainer.new();front_profiles.size_flags_horizontal=Control.SIZE_EXPAND_FILL;front_profiles.size_flags_stretch_ratio=1.4;front_body.add_child(front_profiles)
	front_label(front_profiles,"01  /  КАРЬЕРА",12,Premium.GOLD)
	var section:=HBoxContainer.new();front_profiles.add_child(section)
	var title:=front_label(section,"Твои спортсмены",25,Premium.PAPER);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	profile_count=front_label(section,"",14,Premium.GOLD);profile_count.autowrap_mode=TextServer.AUTOWRAP_OFF;profile_count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var mode:="Кооп · локальная копия + сервер" if desktop_online or OS.has_feature("web") else "Локальные сохранения"
	front_label(front_profiles,mode+"   /   Клавиши 1–4   /   Автосохранение",13,Premium.MUTED)
	slot_scroll=ScrollContainer.new();slot_scroll.resized.connect(sync_card_columns);slot_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;slot_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;slot_scroll.follow_focus=true;front_profiles.add_child(slot_scroll)
	cards=GridContainer.new();cards.size_flags_horizontal=Control.SIZE_EXPAND_FILL;slot_scroll.add_child(cards)
	showcase=Showcase.new();showcase.size_flags_horizontal=Control.SIZE_EXPAND_FILL;showcase.size_flags_stretch_ratio=1.0;front_body.add_child(showcase)
	resized.connect(sync_showcase_layout);get_viewport().size_changed.connect(queue_front_fit);visibility_changed.connect(sync_showcase_layout);visibility_changed.connect(queue_landing_focus)
	notice=front_label(front_root,"",14,Premium.TEAL)
	confirm=ConfirmationDialog.new();confirm.title="Удаление сохранения";confirm.ok_button_text="Удалить навсегда";confirm.cancel_button_text="Отмена";confirm.confirmed.connect(delete_confirmed);add_child(confirm)
	var err:=store.migrate_legacy();UI.prepare_feedback(self);refresh();sync_showcase_layout.call_deferred()
	if err!=OK:notice.text="Старый сейв оставлен без изменений: перенос не выполнен (%s)."%error_string(err)
	elif local_hosting:notice.text="Сервер запущен. Скопируй приглашение для друга и выбери сетевой слот. Сетевые сохранения отдельны от одиночных."

# Use real physical viewport pixels: stretch canvas coordinates alone hide
# cramped 800px screens. Cards still scroll and every keyboard action remains.
func sync_card_columns()->void:
	if is_instance_valid(cards) and is_instance_valid(slot_scroll):
		var actual_width:=slot_scroll.size.x if get_window().content_scale_mode==Window.CONTENT_SCALE_MODE_DISABLED else slot_scroll.size.x/front_unit
		cards.columns=2 if actual_width>=790.0 else 1

func queue_front_fit()->void:
	# The logical canvas can be unchanged when the real window scales.
	sync_showcase_layout.call_deferred()

func fit_front_elements()->void:
	for item:Control in find_children("*","Control",true,false):
		if item.has_meta("premium_font"):
			item.add_theme_font_size_override("font_size",roundi(float(item.get_meta("premium_font"))*front_unit*front_density))
		if item is Button and item.has_meta("premium_role"):Premium.fit_button(item,front_unit,front_density)
		if item is VBoxContainer and item.has_meta("premium_card_body"):item.add_theme_constant_override("separation",roundi(5.*front_unit))
		if item is HFlowContainer and item.has_meta("premium_card_actions"):
			item.add_theme_constant_override("h_separation",roundi(7.*front_unit));item.add_theme_constant_override("v_separation",roundi(5.*front_unit))
		if item is PanelContainer and item.has_meta("premium_slot_state"):
			var status:=str(item.get_meta("premium_slot_state"));var color:=Premium.CARD if status=="occupied" else Premium.PANEL
			var edge:=Premium.TEAL if status=="occupied" else (Premium.RED if status=="damaged" else Premium.LINE)
			item.add_theme_stylebox_override("panel",Premium.plate(color,edge,front_unit,12.,10.,status=="occupied"))

func sync_showcase_layout()->void:
	if not is_instance_valid(showcase) or not is_instance_valid(menu_margin):return
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y);front_unit=1./px
	var physical:=size*px;front_density=clampf(physical.x/1440.,1.,1.18)
	var wide:=physical.x>=1150. and physical.y>=550.
	var inset:=24. if wide else 14.
	for edge in ["left","right","top","bottom"]:menu_margin.add_theme_constant_override("margin_"+edge,roundi(inset*front_unit))
	front_root.add_theme_constant_override("separation",roundi(11.*front_unit));front_header.add_theme_constant_override("separation",roundi(14.*front_unit));front_body.add_theme_constant_override("separation",roundi(22.*front_unit));front_profiles.add_theme_constant_override("separation",roundi(7.*front_unit))
	front_services_flow.add_theme_constant_override("h_separation",roundi(7.*front_unit));front_services_flow.add_theme_constant_override("v_separation",roundi(6.*front_unit));front_services.add_theme_stylebox_override("panel",Premium.plate(Premium.PANEL,Premium.LINE,front_unit,8.,9.))
	brand_mark.custom_minimum_size=Vector2.ONE*55.*front_unit*front_density
	cards.add_theme_constant_override("h_separation",roundi(10.*front_unit));cards.add_theme_constant_override("v_separation",roundi(10.*front_unit))
	fit_front_elements();sync_card_columns()
	showcase.visible=wide;showcase.set_suspended(showcase_suspended or not is_visible_in_tree() or not wide)
	if showcase.has_method("fit_entrance"):showcase.fit_entrance(front_unit,front_density)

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
		scroll.custom_minimum_size=Vector2(380,310)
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
	for child in cards.get_children():cards.remove_child(child);child.queue_free()
	var occupied_count:=0;landing_action=null
	var first_empty:Button
	for slot in range(Slots.SLOT_COUNT):
		var data:=store.read_slot(slot);var present:=store.occupied(slot);var occupied:=not data.is_empty()
		var card:=PanelContainer.new();card.set_meta("premium_slot_state","occupied" if occupied else ("damaged" if present else "empty"));card.size_flags_horizontal=Control.SIZE_EXPAND_FILL;cards.add_child(card)
		var info:=VBoxContainer.new();info.set_meta("premium_card_body",true);info.add_theme_constant_override("separation",roundi(5.*front_unit));card.add_child(info)
		var serial:=HBoxContainer.new();info.add_child(serial)
		var index:=front_label(serial,"%02d  /  КАРЬЕРА"%(slot+1),12,Premium.GOLD if occupied else Premium.MUTED);index.size_flags_horizontal=Control.SIZE_EXPAND_FILL;index.autowrap_mode=TextServer.AUTOWRAP_OFF
		var status:=front_label(serial,"СОХРАНЕНА" if occupied else ("ОШИБКА" if present else "СВОБОДЕН"),12,Premium.TEAL if occupied else (Premium.RED if present else Premium.MUTED));status.autowrap_mode=TextServer.AUTOWRAP_OFF
		var row:=HFlowContainer.new();row.set_meta("premium_card_actions",true);row.add_theme_constant_override("h_separation",roundi(7.*front_unit));row.add_theme_constant_override("v_separation",roundi(5.*front_unit))
		if occupied:
			occupied_count+=1
			var display_name:=Slots.clean_nickname(data.get("nickname",""));if display_name.is_empty():display_name="Игрок %02d"%(slot+1)
			front_label(info,display_name,20,Premium.PAPER)
			var seconds:=maxi(0,int(data.get("training",0.0)));var duration:="%d ч %02d мин"%[floori(seconds/3600.0),floori(seconds/60.0)%60]
			front_label(info,"%d см  ·  %.1f кг  ·  %s тренировок"%[Genetics.clean(data.get("height_cm")),body_mass(data),duration],14,Premium.MUTED)
			front_label(info,"Сохранено: "+str(data.get("saved_at","ранее")),12,Premium.MUTED)
			var priority:=not is_instance_valid(landing_action);var resume:=action(row,"Продолжить",select_slot.bind(slot),priority);Premium.mark_button(resume,priority,false,"play",true);resume.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			if priority:landing_action=resume
			action(row,"Удалить",request_delete.bind(slot),false,true)
		elif present:
			front_label(info,"Повреждённое сохранение",19,Premium.RED)
			front_label(info,"Загрузка невозможна. Можно удалить этот слот.",14,Premium.MUTED)
			action(row,"Удалить",request_delete.bind(slot),false,true)
		else:
			front_label(info,"Свободный слот",20,Premium.PAPER)
			front_label(info,"50 кг на старте  ·  Рост 167 см",14,Premium.MUTED)
			var create:=action(row,"Создать",select_slot.bind(slot));Premium.mark_button(create,false,false,"plus",true);create.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			if first_empty==null:first_empty=create
		info.add_child(row)
	if occupied_count==0 and first_empty!=null:Premium.mark_button(first_empty,true,false,"plus",true)
	if not is_instance_valid(landing_action):landing_action=first_empty
	slot_scroll.scroll_vertical=0;fit_front_elements();queue_landing_focus()
	profile_count.text="Спортсменов: %d / %d"%[occupied_count,Slots.SLOT_COUNT]
	UI.wire_feedback(self)

# Gamepad and keyboard users get a safe entry point without first clicking.
# Never focus a destructive action or pull focus from an already open form.
func queue_landing_focus() -> void:
	if is_inside_tree() and is_visible_in_tree() and is_instance_valid(landing_action):
		focus_landing.call_deferred()

func focus_landing() -> void:
	if not is_visible_in_tree() or not is_instance_valid(landing_action) or not landing_action.is_visible_in_tree():
		return
	if get_viewport().gui_get_focus_owner()!=null or (is_instance_valid(nickname_dialog) and nickname_dialog.visible):
		return
	for window in [confirm,connection_dialog,host_dialog,settings_dialog]:
		if is_instance_valid(window) and window.visible:
			return
	landing_action.grab_focus()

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
	queue_landing_focus()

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

# AcceptDialog queries wrapped labels before assigning the VBox its final size.
# Give the form a real design width before its first minimum-height calculation.
func network_form(dialog: ConfirmationDialog, code: String, heading: String) -> VBoxContainer:
	var form:=VBoxContainer.new()
	form.custom_minimum_size.x=minf(510.0,maxf(280.0,get_viewport_rect().size.x*0.8))
	dialog.add_child(form)
	form.add_theme_constant_override("separation",10)
	ClubUI.folio(form,code,heading)
	return form

func form_copy(parent: VBoxContainer, value: String, points: int, color: String="#f6eddc") -> Label:
	var text:=text_label(parent,value,points,color)
	text.custom_minimum_size.x=parent.custom_minimum_size.x
	return text

func open_connection() -> void:
	if cards.process_mode==Node.PROCESS_MODE_DISABLED:
		return
	if is_instance_valid(connection_dialog):
		connection_dialog.popup_centered_clamped(Vector2i(630,328),0.92)
		connection_link.grab_focus.call_deferred()
		return
	connection_dialog=ConfirmationDialog.new()
	connection_dialog.title="Кооператив · нативный ПК"
	connection_dialog.ok_button_text="Подключиться"
	connection_dialog.cancel_button_text="Отмена"
	var content:=network_form(connection_dialog,"LAN","ГОСТЕВОЙ ВХОД")
	form_copy(content,"В одной сети Radmin VPN вставь приглашение от хозяина. Сохранения останутся на сервере и локально на обоих ПК.",18)
	form_copy(content,"Приглашение",17,"#8bdad4")
	connection_link=LineEdit.new()
	connection_link.placeholder_text="http://26.x.x.x:8765/#key=..."
	connection_link.secret=true
	content.add_child(connection_link)
	connection_link.custom_minimum_size.y=44
	connection_dialog.get_ok_button().theme_type_variation=&"DvorPrimary"
	connection_link.text_submitted.connect(func(_value: String): connection_dialog.hide(); connection_dialog.confirmed.emit())
	connection_dialog.confirmed.connect(func():
		var value:String=connection_link.text
		connection_link.clear()
		connect_requested.emit(value))
	connection_dialog.canceled.connect(func(): connection_link.clear())
	add_child(connection_dialog)
	connection_dialog.popup_centered_clamped(Vector2i(630,328),0.92)
	connection_link.grab_focus.call_deferred()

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
	var content:=network_form(host_dialog,"LAN","ХОЗЯИН ДВОРА")
	form_copy(content,"Подключись к общей сети Radmin VPN. Выбери свой IPv4 (обычно 26.x.x.x).",18)
	form_copy(content,"Адрес компьютера",17,"#8bdad4")
	host_address=OptionButton.new()
	for address in LocalHost.addresses():
		host_address.add_item(address+(" · Radmin VPN" if address.begins_with("26.") else (" · только этот ПК" if address=="127.0.0.1" else " · LAN / VPN")))
		host_address.set_item_metadata(host_address.item_count-1,address)
	content.add_child(host_address)
	form_copy(content,"TCP-порт",14)
	host_port=SpinBox.new()
	host_port.min_value=1024
	host_port.max_value=65535
	host_port.value=LocalHost.PORT
	content.add_child(host_port)
	var launch:=host_dialog.get_ok_button()
	launch.text="Запустить сервер"
	launch.theme_type_variation=&"DvorPrimary"
	form_copy(content,"Разреши DvorServer.exe только для нужной сети. Не открывай порт в Интернет.",16,"#c2cecc")
	host_dialog.confirmed.connect(func(): host_requested.emit(str(host_address.get_item_metadata(host_address.selected)),int(host_port.value)))
	add_child(host_dialog)
	host_dialog.popup_centered_clamped(Vector2i(630,410),0.92)
	launch.grab_focus()
