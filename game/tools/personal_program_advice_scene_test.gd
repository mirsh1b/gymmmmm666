extends SceneTree
## Actual ordinary E/F/Space PBs, read-only advice job and explicit existing
## personal-program start. No direct record, body, fatigue, or credit writes.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Circuit=preload("res://core/practice_circuit.gd")
const Rows=preload("res://core/personal_training_program.gd")
const Advice=preload("res://core/personal_program_advice.gd")
const Pace=preload("res://core/auto_pacing.gd")
const Layout=preload("res://station_layout.gd")
const DT:=1.0/60.0
const KEY_FIELD="weekly_program_v1"
var checks:=0
var bad:=0
var app:Node
var g:Node

func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",what)
	return ok

func safe_profile()->bool:
	var p:=OS.get_user_data_dir().replace("\\","/")
	var home:=OS.get_environment("XDG_DATA_HOME").replace("\\","/")
	var data:=OS.get_environment("APPDATA").replace("\\","/")
	return p.get_file().begins_with("DvorAudit_") or (not home.is_empty() and home.get_file().begins_with("dvor-weekly-qa") and p.begins_with(home+"/")) or (not data.is_empty() and data.get_file().begins_with("dvor-weekly-qa") and p.begins_with(data+"/"))

func spin(n:int=5)->void:
	for i in range(n):await process_frame
func disable_game()->void:
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events();g._physics_process(DT)
func tap(code:Key)->void:key(code,true);key(code,false)
func frames(n:int)->void:
	for i in range(n):g._physics_process(DT)
func recover()->void:
	g.resting=true
	for i in range(500):
		g.recover_step(.2)
		if not g.resting:break
func fixture_position(p:Vector3)->void:
	# Explicit test starting position, not a feature or a traversal claim.
	g.walk_pos=p;g.athlete.position=p;g.refresh_hud()
func mount(ex:int)->bool:
	if g.mounted or g.active:return false
	recover()
	if ex==1:
		var p:Vector3=Layout.FLOOR_POINTS[1]
		if not g.floor_training_safe(p):
			for mat in Layout.FLOOR_POINTS:
				if g.floor_training_safe(mat):p=mat;break
		if not g.floor_training_safe(p):return false
		fixture_position(p);tap(KEY_F)
	else:
		var sid:=-1
		for i in range(Layout.TYPES.size()):
			if Layout.station_type(i)==Layout.family(ex) and not g.all_occupied_stations().has(i) and not g.npc_crowd.meet_lane_reserved(i):sid=i;break
		if sid<0:return false
		fixture_position(Layout.center(sid)+Vector3(0,0,1.05));tap(KEY_E)
	frames(100)
	return g.mounted and g.exercise==ex and g.mount_blend>=1.0
func finish()->void:
	if g.mounted:tap(KEY_E);frames(100)
	g.refresh_hud()
func hang(seconds:float)->bool:
	tap(KEY_SPACE)
	for i in range(900):
		if g.best_hold>=seconds or not g.mounted or g.failed:break
		g._physics_process(DT)
	return g.mounted and g.active and not g.failed and g.best_hold>=seconds
func pushups(target:int)->bool:
	var held:=false
	for i in range(2000):
		if not g.mounted or g.failed or g.reps>=target:break
		var effort:bool=not g.reached_top
		if effort!=held:key(KEY_SPACE,effort);held=effort
		else:g._physics_process(DT)
		if effort and g.sway>.28 and g.control_cooldown<=0.0:tap(KEY_SHIFT)
	if held:key(KEY_SPACE,false)
	return g.mounted and g.active and not g.failed and g.reps==target

func athlete_digest()->String:
	return JSON.stringify([Pace.snapshot(g),g.records,g.record_details,g.record_history,g.progress_history,g.physique,g.composition_v1,g.growth,g.recent_dose,g.recent_grip,g.recent_power,g.total_training,g.nutrition.status(),g.economy.snapshot(),g.deaths,g.exercise,g.mass,g.grip,g.station_id,g.walk_pos,g.athlete.position,g.mounted,g.active,g.dismounting,g.resting,g.reps,g.best_hold,g.weekly_continuous_hold,g.sport_meet.meet.snapshot(),g.npc_crowd.occupied(),g.public_player_profile()],"",true,true).sha256_text()
func digest()->String:
	return JSON.stringify([athlete_digest(),g.practice_circuit.weekly_snapshot(),g.practice_circuit.selected,g.practice_circuit.completed,g.practice_circuit.auto_view(),g.autosave_clock],"",true,true).sha256_text()
func disk_hashes()->Dictionary:
	var path:String=app.store.path_for(g.slot_index)
	var hashes:Dictionary={}
	for suffix in ["",".bak",".tmp"]:
		var p:String=path+str(suffix)
		hashes[suffix]=FileAccess.get_sha256(p) if FileAccess.file_exists(p) else "absent"
	return hashes
