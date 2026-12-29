extends SceneTree
## Actual ordinary player movement/effort branches driven by opt-in program.
## Never writes player position, reps, credited ledger, fatigue or score.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Athlete=preload("res://athlete.gd")
const PerfPolicy=preload("res://performance.gd")
const Pace=preload("res://core/auto_pacing.gd")
const DT:=1.0/60.0
const KEY_FIELD="weekly_program_v1"
var checks:=0
var bad:=0
var frames:=0
var moved:=0.0
var peak_speed:=0.0
var saw_mount:=false
var saw_active:=false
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
func r(ex:int,kg:float,target:int,sets:int=1)->Dictionary:return {"ex":ex,"kg":kg,"grip":0,"target":target,"sets":sets}
func view()->Dictionary:return g.practice_circuit.auto_view()
func weekly()->Dictionary:return g.practice_circuit.weekly_view()
func count()->int:return int(weekly().done_sets)
func saved_count()->int:
	var data:Dictionary=app.store.read_slot(g.slot_index)
	if not data.has(KEY_FIELD):return -1
	var n:=0
	for day in data[KEY_FIELD].marks:
		for row in day:n+=row.size()
	return n
func set_manual_key(code:Key,down:bool)->void:
	var event:=InputEventKey.new();event.physical_keycode=code;event.keycode=code;event.pressed=down
	Input.parse_input_event(event);Input.flush_buffered_events()
func frame()->void:
	var before:Vector3=g.athlete.position
	var before_mount:bool=g.mounted
	var prior:=count()
	g._physics_process(DT)
	frames+=1
	# Same real residents/occupancy authority as Game._process; isolate
	# spontaneous invitations and unrelated weather/autosave here.
	if frames%12==0:
		var humans:Array=g.remote_occupied_stations()
		if g.mounted and g.station_id>=0:humans.append(g.station_id)
		g.npc_crowd.step(.2,humans)
		g.sport_meet.tick(.2)
	if not before_mount and not g.mounted:
		moved+=before.distance_to(g.athlete.position)
		peak_speed=maxf(peak_speed,float(g.net_walk_speed))
		if g.station_id!=-1 or g.active:ck(false,"Unnecessary apparatus reservation or effort before canonical mount")
	if g.mounted:saw_mount=true
	if g.active:saw_active=true
	if count()<prior or count()>prior+1:ck(false,"Actual settlement cannot add multiple or remove marks")
func key(code:Key,down:bool)->void:set_manual_key(code,down);frame()
func tap(code:Key)->void:key(code,true);key(code,false)
func disable_game()->void:
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
func wait_for_phase(expected:String,limit:int)->bool:
	for i in range(limit):
		if view().phase==expected:return true
		if not view().active:return false
		frame()
	return false
func wait_until_active(limit:int)->bool:
	for i in range(limit):
		if g.active:return true
		if not view().active:return false
		frame()
	return false
func wait_until_mounted(limit:int)->bool:
	for i in range(limit):
		if g.mounted and not g.active:return true
		if not view().active:return false
		frame()
	return false

func matched_ledger()->bool:
	var disk:Dictionary=app.store.read_slot(g.slot_index)
	if not disk.has(KEY_FIELD):return false
	var memory:Dictionary=g.practice_circuit.weekly_snapshot()
	# JSON may parse integral dynamic numbers as floats; compare the exact
	# canonical cleaned disk ledger against the live canonical snapshot.
	var cleaned:Dictionary=preload("res://core/personal_training_program.gd").clean_snapshot(disk[KEY_FIELD])
	if cleaned.is_empty():return false
	var saved_hash:String=JSON.stringify(cleaned.marks,"",true,true).sha256_text()
	var active_hash:String=JSON.stringify(memory.marks,"",true,true).sha256_text()
	print("AUTOMATIC_LEDGER disk=",saved_hash," memory=",active_hash," marks=",count())
	return saved_hash==active_hash and memory==cleaned and saved_count()==count()

func finish_day(limit:int)->bool:
	for i in range(limit):
		if not view().active:break
		frame()
	print("AUTOMATIC_DAY phase=",view()," marks=",count()," frames=",frames," moved=",moved," peak_speed=",peak_speed)
	return view().phase=="done" and not view().active

