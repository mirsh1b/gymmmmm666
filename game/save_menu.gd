extends Control
const ClubUI=preload("res://club_ui.gd")
const UI=preload("res://ui_motion.gd")
const Showcase=preload("res://menu_showcase.gd")
const Editorial=preload("res://ui/editorial/editorial_ui.gd")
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
const DesktopSettingsDialog=preload("res://ui/editorial/settings_dialog.gd")
var settings_dialog:DesktopSettingsDialog
var settings_return_focus:Control
var settings_front_process:int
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

# Editorial landing art is static and separated from all interactive controls.
# Four durable slots, online/host actions and optional live movement examples
# still use the original Startup signals and save boundaries.
var landing_action:Button
var new_career_action:Button
var landing_slot:=-1
var vacant_slot:=-1
var profile_count:Label
var wordmark:Label
var subtitle:Label
var mode_badge:Label
var mode_badge_shell:PanelContainer
var accent_rule:ColorRect
var front_root:VBoxContainer
var front_header:HBoxContainer
var front_body:HBoxContainer
var hero_space:Control
var landing_column:VBoxContainer
var front_services_flow:HFlowContainer
var front_profiles:VBoxContainer
var career_hint:Label
var showcase_scroll:ScrollContainer
var showcase_drawer:PanelContainer
var showcase_toggle:Button
var showcase_close:Button
var showcase_open:=false
var front_unit:=1.0
var front_density:=1.0
var physical_size:=Vector2.ZERO

func text_label(parent: Node, value: String, font_size: int, color: String = "#f4f4f4") -> Label:
	var item := Label.new()
	item.text = value
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", Color(color))
	parent.add_child(item)
	return item

func front_label(parent:Node,value:String,points:int,color:Color=Editorial.PAPER,display:=false)->Label:
	var item:=Label.new();item.text=value;item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	item.set_meta("editorial_font",float(points));item.set_meta("editorial_display",display)
	item.add_theme_color_override("font_color",color);parent.add_child(item)
	Editorial.label(item,float(points),front_unit,front_density);return item

func action(parent:Node,title:String,callback:Callable,role:="card",key:="",large:=false)->Button:
	var b:=Button.new();b.text=title;b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	Editorial.mark_button(b,role,key,large);Editorial.fit_button(b,front_unit,front_density)
	b.pressed.connect(callback);parent.add_child(b);return b

