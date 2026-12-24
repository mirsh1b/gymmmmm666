extends Node
const Game = preload("res://game.gd")
const Genetics = preload("res://genetics.gd")
const SaveMenu = preload("res://save_menu.gd")
const Slots = preload("res://save_slots.gd")
const OnlineClient = preload("res://online_client.gd")
const OnlineSlots = preload("res://online_slots.gd")
const DesktopConnection = preload("res://desktop_connection.gd")
const Desktop = preload("res://pc_desktop.gd")
const DesktopUpdate = preload("res://desktop_update.gd")
var menu: SaveMenu
var game: Game
var starting := false
var store: Slots = Slots.new()
var online: OnlineClient
var connection_screen: Label
const LocalHost=preload("res://pc_local_host.gd")
var local_host: LocalHost
var quitting := false
var quit_after_start := false
var quit_warning: ConfirmationDialog
var smoke_save := false

func _ready() -> void:
	smoke_save=OS.get_cmdline_user_args().has("--smoke-save") and not OS.has_feature("web")
	if smoke_save:
		var directory: String="user://native_save_smoke_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
		store=Slots.new(directory,directory.path_join("legacy.json"))
	if Desktop.native_display():
		get_tree().auto_accept_quit=false
		add_child(Desktop.new())
		local_host=LocalHost.new()
		add_child(local_host)
		local_host.ready_to_connect.connect(local_host_ready)
		local_host.failed.connect(local_host_failed)
		local_host.stopped.connect(local_host_stopped)
	if OS.has_feature("web"):
		setup_connection()
		online.connect_browser()
	else:
		if Desktop.native_display() and OS.has_feature("windows") and not smoke_save:
			var updater:=DesktopUpdate.new()
			add_child(updater)
			updater.setup(can_install_update,request_quit)
			var update_status:=Label.new()
			add_child(update_status)
			update_status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			update_status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			update_status.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			update_status.text="ДВОР / Проверка обновлений..."
			update_status.add_theme_font_size_override("font_size",22)
			if await updater.check_before_launch():
				return
			update_status.queue_free()
		build_menu()
		if smoke_save:
			run_save_smoke.call_deferred()

func can_install_update() -> bool:
	return not quitting and not starting and not is_instance_valid(game) and not is_instance_valid(online) and (not is_instance_valid(menu) or menu.visible) and (not is_instance_valid(local_host) or local_host.state=="idle")

