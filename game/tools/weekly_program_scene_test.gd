extends SceneTree
## Actual ordinary E/F/Space, canonical finish, durable save, and pure model rejection matrix.
const Circuit:=preload("res://core/practice_circuit.gd")
const Weekly:=preload("res://core/personal_training_program.gd")
const Startup:=preload("res://startup.gd")
const Slots:=preload("res://save_slots.gd")
const Layout:=preload("res://station_layout.gd")
const Guide:=preload("res://ui/walking_guidance.gd")
const Progress:=preload("res://progression.gd")
const PC:=preload("res://pc_desktop.gd")
const DT:=1.0/60.0
const KEY_FIELD="weekly_program_v1"
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",what)
func isolated_profile()->bool:
	var p:=OS.get_user_data_dir().replace("\\","/")
	var home:=OS.get_environment("XDG_DATA_HOME").replace("\\","/")
	var appdata:=OS.get_environment("APPDATA").replace("\\","/")
	return p.get_file().begins_with("DvorAudit_") or (not home.is_empty() and home.get_file().begins_with("dvor-weekly-qa") and p.begins_with(home+"/")) or (not appdata.is_empty() and appdata.get_file().begins_with("dvor-weekly-qa") and p.begins_with(appdata+"/"))

func r(ex:int,kg:float,target:int,sets:int=1,grip:int=0)->Dictionary:return Weekly.row(ex,kg,target,sets,grip)
func custom()->Array:return [[r(9,0,2,2),r(1,0,1)],[r(22,20,1)],[r(1,0,1),r(9,0,2)]]
func count(g:Node)->int:return int(g.practice_circuit.weekly_view().done_sets)
func saved_count(store,slot:int)->int:
	var data:Dictionary=store.read_slot(slot)
	if not data.has(KEY_FIELD):return -1
	var n:=0
	for day in data[KEY_FIELD].marks:
		for a in day:n+=a.size()
	return n

func key(g:Node,code:Key,down:bool)->void:
	var input:=InputEventKey.new()
	input.physical_keycode=code;input.keycode=code;input.pressed=down
	Input.parse_input_event(input);Input.flush_buffered_events();g._physics_process(DT)
func tap(g:Node,code:Key)->void:key(g,code,true);key(g,code,false)
func step(g:Node,count:int)->void:
	for i in range(count):g._physics_process(DT)
func settle(count:int=5)->void:
	for i in range(count):await process_frame
func move_fixture(g:Node,position:Vector3)->void:
	g.walk_pos=position;g.athlete.position=position;g.refresh_hud()
func rest(g:Node)->void:
	g.resting=true
	for i in range(500):
		g.recover_step(.2)
		if not g.resting:break

func mount(g:Node,ex:int)->bool:
	if g.mounted:tap(g,KEY_E);step(g,100)
	rest(g)
	if ex==1:
		var p:Vector3=Layout.FLOOR_POINTS[1]
		if not g.floor_training_safe(p):
			for mat in Layout.FLOOR_POINTS:
				if g.floor_training_safe(mat):p=mat;break
		move_fixture(g,p);tap(g,KEY_F)
	else:
		var sid:=-1
		for i in range(Layout.TYPES.size()):
			if Layout.station_type(i)==Layout.family(ex) and not g.all_occupied_stations().has(i) and not g.npc_crowd.meet_lane_reserved(i):sid=i;break
		if sid<0:return false
		move_fixture(g,Layout.center(sid)+Vector3(0,0,1.05));tap(g,KEY_E)
	step(g,100)
	return g.mounted and g.exercise==ex

func snapshot(g:Node)->String:
	return JSON.stringify([g.records,g.physique,g.strength,g.endurance,g.growth,g.mastery,g.nutrition.status(),g.economy.snapshot(),g.total_training,g.sport_meet.meet.snapshot(),g.npc_crowd.occupied(),g.walk_pos]).sha256_text()

