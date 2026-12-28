extends SceneTree
# Select and use real desktop controls at actual station anchors on an empty
# local slot. The movement/rep scorer is exercised separately in gameplay QA.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const Weights=preload("res://free_weights.gd")
const Book=preload("res://record_book.gd")
var checks:=0
var bad:=0
func expect(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(msg)
func pad(code:JoyButton)->void:
	for on in [true,false]:
		var e:=InputEventJoypadButton.new();e.button_index=code;e.pressed=on;root.push_input(e,true)
func mount(g:Node,kind:int)->bool:
	g.effort_touch=false;g.control_touch=false
	if g.mounted:g.toggle_mount()
	for n in 75:g._physics_process(1./60)
	var id:=Stations.TYPES.find(kind)
	g.walk_pos=Stations.center(id)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos
	g.refresh_hud();g.toggle_mount();for n in 85:g._physics_process(1./60)
	g.refresh_hud();return g.mounted and g.station==kind
func _initialize()->void:call_deferred("run")
func run()->void:
	var g:=Game.new();var d:="user://apparatus_controls_%d"%Time.get_ticks_usec()
	g.save_store=Slots.new(d,d.path_join("unused.json"));g.slot_index=1;root.add_child(g);await process_frame
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	expect(mount(g,23),"Reached actual Scott station")
	expect(g.bench_plate_panel.visible and g.bench_plate_select.item_count==Weights.SCOTT_VALUES.size() and g.bench_clear.text.contains("8 кг"),"Only five legal Scott pair choices")
	g.bench_plate_select.select(1);g.bench_add.pressed.emit();expect(g.scott_stack==[2.5] and is_equal_approx(g.mass,13.0) and g.bench_plate_summary.text.contains("24/228 мм"),"Pair control adds two real plates")
	g.bench_remove.pressed.emit();expect(g.scott_stack.is_empty() and g.bench_remove.disabled,"Removing empties actual stack")
	pad(JOY_BUTTON_BACK);expect(g.bench_plate_select.has_focus(),"Select enters contextual equipment controls")
	pad(JOY_BUTTON_B);expect(g.field_pad_controls.is_empty() and not g.bench_plate_select.has_focus(),"B releases focus without starting")
	expect(mount(g,6),"Reached actual bench rack")
	expect(g.bench_plate_select.item_count==g.PlateLoad.VALUES.size() and g.bench_clear.text.contains("20 кг"),"Original full-length 20 kg bar is restored")
	expect(mount(g,24),"Reached dumbbell bay")
	for ex in [24,25,26,27]:
		g.exercise_buttons[ex].pressed.emit();g.refresh_hud()
		var old:float=g.mass;g.plus.pressed.emit()
		expect(g.weight_row.visible and g.load_unit.text.contains("одной гантели") and g.mass>old and g.weight_text.text.ends_with("кг"),"Per-bell weight selectable at "+str(ex))
		expect(g.record_book.load_caption(ex,g.mass,0).contains("за гантель"),"Journal uses identical unit at "+str(ex))
	expect(mount(g,28),"Reached actual rings")
	for ex in [28,29,30,31,32,33]:
		g.exercise_buttons[ex].pressed.emit();g.refresh_hud()
		expect(g.exercise==ex and g.weight_row.visible==(ex==29),"Only weighted ring pull-ups offer extra load: "+str(ex))
		if ex==29:
			var old:float=g.mass;g.plus.pressed.emit()
			expect(is_equal_approx(g.mass,old+2.5) and g.weight_text.text.begins_with("+"),"Ring belt changes in actual 2.5 kg increments")
		if ex in [30,31]:
			expect(g.readiness_timing.visible and not g.readiness_timing.text.is_empty(),"Ring transfer exposes the timing gate on "+str(ex))
	g.queue_free();await create_timer(.2).timeout;print("Apparatus controls: ",checks," checks, ",bad," failures");quit(int(bad>0))