func _ready() -> void:
	ClubUI.prepare_navigation()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop:=Editorial.Hero.new();add_child(backdrop);backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_margin=MarginContainer.new();add_child(menu_margin);menu_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	front_root=VBoxContainer.new();menu_margin.add_child(front_root)
	front_header=HBoxContainer.new();front_root.add_child(front_header)
	var identity:=VBoxContainer.new();identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL;identity.add_theme_constant_override("separation",0);front_header.add_child(identity)
	wordmark=front_label(identity,"ДВОР",92,Editorial.PAPER,true);wordmark.autowrap_mode=TextServer.AUTOWRAP_OFF
	subtitle=front_label(identity,"W O R K O U T   S I M U L A T O R",13,Editorial.PAPER);subtitle.autowrap_mode=TextServer.AUTOWRAP_OFF
	accent_rule=ColorRect.new();accent_rule.color=Editorial.ACID;accent_rule.mouse_filter=Control.MOUSE_FILTER_IGNORE;accent_rule.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN;identity.add_child(accent_rule)
	mode_badge_shell=PanelContainer.new();mode_badge_shell.size_flags_vertical=Control.SIZE_SHRINK_BEGIN;front_header.add_child(mode_badge_shell)
	mode_badge=front_label(mode_badge_shell,"LAN  /  КООП" if desktop_online or OS.has_feature("web") else "ОДИНОЧНАЯ ИГРА",13,Editorial.PAPER,true)
	mode_badge.autowrap_mode=TextServer.AUTOWRAP_OFF;mode_badge.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	front_body=HBoxContainer.new();front_body.size_flags_vertical=Control.SIZE_EXPAND_FILL;front_root.add_child(front_body)
	landing_column=VBoxContainer.new();landing_column.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN;landing_column.size_flags_vertical=Control.SIZE_SHRINK_CENTER;front_body.add_child(landing_column)
	landing_action=action(landing_column,"НОВАЯ КАРЬЕРА",func():select_slot(landing_slot),"primary","next",true)
	landing_action.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	front_services_flow=HFlowContainer.new();landing_column.add_child(front_services_flow)
	new_career_action=action(front_services_flow,"НОВАЯ КАРЬЕРА",func():select_slot(vacant_slot),"nav","plus")
	new_career_action.hide()
	if not OS.has_feature("web"):
		action(front_services_flow,"Настройки ПК",open_pc_settings,"nav","gear")
		if desktop_online:
			if local_hosting:
				action(front_services_flow,"Копировать приглашение",copy_invitation,"nav","copy")
				action(front_services_flow,"Остановить сервер",func():offline_requested.emit(),"nav","stop")
			else:action(front_services_flow,"Одиночная игра",func():offline_requested.emit(),"nav","play")
		else:
			if host_available:action(front_services_flow,"Создать сервер",open_host,"nav","host")
			action(front_services_flow,"Подключиться",open_connection,"nav","link")
	showcase_toggle=action(front_services_flow,"Атлас движений",toggle_showcase,"nav","muscle")
	action(front_services_flow,"Выйти из игры",func():quit_requested.emit(),"nav","exit")
	hero_space=Control.new();hero_space.mouse_filter=Control.MOUSE_FILTER_IGNORE;hero_space.size_flags_horizontal=Control.SIZE_EXPAND_FILL;front_body.add_child(hero_space)
	front_profiles=VBoxContainer.new();front_root.add_child(front_profiles)
	var section:=HBoxContainer.new();front_profiles.add_child(section)
	var title:=front_label(section,"ВЫБОР КАРЬЕРЫ",19,Editorial.PAPER,true);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	profile_count=front_label(section,"",13,Editorial.MUTED);profile_count.autowrap_mode=TextServer.AUTOWRAP_OFF;profile_count.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	career_hint=front_label(front_profiles,"Клавиши 1–4   /   Автосохранение   /   "+("Локальная копия + сервер" if desktop_online or OS.has_feature("web") else "Локальные сохранения"),12,Editorial.MUTED)
	slot_scroll=ScrollContainer.new();slot_scroll.resized.connect(sync_card_columns);slot_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;slot_scroll.follow_focus=true;front_profiles.add_child(slot_scroll)
	cards=GridContainer.new();cards.size_flags_horizontal=Control.SIZE_EXPAND_FILL;slot_scroll.add_child(cards)
	notice=front_label(front_root,"",13,Editorial.MUTED);notice.hide()
	# The showcase remains the real, isolated exercise renderer. Open it on
	# demand instead of covering the authored courtyard with a second hero.
	showcase_drawer=PanelContainer.new();showcase_drawer.hide();add_child(showcase_drawer)
	var drawer_column:=VBoxContainer.new();showcase_drawer.add_child(drawer_column)
	var drawer_head:=HBoxContainer.new();drawer_column.add_child(drawer_head)
	var drawer_title:=front_label(drawer_head,"АТЛАС ДВИЖЕНИЙ",20,Editorial.PAPER,true);drawer_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	showcase_close=action(drawer_head,"Закрыть",toggle_showcase,"card","back")
	showcase_scroll=ScrollContainer.new();showcase_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;showcase_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;showcase_scroll.follow_focus=true;drawer_column.add_child(showcase_scroll)
	showcase=Showcase.new();showcase.size_flags_horizontal=Control.SIZE_EXPAND_FILL;showcase_scroll.add_child(showcase)
	resized.connect(sync_showcase_layout);get_viewport().size_changed.connect(queue_front_fit);visibility_changed.connect(sync_showcase_layout);visibility_changed.connect(queue_landing_focus)
	confirm=ConfirmationDialog.new();confirm.title="Удаление сохранения";confirm.ok_button_text="Удалить навсегда";confirm.cancel_button_text="Отмена";confirm.confirmed.connect(delete_confirmed);add_child(confirm)
	var err:=store.migrate_legacy();UI.prepare_feedback(self);refresh();sync_showcase_layout.call_deferred()
	if err!=OK:set_notice("Старый сейв оставлен без изменений: перенос не выполнен (%s)."%error_string(err))
	elif local_hosting:set_notice("Сервер запущен. Скопируй приглашение для друга и выбери сетевой слот. Сетевые сохранения отдельны от одиночных.")

