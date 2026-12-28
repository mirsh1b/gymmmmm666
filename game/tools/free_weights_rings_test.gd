extends SceneTree
# New slot, real proximity interaction, real physics, recorded reps and per-exercise mastery.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
const Balance=preload("res://training_balance.gd")
const Iron=preload("res://free_weights.gd")
const Rings=preload("res://ring_training.gd")
const Book=preload("res://record_book.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func verify(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)
func _initialize()->void:call_deferred("run")
func step(g:Node,press:bool,tap:bool=false)->void:
	g.effort_touch=press
	g.control_touch=tap
	g._physics_process(DT)
func mount(g:Node,kind:int)->bool:
	g.effort_touch=false;g.control_touch=false
	if g.mounted:
		g.toggle_mount()
		for i in range(90):step(g,false)
	var sid:=Layout.TYPES.find(kind)
	if sid<0:return false
	g.walk_pos=Layout.center(sid)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos
	g.refresh_hud()
	g.toggle_mount()
	for i in range(90):step(g,false)
	return g.mounted and g.station==kind and g.station_id==sid

func rep(g:Node,ex:int)->void:
	var ex_key:String=g.record_key()
	var old_bar=float(g.mastery_work_seconds[0])
	var threshold:=0.0
	if ex in [30,31]:threshold=(g.muscle_up_window().x+g.muscle_up_window().y)*0.5
	if ex==32:
		step(g,true)
		for j in range(150):step(g,false)
	for i in range(450):
		var transfer:bool=ex in [30,31] and not g.transitioned and g.height>=threshold
		step(g,true,transfer)
		if g.reached_top or g.reps>0 or g.failed:break
	for i in range(180):
		step(g,false)
		if g.reps>0 or g.failed:break
	verify(not g.failed and g.reps==1,"%s: clean complete rep (%s; h=%.2f sway=%.2f)"%[ex,g.message,g.height,g.sway])
	verify(g.records.get(ex_key,0)==1 and g.mastery_work_seconds[ex]>0.0,"Lift gets its own weight-specific record and mastery: "+ex_key)
	if ex>=28:verify(g.mastery_work_seconds[0]==old_bar,"Ring mastery does not copy back to the bar")
	g.finish_set()

func run()->void:
	var folder:="user://campus_apparatus_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Startup.new();app.store=Slots.new(folder,folder.path_join("legacy.json"));root.add_child(app)
	await process_frame
	await app.start_slot(0,"Тренер")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		push_error("Fresh slot did not reach yard");quit(1);return
	g.set_physics_process(false);g.set_process(false);g.npc_crowd.set_process(false)
	verify(Balance.EXERCISE_COUNT==34 and g.NAMES.size()==34 and g.HINTS.size()==34 and Book.EXERCISES.size()==34,"All 34 exercises available without moving old IDs")
	verify(g.muscle_up_select.item_count==5,"Bar menu still contains only its four legacy variants")
	verify(Iron.clean_stack([-1.0]).is_empty() and not Iron.can_add_scott([15.,15.,15.,15.,10.],1.25) and Iron.can_add_scott([15.,15.],1.25),"Illegal stack or mass rejected")
	if not mount(g,23):
		push_error("Real Scott station missing or inaccessible");quit(1);return
	verify(g.station_options()==[23] and g.mass==8.0,"Scott starts with an empty 8 kg bar")
	g.bench_plate_select.select(1);g.edit_bench_plates(1)
	g.bench_plate_select.select(0);g.edit_bench_plates(1)
	verify(g.scott_stack==[2.5,1.25] and g.mass==15.5,"Exact symmetric pair order; not bench mass")
	g.edit_bench_plates(-1)
	verify(g.mass==13.0 and g.scott_stack==[2.5],"Removing pair removes exactly twice its selected weight")
	step(g,true);g.edit_bench_plates(0)
	verify(g.scott_stack==[2.5] and g.mass==13.0,"Cannot change loaded bar during a set")
	for i in range(8):step(g,true)
	for i in range(90):step(g,false)
	verify(g.reps==0 and g.mastery_work_seconds[23]==0.0,"Half curl cannot grant a record or mastery")
	g.finish_set()
	rep(g,23)
	var old_bench:float=g.bench_weight
	verify(app.store.read_slot(0).scott_stack==[2.5] and old_bench==g.bench_weight,"Scott load survives ordinary save; bench independent")
	if not mount(g,24):push_error("Real dumbbell bay inaccessible");quit(1);return
	verify(g.station_options()==[24,25,26,27],"Four real options on dumbbell bay")
	for ex in [24,25,26,27]:
		g.choose(ex);g.fatigue.fill(0.0);g.grip_fatigue=0.0;g.power_fatigue=0.0
		var m:float=g.mass;g.change_weight(1);verify(m<g.mass and g.mass==g.bell_loads[ex-24],"Adjust one dumbbell in preparation: "+str(ex))
		var kg:float=g.mass;step(g,true);g.change_weight(1);verify(g.mass==kg,"Active set locks selection")
		rep(g,ex)
		verify(is_equal_approx(g.record_details[str(ex)].volume,(2.0 if ex!=27 else 1.0)*kg),"Journal counts actual number of bells lifted")
	verify(app.store.read_slot(0).dumbbells==g.bell_loads,"All four weights saved separately")
	if not mount(g,28):push_error("Real outdoor rings inaccessible");quit(1);return
	verify(g.station_options()==[28,29,30,31,32,33],"Six distinct ring movements")
	g.choose(28);g.fatigue.fill(0.0);g.grip_fatigue=0.0;g.power_fatigue=0.0
	var fresh:float=g.capacity(g.weights())
	g.mastery[0]=100.0
	var transfer:float=g.capacity(g.weights())
	verify(transfer>fresh and g.mastery[28]==0.0 and transfer<fresh/Rings.capacity_modifier(28,0.0,0.0),"Bar transfers only part of technique, never grants ring mastery")
	g.mastery[0]=0.0
	# Expert standards for transfers are intentional. The five iron movements above used stock abilities.
	g.strength.fill(105.0);g.endurance.fill(90.0);g.explosive_power=85.0;g.grip_strength=145.0
	for ex in [28,29,30,31,32]:
		g.choose(ex);g.fatigue.fill(0.0);g.grip_fatigue=0.0;g.power_fatigue=0.0
		if ex==29:
			g.change_weight(1);verify(g.mass==5.0 and g.grip_load()>50,"Weighted pull-up has real external load")
		else:verify(g.mass==0.0,"No bogus hanging weight on an unweighted ring skill")
		rep(g,ex)
	g.choose(33);g.fatigue.fill(0);g.grip_fatigue=0;g.power_fatigue=0
	for i in range(30):step(g,false)
	verify(g.hold_time==0.0 and g.mastery[33]==0.0,"Idle at rings never counts as support")
	for i in range(480):
		step(g,true,g.height>=0.99 and g.form<=0.944 and g.control_cooldown<=0)
		if g.failed or g.best_hold>=2.2:break
	verify(g.best_hold>=2.0 and g.mastery_work_seconds[33]>0 and g.reps==0 and g.records.get("33:0",0.0)>=2.0,"Timed support credits real controlled seconds rather than reps")
	g.finish_set()
	verify(app.store.read_slot(0).mastery_work_seconds.size()==34,"Actual new career persists all mastery slots")
	print("FREE_WEIGHTS_RINGS: %d checks, %d failures"%[checks,failures])
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)