func hang(g:Node,amount:float)->void:
	tap(g,KEY_SPACE)
	for i in range(900):
		if g.best_hold>=amount or not g.mounted or g.failed:break
		g._physics_process(DT)

func reps(g:Node,ex:int,count:int)->void:
	if ex==22:tap(g,KEY_SPACE)
	var held:=false
	for i in range(2000):
		if not g.mounted or g.failed or g.reps>=count:break
		var effort:bool=(g.dip_lowered or (g.height<1.0 and held)) if ex==22 else not g.reached_top
		if effort!=held:key(g,KEY_SPACE,effort);held=effort
		else:g._physics_process(DT)
		if effort and g.sway>.28 and g.control_cooldown<=0.0:tap(g,KEY_SHIFT)
	if held:key(g,KEY_SPACE,false)

func finish(g:Node)->void:
	if g.mounted:tap(g,KEY_E);step(g,100)
	g.refresh_hud()


func model_contracts()->void:
	var c:=Circuit.new()
	ck(c.weekly_view().phase=="none" and c.weekly_snapshot().is_empty(),"No program by default")
	for ex in range(34):
		var loads:=c.weekly_load_options(ex)
		var limits:=c.weekly_target_limits(ex)
		ck(not loads.is_empty() and not limits.is_empty(),"Every exercise has exact choices")
		for load in loads:
			ck(c.weekly_validate_row(r(ex,load,limits.min)),"Physical option accepted")
			ck(not c.weekly_validate_row(r(ex,load+.0001,limits.min)),"No approximate fractional load")
		ck(c.weekly_grip_options(ex).size()==(3 if ex==0 else 1),"Exact grip choices")
		ck(c.weekly_validate_row(r(ex,loads[0],limits.max)) and not c.weekly_validate_row(r(ex,loads[0],limits.max+1)),"Target maxima")
	for p in c.weekly_templates():
		ck(p.days.size()==3 and p.days[0] is Dictionary and p.days[0].has("title") and p.days[0].has("rows") and p.days[0].rows[0].status=="upcoming","Template rich presentation matches journal API")
		var scratch:Array=c.weekly_templates();scratch[0].days[0].rows[0].kg=-5.0
		ck(c.weekly_templates()[0].days[0].rows[0].kg==0.0,"Template view is immutable from caller")
		ck(c.begin_week(p.id) and c.weekly_view().phase=="active","Explicit preset begins")
		ck(not c.begin("starter") and not c.begin_week(p.id),"Exclusive quick circuit and weekly program")
		for d in range(3):
			for row in p.days[d].rows:
				var ex:int=row.ex;var kg:float=row.kg;var target:int=row.target;var grip:int=row.grip
				var n:int=c.weekly_view().done_sets
				ck(not c.observe(-1,kg,target,target,target,grip,target) and not c.observe(ex,kg+.01,target,target,target,grip,target),"Wrong exercise and exact weight do not count")
				ck(not c.observe(ex,kg,target,target,target,grip,target,true) and not c.observe(ex,kg,target,target,target,grip,target,false,true),"Failed and scored sets never count")
				if ex==0:ck(not c.observe(ex,kg,target,0.,0.,(grip+1)%3,0.),"Exact pullup grip")
				ck(not c.observe(ex,kg,target-1,target-.1,target-.1,grip,target-2),"Short count/continuous ledger cannot count")
				for repeat in range(row.sets):
					ck(c.observe(ex,kg,target,target+.04,target,grip,target),"Canonical valid set advances exactly one")
				ck(c.weekly_view().done_sets==n+row.sets,"Exact prefix")
			var snapshot_value:=c.weekly_snapshot()
			var copy:=Circuit.new();copy.restore_weekly(JSON.parse_string(JSON.stringify(snapshot_value)))
			ck(copy.weekly_snapshot()==snapshot_value,"Roundtrip exact phase and marks")
			ck(c.weekly_view().phase==("complete" if d==2 else "between"),"Explicit session boundary")
			if d<2:ck(c.begin_next_session(),"Only explicit next day")
		var advice:Array=c.weekly_view().next_days
		var previous:=c.weekly_snapshot()
		ck(c.begin_next_cycle(true) and c.weekly_view().cycle==2 and c.weekly_view().done_sets==0 and c.weekly_snapshot().previous.days==previous.days,"Real history retained for explicit new cycle")
		for d in range(3):
			for i in range(advice[d].rows.size()):
				ck(c.weekly_snapshot().days[d][i].kg==advice[d].rows[i].kg and c.weekly_snapshot().days[d][i].target==advice[d].rows[i].target,"Preview exact accepted future prescription")
		var raw:=c.weekly_snapshot();raw.days[0][0].ex=-1
		ck(c.weekly_snapshot().days[0][0].ex>=0 and Weekly.clean_snapshot(raw).is_empty(),"Deep copy and strict validation")
		ck(c.cancel_week(),"Explicit cancel")
	var days:=custom()
	ck(c.begin_custom_week(days),"Custom exact plan")
	days[0][0].kg=88
	ck(c.weekly_snapshot().days[0][0].kg==0.,"Caller cannot mutate plan")
	var prior:=c.weekly_snapshot()
	c.bind_weekly_save(func()->bool:return false,func()->bool:return true)
	ck(not c.cancel_week() and c.weekly_snapshot()==prior,"Rejected durable write rolls back plan exactly")
	c.bind_weekly_save(func()->bool:return true,func()->bool:return false)
	ck(not c.restart_week() and c.weekly_snapshot()==prior,"Edit guard prevents in-flight replacement")
	var bad:=prior.duplicate(true);bad.marks[0][1].append(1)
	ck(Weekly.clean_snapshot(bad).is_empty(),"No forged later row before prefix")
	bad=prior.duplicate(true);bad.marks[1][0].append(1)
	ck(Weekly.clean_snapshot(bad).is_empty(),"No future session mark")
	bad=prior.duplicate(true);bad.marks[0][0].append(2.1)
	ck(Weekly.clean_snapshot(bad).is_empty(),"Credited hold exact two-second units")
	bad=prior.duplicate(true);bad.days[0][1]=bad.days[0][0].duplicate(true)
	ck(Weekly.clean_snapshot(bad).is_empty(),"No duplicate exact prescription in same day")
	print("WEEKLY_PROGRAM_MODEL ",checks," checks, ",failures," failures")

