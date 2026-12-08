extends Node
const Game = preload("res://game.gd")
const DesktopConnection=preload("res://desktop_connection.gd")
var desktop_panel: Control
var invitation: LineEdit
var desktop_status: Label
var desktop_connect: Button
var desktop_solo: Button
const Genetics = preload("res://genetics.gd")
const SaveMenu = preload("res://save_menu.gd")
const Slots = preload("res://save_slots.gd")
const OnlineClient = preload("res://online_client.gd")
const OnlineSlots = preload("res://online_slots.gd")
var menu: SaveMenu
var game: Game
var starting := false
var store: Slots = Slots.new()
var online: OnlineClient
var connection_screen: Label

func _ready() -> void:
	if OS.has_feature("web"):
		connection_screen = Label.new()
		add_child(connection_screen)
		connection_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		connection_screen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		connection_screen.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		connection_screen.text = "ДВОР / Подключение к единственному серверу…"
		connection_screen.add_theme_font_size_override("font_size", 22)
		online = OnlineClient.new()
		add_child(online)
		online.connected.connect(online_ready)
		online.connection_failed.connect(online_failed)
		online.save_failed.connect(online_save_failed)
		online.saves_confirmed.connect(online_saves_confirmed)
		online.connect_browser()
	else:
		# Headless tests and editor runs keep the existing offline entry.
		if DisplayServer.get_name()=="headless" or not DesktopConnection.valid_build(DesktopConnection.version()):
			build_menu()
		else:
			build_desktop_launcher()

func build_desktop_launcher() -> void:
	desktop_panel=ColorRect.new()
	add_child(desktop_panel)
	desktop_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(desktop_panel as ColorRect).color=Color("#101419")
	var center:=CenterContainer.new()
	desktop_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box:=VBoxContainer.new()
	box.custom_minimum_size.x=530
	box.add_theme_constant_override("separation",16)
	center.add_child(box)
	var title:=Label.new()
	title.text="ДВОР / PC EDITION"
	title.add_theme_font_size_override("font_size",38)
	box.add_child(title)
	var hint:=Label.new()
	hint.text="Одиночная игра или общий район на сервере хозяина."
	box.add_child(hint)
	desktop_solo=Button.new()
	desktop_solo.text="Одиночная игра"
	box.add_child(desktop_solo)
	desktop_solo.pressed.connect(func():
		desktop_panel.hide()
		build_menu()
	)
	invitation=LineEdit.new()
	invitation.placeholder_text="Вставь приватную ссылку HOST / GUEST"
	invitation.secret=true
	invitation.max_length=512
	box.add_child(invitation)
	desktop_connect=Button.new()
	desktop_connect.text="Подключиться к общему двору"
	box.add_child(desktop_connect)
	desktop_connect.pressed.connect(connect_desktop)
	invitation.text_submitted.connect(func(_value): connect_desktop())
	desktop_status=Label.new()
	desktop_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	desktop_status.text="Ключ не сохраняется. Сетевые сохранения остаются на сервере."
	box.add_child(desktop_status)

func connect_desktop() -> void:
	if is_instance_valid(online):
		return
	var parsed:=DesktopConnection.parse_invite(invitation.text)
	if parsed.is_empty():
		desktop_status.text="Нужна приватная HTTPS-ссылка или локальная ссылка 127.0.0.1 с #key=."
		return
	desktop_connect.disabled=true
	desktop_solo.disabled=true
	desktop_status.text="Подключение…"
	online=OnlineClient.new()
	add_child(online)
	online.connected.connect(online_ready)
	online.connection_failed.connect(online_failed)
	online.save_failed.connect(online_save_failed)
	online.saves_confirmed.connect(online_saves_confirmed)
	online.connect_to_world(parsed.url,parsed.key,DesktopConnection.version(),true)

func online_ready() -> void:
	var remote_store := OnlineSlots.new()
	remote_store.connection = online
	store = remote_store
	if is_instance_valid(connection_screen):
		connection_screen.hide()
	if is_instance_valid(desktop_panel):
		invitation.clear()
		desktop_panel.hide()
	build_menu()