func open_recovery_fixture(data:Dictionary)->bool:
	if is_instance_valid(g):
		await g.leave_to_menu();await spin()
	if not ck(app.store.write_slot(1,data)==OK,"Private explicit recovery fixture written"):return false
	await app.start_slot(1);g=app.game
	if not ck(is_instance_valid(g) and g.session_ready and g.slot_index==1,"Actual private recovery career loaded"):return false
	# Disable ordinary ticks immediately after the real synchronous Game ready;
	# settle only UI/frames afterwards, so no incidental pre-witness recovery.
	disable_game();await spin()
	return true

func recovery_boundary(base:Dictionary,grip:float,action:String,hard_possible:bool)->bool:
	var sample:Dictionary=base.duplicate(true)
	sample.nickname="Проверка хвата";sample.growth=[1.,1.,1.,1.,1.,1.]
	sample.grip_strength=grip;sample.grip_endurance=220.;sample.grip_fatigue=0.;sample.power_fatigue=0.;sample.fatigue=[0.,0.,0.,0.,0.,0.]
	if not (await open_recovery_fixture(sample)):return false
	var load:float=preload("res://training_balance.gd").exercise_grip_load(9,0.,g.body_mass(),0,0.,false,0.)
	var ratio:=PerfPolicy.grip_ratio(g.grip_strength,g.grip_fatigue,load)
	if not ck(g.body_mass()==100. and g.grip_strength==grip and g.grip_endurance==220. and g.grip_fatigue==0. and load==100.,"Actual fresh canonical 100 kg body and exact grip boundary"):return false
	if not ck(g.practice_circuit.begin_custom_week([[r(9,0,6)],[r(1,0,1)],[r(9,0,2)]]),"Actual six-second plan for boundary"):return false
	var d:Dictionary=Pace.rest_decision(Pace.snapshot(g),weekly().current)
	print("AUTOMATIC_REAL_RECOVERY_BOUNDARY body=",g.body_mass()," grip=",g.grip_strength," fatigue=",g.grip_fatigue," load=",load," ratio=",ratio," action=",d.action," forecast=",d.forecast)
	if not ck(d.action==action and bool(d.forecast.hard_possible)==hard_possible,"Canonical fully-rested boundary matches actual forecast"):return false
	if action=="blocked":
		var pos:Vector3=g.athlete.position;var records:Dictionary=g.records.duplicate(true);var cash:int=g.economy.balance
		if not ck(g.practice_circuit.auto_start() and wait_for_phase("blocked",60),"Actual auto executor refuses impossible full hold"):return false
		if not ck(not g.mounted and not g.active and g.station_id==-1 and g.athlete.position.distance_to(pos)<.001 and count()==0 and saved_count()==0 and g.records==records and g.economy.balance==cash,"No motion, apparatus reserve, mark, record or reward for blocked boundary"):return false
	return true