func run()->void:
	model_contracts()
	if OS.get_cmdline_user_args().has("--model-only"):quit(1 if failures else 0);return
	if not isolated_profile():printerr("Refusing nonprivate user-data root ",OS.get_user_data_dir());quit(2);return
	seed(42872)
	var app:=Startup.new()
	var folder:="user://weekly_program_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(folder,folder.path_join("unused.json"))
	root.add_child(app);await settle();await app.start_slot(0,"Спортсмен")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"Real fresh slot");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	var core_before:=snapshot(g)
	ck(g.practice_circuit.begin_custom_week(custom()) and saved_count(app.store,0)==0 and snapshot(g)==core_before,"Explicit plan saves immediately but never changes athlete")
	ck(mount(g,1),"Actual F pushup instead of prescribed hang")
	reps(g,1,1);finish(g)
	ck(g.records.get("1:0",0.)>=1 and count(g)==0,"Wrong actual exercise earns its ordinary record but no program mark")
	ck(mount(g,9),"Actual E hang")
	hang(g,1.2);finish(g)
	ck(count(g)==0 and saved_count(app.store,0)==0,"Short actual hold gives no mark")
	ck(mount(g,9),"Remount for actual grip slip")
	var grip_before:float=g.grip_strength
	g.grip_strength=1.
	tap(g,KEY_SPACE);step(g,100)
	ck(not g.mounted and count(g)==0,"Actual grip slip no program mark")
	g.grip_strength=grip_before;g.save_game()
	ck(mount(g,9),"Real E after grip recovery")
	hang(g,2.7)
	ck(g.best_hold>=2.7 and g.weekly_continuous_hold==2. and count(g)==0 and not g.practice_circuit.restart_week(),"Actual credited chunk before settlement, in-flight edit blocked")
	finish(g)
	ck(count(g)==1 and saved_count(app.store,0)==1,"Actual E settles exactly first mark")
	ck(mount(g,9),"Actual repeated planned hang")
	hang(g,2.1)
	ck(g.best_hold>=2.1 and g.best_hold<2.7 and g.weekly_continuous_hold==2.,"Actual sub-PB receives ordinary credited chunk")
	finish(g)
	ck(count(g)==2 and saved_count(app.store,0)==2,"Sub-PB counts once")
	g.finish_set();ck(count(g)==2 and saved_count(app.store,0)==2,"Empty repeated finish cannot duplicate")
	var ordinary:Dictionary=g.records.duplicate(true)
	await g.leave_to_menu();await settle();await app.start_slot(0);await settle()
	g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"Actual menu reload");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	ck(count(g)==2 and g.records==ordinary and g.practice_circuit.weekly_view().current.ex==1,"Actual reopened career restores exact partial prefix")
	ck(mount(g,1),"Actual F for last A row")
	reps(g,1,1);finish(g)
	ck(count(g)==3 and g.practice_circuit.weekly_view().phase=="between" and saved_count(app.store,0)==3,"Day A complete, no automatic next day")
	var prior:Dictionary=g.practice_circuit.weekly_snapshot()
	g.slot_index=-1
	ck(not g.practice_circuit.begin_next_session() and g.practice_circuit.weekly_snapshot()==prior,"Actual invalid-slot write rolls back plan")
	g.slot_index=0
	ck(g.practice_circuit.begin_next_session() and g.practice_circuit.weekly_view().session==1,"Explicit next day persists")
	ck(mount(g,22) and g.mass==20.,"Actual squat E exact total 20kg")
	reps(g,22,1);finish(g)
	ck(count(g)==4 and g.practice_circuit.weekly_view().phase=="between","Actual day B squat settled")
	ck(g.practice_circuit.begin_next_session(),"Explicit day C")
	ck(mount(g,1),"Actual F for day C")
	reps(g,1,1);finish(g)
	ck(count(g)==5 and mount(g,9),"Actual fifth set and next E")
	hang(g,2.15);finish(g)
	var complete:Dictionary=g.practice_circuit.weekly_snapshot()
	ck(count(g)==6 and saved_count(app.store,0)==6 and g.practice_circuit.weekly_view().phase=="complete","Six earned sets complete A/B/C")
	ck(g.records.get("22:40",0.)>=1 and g.economy.balance==200 and g.economy.transactions.is_empty(),"Same ordinary records and zero extra currency")
	var core:=snapshot(g)
	ck(g.practice_circuit.begin_next_cycle(true) and count(g)==0 and g.practice_circuit.weekly_snapshot().previous.marks==complete.marks and snapshot(g)==core,"Explicit new cycle alters prescription only, not athlete")
	var saved:Dictionary=app.store.read_slot(0)
	var journal:Dictionary=g.records.duplicate(true)
	saved[KEY_FIELD].marks=[[[]],[],[]]
	ck(app.store.write_slot(0,saved)==OK,"Private optional corruption fixture only")
	app.queue_free();await settle();var second:=Startup.new();second.store=Slots.new(folder,folder.path_join("unused.json"))
	root.add_child(second);await settle();await second.start_slot(0);await settle()
	g=second.game
	ck(is_instance_valid(g) and g.session_ready and g.practice_circuit.weekly_view().phase=="none" and g.records==journal and g.economy.balance==200,"Corrupt optional program alone dropped on actual reload")
	second.queue_free();await settle()
	print("WEEKLY_PROGRAM_SCENE ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