func ordinary_disk()->Dictionary:
	var data:Dictionary=app.store.read_slot(g.slot_index)
	data.erase(KEY_FIELD);data.erase("saved_at");data.erase("yard_climate")
	return data
func start_job(preset:String)->Advice:
	return g.practice_circuit.weekly_advice_start(preset) as Advice

func step_job(job:Advice,before:String,files:Dictionary)->Dictionary:
	var prior:=0
	var n:=0
	for i in range(36):
		if job.view().done:break
		# One explicit observer step per caller frame. Physics is disabled.
		job.step();n+=1
		if not ck(job.forecasts.size()-prior<=1 and job.view().rows_ready<=job.view().rows_total,"At most one new candidate forecast per caller frame"):return {}
		prior=job.forecasts.size()
		await process_frame
		if not ck(digest()==before and disk_hashes()==files,"Each actual preview frame leaves all game authority and save bytes unchanged"):return {}
	var result:=job.view()
	if not ck(n>=result.rows_total and n<=2*result.rows_total and result.done and result.valid and result.rows_ready==result.rows_total and result.days.size()==3 and not Rows.clean_days(result.days).is_empty(),"Exact complete bounded 3-day preview"):return {}
	return result

# JSON numbers are parsed as float, while live exercise/grip IDs are
# ints. Array equality is type-sensitive in Godot. Compare every exact
# numeric value after type normalization, not rounded/tolerant values.
func same_history_numbers(a:Variant,b:Variant)->bool:
	if not a is Array or not b is Array or a.size()!=b.size():return false
	for i in range(a.size()):
		if not a[i] is Array or not b[i] is Array or a[i].size()!=5 or b[i].size()!=5:return false
		for j in range(5):
			var x:Variant=a[i][j];var y:Variant=b[i][j]
			if not (x is int or x is float) or not (y is int or y is float):return false
			if not is_finite(float(x)) or not is_finite(float(y)) or float(x)<0.0 or float(x)>1e9 or float(x)!=float(y):return false
			if j==1 or j==3:
				var hi:int=33 if j==1 else 2
				if float(x)<0.0 or float(x)>float(hi) or float(x)!=floorf(float(x)):return false
	return true

func history_types(rows:Variant)->Array:
	var out:Array=[]
	if not rows is Array:return out
	for row in rows:
		if row is Array:
			var types:Array=[]
			for value in row:types.append(typeof(value))
			out.append(types)
	return out

func actual_history_value(ex:int)->Dictionary:
	for i in range(g.record_history.size()-1,-1,-1):
		var row:Array=g.record_history[i]
		if int(row[1])==ex and float(row[2])==0.0 and int(row[3])==0:
			return {"stamp":float(row[0]),"value":float(row[4])}
	return {}

