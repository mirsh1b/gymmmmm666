extends SceneTree
# godot --headless --path . --script res://tools/startup_test.gd
const App = preload("res://startup.gd")
const Slots = preload("res://save_slots.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var directory := "user://startup_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var store := Slots.new(directory, directory.path_join("legacy.json"))
	var app := App.new()
	app.store = store
	root.add_child(app)
	await process_frame
	check(app.menu.visible and app.menu.cards.get_child_count() == 3, "Startup must display three slots")
	var buttons := app.menu.cards.find_children("*", "Button", true, false)
	var create: Button
	for button in buttons:
		if button.text == "Создать":
			create = button
			break
	check(is_instance_valid(create), "Create button must exist")
	if is_instance_valid(create):
		create.pressed.emit()
		for i in range(8):
			await process_frame
		check(is_instance_valid(app.game), "Create must start the game")
		check(store.occupied(0) and not store.read_slot(0).is_empty(), "Create must persist a valid save")
		check(not app.menu.visible, "Menu must hide after successful start")
		if is_instance_valid(app.game):
			check(app.game.session_ready, "World and HUD must be initialized")
			app.game.strength[0] = 45.0
			app.game.leave_to_menu()
			for i in range(4):
				await process_frame
			check(app.menu.visible and not is_instance_valid(app.game), "Return to menu must unload game")
			check(float(store.read_slot(0).get("strength", [0.0])[0]) == 45.0, "Return must preserve progress")
			app.menu.select_slot(1)
			for i in range(8):
				await process_frame
			check(is_instance_valid(app.game), "Second slot must launch")
			if is_instance_valid(app.game):
				check(float(app.game.strength[0]) == 32.0, "Second slot must start fresh")
	app.queue_free()
	await process_frame
	for i in range(3):
		store.delete_slot(i)
	store.remove_file(directory.path_join("legacy_migrated.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	quit(0 if failures == 0 else 1)
