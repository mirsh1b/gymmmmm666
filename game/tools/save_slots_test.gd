extends SceneTree
# Run: godot --headless --path . --script res://tools/save_slots_test.gd
const Slots = preload("res://save_slots.gd")
const Game = preload("res://game.gd")
const Menu = preload("res://save_menu.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func sample(value: float) -> Dictionary:
	return {"strength": [value,30.0,28.0,30.0,28.0,30.0], "endurance": [32.0,42.0,32.0,32.0,42.0,26.0], "records": {"0:0:0": value}, "training": 100.0}

func _run() -> void:
	# Entire test uses a separate directory and never touches player data.
	var test_dir := "user://save_slots_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var store := Slots.new(test_dir, test_dir.path_join("legacy.json"))
	check(store.ensure_directory() == OK, "Test storage should be created")
	check(Slots.valid_nickname("Миша") and Slots.valid_nickname("Gym Rat") and not Slots.valid_nickname("А") and not Slots.valid_nickname("bad/name") and not Slots.valid_nickname(""), "Nicknames accept readable names and reject invalid lengths or separators")
	check(Slots.persistent_directory().find("Dvor")>=0 or OS.has_feature("web"), "Default saves live in a dedicated per-user persistent data folder")
	check(store.write_document(store.legacy, sample(44.0)) == OK, "Legacy fixture should be written")
	check(store.migrate_legacy() == OK, "Legacy save should migrate")
	check(float(store.read_slot(0).get("training", 0.0)) == 100.0, "Slot one should contain legacy training")
	check(not store.occupied(1) and not store.occupied(2) and not store.occupied(3), "Other slots should remain empty")
	# Crash during first creation: valid temp is recoverable; a malformed
	# temp is not an occupied profile. Subsequent save preserves recovery.
	check(store.write_document(store.path_for(1)+".tmp",sample(55.12345678901234))==OK,"Interrupted initial write fixture")
	check(store.occupied(1) and is_equal_approx(float(store.read_slot(1).strength[0]),55.12345678901234),"Recover first save from valid temporary file")
	check(store.write_slot(1,sample(55.23456789012345))==OK,"Recovery can be saved again")
	check(is_equal_approx(float(store.read_document(store.path_for(1)+".bak").strength[0]),55.12345678901234),"Previous valid temp preserved as backup")
	check(store.delete_slot(1)==OK and not store.occupied(1),"Recovered slot deletes all generations")
	check(store.write_document(store.path_for(2)+".tmp",{"broken":true})==OK,"Invalid temporary fixture")
	check(not store.occupied(2),"Invalid temporary file does not occupy a free slot")
	store.remove_file(store.path_for(2)+".tmp")
	check(store.write_slot(1, sample(55.0)) == OK, "Second slot should be writable")
	check(store.write_slot(2, sample(66.0)) == OK, "Third slot should be writable")
	check(store.write_slot(3, sample(77.0)) == OK, "Fourth slot should be writable")
	check(store.write_slot(4, sample(99.0)) == ERR_INVALID_PARAMETER, "Fifth slot must not be accepted")
	check(float(store.read_slot(1)["strength"][0]) == 55.0, "Slot two must be independent")
	check(float(store.read_slot(0)["strength"][0]) == 44.0, "Slot one must remain unchanged")
	check(float(store.read_slot(3)["strength"][0]) == 77.0, "Fourth slot must persist independently")
	check(store.write_slot(1, sample(56.0)) == OK, "Second write should retain backup")
	var broken := FileAccess.open(store.path_for(1), FileAccess.WRITE)
	if broken != null:
		broken.store_string("{broken")
		broken.close()
	check(float(store.read_slot(1).get("strength", [0.0])[0]) == 55.0, "Corrupt primary should recover previous backup")
	check(store.write_slot(1, sample(57.0)) == OK, "Recovered slot should be writable")
	check(store.delete_slot(0) == OK, "Delete should clear imported slot")
	check(store.migrate_legacy() == OK and not store.occupied(0), "Deleted legacy save must never reappear")
	check(FileAccess.file_exists(store.legacy), "Original legacy recovery copy should remain")
	check(float(store.read_slot(2)["strength"][0]) == 66.0, "Deleting slot one must not affect slot three")

	var g := Game.new()
	g.slot_index = 3
	g.save_store = store
	g.load_game()
	check(float(g.strength[0]) == 77.0, "Game must load fourth selected slot")
	g.strength[0] = 78.0
	check(g.save_game(), "Game should save only selected slot")
	check(float(store.read_slot(3)["strength"][0]) == 78.0, "Game must persist fourth athlete")
	check(float(store.read_slot(2)["strength"][0]) == 66.0, "Fourth slot must not overwrite third athlete")
	check(float(store.read_slot(1)["strength"][0]) == 57.0, "Game save must not overwrite other athletes")
	g.free()
	var fresh := Game.new()
	fresh.slot_index = 0
	fresh.save_store = store
	fresh.load_game()
	check(float(fresh.strength[0]) == 32.0 and fresh.records.is_empty(), "Empty slot must create default athlete")
	fresh.nickname="Тренер"
	check(fresh.save_game(), "New athlete should be persisted")
	check(str(store.read_slot(0).get("nickname",""))=="Тренер", "Character nickname is persisted with the save")
	var reload := Game.new()
	reload.slot_index=0
	reload.save_store=store
	reload.load_game()
	check(reload.nickname=="Тренер", "Character nickname survives loading the save")
	reload.free()
	fresh.free()

	var menu := Menu.new()
	menu.store = store
	root.add_child(menu)
	check(menu.cards.get_child_count() == 4, "Menu should render exactly four slots")
	menu.request_delete(0)
	check(store.occupied(0), "Requesting deletion must not immediately delete")
	menu.confirm.hide()
	menu.pending_delete = -1
	menu.queue_free()
	for slot in range(Slots.SLOT_COUNT):
		store.delete_slot(slot)
	store.remove_file(store.legacy)
	store.remove_file(test_dir.path_join("legacy_migrated.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_dir))
	if failures == 0:
		print("Save slots tests OK")
	quit(0 if failures == 0 else 1)
