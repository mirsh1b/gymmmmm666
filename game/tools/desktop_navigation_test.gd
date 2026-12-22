extends SceneTree
# Standard fresh single-player Game; no past career, network, or virtual event remapping.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Book=preload("res://record_book.gd")
var checks:=0
var failures:=0
func expect(ok:bool,what:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(what)
func step(n:int=3)->void:
	for i in n:await process_frame
func pad(btn:JoyButton)->void:
	for flag in [true,false]:
		var e:=InputEventJoypadButton.new();e.button_index=btn;e.pressed=flag;root.push_input(e,true)
func _initialize()->void:call_deferred("run")
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(800,600)
	var g:=Game.new();var folder:="user://desktop_ui_%d"%Time.get_ticks_usec()
	g.save_store=Slots.new(folder,folder.path_join("unused.json"));g.slot_index=1;root.add_child(g);await step()
	expect(g.session_ready,"Fresh single-player game is ready")
	g.set_physics_process(false)
	pad(JOY_BUTTON_START);await step();expect(g.pause_panel.visible and g.pause_resume.has_focus(),"Start opens pause with safe focus")
	g.pause_journal_button.grab_focus();pad(JOY_BUTTON_A);await step()
	expect(g.record_book.visible and not g.pause_panel.visible,"A opens the journal from pause")
	var book:=g.record_book;var px:=root.get_stretch_transform().get_scale().y
	expect(book.jump_to_page.visible and book.jump_to_page.has_focus() and not book.index_rail.visible,"Compact journal focuses actual page selector")
	expect(book.summary.get_theme_font_size("font_size")*px>=13.0,"Page summary is physically readable")
	for page in range(Book.TAB_NAMES.size()):
		book.jump_to_page.select(page);book.jump_to_page.item_selected.emit(page);await step(2)
		expect(book.page==page and book.get_global_rect().grow(2).encloses(book.scroll.get_global_rect()),"Compact page fits: "+Book.TAB_NAMES[page])
	pad(JOY_BUTTON_B);await step();expect(not book.visible and g.pause_panel.visible,"B returns to the pause parent, not the world")
	g.pause_profile_button.grab_focus();pad(JOY_BUTTON_A);await step()
	expect(g.character_panel.visible and g.character_panel.is_ancestor_of(root.gui_get_focus_owner()),"A opens profile and moves focus inside")
	pad(JOY_BUTTON_B);await step();expect(not g.character_panel.visible and g.pause_panel.visible,"B closes profile to the pause parent")
	g.request_pause_exit("characters");pad(JOY_BUTTON_B);await step();expect(g.pause_actions.visible and not g.returning_to_menu,"B cancels rather than confirming save/exit")
	pad(JOY_BUTTON_B);await step();expect(not g.pause_panel.visible,"B dismisses pause")
	g.toggle_record_book();await step();pad(JOY_BUTTON_B);await step();expect(not book.visible and not g.pause_panel.visible,"World journal returns to world")
	g.athlete.position=g.CampusShop.Map.SHOP_POINTS["grocery"];g.toggle_mount();await step();var money:int=g.economy.balance
	expect(g.campus_shop.visible,"Actual grocery opened at correct counter")
	pad(JOY_BUTTON_B);await step();expect(not g.campus_shop.visible and g.economy.balance==money,"B closes shop without buying")
	g.npc_dialogue.open_for(0,g.npc_crowd.conversation_data.bind(0),false);await step();pad(JOY_BUTTON_B);await step()
	expect(not g.npc_dialogue.visible and not g.npc_crowd.duel_active(),"B dismisses a real resident without submitting an invitation")
	g.queue_free();await step(4);print("Desktop navigation: %d checks, %d failures"%[checks,failures]);quit(int(failures>0))