static func card_columns(physical_width:float)->int:
	# Two wider columns at narrow desktop widths. Four large tiles at
	# desktop size; the scroll still makes every slot keyboard accessible.
	return 4 if physical_width>=1090. else (2 if physical_width>=630. else 1)

func sync_card_columns()->void:
	if is_instance_valid(cards) and is_instance_valid(slot_scroll):
		cards.columns=card_columns(slot_scroll.size.x/front_unit)

func queue_front_fit()->void:
	sync_showcase_layout.call_deferred()

func fit_front_elements()->void:
	for item:Control in find_children("*","Control",true,false):
		if item.has_meta("editorial_font"):
			Editorial.label(item,float(item.get_meta("editorial_font")),front_unit,front_density)
		if item is Button and item.has_meta("editorial_role"):Editorial.fit_button(item,front_unit,front_density)
		if item is VBoxContainer and item.has_meta("editorial_card_body"):item.add_theme_constant_override("separation",roundi(3.*front_unit))
		if item is HFlowContainer and item.has_meta("editorial_card_actions"):
			item.add_theme_constant_override("h_separation",roundi(6.*front_unit));item.add_theme_constant_override("v_separation",roundi(4.*front_unit))
		if item is PanelContainer and item.has_meta("editorial_slot_state"):
			var status:=str(item.get_meta("editorial_slot_state"))
			var selected:=bool(item.get_meta("editorial_selected",false))
			var bg:=Color(.105,.108,.12,.96) if selected else Color(.085,.087,.095,.85)
			var edge:=Editorial.ACID if selected else (Editorial.RED if status=="damaged" else Editorial.LINE)
			item.add_theme_stylebox_override("panel",Editorial.plate(bg,edge,front_unit,9.,selected))
	# Wide, boldly typeset title; actual pixel size changes independently
	# from Godot's stretched canvas. Inter is legible in Cyrillic and Latin.
	var title_px:=clampf(physical_size.y*.139,36.,146.)
	if physical_size.y<350.:title_px=36.
	wordmark.add_theme_font_override("font",Editorial.FONT_BOLD)
	wordmark.add_theme_font_size_override("font_size",roundi(title_px*front_unit))
	subtitle.add_theme_font_size_override("font_size",roundi(clampf(physical_size.y*.020,11.,17.)*front_unit))

func sync_showcase_layout()->void:
	if not is_instance_valid(showcase) or not is_instance_valid(menu_margin):return
	var px:=maxf(.01,get_viewport().get_stretch_transform().get_scale().y);front_unit=1./px
	physical_size=size*px;front_density=clampf(physical_size.x/1440.,1.,1.16)
	var wide:=physical_size.x>=1080. and physical_size.y>=550.
	var compact:=physical_size.y<530.
	var tiny:=physical_size.y<350.
	var split_hero:=physical_size.x>=760. and physical_size.y>=420.
	var inset:=24. if wide else (7. if tiny else 14.)
	for edge in ["left","right","top","bottom"]:menu_margin.add_theme_constant_override("margin_"+edge,roundi(inset*front_unit))
	front_root.add_theme_constant_override("separation",roundi((3. if tiny else (6. if compact else 12.))*front_unit))
	front_header.add_theme_constant_override("separation",roundi(10.*front_unit))
	front_body.add_theme_constant_override("separation",roundi((12. if split_hero else 0.)*front_unit))
	hero_space.visible=split_hero
	front_profiles.add_theme_constant_override("separation",roundi((2. if tiny else 4.)*front_unit))
	career_hint.visible=not tiny
	landing_column.add_theme_constant_override("separation",roundi((4. if compact else 8.)*front_unit))
	landing_column.custom_minimum_size.x=maxf(0.,physical_size.x-2.*inset-2.)*front_unit
	if split_hero:landing_column.custom_minimum_size.x=minf(500.,physical_size.x*.62)*front_unit
	if wide:landing_column.custom_minimum_size.x=minf(450.,physical_size.x*.35)*front_unit
	front_services_flow.add_theme_constant_override("h_separation",roundi(8.*front_unit));front_services_flow.add_theme_constant_override("v_separation",roundi(4.*front_unit))
	for item:Button in front_services_flow.get_children():
		item.custom_minimum_size.x=(landing_column.custom_minimum_size.x*.94 if wide and physical_size.y>=800. else 0.)
	accent_rule.custom_minimum_size=Vector2(64. if wide else 40.,3.)*front_unit
	mode_badge_shell.add_theme_stylebox_override("panel",Editorial.plate(Color(.05,.05,.06,.86),Color(0,0,0,0),front_unit,6.))
	cards.add_theme_constant_override("h_separation",roundi(8.*front_unit));cards.add_theme_constant_override("v_separation",roundi(7.*front_unit))
	slot_scroll.custom_minimum_size.y=(148. if wide else (59. if tiny else (105. if compact else 138.)))*front_unit
	fit_front_elements();sync_card_columns()
	if tiny:
		landing_action.add_theme_font_size_override("font_size",roundi(24.*front_unit));landing_action.custom_minimum_size.y=42.*front_unit
		for item:Button in front_services_flow.get_children():
			item.add_theme_font_size_override("font_size",roundi(14.*front_unit));item.custom_minimum_size.y=33.*front_unit
	layout_showcase()

