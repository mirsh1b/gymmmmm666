extends SceneTree
# godot --headless --path . --script res://tools/startup_test.gd
const App = preload("res://startup.gd")
const Slots = preload("res://save_slots.gd")
const Catalog = preload("res://cosmetic_catalog.gd")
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
			game.refresh_hud()
			check(not game.hint.visible and not game.readiness_panel.visible, "Free walk HUD must hide exercise guidance")
			check(game.hud_tools.visible and game.free_controls.visible, "Free walk must retain tools and navigation")
			game.mounted = true
			game.refresh_hud()
			check(game.hint.visible and game.readiness_panel.visible and game.effort_controls.visible, "Mounted HUD must retain exercise guidance and touch controls")
			check(not game.readiness_details.visible, "Readiness details should start collapsed")
			game.readiness_toggle.pressed.emit()
			check(game.readiness_details.visible, "Readiness details must be available on demand")
			game.mounted = false
			game.refresh_hud()
			check(not game.readiness_details.visible and not game.readiness_panel.visible, "Leaving the station must reset readiness details")
			check(Catalog.unlocked_outfit([3,3,3,3],{}) == [0,0,0,0], "Locked cosmetic items must not equip")
			game.records["6:360"] = 3.0
			check(Catalog.unlocked_outfit([2,3,1,1],game.records) == [2,3,1,1], "Bench achievement must unlock gold shoes")
			game.athlete.position = game.yard.locker_position + Vector3(0,0,-0.65)
			game.open_wardrobe()
			check(game.wardrobe_open and game.outfit_selects.size() == 4, "Wardrobe must open and show four outfit categories")
			game.select_outfit_item(2,0)
			game.close_wardrobe(false)
			check(game.outfit == [0,0,0,0] and game.athlete.anatomical_model.outfit == [0,0,0,0], "Cancel must restore original outfit")
			game.open_wardrobe()
			game.select_outfit_item(2,0)
			game.select_outfit_item(3,1)
			game.select_outfit_item(1,2)
			game.select_outfit_item(1,3)
			game.close_wardrobe(true)
			check(game.outfit == [2,3,1,1], "Saving wardrobe must equip selected items")
			check(game.athlete.anatomical_model.cosmetic_head.cap.visible and game.athlete.anatomical_model.cosmetic_head.headphones.visible, "Headgear must be actual visible geometry")
			check(not game.athlete.anatomical_model.head_accessories.hair.visible, "Cap must hide clipping hair")
			app.game.strength[0] = 45.0
			app.game.leave_to_menu()
			for i in range(4):
				await process_frame
			check(app.menu.visible and not is_instance_valid(app.game), "Return to menu must unload game")
			check(float(store.read_slot(0).get("strength", [0.0])[0]) == 45.0, "Return must preserve progress")
			check(Catalog.clean(store.read_slot(0).get("outfit",[])) == [2,3,1,1], "Outfit must survive save")
			check(Catalog.unlocked_outfit(store.read_slot(0).get("outfit",[]),store.read_slot(0).get("records",{})) == [2,3,1,1], "Saved outfit and earned unlock must reload")
			check(Catalog.npc_outfit({"style":2,"records":{}}) != Catalog.npc_outfit({"style":0,"records":{}}), "NPC specialties must have distinct starter looks")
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