func run()->void:
	if not safe_profile():printerr("Refusing nonprivate user-data root ",OS.get_user_data_dir());quit(2);return
	var standalone:=Circuit.new()
	ck(not standalone.weekly_advice_available() and standalone.weekly_advice_start("balanced")==null,"Standalone journal owner cannot invent a Game snapshot")
	seed(42872)
	var folder:="user://weekly_advice_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app=Startup.new();app.store=Slots.new(folder,folder.path_join("unused.json"))
	var fixture:Dictionary={"nickname":"Совет","height_cm":178,"yard_population":30,"strength":[200.,200.,200.,200.,200.,200.],"endurance":[180.,180.,180.,180.,180.,180.],"grip_strength":320.,"grip_endurance":220.,"explosive_power":110.}
	if not ck(app.store.write_slot(0,fixture)==OK,"Private starting career contains no fabricated records"):quit(1);return
	root.add_child(app);await spin();await app.start_slot(0);g=app.game
	if not ck(is_instance_valid(g) and g.session_ready and g.records.is_empty() and g.record_history.is_empty(),"Actual fresh Game has no earned records"):quit(1);return
	disable_game();await spin()
	ck(g.practice_circuit.weekly_advice_available() and g.practice_circuit.weekly_view().phase=="none" and not g.practice_circuit.auto_view().active,"Actual Game binds advice only; no automatic plan")
	var fresh_before:=digest();var fresh_files:=disk_hashes()
	ck(start_job("unknown")==null and digest()==fresh_before and disk_hashes()==fresh_files,"Invalid preset fails closed")
	var trial:Advice=start_job("balanced")
	if not ck(is_instance_valid(trial),"Explicit fresh-profile preview without history"):quit(1);return
	trial.step()
	ck(trial.days[0][0].target==2 and trial.days[0][0].sets==1 and trial.notes[0][0].evidence=="trial","No-history hang starts at exact minimum, not a guessed record")
	trial=null
	ck(digest()==fresh_before and disk_hashes()==fresh_files and g.practice_circuit.weekly_snapshot().is_empty(),"Discarding an unfinished preview leaves no plan or save write")
	ck(g.practice_circuit.begin("starter"),"Existing ordinary quick circuit starts")
	var quick_before:=digest()
	ck(start_job("balanced")==null and g.create_weekly_advice("balanced")==null and digest()==quick_before,"Advice cannot replace an active quick circuit")
	g.practice_circuit.cancel()
	if not ck(mount(9) and start_job("balanced")==null,"Actual E mount; advice blocked while on apparatus"):quit(1);return
	if not ck(hang(8.25) and g.weekly_continuous_hold==8.0 and g.best_hold>=8.25,"Actual ordinary Space gives four contiguous credit chunks, separate raw PB"):quit(1);return
	var real_hold:float=g.best_hold
	finish()
	if not ck(not g.mounted and not g.active and g.records.get("9:0",0.)==real_hold,"Ordinary E settlement saves actual hang PB"):quit(1);return
	if not ck(mount(1) and pushups(5),"Actual ordinary F and Space drive five clean push-ups"):quit(1);return
	finish()
	if not ck(not g.mounted and not g.active and g.records.get("1:0",0.)==5,"Ordinary E settlement saves actual five-rep PB"):quit(1);return
	var history_hold:=actual_history_value(9);var history_push:=actual_history_value(1)
	var earned:Dictionary=app.store.read_slot(0)
	var history_matches:=same_history_numbers(earned.get("record_history",[]),g.record_history)
	var hold_ok:bool=not history_hold.is_empty() and history_hold.value==snappedf(real_hold,.01)
	var push_ok:bool=not history_push.is_empty() and history_push.value==5.0
	var records_ok:bool=earned.get("records",{})==g.records
	var no_plan:bool=not earned.has(KEY_FIELD)
	print("ADVICE_EARNED_OBSERVED raw_hold=",real_hold," snapped_hold=",snappedf(real_hold,.01)," derived=",JSON.stringify([history_hold,history_push],"",true,true)," disk_records=",JSON.stringify(earned.get("records",{}),"",true,true)," live_records=",JSON.stringify(g.records,"",true,true)," disk_history=",JSON.stringify(earned.get("record_history",[]),"",true,true)," live_history=",JSON.stringify(g.record_history,"",true,true)," disk_types=",history_types(earned.get("record_history",[]))," live_types=",history_types(g.record_history)," strict_variant_history=",earned.get("record_history",[])==g.record_history," exact_numeric_history=",history_matches," hold_ok=",hold_ok," push_ok=",push_ok," records_ok=",records_ok," no_plan=",no_plan)
	if not ck(hold_ok and push_ok and records_ok and history_matches and no_plan,"Actual canonical PB events and exact numeric persistent history, no previously chosen personal plan"):quit(1);return
	ck(not (earned.get("record_history",[])==g.record_history) and history_matches,"Real JSON number type conversion, every persisted numeric value exactly equal")
	# The comparator is not an approximation or schema bypass. Independent
	# malformed and numerically changed copies of real history must fail.
	var different_category:Array=earned.record_history.duplicate(true)
	different_category[0][1]=float(different_category[0][1])+.5
	ck(not same_history_numbers(different_category,g.record_history),"Fractional exercise ID rejected by exact cross-JSON comparator")
	var different_value:Array=earned.record_history.duplicate(true)
	different_value[0][4]=float(different_value[0][4])+.01
	ck(not same_history_numbers(different_value,g.record_history),"Even a changed 0.01 real record value is not equal")
	var different_shape:Array=earned.record_history.duplicate(true)
	different_shape[0].pop_back()
	ck(not same_history_numbers(different_shape,g.record_history),"Changed five-field history shape rejected")
	print("ADVICE_EARNED_PB hang=",real_hold," push=",g.records["1:0"]," history=",JSON.stringify([history_hold,history_push])," productive_seconds=",g.total_training)
	# Open actual ordinary diary, then invoke its bound backend explicitly.
	tap(KEY_J)
	if not ck(g.record_book.visible and g.record_book.practice_circuit==g.practice_circuit,"Actual diary receives the sole bound Game circuit"):quit(1);return
	# Settle the already earned ordinary data once before the byte-identical preview baseline.
	# E dismount plus J may have applied real passive recovery since Finish saved.
	if not ck(g.save_game(),"Explicit existing ordinary save establishes post-recovery baseline"):quit(1);return
	var before:=digest();var files:=disk_hashes();var ordinary_before:=ordinary_disk()
	var preview:Advice=g.record_book.practice_circuit.weekly_advice_start("balanced") as Advice
	if not ck(is_instance_valid(preview) and preview.view().days.is_empty() and not preview.view().done,"Explicit diary backend returns disposable incomplete job, not saved plan"):quit(1);return
	var result:=await step_job(preview,before,files)
	if result.is_empty():quit(1);return
	var marks:=0
	for d in range(result.days.size()):
		for i in range(result.days[d].size()):
			var row:Dictionary=result.days[d][i];var note:Dictionary=result.notes[d][i]
			ck(Rows.valid_row(row) and row.ex==note.ex and row.kg==note.kg and row.grip==note.grip,"Each recommendation uses an actual legal physical exercise/load/target")
			if note.evidence=="pb":
				marks+=1
				var pb:float=float(g.records.get(Advice.key(int(row.ex),float(row.kg),int(row.grip)),0.0))
				var h:Dictionary=history_hold if int(row.ex)==9 else history_push
				ck(note.pb==pb and pb>0.0 and note.event_value==h.value and absf(float(note.productive_seconds_since_pb)-maxf(0.0,g.total_training-float(h.stamp)))<.000001,"Evidence refers to exact actual career PB/time, not wall time")
			else:
				ck(note.evidence=="trial" and row.sets==1 and row.target==Rows.target_limits(int(row.ex)).min,"Unobserved exercises keep conservative minimum trial prescription")
	if not ck(marks==4 and result.days[0][0].target==4 and result.days[0][1].target==3 and result.notes[0][0].raw_timed_pb and result.notes[0][1].raw_timed_pb==false,"Actual hang PB yields four proposed even seconds; five clean push-ups yield three, not max"):quit(1);return
	print("ADVICE_REAL_PRESCRIPTION pb_rows=",marks," hang_target=",result.days[0][0].target," push_target=",result.days[0][1].target," rows=",result.rows_total," digest=",before)
	var raw_days:Array=result.days.duplicate(true)
	result.days[0][0].target=120;result.notes[0][0].pb=9999.
	ck(preview.view().days==raw_days and preview.view().notes[0][0].pb==real_hold,"Caller edits cannot mutate real job snapshot")
	ck(digest()==before and disk_hashes()==files and ordinary_disk()==ordinary_before and g.practice_circuit.weekly_view().phase=="none","Completion and unsaved draft copy leave actual athlete/records/wallet/energy and all save bytes identical")
	# Keep a separate incomplete job alive before the plan is chosen. It
	# has no callback or save authority even if a stale caller steps it.
	var pending:Advice=start_job("street")
	if not ck(is_instance_valid(pending) and not pending.view().done and digest()==before and disk_hashes()==files,"Another unaccepted job still cannot modify career"):quit(1);return
	# Existing explicit custom Start is the ONLY path that persists a plan.
	var old_athlete:=athlete_digest()
	if not ck(g.practice_circuit.begin_custom_week(raw_days) and g.practice_circuit.weekly_view().phase=="active" and g.practice_circuit.weekly_view().done_sets==0,"Explicit existing custom Start accepts an editable legal preview"):quit(1);return
	var saved:Dictionary=app.store.read_slot(0)
	var plan:Dictionary=g.practice_circuit.weekly_snapshot()
	ck(plan.days==raw_days and Rows.clean_snapshot(saved[KEY_FIELD])==plan and ordinary_disk()==ordinary_before and athlete_digest()==old_athlete,"Only established program key changes; exact earned career/statistics not changed")
	var active_before:=digest();var active_files:=disk_hashes()
	ck(start_job("street")==null and start_job("balanced")==null and g.create_weekly_advice("balanced")==null,"Active program cannot be replaced by another advice preview")
	preview.step();pending.step();raw_days[0][0].target=2
	ck(digest()==active_before and disk_hashes()==active_files and g.practice_circuit.weekly_snapshot()==plan,"Stale job and mutable draft have zero authority over active saved plan")
	await g.leave_to_menu();await spin();await app.start_slot(0);g=app.game
	if not ck(is_instance_valid(g) and g.session_ready,"Actual menu reload"):quit(1);return
	disable_game();await spin()
	ck(g.records==earned.records and same_history_numbers(g.record_history,earned.record_history) and g.practice_circuit.weekly_snapshot()==plan and start_job("balanced")==null and not g.practice_circuit.auto_view().active,"Real record history and chosen program persist; advice remains unavailable for active program")
	ck(g.practice_circuit.cancel_week(),"Only existing explicit cancel clears selected plan")
	var reloaded:Advice=start_job("balanced")
	ck(is_instance_valid(reloaded) and reloaded.current_records==g.records,"After explicit cancel new preview sees actual restored PBs")
	print("PERSONAL_PROGRAM_ADVICE_SCENE ",checks," checks, ",bad," failures")
	app.queue_free();await process_frame;quit(1 if bad else 0)