func run_save_smoke() -> void:
	print("SAVE_SMOKE create")
	# New profiles now require a valid nickname; use a deterministic smoke-test name.
	await start_slot(0, "SmokeTest")
	if not is_instance_valid(game) or not game.session_ready:
		get_tree().quit(1)
		return
	for frame in range(90):
		await get_tree().process_frame
	game.strength[0]=45.0
	await game.leave_to_menu()
	for frame in range(5):
		await get_tree().process_frame
	if is_instance_valid(game) or not is_equal_approx(float(store.read_slot(0).get("strength",[0.0])[0]),45.0):
		push_error("SAVE_SMOKE save failed")
		get_tree().quit(1)
		return
	print("SAVE_SMOKE reload")
	await start_slot(0)
	if not is_instance_valid(game) or not game.session_ready or not is_equal_approx(float(game.strength[0]),45.0):
		push_error("SAVE_SMOKE reload failed")
		get_tree().quit(1)
		return
	for frame in range(180):
		await get_tree().process_frame
	await game.leave_to_menu()
	for frame in range(5):
		await get_tree().process_frame
	if is_instance_valid(game):
		get_tree().quit(1)
		return
	store.delete_slot(0)
	store.remove_file(store.directory.path_join("legacy_migrated.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store.directory))
	print("SAVE_SMOKE PASS")
	get_tree().quit(0)

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and Desktop.native_display():
		# Defer scene teardown outside OS notification propagation.
		request_quit.call_deferred()

func request_quit() -> void:
	if quitting or (is_instance_valid(quit_warning) and quit_warning.visible):
		return
	if starting:
		quit_after_start=true
		return
	quit_after_start=false
	quitting=true
	if is_instance_valid(game):
		if game.returning_to_menu:
			# An earlier return-to-menu may still be awaiting its save ACK.
			var deadline:=Time.get_ticks_msec()+11000
			while is_instance_valid(game) and game.returning_to_menu and Time.get_ticks_msec()<deadline:
				await get_tree().process_frame
		if is_instance_valid(game) and not game.returning_to_menu:
			await game.leave_to_menu()
		await get_tree().process_frame
		if is_instance_valid(game):
			show_quit_warning(game.message)
			return
	if is_instance_valid(online) and not online.pending_operations.is_empty():
		if not store.has_pending_local_backups() and not await online.wait_for_saves(online.save_error_revision):
			show_quit_warning("Сервер не подтвердил сохранение, а локальная копия не найдена.")
			return
	await finish_quit()

func show_quit_warning(reason: String) -> void:
	quitting=false
	if not is_instance_valid(game) and is_instance_valid(menu):
		menu.refresh()
		menu.show()
		menu.suspend_showcase(false)
	if not is_instance_valid(quit_warning):
		quit_warning=ConfirmationDialog.new()
		quit_warning.title="Не удалось сохранить прогресс"
		quit_warning.ok_button_text="Выйти без сохранения"
		quit_warning.cancel_button_text="Остаться"
		quit_warning.confirmed.connect(quit_without_save)
		add_child(quit_warning)
	quit_warning.dialog_text=reason+"\nМожно остаться в игре и повторить сохранение или выйти без неподтверждённого прогресса."
	quit_warning.popup_centered(Vector2i(540,200))

func quit_without_save() -> void:
	if quitting:
		return
	quitting=true
	if is_instance_valid(game):
		game.returning_to_menu=true
		game.set_physics_process(false)
	await finish_quit()

func finish_quit() -> void:
	# Stop reconnect attempts and drain the final world messages before closing.
	if is_instance_valid(online):
		online.set_process(false)
		var deadline:=Time.get_ticks_msec()+1000
		while online.peer.get_ready_state()==WebSocketPeer.STATE_OPEN and online.peer.get_current_outbound_buffered_amount()>0 and Time.get_ticks_msec()<deadline:
			online.peer.poll()
			await get_tree().process_frame
		online.peer.close()
		deadline=Time.get_ticks_msec()+500
		while online.peer.get_ready_state()==WebSocketPeer.STATE_CLOSING and Time.get_ticks_msec()<deadline:
			online.peer.poll()
			await get_tree().process_frame
	if is_instance_valid(local_host):
		local_host.request_stop()
		# The helper monitors the parent too; allow its own stop timeout to run.
		var deadline:=Time.get_ticks_msec()+9000
		while local_host.state!="idle" and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
	quit_tree()

func quit_tree() -> void:
	get_tree().quit()

func setup_connection() -> void:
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

func start_local_host(address: String,port: int) -> void:
	if quitting or not is_instance_valid(local_host) or is_instance_valid(online) or starting or is_instance_valid(game):
		return
	var error:=local_host.launch(address,port)
	if not error.is_empty():
		menu.notice.text=error
		return
	menu.cards.process_mode=Node.PROCESS_MODE_DISABLED
	menu.notice.text="Запуск локального сервера…"

func local_host_ready(host_link: String,_guest_link: String) -> void:
	connect_desktop(host_link)

func local_host_failed(reason: String) -> void:
	if is_instance_valid(menu) and not is_instance_valid(game) and not is_instance_valid(online):
		menu.cards.process_mode=Node.PROCESS_MODE_INHERIT
		menu.notice.text=reason

func local_host_stopped() -> void:
	if is_instance_valid(menu) and not is_instance_valid(online) and not is_instance_valid(game):
		menu.cards.process_mode=Node.PROCESS_MODE_INHERIT
		menu.notice.text="Сервер остановлен. Сетевые сохранения сохранены отдельно."

func connect_desktop(link: String) -> void:
	if quitting or OS.has_feature("web") or starting or is_instance_valid(game) or is_instance_valid(online):
		return
	if is_instance_valid(local_host) and local_host.state in ["starting","stopping"]:
		return
	var parsed:=DesktopConnection.parse_link(link)
	var build:=DesktopConnection.revision()
	if parsed.is_empty() or build.is_empty():
		menu.notice.text="Неверная приватная ссылка." if parsed.is_empty() else "Для кооператива нужна ПК-сборка с номером версии (Windows native game)."
		return
	menu.cards.process_mode=Node.PROCESS_MODE_DISABLED
	setup_connection()
	connection_screen.hide()
	menu.notice.text="Подключение к серверу…"
	online.connect_to_world(str(parsed.url),str(parsed.key),build)

func offline_menu() -> void:
	if quitting or is_instance_valid(game) or starting:
		return
	if is_instance_valid(online):
		# Do not leave while a save acknowledgment is outstanding.
		if not online.pending_operations.is_empty():
			menu.notice.text="Дождись подтверждения сохранения сервером."
			return
		online.peer.close()
		online.queue_free()
		online=null
	if is_instance_valid(local_host):
		local_host.request_stop()
	if is_instance_valid(connection_screen):
		connection_screen.queue_free()
		connection_screen=null
	if is_instance_valid(menu):
		remove_child(menu)
		menu.queue_free()
	store=Slots.new()
	build_menu()

func online_ready() -> void:
	# On every reconnect, compare the durable local journal with the server.
	if store.has_method("reconcile"):
		await store.call("reconcile")
	var sync_message:=str(store.get("sync_warning")) if store.has_method("local_directory") else ""
	if is_instance_valid(game):
		connection_screen.hide()
		game.message=sync_message if not sync_message.is_empty() else "Связь восстановлена. Локальная копия сверена с сервером."
		game.refresh_hud()
		return
	if is_instance_valid(menu) and menu.desktop_online:
		connection_screen.hide()
		menu.cards.process_mode=Node.PROCESS_MODE_INHERIT
		menu.refresh()
		menu.notice.text=sync_message if not sync_message.is_empty() else "Связь восстановлена. Локальная копия сверена с сервером."
		return
	var remote_store := OnlineSlots.new()
	var storage_error:=remote_store.configure(online)
	if storage_error!=OK:
		online_failed("Не удалось создать локальную копию кооператива: "+error_string(storage_error))
		return
	store = remote_store
	await remote_store.reconcile()
	connection_screen.hide()
	if is_instance_valid(menu):
		remove_child(menu)
		menu.queue_free()
	build_menu()
	if not remote_store.sync_warning.is_empty():
		menu.notice.text=remote_store.sync_warning

func online_failed(reason: String) -> void:
	if not OS.has_feature("web") and not is_instance_valid(game) and is_instance_valid(menu) and not menu.desktop_online:
		if is_instance_valid(online):
			online.queue_free()
			online=null
		if is_instance_valid(connection_screen):
			connection_screen.queue_free()
			connection_screen=null
		if is_instance_valid(local_host):
			local_host.request_stop()
		menu.cards.process_mode=Node.PROCESS_MODE_INHERIT
		menu.notice.text=reason+" Проверь версию ПК-сборки и сервер."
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
	var visible_reason:=reason
	if store.has_pending_local_backups():
		visible_reason="Сервер не подтвердил сохранение. Локальная копия сохранена и будет отправлена при восстановлении связи."
	if is_instance_valid(game):
		game.message = visible_reason
		game.refresh_hud()
	if is_instance_valid(menu):
		menu.refresh()
		menu.notice.text = visible_reason

func online_saves_confirmed() -> void:
	if is_instance_valid(menu) and menu.visible:
		menu.notice.text = "Сохранение подтверждено сервером."

func build_menu() -> void:
	menu = SaveMenu.new()
	menu.store = store
	menu.desktop_online=is_instance_valid(online) and online.ready_online
	menu.host_available=is_instance_valid(local_host) and local_host.available()
	menu.local_hosting=menu.desktop_online and is_instance_valid(local_host) and local_host.state=="running"
	if menu.local_hosting:
		menu.guest_invitation=local_host.invitation
	menu.host_requested.connect(start_local_host)
	menu.quit_requested.connect(request_quit)
	menu.connect_requested.connect(connect_desktop)
	menu.offline_requested.connect(offline_menu)
	menu.slot_selected.connect(start_slot)
	add_child(menu)

func start_slot(slot: int,nickname: String="") -> void:
	if quitting or starting or is_instance_valid(game) or menu.cards.process_mode==Node.PROCESS_MODE_DISABLED or not menu.store.valid_slot(slot):
		return
	starting = true
	menu.suspend_showcase(true)
	menu.notice.text = "Загрузка спортсмена %02d…" % (slot + 1)
	menu.cards.process_mode = Node.PROCESS_MODE_DISABLED
	# Allow the menu to render the loading state and finish the button event.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(online) and not online.ready_online:
		start_failed("Нет связи с сервером.")
		return
	if is_instance_valid(online) and not await store.wait_for_saves(online.save_error_revision):
		start_failed("Предыдущее сохранение не подтверждено и локальная копия недоступна.")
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
		if not Slots.valid_nickname(nickname):
			candidate.free()
			start_failed("Для нового персонажа нужен ник от 2 до 18 символов.")
			return
		candidate.nickname=Slots.clean_nickname(nickname)
		# New offline careers have one deliberate starting height; NPCs and existing slots are untouched.
		if not is_instance_valid(online):
			candidate.height_cm=Genetics.MIN_HEIGHT
			menu.notice.text="Рост спортсмена · %d см"%candidate.height_cm
		else:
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
	if is_new and is_instance_valid(online) and not await store.wait_for_saves(error_revision):
		candidate.free()
		start_failed("Не удалось подтвердить создание персонажа или сохранить локальную копию.")
		return
	if menu.store.read_slot(slot).is_empty():
		candidate.free()
		start_failed("Сохранение не читается. Проверь папку локальных данных игры в AppData.")
		return
	game = candidate
	game.return_to_menu.connect(end_game, CONNECT_DEFERRED)
	game.quit_requested.connect(request_quit)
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
	if quit_after_start:
		request_quit.call_deferred()

func start_failed(reason: String) -> void:
	starting = false
	menu.suspend_showcase(false)
	menu.cards.process_mode = Node.PROCESS_MODE_DISABLED if is_instance_valid(online) and not online.ready_online else Node.PROCESS_MODE_INHERIT
	menu.refresh()
	menu.notice.text = reason
	push_error("Workout startup: " + reason)
	if quit_after_start:
		request_quit.call_deferred()

func end_game() -> void:
	if not is_instance_valid(game):
		return
	if is_instance_valid(online):
		online.leave_world()
	remove_child(game)
	game.queue_free()
	game = null
	# Do not recreate the expensive 3D menu preview just to exit the process.
	if quitting:
		return
	menu.refresh()
	if not is_instance_valid(online):
		menu.notice.text="Прогресс сохранён локально."
	elif store.has_pending_local_backups():
		menu.notice.text="Локальная копия сохранена. Синхронизация ожидает подключения."
	elif not online.pending_operations.is_empty():
		menu.notice.text="Сохранение отправлено на сервер…"
	else:
		menu.notice.text="Прогресс сохранён локально и на сервере."
	menu.show()
	menu.suspend_showcase(false)
