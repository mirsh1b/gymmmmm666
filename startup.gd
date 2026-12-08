extends Node
const Game = preload("res://game.gd")
const SaveMenu = preload("res://save_menu.gd")
const Slots = preload("res://save_slots.gd")
var menu: SaveMenu
var game: Game
var starting := false
var store: Slots = Slots.new()

func _ready() -> void:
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
	var is_new := not menu.store.occupied(slot)
	var candidate := Game.new()
	if candidate == null:
		start_failed("Не удалось создать игровую сцену.")
		return
	candidate.slot_index = slot
	candidate.save_store = menu.store
	# Persist the initial athlete before initializing the expensive 3D scene.
	if is_new and not candidate.save_game():
		var reason := candidate.message
		candidate.free()
		start_failed(reason)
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
	menu.cards.process_mode = Node.PROCESS_MODE_INHERIT
	menu.refresh()
	menu.notice.text = reason
	push_error("Workout startup: " + reason)

func end_game() -> void:
	if not is_instance_valid(game):
		return
	remove_child(game)
	game.queue_free()
	game = null
	menu.refresh()
	menu.notice.text = "Прогресс сохранён."
	menu.show()
