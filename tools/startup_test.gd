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
			var game = app.game
			check(game.bench_weight==20.0,"New bench must begin with empty bar")
			game.athlete.position = Vector3(-3.7,0,1.8)
			game.refresh_hud()
			check(game.bench_load_panel.visible,"Plate selector must appear near bench")
			game.change_bench_plate(0,1)
			game.change_bench_plate(4,1)
			game.change_bench_plate(4,1)
			check(game.bench_weight==90.0,"Two 25 kg plates and four 5 kg plates plus bar")
			check(game.yard.rack_plates[2].visible and not game.yard.rack_plates[3].visible,"Rack must show exact selected plates")
			check(int(store.read_slot(0).get("bench_plates",[])[4])==2,"Selected plates must persist")
			game.toggle_mount()
			game.mount_blend = 1.0
			game.athlete.pose(6,0.0,0.0,1.0,game.mass,game.growth)
			check(game.mass==90.0 and game.athlete.plates[2].visible and not game.athlete.plates[3].visible,"Mounted bar must match selected plates")
			game.active = true
			game.change_bench_plate(0,-1)
			check(game.bench_weight==90.0,"Weight cannot change during a set")
			game.active = false
			game.clear_bench_plates()
			check(game.mass==20.0 and game.bench_weight==20.0,"Remove all returns to empty bar")
			game.toggle_mount()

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
