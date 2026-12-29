extends SceneTree
# Real Game, two genuine incomplete 80 kg presses via E/Space, followed by
# the existing Finish action and direct E. Never credit an uncompleted lift.
const Main=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const State=preload("res://core/session_state.gd")
const Stations=preload("res://station_layout.gd")
const Plates=preload("res://plate_load.gd")
const Weekly=preload("res://core/personal_training_program.gd")
const DT:=1.0/60.0
const PRE:="Пробел — жми штангу. Отпусти для опускания. "
const OLD:="Не хватит силы — штанга упадёт на грудь!"
const NEW:="При нехватке сил повтор не засчитывается."
const FAIL_TEXT:="Не хватило сил выжать штангу. Заверши подход или отдохни."
var g
var app
var checks:=0
var bad:=0
var frame:=0
var trace:Array=[]
var saves:Array=[]
var phase:=""
var expected_hint:=""
var weekly_before:Dictionary={}
func ck(ok:bool,reason:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<25:printerr("FAIL "+reason)
func isolated()->bool:
	var en:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var env:=OS.get_environment(en).replace("\\","/").simplify_path().trim_suffix("/")
	var data:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	return env.is_absolute_path() and env.get_file().begins_with("dvor-bench-hint-qa-") and data.begins_with(env+"/")
func _initialize()->void:call_deferred("run")
func ledger()->Array:
	return [g.records.duplicate(true),g.record_details.duplicate(true),g.record_history.duplicate(true),g.mastered.duplicate(),g.mastery.duplicate(),g.mastery_work_seconds.duplicate(),g.strength.duplicate(),g.endurance.duplicate(),g.growth.duplicate(),g.grip_strength,g.grip_endurance,g.explosive_power,g.economy.snapshot().duplicate(true),g.practice_circuit.weekly_snapshot()]
func unpaid()->bool:
	return g.reps==0 and g.best_hold==0.0 and g.set_record_before<0.0 and g.earned_work.max()==0.0 and g.earned_endurance.max()==0.0 and g.earned_growth.max()==0.0 and g.earned_grip==0.0 and g.earned_power==0.0
func vec3(v:Vector3)->Array:return [v.x,v.y,v.z]
func tick(n:int)->void:
	for i in n:
		g._physics_process(DT)
		frame+=1
		trace.append([phase,frame,g.station_id,g.exercise,g.mounted,g.dismounting,g.mount_blend,g.active,g.failed,g.bench_failed,g.height,g.velocity,g.sway,g.form,g.technique,g.reached_top,g.reps,g.hold_time,g.best_hold,g.mass,g.bench_weight,g.bench_stack.duplicate(),g.fatigue.duplicate(),g.grip_fatigue,g.power_fatigue,g.total_training,g.work.duplicate(),g.pending_work.duplicate(),g.pending_endurance.duplicate(),g.pending_growth.duplicate(),g.earned_work.duplicate(),g.earned_endurance.duplicate(),g.earned_growth.duplicate(),g.pending_grip,g.pending_power,g.earned_grip,g.earned_power,g.pending_mastery_seconds,g.set_record_before,g.set_record_after,g.records.duplicate(true),g.economy.balance,g.weekly_started_with_plan,g.weekly_scored_at_start,g.weekly_continuous_hold,g.practice_circuit.weekly_snapshot(),vec3(g.athlete.global_position),vec3(g.athlete.bar.global_position),g.athlete.bar.is_visible_in_tree(),g.message])
func key(k:Key,on:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=k;e.keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
	ck(Input.is_physical_key_pressed(k)==on,"Actual physical key state "+str(k))
func e_tap()->void:
	key(KEY_E,true);tick(1);key(KEY_E,false);tick(1)
func save_witness(label:String)->void:
	ck(g.save_game(),"Real private save "+label)
	var data:Dictionary=app.store.read_slot(0)
	ck(not data.is_empty() and int(data.get("height_cm",0))==178,"Read actual 178 cm slot "+label)
	# File timestamps and ambient climate are not bench authority. Record the
	# complete remaining persisted player profile, including nutrition/fitness.
	ck(data.has("saved_at") and data.has("yard_climate"),"Actual persisted timestamp and live climate "+label)
	ck(Weekly.clean_snapshot(data.get("weekly_program_v1",{}))==weekly_before and g.practice_circuit.weekly_view().done_sets==0 and g.practice_circuit.weekly_view().current.ex==6,"Actual chosen personal program persists zero paid sets "+label)
	data.erase("saved_at");data.erase("yard_climate")
	saves.append([label,data])
func fail_press(label:String,original:Array)->void:
	phase=label+":effort"
	var before_time:float=g.total_training
	var before_fatigue:float=g.max_fatigue()
	var entered_ratio:float=g.bench_limit()/maxf(g.demand(),1.0)
	ck(entered_ratio>0.28 and entered_ratio<0.97 and g.mounted and g.mass==80.0 and not g.failed and not g.active,"Actual low-force 80 kg exercise before Space")
	key(KEY_SPACE,true)
	var ticks:=0
	for i in 180:
		tick(1);ticks+=1
		if g.failed:break
	key(KEY_SPACE,false)
	g.refresh_hud()
	ck(ticks>1 and ticks<180 and g.active and g.failed and g.bench_failed and g.height>0.0 and not g.reached_top,"Genuine incomplete rising press reached the canonical strength-failure branch")
	ck(g.weekly_started_with_plan and not g.weekly_scored_at_start and g.practice_circuit.weekly_view().done_sets==0,"Actual failed effort belonged to the selected personal planned bench set, not a match")
	ck(g.status.is_visible_in_tree() and g.status.text==FAIL_TEXT and g.message==FAIL_TEXT,"Actual live HUD uses the real strength-failure text")
	ck(g.hint.is_visible_in_tree() and g.hint.text==expected_hint and g.output_state.text=="ОТКАЗ" and g.counter.text=="0 повт.","Actual mounted HUD shows correct hint, failure and zero reps")
	ck(g.athlete.bar.is_visible_in_tree() and Plates.matches(g.bench_stack,80.0) and g.station_id==2,"Real loaded bar still presented at reserved bench")
	ck(unpaid() and ledger()==original,"Failed effort changes neither paid progression nor real records/wallet")
	ck(g.total_training>before_time and g.max_fatigue()>before_fatigue,"Genuine failed exertion still costs time and fatigue")
	print("BENCH_HINT_REAL_FAILURE ",label," frames=",ticks," ratio=",entered_ratio," height=",g.height," reps=",g.reps," fatigue=",g.max_fatigue()," seconds=",g.total_training)
	save_witness(label+":failed")
func run()->void:
	if not isolated():printerr("Refusing nonprivate bench-hint data root ",OS.get_user_data_dir());quit(2);return
	var args:=OS.get_cmdline_user_args()
	if args.has("--hint-baseline")==args.has("--hint-candidate"):printerr("Exactly one baseline/candidate");quit(2);return
	expected_hint=PRE+(OLD if args.has("--hint-baseline") else NEW)
	ck(State.HINTS[6]==expected_hint,"Exact authored State.HINTS[6] variant")
	seed(42872)
	app=Main.instantiate()
	var folder:="user://bench_hint_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(folder,folder.path_join("unused.json"))
	var fixture:Dictionary={"nickname":"Жим QA","version":11,"height_cm":178,"yard_population":1,"meet_career_key":"career:bench-hint-qa","strength":[32.,30.,28.,30.,28.,30.],"endurance":[32.,42.,32.,32.,42.,26.],"fatigue":[0.,0.,0.,0.,0.,0.],"growth":[0.,0.,0.,0.,0.,0.],"bench_weight":20.,"bench_plates":[]}
	ck(app.store.write_slot(0,fixture)==OK,"Synthetic private real 178 cm novice profile")
	root.add_child(app);await process_frame;await app.start_slot(0,"Жим QA")
	g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"Real fresh Game session ready");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	for a:Dictionary in g.npc_crowd.agents:a.timer=10000.0
	ck(g.height_cm==178 and is_equal_approx(g.body_mass(),50.0) and g.strength==fixture.strength and g.endurance==fixture.endurance and g.athlete.anatomical_model.d7_ready(),"Verified actual height, body mass, novice stats and loaded D7 before any bench result")
	if bad:app.queue_free();await process_frame;quit(1);return
	# Real newly published personal program API, not direct marks injection.
	ck(g.practice_circuit.begin_custom_week([[Weekly.row(6,80.,1,2)],[Weekly.row(1,0.,1,1)],[Weekly.row(9,0.,2,1)]]),"Actual personal program selects two planned 80 kg bench sets")
	if bad:app.queue_free();await process_frame;quit(1);return
	weekly_before=g.practice_circuit.weekly_snapshot()
	ck(not weekly_before.is_empty() and g.practice_circuit.weekly_view().current.ex==6 and g.practice_circuit.weekly_view().current.kg==80. and g.practice_circuit.weekly_view().done_sets==0,"Actual planned row is 80 kg, target one rep, zero completed")
	# Synthetic start position only; actual E input and subsequent mounted
	# movement/effort are unmodified. Not a claim of autonomous approach.
	g.walk_pos=Stations.center(2)+Vector3.BACK*1.05
	g.athlete.position=g.walk_pos
	g.refresh_hud()
	ck(Stations.nearest(g.athlete.position)==2 and not g.all_occupied_stations().has(2),"Actual station two in reach and canonically free")
	phase="mount";e_tap();tick(60);g.refresh_hud()
	ck(g.mounted and g.exercise==6 and g.station_id==2 and g.mount_blend>=0.999 and g.athlete.bar.is_visible_in_tree(),"Real E mounted at the actual bench")
	ck(g.hint.is_visible_in_tree() and g.hint.text==expected_hint and g.output_state.text=="ПОДГОТОВКА","Actual visible pre-set bench hint")
	ck(g.mass==20.0 and g.bench_stack.is_empty(),"Fixture starts with actual bare 20 kg bar")
	# Existing real plate selector/controller, no fabricated loaded mark.
	g.bench_plate_select.select(Plates.VALUES.find(30.0))
	g.edit_bench_plates(1);g.refresh_hud()
	ck(g.mass==80.0 and g.bench_stack==[30.0] and Plates.matches(g.bench_stack,g.mass),"Actual plate edit selects one real 30 kg pair")
	var original:=ledger()
	save_witness("loaded")
	fail_press("finish",original)
	phase="finish:action"
	ck(g.finish_attempt.is_visible_in_tree() and not g.finish_attempt.disabled,"Actual Finish action available")
	g.finish_attempt.pressed.emit();g.refresh_hud()
	ck(g.mounted and not g.active and not g.failed and not g.bench_failed and g.height==0.0 and g.reps==0,"Existing Finish action resets canonical attempt without exiting")
	ck(g.status.text=="Нет чистых повторов / удержания 2 с — только усталость." and ledger()==original and unpaid(),"Actual result remains no clean rep or paid credit")
	tick(40)
	save_witness("finish:reset")
	fail_press("direct_e",original)
	phase="exit:e";e_tap();tick(65);g.refresh_hud()
	ck(not g.mounted and not g.dismounting and g.station_id==-1 and not g.active and not g.failed and not g.bench_failed,"Actual E releases station and clears failed attempt")
	ck(ledger()==original and unpaid() and not g.hint.visible and g.bench_weight==80.0 and Plates.matches(g.bench_stack,80.0),"Actual E leaves no paid result, no stale hint and exact plate load")
	save_witness("direct_e:released")
	var serialized:=JSON.stringify({"trace":trace,"saves":saves},"",true,true)
	var output:=FileAccess.open("user://bench-hint-authority.json",FileAccess.WRITE)
	ck(output!=null,"Private actual authority trace artifact")
	if output!=null:output.store_string(serialized);output.close()
	print("BENCH_HINT_AUTHORITY trace_frames=",trace.size()," saves=",saves.size()," sha256=",serialized.sha256_text())
	print("BENCH_HINT_ACTUAL checks=",checks," failures=",bad," height_cm=",g.height_cm," body_kg=",g.body_mass()," loaded_kg=",g.bench_weight," variant=",("old" if args.has("--hint-baseline") else "new"))
	print("BENCH_HINT_RENDER_SCOPE actual headless Game nodes; no native frame or new animation claim")
	app.queue_free();await process_frame;quit(1 if bad else 0)
