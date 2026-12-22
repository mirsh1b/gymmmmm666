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
	g.set_plan_panel.latch.pressed.emit();ticks(g,2)
	expect(g.active and g.set_plan.latched,"button starts a live set")
	var active_mass:float=g.mass
	g._unhandled_key_input(key)
	expect(is_equal_approx(g.mass,active_mass),"cannot change weight during a set")
	g.finish_attempt.pressed.emit();g.refresh_hud()
	expect(not g.active and not g.set_plan.latched and g.mounted,"manual stop releases input without leaving station")
	if not expect(mount(g,0),"mounted at free horizontal bar"):
		quit(1);return
	g.exercise_buttons[9].pressed.emit();g.refresh_hud()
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
	print("SET PLAN SCENE: %d checks, %d failures"%[checks,bad])
	quit(1 if bad else 0)
