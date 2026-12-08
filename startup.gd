extends Node
const Game = preload("res://game.gd")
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
var join_dialog: ConfirmationDialog
var server_input: LineEdit
var token_input: LineEdit
var native_joining:=false
const Desktop = preload("res://pc_desktop.gd")

func _ready() -> void:
	if Desktop.native_display():
		var desktop:=Desktop.new()
		add_child(desktop)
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
		build_menu()

func online_ready() -> void:
	var remote_store := OnlineSlots.new()
	remote_store.connection = online
	store = remote_store
	if is_instance_valid(connection_screen):
		connection_screen.hide()
	if native_joining:
		native_joining=false
		if is_instance_valid(menu):
			menu.hide()
			menu.queue_free()
	build_menu()

func online_failed(reason: String) -> void:
	if native_joining:
		native_joining=false
		if is_instance_valid(menu):
			menu.cards.process_mode=Node.PROCESS_MODE_INHERIT
			menu.notice.text=reason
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
	menu.allow_native_online=Desktop.native_display() and not is_instance_valid(online)
	menu.online_requested.connect(show_native_join)
	menu.slot_selected.connect(start_slot)
	add_child(menu)

func show_native_join() -> void:
	if native_joining or starting or is_instance_valid(game) or is_instance_valid(online):
		return
	if is_instance_valid(join_dialog):
		join_dialog.queue_free()
	join_dialog=ConfirmationDialog.new()
	join_dialog.title="Кооператив · подключение к своему серверу"
	join_dialog.ok_button_text="Подключиться"
	join_dialog.cancel_button_text="Отмена"
	var form:=VBoxContainer.new()
	form.custom_minimum_size.x=530
	var hint:=Label.new()
	hint.text="Адрес сервера хозяина (HTTPS / WSS или локальная сеть) и приватный ключ. Ключ не сохраняется на диске. Версия игры должна совпадать с серверной."
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	form.add_child(hint)
	server_input=LineEdit.new()
	server_input.placeholder_text="https://ваш-сервер или http://192.168.1.2:8765"
	form.add_child(server_input)
	token_input=LineEdit.new()
	token_input.placeholder_text="Приватный ключ из ссылки после #key="
	token_input.secret=true
	form.add_child(token_input)
	join_dialog.add_child(form)
	add_child(join_dialog)
	join_dialog.confirmed.connect(connect_native)
	join_dialog.canceled.connect(func(): token_input.clear())
	join_dialog.popup_centered()

func connect_native() -> void:
	if native_joining or is_instance_valid(online):
		return
	var url:=Desktop.websocket_url(server_input.text)
	var token:=token_input.text.strip_edges()
	token_input.clear()
	var version:=Desktop.build_version()
	if url.is_empty() or token.is_empty() or version.is_empty():
		menu.notice.text="Проверь адрес, ключ и файл version.txt рядом с Dvor.exe."
		return
	native_joining=true
	menu.cards.process_mode=Node.PROCESS_MODE_DISABLED
	menu.notice.text="Подключение к двору…"
	online=OnlineClient.new()
	add_child(online)
	online.connected.connect(online_ready)
	online.connection_failed.connect(online_failed)
	online.save_failed.connect(online_save_failed)
	online.saves_confirmed.connect(online_saves_confirmed)
	online.connect_to_world(url,token,version)

func start_slot(slot: int) -> void:
	if native_joining or starting or is_instance_valid(game) or not menu.store.valid_slot(slot):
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