func layout_showcase()->void:
	var present:=showcase_open and is_visible_in_tree() and not showcase_suspended
	showcase_drawer.visible=present
	showcase.set_suspended(not present)
	if not present:return
	showcase.fit_entrance(front_unit,front_density)
	showcase.custom_minimum_size.y=minf(480.,maxf(320.,physical_size.y-56.))*front_unit
	fit_showcase_rect.call_deferred()

func fit_showcase_rect()->void:
	# Shrunken viewport: wait for the real ScrollContainer minimum update
	# before applying the outer size (old large-font minimum can linger).
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(showcase_drawer) or not showcase_drawer.visible:return
	var target_width:=minf(520.,physical_size.x-24.)*front_unit
	var target_height:=minf(530.,physical_size.y-20.)*front_unit
	showcase_drawer.add_theme_stylebox_override("panel",Editorial.plate(Color(.065,.067,.075,.985),Editorial.LINE,front_unit,12.))
	showcase_drawer.reset_size()
	showcase_drawer.size=Vector2(target_width,target_height)
	showcase_drawer.position=Vector2(maxf(6.*front_unit,size.x-target_width-16.*front_unit),maxf(5.*front_unit,(size.y-target_height)*.5))

func toggle_showcase()->void:
	showcase_open=not showcase_open
	layout_showcase()
	if showcase_open:showcase_close.grab_focus.call_deferred()
	else:showcase_toggle.grab_focus.call_deferred()

func suspend_showcase(value: bool) -> void:
	showcase_suspended=value
	if value:showcase_open=false
	sync_showcase_layout()

func set_notice(value:String)->void:
	notice.text=value;notice.visible=not value.is_empty()

func open_pc_settings() -> void:
	if not is_instance_valid(settings_dialog):
		settings_dialog=DesktopSettingsDialog.new();add_child(settings_dialog)
		settings_dialog.closed.connect(close_pc_settings)
	if settings_dialog.visible:return
	settings_return_focus=get_viewport().gui_get_focus_owner()
	settings_front_process=front_root.process_mode
	front_root.process_mode=Node.PROCESS_MODE_DISABLED
	showcase.set_dialog_open(true)
	settings_dialog.open()