func online_failed(reason: String) -> void:
	if is_instance_valid(desktop_panel) and desktop_panel.visible:
		desktop_status.text=reason
		desktop_connect.disabled=false
		desktop_solo.disabled=false
		if is_instance_valid(online):
			online.queue_free()
			online=null
		return
	if is_instance_valid(connection_screen):
		connection_screen.text = reason + "\nОбнови страницу по своей приватной ссылке."
		connection_screen.show()
	if is_instance_valid(game):
		game.message = reason
		game.refresh_hud()
	if is_instance_valid(menu):
		menu.notice.text = reason
		menu.cards.process_mode = Node.PROCESS_MODE_DISABLED

func online_save_failed(reason: String) -> void:
	if is_instance_valid(game):
		game.message = reason
		game.refresh_hud()
	if is_instance_valid(menu):
		menu.refresh()
		menu.notice.text = reason

func online_saves_confirmed() -> void:
	if is_instance_valid(menu) and menu.visible:
		menu.notice.text = "Сохранение подтверждено сервером."

func build_menu() -> void:
	menu = SaveMenu.new()
	menu.store = store
	menu.slot_selected.connect(start_slot)
	add_child(menu)

func start_slot(slot: int) -> void:
	if starting or is_instance_valid(game) or not menu.store.valid_slot(slot):
		return
	starting = true
	menu.notice.text = "Загрузка спортсмена %02d…" % (slot + 1)
	menu.cards.process_mode = Node.PROCESS_MODE_DISABLED
	# Allow the menu to render the loading state and finish the button event.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(online) and not online.ready_online:
		start_failed("Нет связи с сервером.")
		return
	if is_instance_valid(online) and not await online.wait_for_saves(online.save_error_revision):
		start_failed("Предыдущее сохранение не подтверждено сервером.")
		return
	var is_new := not menu.store.occupied(slot)
	var candidate := Game.new()
	if candidate == null:
		start_failed("Не удалось создать игровую сцену.")
		return
	candidate.slot_index = slot
	candidate.save_store = menu.store
	candidate.online_connection = online
	if is_new:
		# One committed result. The brief animation has no effect on the roll.
		candidate.height_cm=Genetics.roll()
		for face in range(5):
			menu.notice.text="КУБИК ГЕНЕТИКИ  ·  [%d]  ·  %d см"% [face+1,Genetics.roll()]
			await get_tree().create_timer(0.08).timeout
		menu.notice.text="КУБИК ГЕНЕТИКИ  ·  ВЫПАЛО %d СМ"%candidate.height_cm
		await get_tree().create_timer(0.30).timeout
	# Persist the initial athlete before initializing the expensive 3D scene.
	var error_revision := online.save_error_revision if is_instance_valid(online) else 0
	if is_new and not candidate.save_game():
		var reason := candidate.message
		candidate.free()
		start_failed(reason)
		return
	if is_new and is_instance_valid(online) and not await online.wait_for_saves(error_revision):
		candidate.free()
		start_failed("Сервер не подтвердил создание сохранения.")
		return
	if menu.store.read_slot(slot).is_empty():
		candidate.free()
		start_failed("Сохранение не читается. Проверь папку user://workout_saves.")
		return
	game = candidate
	game.return_to_menu.connect(end_game, CONNECT_DEFERRED)
	add_child(game)
	if not game.session_ready:
		remove_child(game)
		game.queue_free()
		game = null
		start_failed("Не удалось запустить площадку. Подробности в Debugger / Output Godot.")
		return
	starting = false
	menu.cards.process_mode = Node.PROCESS_MODE_INHERIT
	menu.hide()

func start_failed(reason: String) -> void:
	starting = false
	menu.cards.process_mode = Node.PROCESS_MODE_DISABLED if is_instance_valid(online) and not online.ready_online else Node.PROCESS_MODE_INHERIT
	menu.refresh()
	menu.notice.text = reason
	push_error("Workout startup: " + reason)

func end_game() -> void:
	if not is_instance_valid(game):
		return
	if is_instance_valid(online):
		online.leave_world()
	remove_child(game)
	game.queue_free()
	game = null
	menu.refresh()
	menu.notice.text = "Сохранение отправлено на сервер…" if is_instance_valid(online) and not online.pending_operations.is_empty() else "Прогресс сохранён."
	menu.show()
