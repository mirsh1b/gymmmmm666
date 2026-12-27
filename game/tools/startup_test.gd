extends SceneTree
# godot --headless --path . --script res://tools/startup_test.gd
const APP_PATH = "res://startup.gd"
const Slots = preload("res://save_slots.gd")
const Catalog = preload("res://cosmetic_catalog.gd")
var failures := 0
var checks:=0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks+=1
	if not condition:
		failures += 1
		push_error(message)

func inside(control: Control, boundary: Rect2) -> bool:
	return boundary.grow(2.0).encloses(control.get_global_rect())

func disjoint(a: Control, b: Control) -> bool:
	return not a.get_global_rect().grow(-1.0).intersects(b.get_global_rect().grow(-1.0))

func test_ui_layout(game: Node) -> void:
	game.set_process(false)
	game.set_physics_process(false)
	var old_size := root.size
	var profile: Dictionary = game.npc_crowd.profiles[0].duplicate(true)
	var state: Array = game.npc_crowd.snapshots()[0]
	var provider := func(): return {"profile":profile,"state":state}
	for window_size in [Vector2i(1280,720),Vector2i(1024,768),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
		root.size = window_size
		for i in range(3):
			await process_frame
		var bounds: Rect2 = game.hud_root.get_global_rect()
		game.mounted = true
		game.station = 0
		game.exercise = 0
		game.refresh_hud()
		if not game.readiness_expanded:
			game.toggle_readiness_details()
		game.duel_panel.show()
		game.duel_label.text = "ДУЭЛЬ · ТЕСТ\nСпортсмен: 12 повт. / Ты: 15 повт.\nТвой ход."
		game.record_popup.show()
		game.record_popup_text.text = "Подтягивания · 15 повт.\nНовый рекорд!"
		for i in range(4):
			await process_frame
		for control in [game.left_panel,game.readiness_panel,game.hud_tools,game.duel_panel,game.record_popup,game.bottom_panel]:
			if control.visible:
				check(inside(control,bounds),"Visible HUD panel must fit viewport %s: %s %s" % [str(window_size),str(control),str(control.get_global_rect())])
		check(disjoint(game.left_panel,game.bottom_panel) and disjoint(game.readiness_panel,game.bottom_panel),"Workout sidebars must not overlap bottom controls")
		check(disjoint(game.hud_tools,game.duel_panel) and disjoint(game.duel_panel,game.record_popup) and disjoint(game.record_popup,game.bottom_panel),"Tools, duel and record notification must be stacked without overlap")
		game.active=true
		game.refresh_hud()
		check(not game.left_panel.visible and game.active_set_actions.visible and game.readiness_panel.visible,"Active set retains counters and finish controls without exercise menu")
		for i in range(3):
			await process_frame
		check(inside(game.bottom_panel,bounds) and inside(game.readiness_panel,bounds),"Compact HUD fits active set")
		check(disjoint(game.readiness_panel,game.bottom_panel),"Compact HUD avoids overlap")
		game.active=false
		game.refresh_hud()
		check(game.left_panel.visible and not game.active_set_actions.visible,"Set preparation restores exercise controls")
		game.mounted = false
		game.station = -1
		game.refresh_hud()
		game.npc_dialogue.open_for(0,provider)
		game.npc_dialogue.select_sport(6)
		for i in range(4):
			await process_frame
		check(not game.bottom_panel.visible and not game.hud_tools.visible and not game.npc_info.visible,"Invite must hide world HUD immediately")
		var dialogue = game.npc_dialogue
		check(inside(dialogue.dialogue_shell,bounds),"Invite shell must fit viewport")
		for control in [dialogue.body_scroll,dialogue.back,dialogue.send]:
			check(inside(control,dialogue.dialogue_shell.get_global_rect()),"Invite controls inside card")
		check(disjoint(dialogue.back,dialogue.send) and disjoint(dialogue.body_scroll,dialogue.send),"Content cannot overlap fixed match confirmation")
		check(dialogue.bench_input.is_visible_in_tree() and not dialogue.send.disabled,"Bench load and explicit confirmation reachable")
		dialogue.close_dialogue()
		game.toggle_record_book()
		for i in range(3):
			await process_frame
		check(game.record_book.visible and not game.bottom_panel.visible,"Journal must exclusively own modal input")
		game.record_book.select_page(1)
		game.record_book.focus_search()
		check(game.record_book.search.has_focus(),"Journal search is keyboard accessible")
		var letter:=InputEventKey.new()
		letter.physical_keycode=KEY_J
		letter.pressed=true
		game._input(letter)
		check(game.record_book.visible,"Typing in journal search must not close journal")
		game.record_book.search.release_focus()
		game.toggle_record_book()
		game.toggle_tree()
		for i in range(3):
			await process_frame
		check(game.record_book.visible and game.record_book.page==2 and inside(game.record_book.shell,bounds) and not game.bottom_panel.visible,"Achievement shortcut opens unified journal")
		game.record_book.select_page(1)
		game.toggle_tree()
		check(game.record_book.visible and game.record_book.page==2,"T switches to achievements without closing journal")
		game.toggle_tree()
		check(not game.record_book.visible,"T closes achievement tab")
		game.net_walk_speed=5.0
		game.toggle_visual_settings()
		check(game.visual_settings.visible and not game.hud_tools.visible,"Settings must hide world controls")
		check(not is_instance_valid(game.walk_style_preview),"Settings does not eagerly construct 3D preview")
		check(game.net_walk_speed==0.0 and game.yard.camera_input_blocked,"Modal stops locomotion and blocks orbit")
		var zoom_before: float=game.yard.zoom
		var wheel:=InputEventMouseButton.new()
		wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed=true
		game.yard._unhandled_input(wheel)
		check(game.yard.zoom==zoom_before,"Scrolling settings must not zoom world")
		var key:=InputEventKey.new()
		key.physical_keycode=KEY_B
		key.pressed=true
		game._input(key)
		check(game.visual_settings.visible and not game.mounted,"Unrelated hotkey cannot leave settings or start a set")
		game.toggle_visual_settings()
		check(game.bottom_panel.visible and game.hud_tools.visible and not game.yard.camera_input_blocked,"Closing modal must restore HUD and camera")
		var escape:=InputEventKey.new()
		escape.keycode=KEY_ESCAPE
		escape.physical_keycode=KEY_ESCAPE
		escape.pressed=true
		game._input(escape)
		check(game.pause_panel.visible and not game.returning_to_menu,"Escape opens pause menu, never character selection")
		check(not game.bottom_panel.visible and game.yard.camera_input_blocked,"Pause owns input and camera")
		game.request_pause_exit("characters")
		check(game.pause_confirmation.visible and not game.returning_to_menu,"Exit needs explicit confirmation")
		game._input(escape)
		check(game.pause_panel.visible and not game.pause_confirmation.visible,"Escape cancels exit confirmation")
		game.open_pause_settings()
		check(game.visual_settings.visible and not game.pause_panel.visible,"Settings open from pause")
		game._input(escape)
		check(game.pause_panel.visible and not game.visual_settings.visible,"Escape returns from settings to pause")
		game._input(escape)
		check(not game.pause_panel.visible and not game.returning_to_menu,"Escape resumes without leaving")
		game.mounted=true
		var previous_reps: int=game.reps
		game._input(escape)
		game._physics_process(0.1)
		check(game.pause_panel.visible and game.mounted and game.reps==previous_reps,"Pause keeps current set intact")
		game._input(escape)
		game.mounted=false
	root.size = old_size
	game.exercise = 0
	game.station = -1
	game.refresh_hud()
	game.set_process(true)
	game.set_physics_process(true)

func _run() -> void:
	var directory := "user://startup_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var store := Slots.new(directory, directory.path_join("legacy.json"))
	var app_script: Script=load(APP_PATH)
	if app_script==null or not app_script.can_instantiate():
		push_error("Startup script must be instantiable")
		quit(1)
		return
	var app=app_script.new()
	app.store = store
	root.add_child(app)
	await process_frame
	check(app.menu.visible and app.menu.cards.get_child_count() == 4, "Startup must display four character slots")
	check(is_instance_valid(app.menu.showcase),"Startup contains exercise showcase")
	check(app.menu.showcase.count_label.autowrap_mode==TextServer.AUTOWRAP_OFF and app.menu.showcase.count_label.custom_minimum_size.x>=70.0,"Demo counter stays on one line")
	app.menu.showcase.step_clip(1)
	check(app.menu.showcase.clip_index==1,"Showcase can change clip without selecting a slot")
	app.menu.showcase.toggle_pause()
	check(app.menu.showcase.paused,"Showcase supports pause")
	app.menu.showcase.toggle_pause()
	var buttons: Array[Node] = app.menu.cards.find_children("*", "Button", true, false)
	var create: Button
	for button in buttons:
		if button.text == "Создать":
			create = button
			break
	check(is_instance_valid(create), "Create button must exist")
	if is_instance_valid(create):
		create.pressed.emit()
		await process_frame
		check(is_instance_valid(app.menu.nickname_dialog) and app.menu.nickname_dialog.visible, "Creating a character must request a nickname")
		if is_instance_valid(app.menu.nickname_input):
			var dialog=app.menu.nickname_dialog
			var prior_size: Vector2i=root.size
			for dimensions in [Vector2i(640,720),Vector2i(1024,768),Vector2i(1920,1080)]:
				root.size=dimensions
				for frame in range(3):
					await process_frame
				var bounds: Rect2=app.menu.get_global_rect()
				check(inside(dialog.input,bounds) and inside(dialog.ok,bounds) and inside(dialog.cancel,bounds),"Create controls fit viewport "+str(dimensions))
				check(dialog.ok.visible and dialog.cancel.visible and disjoint(dialog.input,dialog.ok),"Create buttons are visible and separate from input")
			root.size=prior_size
			check(dialog.get_ok_button().disabled,"Blank nickname disables creation")
			dialog.input.text="Я"
			dialog.input.text_changed.emit("Я")
			dialog.input.text_submitted.emit("Я")
			check(dialog.visible and dialog.get_ok_button().disabled and not store.occupied(0),"Invalid Enter keeps form open")
			dialog.cancel.pressed.emit()
			check(not dialog.visible and not store.occupied(0),"Cancel does not create profile")
			app.menu.select_slot(3)
			await process_frame
			check(dialog.visible and app.menu.pending_create_slot==3,"Fourth slot opens same form")
			dialog.cancel.pressed.emit()
			app.menu.select_slot(0)
			await process_frame
			dialog.input.text="Миша"
			dialog.input.text_changed.emit("Миша")
			check(not dialog.get_ok_button().disabled,"Valid Cyrillic nickname enables creation")
			dialog.get_ok_button().pressed.emit()
		for i in range(180):
			if is_instance_valid(app.game):
				break
			await create_timer(0.02).timeout
		check(is_instance_valid(app.game), "Create must start the game")
		check(store.occupied(0) and not store.read_slot(0).is_empty(), "Create must persist a valid save")
		check(str(store.read_slot(0).get("nickname",""))=="Миша" and app.game.nickname=="Миша", "New character nickname is saved and loaded")
		var starting_height: int=int(store.read_slot(0).get("height_cm",0))
		check(starting_height==167,"New player has fixed starting height")
		check(not app.menu.visible, "Menu must hide after successful start")
		check(app.menu.showcase.suspended and not is_instance_valid(app.menu.showcase.viewport),"Showcase is unloaded during gameplay")
		if is_instance_valid(app.game):
			check(app.game.session_ready, "World and HUD must be initialized")
			check(app.game.height_cm==starting_height and is_equal_approx(app.game.athlete.scale.y,float(starting_height)/178.0),"Starting height applied to actual model")
			var game = app.game
			game.refresh_hud()
			var public_profile: Dictionary=game.public_player_profile()
			public_profile.nickname="Тестовый друг"
			game.npc_info.render_player(public_profile,game.npc_crowd.snapshots()[0],"guest")
			check(game.npc_info.visible and game.npc_info.heading.text.begins_with("Тестовый друг"), "Nearby co-op player uses the NPC-style stats panel")
			game.npc_info.hide()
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
			await test_ui_layout(game)
			check(Catalog.unlocked_outfit([3,3,3,3],{}) == [0,0,0,0], "Locked cosmetic items must not equip")
			game.records["6:360"] = 3.0
			check(Catalog.unlocked_outfit([2,3,1,1],game.records) == [2,3,1,1], "Bench achievement must unlock gold shoes")
			game.athlete.position = game.yard.locker_position + Vector3(0,0,-0.65)
			game.open_wardrobe()
			check(game.wardrobe_open and game.outfit_selects.size() == 4, "Wardrobe must open and show four outfit categories")
			for choice in game.outfit_selects:
				check(choice.item_count==10,"All expanded wardrobe items visible")
			game.select_outfit_item(4,0)
			game.select_outfit_item(4,3)
			check(game.athlete.anatomical_model.cosmetic_head.buds.visible,"Earbuds use distinct geometry")
			check(not bool(game.athlete.anatomical_model.material_slots[0].get_shader_parameter("pants")),"New shorts must not become trousers")
			game.select_outfit_item(2,0)
			game.close_wardrobe(false)
			check(game.outfit == [0,0,0,0] and game.athlete.anatomical_model.outfit == [0,0,0,0], "Cancel must restore original outfit")
			# The wardrobe equips owned kit. Only the campus sports counter sells it.
			var return_to:Vector3=game.athlete.position
			game.walk_pos=preload("res://district_map.gd").SHOP_POINTS.sports
			game.athlete.position=game.walk_pos
			check(game.campus_shop.enter(),"Physical sports counter opens on the fresh slot")
			for key in ["0:2","2:1","3:1"]:
				game.campus_shop.buy(key)
				check(game.economy.owned.has(key),"Sports counter transaction: "+key)
			game.campus_shop.close()
			game.walk_pos=return_to;game.athlete.position=return_to
			game.open_wardrobe()
			game.select_outfit_item(2,0)
			game.select_outfit_item(3,1)
			game.select_outfit_item(1,2)
			game.select_outfit_item(1,3)
			game.close_wardrobe(true)
			check(game.outfit == [2,3,1,1], "Saving wardrobe must equip selected items")
			check(game.athlete.anatomical_model.cosmetic_head.cap.visible and game.athlete.anatomical_model.cosmetic_head.headphones.visible, "Headgear must be actual visible geometry")
			var d7_hair_visible:=false
			for strand:MeshInstance3D in game.athlete.anatomical_model.cz_d7_visual.hair_nodes:
				d7_hair_visible=d7_hair_visible or strand.visible
			check(not d7_hair_visible, "Cap must hide all actual D7 clipping hair")
			app.game.strength[0] = 45.0
			game.athlete.position=game.yard.locker_position+Vector3(0,0,-0.65)
			game.open_wardrobe()
			check(game.wardrobe_open,"Exit regression starts in the wardrobe")
			app.game.leave_to_menu()
			for i in range(4):
				await process_frame
			check(app.menu.visible and not is_instance_valid(app.game), "Return to menu must unload game")
			check(not app.menu.showcase_suspended,"Return restores optional showcase")
			check(app.menu.notice.text=="Прогресс сохранён локально.","Offline save notice does not claim server sync")
			check(float(store.read_slot(0).get("strength", [0.0])[0]) == 45.0, "Return must preserve progress")
			check(int(store.read_slot(0).get("height_cm",0))==starting_height,"Height persists after leaving")
			check(Catalog.clean(store.read_slot(0).get("outfit",[])) == [2,3,1,1], "Outfit must survive save")
			check(Catalog.unlocked_outfit(store.read_slot(0).get("outfit",[]),store.read_slot(0).get("records",{})) == [2,3,1,1], "Saved outfit and earned unlock must reload")
			check(Catalog.npc_outfit({"style":2,"records":{}}) != Catalog.npc_outfit({"style":0,"records":{}}), "NPC specialties must have distinct starter looks")
			app.menu.select_slot(1)
			await process_frame
			app.menu.nickname_input.text="Второй"
			app.menu.nickname_dialog.get_ok_button().disabled=false
			app.menu.nickname_dialog.confirmed.emit()
			for i in range(180):
				if is_instance_valid(app.game):
					break
				await create_timer(0.02).timeout
			check(is_instance_valid(app.game), "Second slot must launch")
			if is_instance_valid(app.game):
				check(float(app.game.strength[0]) == 32.0, "Second slot must start fresh")
				check(app.game.height_cm==167 and int(store.read_slot(1).get("height_cm",0))==167,"Second new career starts at exactly 167 cm")
				app.game.leave_to_menu()
			for i in range(180):
				if app.menu.visible and not is_instance_valid(app.game):
					break
				await create_timer(0.02).timeout
			check(app.menu.visible and not is_instance_valid(app.game), "Second athlete returns to selection")
			var fourth_key:=InputEventKey.new()
			fourth_key.physical_keycode=KEY_4
			fourth_key.pressed=true
			app.menu._unhandled_key_input(fourth_key)
			await process_frame
			app.menu.nickname_input.text="Четвёртый"
			app.menu.nickname_dialog.get_ok_button().disabled=false
			app.menu.nickname_dialog.confirmed.emit()
			for i in range(180):
				if is_instance_valid(app.game):
					break
				await create_timer(0.02).timeout
			check(is_instance_valid(app.game) and app.game.slot_index==3, "Keyboard 4 creates the fourth character")
			if is_instance_valid(app.game):
				check(store.occupied(3) and not store.read_slot(3).is_empty(), "Fourth character is saved in slot four")
				check(app.game.height_cm==167 and int(store.read_slot(3).get("height_cm",0))==167,"Fourth new career starts at exactly 167 cm")
				app.game.strength[0]=49.0
				app.game.leave_to_menu()
			for i in range(180):
				if app.menu.visible and not is_instance_valid(app.game):
					break
				await create_timer(0.02).timeout
			check(is_equal_approx(float(store.read_slot(3).get("strength",[0.0])[0]),49.0), "Fourth character progress survives returning to menu")
			# Existing non-167 career must not be reset by the creation change.
			var existing: Dictionary=store.read_slot(3).duplicate(true)
			existing.height_cm=191;existing.nickname="Старый атлет"
			check(store.write_slot(2,existing)==OK,"Write an isolated legacy-height fixture")
			app.menu.refresh();app.menu.select_slot(2)
			for i in range(180):
				if is_instance_valid(app.game):break
				await create_timer(.02).timeout
			check(is_instance_valid(app.game),"Existing tall career launches")
			if is_instance_valid(app.game):
				check(app.game.height_cm==191 and is_equal_approx(app.game.athlete.scale.y,191.0/178.0),"Existing height and rig scale are preserved")
				check(float(app.game.strength[0])==49.0,"Existing career retains earned strength")
				app.game.leave_to_menu()
			for i in range(180):
				if app.menu.visible and not is_instance_valid(app.game):break
				await create_timer(.02).timeout
			check(int(store.read_slot(2).get("height_cm",0))==191,"Existing height remains after saving")
	app.queue_free()
	await process_frame
	for i in range(Slots.SLOT_COUNT):
		store.delete_slot(i)
	store.remove_file(directory.path_join("legacy_migrated.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	print("FIXED167_STARTUP_QA checks=",checks," failures=",failures)
	quit(0 if failures == 0 else 1)
