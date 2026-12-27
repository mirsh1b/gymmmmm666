extends SceneTree
# Safety: this exercises real slot saves and the NPC roster. Run only in fresh
# XDG_DATA_HOME (or APPDATA on Windows) whose path contains dvor-set-plan-qa, or project_audit’s private DvorAudit_<uuid>.
const Main = preload("res://main.tscn")
const Slots = preload("res://save_slots.gd")
const Layout = preload("res://station_layout.gd")
var checks:=0
var bad:=0

func expect(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		push_error(what)
	return ok

func ticks(g:Node,count:int)->void:
	for tick in range(count):
		g._physics_process(1.0/60.0)
	g.refresh_hud()

func mount(g:Node,kind:int)->bool:
	if g.mounted:
		g.toggle_mount()
		ticks(g,48)
	var excluded:Array=g.all_occupied_stations()
	for id in range(Layout.TYPES.size()):
		if Layout.TYPES[id]!=kind or id in excluded:continue
		g.walk_pos=Layout.center(id)+Vector3(0,0,1.05)
		g.athlete.position=g.walk_pos
		g.refresh_hud();g.toggle_mount();ticks(g,48)
		return g.mounted and g.station==kind
	return false

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var data_dir:=OS.get_user_data_dir()
	if not data_dir.contains("dvor-set-plan-qa") and not data_dir.get_file().begins_with("DvorAudit_"):
		printerr("Refusing to use a real profile: point the platform user-data root to a fresh dvor-set-plan-qa directory.")
		quit(2);return
	var app=Main.instantiate()
	var path:="user://plan_slot_%d"%OS.get_process_id()
	app.store=Slots.new(path,path+"/legacy.json")
	if not expect(app.store.write_slot(0,{"nickname":"PlanQA","height_cm":178,"yard_population":1,"strength":[130,130,130,130,130,130],"endurance":[100,100,100,100,100,100],"grip_strength":280.0,"grip_endurance":200.0})==OK,"isolated athlete fixture"):
		app.free();quit(1);return
	root.add_child(app)
	await app.start_slot(0)
	if not expect(is_instance_valid(app.game) and app.game.session_ready,"real main scene starts a slot"):
		quit(1);return
	var g=app.game
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	print("SET PLAN SCENE: entered game")
	if not expect(mount(g,28),"mounted at free ring station"):
		quit(1);return
	g.exercise_buttons[29].pressed.emit();g.refresh_hud()
	var key:=InputEventKey.new();key.keycode=KEY_KP_ADD;key.pressed=true
	var old_mass:float=g.mass
	g._unhandled_key_input(key)
	expect(is_equal_approx(g.mass,old_mass+2.5),"numpad prepares the same actual ring-belt load")
	var setup_panel=g.set_plan_panel
	setup_panel.disclosure.pressed.emit();await process_frame
	setup_panel.explosive_slider.value=50.;setup_panel.explosive_slider.grab_focus();await process_frame
	var right:=InputEventKey.new();right.keycode=KEY_RIGHT;right.physical_keycode=KEY_RIGHT;right.pressed=true
	Input.parse_input_event(right);await process_frame
	var right_up:InputEventKey=right.duplicate();right_up.pressed=false;Input.parse_input_event(right_up);await process_frame
	expect(g.set_plan.explosive_percent>50,"actual focused arrow moves slider/model")
	setup_panel.explosive_slider.value=100.;await process_frame
	expect(setup_panel.explosive_label.text.contains("100%") and setup_panel.disclosure.text.contains("100%"),"selected percentage remains visible in preparation")
	var original_size:=root.size
	var original_zoom:int=g.hud_text_index
	var scroll:Node=setup_panel.get_parent()
	while is_instance_valid(scroll) and not scroll is ScrollContainer:scroll=scroll.get_parent()
	expect(scroll is ScrollContainer,"preparation stays inside scrollable station dock")
	for dimensions in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=dimensions
		for idx in [0,2]:
			g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud()
			for frame in range(3):await process_frame
			if scroll is ScrollContainer:scroll.ensure_control_visible(setup_panel.explosive_slider)
			await process_frame
			var px:=root.get_stretch_transform().get_scale().y
			var slider_rect:Rect2=setup_panel.explosive_slider.get_global_rect()
			expect(setup_panel.explosive_label.get_theme_font_size("font_size")*px>=13.9 and slider_rect.size.y*px>=23.9,"readable percentage and slider target at %s / %d"%[str(dimensions),idx])
			expect(g.hud_root.get_global_rect().grow(1.).encloses(slider_rect),"scrolled actual slider inside HUD at %s / %d"%[str(dimensions),idx])
	root.size=original_size;g.hud_text_index=original_zoom;g.apply_hud_text_scale();g.refresh_hud();await process_frame
	setup_panel.explosive_slider.grab_focus();await process_frame
	var focus_mass:float=g.mass
	g._unhandled_key_input(key)
	expect(g.mass==focus_mass and setup_panel.editing_options(),"focused slider owns numpad and cannot change ring load")
	var space:=InputEventKey.new();space.keycode=KEY_SPACE;space.physical_keycode=KEY_SPACE;space.pressed=true
	Input.parse_input_event(space);ticks(g,2)
	expect(not g.active,"focused slider prevents physical Space starting the set")
	var space_up:InputEventKey=space.duplicate();space_up.pressed=false;Input.parse_input_event(space_up);ticks(g,1)
	var escape:=InputEventKey.new();escape.keycode=KEY_ESCAPE;escape.physical_keycode=KEY_ESCAPE;escape.pressed=true
	g._input(escape);await process_frame
	expect(not setup_panel.explosive_editing() and not g.pause_panel.visible,"Escape exits the slider editor, not into pause")
	setup_panel.disclosure.pressed.emit()
	expect(setup_panel.disclosure.text.contains("100%"),"collapsed preparation still shows chosen effort")
	var initial_power:float=g.explosive_power
	g.set_plan_panel.latch.pressed.emit();ticks(g,2)
	expect(g.active and g.set_plan.latched and g.set_plan.active_explosive_percent==100,"button starts live set with frozen 100% actual effort")
	setup_panel.explosive_slider.value=0.;g.refresh_hud()
	expect(g.set_plan.active_explosive_percent==100 and g.set_plan.explosive_percent==100,"active set rejects even a programmatic slider signal")
	var active_mass:float=g.mass
	g._unhandled_key_input(key)
	expect(is_equal_approx(g.mass,active_mass),"cannot change weight during a set")
	g.finish_attempt.pressed.emit();g.refresh_hud()
	expect(not g.active and not g.set_plan.latched and g.mounted,"manual stop releases input without leaving station")
	expect(g.set_plan.active_explosive_percent<0 and g.explosive_power==initial_power,"partial 100% attempt pays nothing and selection unlocks")
	if not expect(mount(g,0),"mounted at free horizontal bar"):
		quit(1);return
	g.exercise_buttons[3].pressed.emit();g.refresh_hud()
	expect(setup_panel.explosive_label.text.contains("вход") and setup_panel.explosive_note.text.contains("время удержания"),"static entry-only UI")
	g.exercise_buttons[9].pressed.emit();g.refresh_hud()
	expect(not setup_panel.explosive_slider.visible and setup_panel.explosive_label.text.contains("не применяется"),"hang does not show a fake slider")
	g.set_plan_panel.duration.value=1;g.set_plan_panel.automatic.button_pressed=false
	g.set_plan_panel.disclosure.pressed.emit()
	g.set_plan_panel.duration.get_line_edit().grab_focus();await process_frame
	expect(g.set_plan_panel.editing_options(),"actual station editor has keyboard priority")
	g.set_plan_panel.duration.get_line_edit().release_focus()
	g.set_plan_panel.disclosure.pressed.emit()
	g.set_plan_panel.latch.pressed.emit();ticks(g,75)
	await process_frame
	expect(g.effort_controls is HFlowContainer and not g.set_plan_panel.latch.get_global_rect().intersects(g.set_plan_panel.extend_hold.get_global_rect()),"active hold controls remain separately hittable")
	expect(g.active and g.hold_time>=1.0,"default goal is nonbinding, clock counts actual hold")
	g.set_plan_panel.extend_hold.pressed.emit()
	expect(g.set_plan.hold_goal==6 and g.active,"player explicitly extends the current hold")
	g.finish_attempt.pressed.emit();g.refresh_hud()
	g.set_plan_panel.duration.value=2;g.set_plan_panel.automatic.button_pressed=true
	g.set_plan_panel.latch.pressed.emit();ticks(g,125)
	expect(not g.active and not g.set_plan.latched and g.mounted and g.message.contains("Цель"),"goal stops the live hold through the normal finish path")
	var recorded:float=float(g.records.get("9:0",0.0))
	expect(recorded>=1.999 and recorded<2.1,"stored time comes from scored simulation")
	await g.leave_to_menu()
	await process_frame
	expect(not is_instance_valid(app.game) and app.menu.visible,"return to slot menu after saving")
	var saved:Dictionary=app.store.read_slot(0)
	expect(is_equal_approx(float(saved.get("records",{}).get("9:0",0.0)),recorded),"real slot persists the timed record")
	await app.start_slot(0)
	expect(is_instance_valid(app.game) and app.game.session_ready and is_equal_approx(float(app.game.records.get("9:0",0.0)),recorded),"reopen the real slot and reload earned hold")
	expect(app.game.set_plan.explosive_percent==50,"new session resets transient selection to ordinary 50%")
	print("SET PLAN SCENE: %d checks, %d failures"%[checks,bad])
	quit(1 if bad else 0)