func run()->void:
	if not safe_profile():printerr("Refusing nonprivate user-data root ",OS.get_user_data_dir());quit(2);return
	seed(42872)
	var folder:="user://weekly_auto_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app=Startup.new();app.store=Slots.new(folder,folder.path_join("unused.json"))
	var fixture:Dictionary={"nickname":"Спортсмен","height_cm":178,"yard_population":30,"strength":[200.,200.,200.,200.,200.,200.],"endurance":[180.,180.,180.,180.,180.,180.],"grip_strength":320.,"grip_endurance":220.,"explosive_power":110.}
	if not ck(app.store.write_slot(0,fixture)==OK,"Synthetic private real career fixture"):quit(1);return
	root.add_child(app);await spin();await app.start_slot(0);await spin()
	g=app.game
	if not ck(is_instance_valid(g) and g.session_ready and g.npc_crowd.profiles.size()==30,"Actual game and all30 residents"):quit(1);return
	disable_game()
	var money:int=g.economy.balance
	ck(view().phase=="idle" and not view().active and not g.practice_circuit.auto_start(),"Default inactive, no automatic plan")
	ck(g.practice_circuit.begin_custom_week([[r(9,0,2),r(1,0,1)],[r(22,25,1),r(1,0,3)],[r(9,0,2)]]) and saved_count()==0,"Exact durable opt-in schedule")
	tap(KEY_J)
	if not ck(g.record_book.visible and g.practice_circuit.auto_start() and view().phase=="queued","Actual journal opt-in queues without moving"):quit(1);return
	var open_position:Vector3=g.athlete.position
	for i in range(60):frame()
	ck(g.record_book.visible and view().elapsed==0. and g.athlete.position==open_position and count()==0,"No simulation auto advancement inside journal")
	tap(KEY_J)
	if not ck(not g.record_book.visible and wait_for_phase("approach",1200),"Actual route chooses a reachable free location from present position"):quit(1);return
	# Real human navigation overrides the optional route before the frame.
	var prev:=count()
	tap(KEY_W)
	ck(not view().active and view().phase=="stopped" and count()==prev,"Actual W immediately cancels route and gives manual control")
	if not ck(g.practice_circuit.auto_start() and wait_until_mounted(60*150),"Explicit restart physically arrives and enters genuine E mount"):quit(1);return
	g.practice_circuit.auto_stop()
	ck(not view().active and g.mounted and not g.active and count()==0,"Explicit Stop immediately after mount never starts or settles an approach")
	tap(KEY_E)
	for i in range(65):frame()
	ck(not g.mounted and count()==0 and saved_count()==0,"Ordinary manual exit after pre-effort stop grants nothing")
	if not ck(g.practice_circuit.auto_start() and wait_until_active(60*150),"Explicit restart arrives, canonical E mount and actual Space effort"):quit(1);return
	ck(g.mounted and g.exercise==9 and g.mass==0. and g.active and count()==0 and saw_mount and saw_active,"Actual selected exercise started; no premature mark")
	# Manual takeover is not a forced Finish and does not invent a clean set.
	tap(KEY_W)
	ck(not view().active and g.mounted and g.active and count()==0,"Actual input mid-set leaves current ordinary approach under player control")
	tap(KEY_E)
	for i in range(65):frame()
	ck(not g.mounted and count()==0 and saved_count()==0,"Real short manually finished attempt remains uncredited")
	if not ck(g.practice_circuit.auto_start() and finish_day(60*240),"Actual automated hang plus floor push-up finish one A session"):quit(1);return
	ck(weekly().phase=="between" and count()==2 and saved_count()==2 and not g.mounted and not g.dismounting and matched_ledger(),"Exact two genuine approaches, no automatic next session")
	ck(g.records.get("9:0",0.)>=2. and g.records.get("1:0",0.)==1. and g.practice_circuit.weekly_snapshot().marks[0]==[[2.],[1]] and g.economy.balance==money and peak_speed<=Athlete.WALK_SPEED+.1 and moved>1.,"Real exact requested two credited seconds and one push-up, no extra repetition or currency")
	ck(g.practice_circuit.begin_next_session() and g.practice_circuit.auto_start(),"Explicit next session starts")
	if not ck(finish_day(60*300),"Actual route to hall, real 25kg squat and later three push-ups on same athlete"):quit(1);return
	ck(weekly().phase=="between" and count()==4 and saved_count()==4 and g.records.get("22:50",0.)==1. and g.records.get("1:0",0.)==3. and g.practice_circuit.weekly_snapshot().marks[1]==[[1],[3]] and g.economy.balance==money and matched_ledger(),"Exact one physically loaded squat and three actual push-ups; same athlete was previously deliberately stopped at one despite reserve")
	var before:Dictionary=g.records.duplicate(true)
	await g.leave_to_menu();await spin();await app.start_slot(0);await spin()
	g=app.game
	if not ck(is_instance_valid(g) and g.session_ready,"Actual menu reload"):quit(1);return
	disable_game()
	ck(view().phase=="idle" and not view().active and count()==4 and g.records==before and g.economy.balance==money,"Automation is ephemeral; actual program results persisted")
	# Deliberate adverse synthetic grip-strength fixture applied only after
	# one real, ordinary credited two-second hold. No credit/phase injection.
	ck(g.practice_circuit.cancel_week() and g.practice_circuit.begin_custom_week([[r(9,0,6)],[r(1,0,1)],[r(9,0,2)]]) and g.practice_circuit.auto_start(),"Start imminent grip-loss negative witness")
	if not ck(wait_until_active(60*150),"Genuine auto route and E mount for grip-risk witness"):quit(1);return
	for i in range(600):
		if not view().active or g.weekly_continuous_hold>=2.:break
		frame()
	if not ck(view().active and g.mounted and g.active and g.exercise==9 and g.weekly_continuous_hold==2. and count()==0,"Actual partial credited hold before prescribed six seconds"):quit(1);return
	var original_grip:float=g.grip_strength
	var before_deaths:int=g.deaths
	g.grip_strength=1.0
	# Even the exact current ordinary grip load already exceeds all
	# remaining available grip; one canonical next grip tick cannot improve it.
	ck(PerfPolicy.grip_ratio(g.grip_strength,g.grip_fatigue,g.grip_load())<1.,"Adverse strength fixture independently proves actual next-frame grip insufficiency")
	frame()
	ck(view().phase=="blocked" and not view().active and g.dismounting and not g.active and g.slip_time<=0. and g.deaths==before_deaths and count()==0,"Managed imminent grip risk performs exactly one ordinary E exit, no slip or false planned credit")
	var partial:Dictionary=g.records.duplicate(true)
	var ordinary_after:String=JSON.stringify([g.strength,g.endurance,g.growth,g.mastery,g.grip_strength,g.grip_endurance,g.explosive_power,g.nutrition.status(),g.economy.snapshot(),g.records], "",true,true).sha256_text()
	for i in range(65):frame()
	ck(not g.mounted and not g.dismounting and g.records==partial and count()==0 and saved_count()==0 and g.economy.balance==money,"Real partial ordinary finish persists, no extra planner credit")
	ck(JSON.stringify([g.strength,g.endurance,g.growth,g.mastery,g.grip_strength,g.grip_endurance,g.explosive_power,g.nutrition.status(),g.economy.snapshot(),g.records], "",true,true).sha256_text()==ordinary_after,"Ordinary dismount has no duplicate paid adaptation")
	g.grip_strength=maxf(g.grip_strength,original_grip)
	g.save_game()
	# Distinct real earlier failure: deliberately weaken the synthetic
	# athlete during the ordinary mount, before a managed effort exists.
	# Let the original mounted-idle grip controller, not an injected flag,
	# produce the genuine slip. The runner must never retry or credit it.
	ck(g.practice_circuit.auto_start(),"Restart explicit same unmet target for mount-failure control")
	if not ck(wait_until_mounted(60*150) and not g.active,"Actual ordinary E mount before effort"):quit(1);return
	var actual_before_failure:Dictionary=g.records.duplicate(true)
	var grip_at_mount:float=g.grip_strength
	g.grip_strength=1.0
	var saw_slip:=false
	for i in range(240):
		frame()
		if g.slip_time>0.0:saw_slip=true
		if saw_slip and not view().active:break
	ck(saw_slip and view().phase=="blocked" and not view().active and not view().error.is_empty() and count()==0 and saved_count()==0 and g.records==actual_before_failure and g.economy.balance==money,"Genuine original early grip slip stops auto and preserves exact unmet target; no hidden retry")
	g.grip_strength=maxf(g.grip_strength,grip_at_mount)
	for i in range(100):frame()
	ck(not g.mounted and not view().active and count()==0,"No automatic remount after actual earlier failure")
	g.save_game()
	ck(g.practice_circuit.cancel_week() and g.practice_circuit.begin_custom_week([[r(7,0,1)],[r(1,0,1)],[r(9,0,2)]]) and g.practice_circuit.auto_start(),"Explicit unsupported technique test")
	var position:Vector3=g.athlete.position
	for i in range(60):
		if not view().active:break
		frame()
	ck(view().phase=="blocked" and not view().error.is_empty() and g.athlete.position==position and count()==0 and not g.mounted and not g.active,"Unsupported automatic exercise explicitly stops, no fake effort or mark")
	# Fresh private exhausted fixture: actual ordinary recovery, not an
	# injected per-frame fatigue mutation. Grip fatigue is loaded from disk.
	# Legacy strength200 without growth migrates to a 100 kg athlete.
	# Preserve that real body explicitly. Grip100 rested ratio==1, not a
	# viable 6-second hold because normal grip fatigue immediately lowers it.
	if not (await recovery_boundary(fixture,100.,"blocked",true)):quit(1);return
	if not (await recovery_boundary(fixture,99.,"blocked",false)):quit(1);return
	if not (await recovery_boundary(fixture,160.,"begin",true)):quit(1);return
	var tired:Dictionary=fixture.duplicate(true)
	tired.nickname="Восстановление";tired.growth=[1.,1.,1.,1.,1.,1.]
	tired.grip_strength=160.;tired.grip_endurance=220.;tired.grip_fatigue=95.;tired.power_fatigue=80.
	tired.fatigue=[70.,65.,60.,55.,50.,45.]
	if not (await open_recovery_fixture(tired)):quit(1);return
	var actual_load:float=preload("res://training_balance.gd").exercise_grip_load(9,0.,g.body_mass(),0,0.,false,0.)
	var tired_ratio:=PerfPolicy.grip_ratio(g.grip_strength,g.grip_fatigue,actual_load)
	var rested_ratio:=PerfPolicy.grip_ratio(g.grip_strength,0.,actual_load)
	print("AUTOMATIC_REAL_RECOVERY_FIXTURE body=",g.body_mass()," grip=",g.grip_strength," grip_endurance=",g.grip_endurance," fatigue=",g.grip_fatigue," power_fatigue=",g.power_fatigue," load=",actual_load," tired_ratio=",tired_ratio," rested_ratio=",rested_ratio)
	if not ck(g.body_mass()==100. and g.grip_strength==160. and g.grip_endurance==220. and g.grip_fatigue==95. and g.power_fatigue==80. and actual_load==100. and absf(tired_ratio-.46)<.00001 and absf(rested_ratio-1.6)<.00001,"Actual saved fatigue makes this load temporarily impossible; rested grip is sufficient"):quit(1);return
	# The existing user's manual timer deliberately conflicts with this
	# new program target. Set it through the real ordinary panel methods.
	g.set_plan_panel.change_goal(2);g.set_plan_panel.change_auto(true)
	ck(g.set_plan.hold_goal==2 and g.set_plan.auto_finish,"Existing ordinary auto-finish preference configured")
	if not ck(g.practice_circuit.begin_custom_week([[r(9,0,6)],[r(1,0,1)],[r(9,0,2)]]) and g.practice_circuit.auto_start(),"Actual six credited seconds target, not old two-second timer"):quit(1);return
	var tired_row:Dictionary=weekly().current
	var decision:Dictionary=Pace.rest_decision(Pace.snapshot(g),tired_row)
	print("AUTOMATIC_REAL_RECOVERY_DECISION ",decision)
	if not ck(decision.action=="recover" and float(decision.max_rest)>0. and float(decision.max_rest)<=20.0,"Current fatigue forecast requests bounded ordinary recovery"):quit(1);return
	var before_rest:String=JSON.stringify([g.records,g.physique,g.strength,g.endurance,g.growth,g.mastery,g.grip_strength,g.grip_endurance,g.explosive_power,g.nutrition.status(),g.economy.snapshot(),g.total_training], "",true,true).sha256_text()
	if not ck(wait_for_phase("recover",60) and g.resting and not g.mounted and not g.active,"Runner enters genuine unmounted explicit rest"):quit(1);return
	var recovery_steps:=0
	var actual_recovery:=0.0
	for i in range(1205):
		if not view().active or view().phase!="recover":break
		var muscle:Array=g.fatigue.duplicate()
		var grip:float=g.grip_fatigue;var power:float=g.power_fatigue
		var at:Vector3=g.athlete.position
		frame()
		if view().phase!="recover":break
		recovery_steps+=1;actual_recovery+=DT
		var exact:bool=g.resting and not g.mounted and not g.active and at.distance_to(g.athlete.position)<.001
		for k in range(6):exact=exact and absf(float(g.fatigue[k])-maxf(0.,float(muscle[k])-5.0*DT))<.000001
		exact=exact and absf(g.grip_fatigue-maxf(0.,grip-5.0*DT))<.000001 and absf(g.power_fatigue-maxf(0.,power-5.0*DT))<.000001
		if not ck(exact and count()==0,"Actual unmounted 5/s recovery per simulation frame, no fake progress"):quit(1);return
	ck(recovery_steps>60 and actual_recovery<=20.0 and view().active and view().phase=="seek" and g.grip_fatigue<95. and not g.resting and not g.mounted,"Bounded actual recovery before searching, never occupying apparatus")
	print("AUTOMATIC_REAL_RECOVERY steps=",recovery_steps," simulation_seconds=",actual_recovery," grip_fatigue=",g.grip_fatigue," max_fatigue=",g.max_fatigue())
	ck(JSON.stringify([g.records,g.physique,g.strength,g.endurance,g.growth,g.mastery,g.grip_strength,g.grip_endurance,g.explosive_power,g.nutrition.status(),g.economy.snapshot(),g.total_training], "",true,true).sha256_text()==before_rest and count()==0 and saved_count()==0,"Real rest changes only ordinary fatigue and recovery bookkeeping, no earnings")
	if not ck(finish_day(60*240),"Recovered athlete performs actual six-second set despite preexisting two-second manual timer"):quit(1);return
	ck(weekly().phase=="between" and count()==1 and saved_count()==1 and matched_ledger() and g.practice_circuit.weekly_snapshot().marks[0]==[[6.]] and g.records.get("9:0",0.)>=6. and g.set_plan.hold_goal==2 and g.set_plan.auto_finish and g.economy.balance==200,"Exact six credited seconds, no premature two-second settlement; user's timer preference preserved")
	app.queue_free();await spin()
	print("WEEKLY_AUTO_SCENE ",checks," checks, ",bad," failures")
	quit(1 if bad else 0)
