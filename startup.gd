extends Node
const Game = preload("res://game.gd")
const Genetics = preload("res://genetics.gd")
const SaveMenu = preload("res://save_menu.gd")
const Slots = preload("res://save_slots.gd")
const OnlineClient = preload("res://online_client.gd")
const OnlineSlots = preload("res://online_slots.gd")
const DesktopPrefs=preload("res://desktop_prefs.gd")
const Invitation=preload("res://desktop_invite.gd")
var menu: SaveMenu
var game: Game
var starting := false
var store: Slots = Slots.new()
var online: OnlineClient
var connection_screen: Label
var local_store: Slots
var native_joining: bool=false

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
		local_store=store
		DesktopPrefs.apply(DesktopPrefs.load_settings(),get_window())
		build_menu()

func _input(event: InputEvent) -> void:
	if DesktopPrefs.available() and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F11:
		DesktopPrefs.toggle_fullscreen(get_window())
		get_tree().call_group("desktop_settings_panels","refresh")
		get_viewport().set_input_as_handled()

func online_ready() -> void:
	var remote_store := OnlineSlots.new()
	remote_store.connection = online
	store = remote_store
	if is_instance_valid(connection_screen):
		connection_screen.hide()
	if is_instance_valid(menu) and not OS.has_feature("web"):
		native_joining=false
		menu.store=store
		menu.set_online_mode(true)
		menu.cards.process_mode=Node.PROCESS_MODE_INHERIT
		menu.refresh()
		menu.notice.text="Подключено к общему двору. Это серверные слоты."
	else:
		build_menu()

func online_failed(reason: String) -> void:
	if not OS.has_feature("web") and not is_instance_valid(game):
		native_joining=false
		if is_instance_valid(menu):
			return_local_slots()
			menu.notice.text=reason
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
	menu.join_requested.connect(join_desktop)
	menu.local_requested.connect(return_local_slots)
	add_child(menu)

func join_desktop(link: String) -> void:
	if OS.has_feature("web") or starting or native_joining or is_instance_valid(game):
		return
	var parsed: Dictionary=Invitation.parse(link)
	var build_id: String=Invitation.build_id()
	if parsed.is_empty():
		menu.notice.text="Вставь исходную приватную HOST/GUEST-ссылку целиком."
		return
	if build_id.is_empty():
		menu.notice.text="Для сети нужна Windows-сборка или точный --desktop-build после --."
		return
	if is_instance_valid(online):
		return_local_slots()
	native_joining=true
	menu.cards.process_mode=Node.PROCESS_MODE_DISABLED
	menu.notice.text="Подключение к домашнему серверу…"
	online=OnlineClient.new()
	add_child(online)
	online.connected.connect(online_ready)
	online.connection_failed.connect(online_failed)
	online.save_failed.connect(online_save_failed)
	online.saves_confirmed.connect(online_saves_confirmed)
	online.connect_to_world(str(parsed.url),str(parsed.key),build_id,true)

func return_local_slots() -> void:
	if is_instance_valid(game) or starting:
		return
	native_joining=false
	if is_instance_valid(online):
		online.peer.close()
		online.queue_free()
		online=null
	store=local_store
	if is_instance_valid(menu):
		menu.store=store
		menu.set_online_mode(false)
		menu.cards.process_mode=Node.PROCESS_MODE_INHERIT
		menu.refresh()
		menu.notice.text="Локальные сохранения. Серверные слоты не изменены."

func start_slot(slot: int) -> void:
	if starting or native_joining or is_instance_valid(game) or not menu.store.valid_slot(slot):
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
