extends SceneTree
## Measure the real Godot controls, not mock coordinates or screenshot pixels.
const Slots=preload("res://save_slots.gd")
const Game=preload("res://game.gd")
const Menu=preload("res://save_menu.gd")
const Book=preload("res://record_book.gd")
var failures:=0
var checks:=0
func require(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func frames() -> void:
	for n in 5:
		await process_frame
func contained(item: Control,outer: Rect2,message: String) -> void:
	require(outer.grow(2).encloses(item.get_global_rect()),message+" "+str(item.get_global_rect())+" in "+str(outer))
func button_width(b: Button) -> void:
	if b.text.is_empty() or b is OptionButton or not b.is_visible_in_tree():
		return
	var font:=b.get_theme_font("font")
	var natural:=font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
	var pad:=b.get_theme_stylebox("normal").get_minimum_size().x
	require(b.size.x+1>=natural+pad,"Clipped button: "+b.text+" "+str(b.size.x)+" vs "+str(natural+pad))
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var menu:=Menu.new()
	var path:="user://club_layout_%d"%Time.get_ticks_usec()
	menu.store=Slots.new(path,path.path_join("unused.json"))
	menu.host_available=true
	root.add_child(menu)
	var pad:=InputEventJoypadButton.new()
	pad.button_index=JOY_BUTTON_A
	pad.pressed=true
	require(pad.is_action_pressed("ui_accept"),"D-pad focus has a confirmation button")
	pad.button_index=JOY_BUTTON_B
	require(pad.is_action_pressed("ui_cancel"),"Controller can cancel UI")
	for dimensions in [Vector2i(1280,720),Vector2i(1280,960),Vector2i(1366,768),Vector2i(1920,1080),Vector2i(1024,768),Vector2i(800,600)]:
		root.size=dimensions
		await frames()
		var area:=menu.get_global_rect()
		require(menu.cards.columns==Menu.card_columns(menu.slot_scroll.size.x/menu.front_unit),"Card columns at "+str(dimensions))
		require(menu.cards.get_child_count()==4,"Four profiles")
		require(menu.landing_action.has_focus(),"Fresh menu focus lands on Create, never Delete")
		for card in menu.cards.get_children():
			var entry:=card as Control
			require(entry.size.x<=menu.slot_scroll.size.x+1,"Card width at "+str(dimensions))
		for b in menu.find_children("*","Button",true,false):
			button_width(b)
		menu.select_slot(3)
		await frames()
		for item in [menu.nickname_dialog.input,menu.nickname_dialog.cancel,menu.nickname_dialog.ok]:
			contained(item,area,"Create action at "+str(dimensions))
		menu.nickname_dialog.dismiss()
	menu.open_connection()
	await frames()
	require(menu.connection_dialog.size.y<=root.size.y and menu.connection_dialog.size.x<=root.size.x,"Guest popup fits viewport")
	require(menu.connection_link.secret and menu.connection_dialog.get_ok_button().text=="Подключиться","Private LAN invitation form")
	menu.connection_dialog.hide()
	menu.open_host()
	await frames()
	require(menu.host_dialog.size.y<=root.size.y and menu.host_dialog.size.x<=root.size.x,"Host popup fits viewport")
	require(menu.host_port.value==8765 and menu.host_address.item_count>0,"Host form retains address/port")
	menu.host_dialog.hide()
	menu.hide()
	var book:=Book.new()
	root.add_child(book)
	book.open_book({"0:0:0":8.0},{},[],[],[],{})
	for dimensions in [Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=dimensions
		await frames()
		require(book.index_rail.vertical==(book.physical_width>=1080),"Journal index changes orientation")
		for page in range(Book.TAB_NAMES.size()):
			book.select_page(page)
			await frames()
			contained(book.index_rail,book.shell.get_global_rect(),"Journal navigation")
			contained(book.scroll,book.shell.get_global_rect(),"Journal page")
			require(book.summary.size.y>=book.summary.get_theme_font("font").get_height(book.summary.get_theme_font_size("font_size")),"Page subtitle fits")
			for tab in book.tabs:
				button_width(tab)
				contained(tab,book.index_rail.get_global_rect(),"Journal tab")
	book.hide()
	# Use the shipped 1920x1080 canvas/stretch. Physical resolution must not
	# change which actions are available at any of the three HUD text sizes.
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_factor=0.85
	var game:=Game.new()
	game.save_store=menu.store
	game.slot_index=0
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	for dimensions in [Vector2i(1280,960),Vector2i(1366,768),Vector2i(1920,1080)]:
		root.size=dimensions
		for preset in range(3):
			game.hud_text_index=preset
			game.apply_hud_text_scale()
			game.mounted=false
			game.refresh_hud()
			if not game.tools_expanded:
				game.tools_disclosure.pressed.emit()
			await frames()
			require(game.hud_visual_row.is_visible_in_tree(),"Tools disclosure opens")
			for widget in game.hud_visual_row.get_children():
				button_width(widget)
				contained(widget,game.hud_tools.get_global_rect(),"Tool buttons fit")
			game.tools_disclosure.pressed.emit()
			for station in [0,2,6]:
				game.station=station
				game.mounted=true
				game.refresh_hud()
				await frames()
				for item in [game.left_panel,game.bottom_panel,game.readiness_panel,game.hud_tools]:
					contained(item,game.hud_root.get_global_rect(),"Workout controls at "+str(dimensions)+" scale "+str(preset))
				for widget in game.left_panel.find_children("*","Button",true,false):
					button_width(widget)
	game.mounted=false
	game.station=-1
	game.npc_info.render_player(game.npc_crowd.profiles[0],game.npc_crowd.snapshots()[0],"host")
	await frames()
	var condensed:float=game.npc_info.size.y
	game.npc_info.detail_button.button_pressed=true
	await frames()
	require(game.npc_info.body_details.visible and game.npc_info.size.y>condensed+30,"Six detailed measures remain available")
	game.npc_info.detail_button.button_pressed=false
	await frames()
	require(not game.npc_info.body_details.visible and absf(game.npc_info.size.y-condensed)<2,"Collapse releases screen space")
	game.queue_free()
	book.queue_free()
	menu.queue_free()
	await process_frame
	print("Club layout checks=",checks," failures=",failures)
	quit(int(failures>0))