func close_pc_settings()->void:
	front_root.process_mode=settings_front_process
	showcase.set_dialog_open(false)
	if is_instance_valid(settings_return_focus) and settings_return_focus.is_visible_in_tree():settings_return_focus.grab_focus.call_deferred()
	else:queue_landing_focus()
	settings_return_focus=null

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
	var occupied_count:=0;landing_slot=-1;vacant_slot=-1
	for slot in range(Slots.SLOT_COUNT):
		var data:=store.read_slot(slot)
		if not data.is_empty() and landing_slot<0:landing_slot=slot
		elif not store.occupied(slot) and vacant_slot<0:vacant_slot=slot
	if landing_slot<0:landing_slot=vacant_slot
	for slot in range(Slots.SLOT_COUNT):
		var data:=store.read_slot(slot);var present:=store.occupied(slot);var occupied:=not data.is_empty()
		var card:=PanelContainer.new();card.set_meta("editorial_slot_state","occupied" if occupied else ("damaged" if present else "empty"));card.set_meta("editorial_selected",slot==landing_slot)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL;cards.add_child(card)
		var info:=VBoxContainer.new();info.set_meta("editorial_card_body",true);info.add_theme_constant_override("separation",roundi(3.*front_unit));card.add_child(info)
		var serial:=HBoxContainer.new();info.add_child(serial)
		var index:=front_label(serial,"СЛОТ %02d"%(slot+1),17,Editorial.ACID if slot==landing_slot else Editorial.PAPER,true)
		index.size_flags_horizontal=Control.SIZE_EXPAND_FILL;index.autowrap_mode=TextServer.AUTOWRAP_OFF
		var status:=front_label(serial,"СОХРАНЕН" if occupied else ("ОШИБКА" if present else "СВОБОДЕН"),12,Editorial.PAPER if occupied else (Editorial.RED if present else Editorial.MUTED))
		status.autowrap_mode=TextServer.AUTOWRAP_OFF;status.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		var row:=HFlowContainer.new();row.set_meta("editorial_card_actions",true);row.add_theme_constant_override("h_separation",roundi(6.*front_unit));row.add_theme_constant_override("v_separation",roundi(4.*front_unit))
		if occupied:
			occupied_count+=1
			var display_name:=Slots.clean_nickname(data.get("nickname",""));if display_name.is_empty():display_name="Игрок %02d"%(slot+1)
			front_label(info,display_name,18,Editorial.PAPER,true)
			var seconds:=maxi(0,int(data.get("training",0.0)));var duration:="%d ч %02d мин"%[floori(seconds/3600.0),floori(seconds/60.0)%60]
			front_label(info,"%d см  ·  %.1f кг  ·  %s тренировок"%[Genetics.clean(data.get("height_cm")),body_mass(data),duration],13,Editorial.MUTED)
			front_label(info,"Сохранено: "+str(data.get("saved_at","ранее")),12,Editorial.MUTED)
			var resume:=action(row,"Продолжить",select_slot.bind(slot),"card","play");resume.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			action(row,"Удалить",request_delete.bind(slot),"danger","trash")
		elif present:
			front_label(info,"Повреждённое сохранение",17,Editorial.RED,true)
			front_label(info,"Загрузка невозможна. Можно удалить этот слот.",13,Editorial.MUTED)
			action(row,"Удалить",request_delete.bind(slot),"danger","trash")
		else:
			front_label(info,"Свободный слот",17,Editorial.PAPER,true)
			front_label(info,"50 кг на старте  ·  Рост 167 см",13,Editorial.MUTED)
			var create:=action(row,"Создать",select_slot.bind(slot),"card","plus");create.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		info.add_child(row)
	landing_action.disabled=landing_slot<0
	landing_action.text="ПРОДОЛЖИТЬ" if occupied_count>0 else "НОВАЯ КАРЬЕРА"
	landing_action.tooltip_text="Открыть слот %02d"%(landing_slot+1) if landing_slot>=0 else "Нет доступных слотов"
	new_career_action.visible=occupied_count>0 and vacant_slot>=0
	slot_scroll.scroll_vertical=0;fit_front_elements();queue_landing_focus()
	profile_count.text="Спортсменов: %d / %d"%[occupied_count,Slots.SLOT_COUNT]
	UI.wire_feedback(self)

# Gamepad and keyboard users get a safe entry point without first clicking.
# Never focus a destructive action or pull focus from an already open form.
func queue_landing_focus() -> void:
	if is_inside_tree() and is_visible_in_tree() and is_instance_valid(landing_action):
		focus_landing.call_deferred()

func focus_landing() -> void:
	if not is_visible_in_tree() or not is_instance_valid(landing_action) or not landing_action.is_visible_in_tree() or landing_action.disabled:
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
		if code==KEY_ESCAPE and showcase_open:
			get_viewport().set_input_as_handled();toggle_showcase();return
		if showcase_open:return
		if code>=KEY_1 and code<=KEY_4:
			get_viewport().set_input_as_handled()
			select_slot(code-KEY_1)

func select_slot(slot: int) -> void:
	if cards.process_mode==Node.PROCESS_MODE_DISABLED or (is_instance_valid(nickname_dialog) and nickname_dialog.visible) or not store.valid_slot(slot):
		return
	if store.occupied(slot):
		if store.read_slot(slot).is_empty():
			set_notice("Сохранение повреждено.")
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
		set_notice("Ник должен содержать от 2 до 18 символов.")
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
	set_notice("Слот %02d удалён." % (slot + 1) if err == OK else "Не удалось удалить сохранение: " + error_string(err))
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
		set_notice("Приглашение гостя скопировано. Отправь только его другу; ключ хозяина не передаётся.")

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
