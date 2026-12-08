extends Node
const Game = preload("res://game.gd")
const SaveMenu = preload("res://save_menu.gd")
var menu: SaveMenu
var game: Game

func _ready() -> void:
	menu = SaveMenu.new()
	menu.slot_selected.connect(start_slot)
	add_child(menu)

func start_slot(slot: int) -> void:
	if is_instance_valid(game):
		return
	game = Game.new()
	game.slot_index = slot
	game.save_store = menu.store
	game.return_to_menu.connect(end_game, CONNECT_DEFERRED)
	var is_new := not menu.store.occupied(slot)
	add_child(game)
	# Write the initial state immediately; never enter a new slot if its
	# creation fails. Existing saves are not overwritten on mere selection.
	if is_new and not game.save_game():
		menu.notice.text = game.message
		remove_child(game)
		game.queue_free()
		game = null
		menu.refresh()
		return
	menu.hide()

func end_game() -> void:
	if not is_instance_valid(game):
		return
	remove_child(game)
	game.queue_free()
	game = null
	menu.refresh()
	menu.notice.text = "Прогресс сохранён."
	menu.show()
