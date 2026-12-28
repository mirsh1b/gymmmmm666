extends SceneTree
## Pure rejection matrix + real J/F/E/Space beginner circuit and ordinary reload.
const Circuit:=preload("res://core/practice_circuit.gd")
const Startup:=preload("res://startup.gd")
const Slots:=preload("res://save_slots.gd")
const Layout:=preload("res://station_layout.gd")
const Guide:=preload("res://ui/walking_guidance.gd")
const Progress:=preload("res://progression.gd")
const PC:=preload("res://pc_desktop.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",what)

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

func model_contracts()->void:
	var c:=Circuit.new()
	ck(not c.begin("unknown") and c.selected.is_empty(),"Unknown program cannot select anything")
	for p in Circuit.PROGRAMS:
		ck(c.begin(str(p.id)) and c.active() and c.completed.is_empty(),"Voluntary start of "+str(p.id))
		ck(not c.begin("gym"),"Active selection cannot silently replace the plan")
		for s in p.steps:
			var ex:int=s.ex;var kg:float=s.kg;var target:float=s.target
			var n:=c.completed.size()
			ck(not c.observe(-1,kg,99,99.,99.) and not c.observe(ex,kg+.5,99,99.,99.) and not c.observe(ex,NAN,99,99.,99.),"Wrong exercise/weight/nonfinite cannot count")
			if bool(s.timed):
				ck(not c.observe(ex,kg,99,target-.1,target) and not c.observe(ex,kg,99,target,target-2.) and not c.observe(ex,kg,0,INF,target),"A short, partial-ledger or invalid hold cannot count")
				ck(c.observe(ex,kg,0,target+.2,target),"Only canonical six-second credited hold advances")
			else:
				ck(not c.observe(ex,kg,int(target)-1,99.,99.),"A short repetition set cannot count")
				ck(c.observe(ex,kg,int(target),0.,0.),"Canonical counted repetitions advance")
			ck(c.completed.size()==n+1 and not c.observe(ex,kg,99,99.,99.),"Same completed exercise cannot advance the distinct next step twice")
		ck(c.finished() and c.completed.size()==3 and not c.active(),"Exact three-step completion")
		c.cancel();ck(c.selected.is_empty() and c.completed.is_empty(),"Cancellation clears only the voluntary circuit")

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

func run()->void:
	model_contracts()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=.85
	root.size=Vector2i(800,600)
	seed(42872)
	var app:=Startup.new()
	var folder:="user://practice_circuit_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(folder,folder.path_join("unused.json"))
	root.add_child(app);await settle();await app.start_slot(0,"Спортсмен")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		ck(false,"Real new solo slot failed to open");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	g.hud_text_index=2;g.apply_hud_text_scale();g.refresh_hud();await settle(8)
	var core_before:=snapshot(g)
	var save_before:Dictionary=app.store.read_slot(0)
	ck(g.practice_circuit.selected.is_empty() and g.economy.balance==200 and g.records.is_empty(),"Virgin slot has no auto selection or reward")
	tap(g,KEY_J);await settle()
	var book=g.record_book
	var start:Button=book.list.find_child("CircuitStart",true,false) as Button
	ck(book.is_visible_in_tree() and is_instance_valid(start) and is_equal_approx(float(PC.HUD_TEXT[g.hud_text_index]),1.3) and root.size==Vector2i(800,600),"Actual J → Overview, compact 800x600/130% program cards")
	if not is_instance_valid(start):quit(1);return
	var picker:OptionButton=book.list.find_child("CircuitPicker",true,false) as OptionButton
	ck(is_instance_valid(picker) and picker.item_count==3 and picker.selected==0,"Real compact list offers three distinct programs without auto-selection")
	book.scroll.ensure_control_visible(start);start.grab_focus();await settle(8)
	print("CIRCUIT_GEOMETRY button=",start.get_global_rect()," scroll=",book.scroll.get_global_rect()," shell=",book.shell.get_global_rect()," focus=",start.has_focus()," offset=",book.scroll.scroll_vertical," max=",book.scroll.get_v_scroll_bar().max_value," page=",book.scroll.get_v_scroll_bar().page," list=",book.list.get_global_rect())
	ck(start.has_focus() and book.scroll.get_global_rect().grow(2.).encloses(start.get_global_rect()) and book.shell.get_global_rect().grow(2.).encloses(book.scroll.get_global_rect()),"Real starter action scrolls and receives focus at compact size")
	if OS.get_cmdline_user_args().has("--geometry-only"):
		app.queue_free();await settle();print("PRACTICE_CIRCUIT_GEOMETRY ",checks," checks, ",failures," failures");quit(1 if failures else 0);return
	picker.select(1);picker.item_selected.emit(1);await settle(8)
	picker=book.list.find_child("CircuitPicker",true,false) as OptionButton
	ck(is_instance_valid(picker) and picker.selected==1 and g.practice_circuit.selected.is_empty() and snapshot(g)==core_before,"Previewing the gym program is not automatic execution or selection")
	if not is_instance_valid(picker):quit(1);return
	picker.select(0);picker.item_selected.emit(0);await settle(8)
	start=book.list.find_child("CircuitStart",true,false) as Button
	if not is_instance_valid(start):ck(false,"Starter button missing after preview");quit(1);return
	start.pressed.emit();await settle(8)
	ck(g.practice_circuit.active() and g.practice_circuit.selected=="starter" and g.practice_circuit.completed.is_empty(),"Real explicit program button starts first step only")
	ck(snapshot(g)==core_before and app.store.read_slot(0)==save_before,"Viewing/choosing circuit changes no gameplay or saved career")
	var cancel_button:Button=book.list.find_child("CircuitCancel",true,false) as Button
	ck(is_instance_valid(cancel_button) and cancel_button.has_focus(),"Cancel action available and focused")
	cancel_button.pressed.emit();await settle()
	ck(g.practice_circuit.selected.is_empty() and snapshot(g)==core_before,"Explicit cancel resets only the voluntary session")
	start=book.list.find_child("CircuitStart",true,false) as Button
	start.pressed.emit();await settle()
	book.hide();await settle();g.refresh_hud()
	ck(Guide.describe(g).text.contains("Круг 1/3") and Guide.describe(g).text.contains("Вис 6 с"),"Unobtrusive walking row shows actual active exercise")
	# A genuine incomplete attempt cannot advance a circuit, and the same
	# first step still appears after normal dismount and recovery.
	ck(mount(g,9),"Actual E on nearest free bar")
	hang(g,1.2)
	ck(g.best_hold<2. and g.credited_hold<2.,"Genuine short hold below first unit")
	finish(g)
	ck(g.practice_circuit.completed.is_empty(),"Partial hold gives no circuit credit")
	ck(mount(g,9),"Remount after normal recovery")
	hang(g,6.12)
	print("CIRCUIT_HANG best=",g.best_hold," credited=",g.credited_hold," before finish=",g.practice_circuit.completed.size())
	ck(g.best_hold>=6. and g.credited_hold>=6. and g.practice_circuit.completed.is_empty(),"Six real credited seconds; no circuit advance while still mounted")
	finish(g)
	ck(g.practice_circuit.completed.size()==1 and int(g.practice_circuit.completed[0].ex)==9 and g.practice_circuit.completed[0].units>=6. and Guide.describe(g).text.contains("Круг 2/3"),"Normal settlement advances exactly to push-ups")
	g.finish_set();ck(g.practice_circuit.completed.size()==1,"Repeated empty finish cannot advance again")
	ck(mount(g,1),"Actual F on a valid outdoor mat")
	reps(g,1,3)
	print("CIRCUIT_PUSH clean=",g.reps," best=",g.records.get("1:0",0.)," before finish=",g.practice_circuit.completed.size())
	ck(g.reps>=3 and g.practice_circuit.completed.size()==1,"Three real push-ups, no premature circuit advance")
	finish(g)
	ck(g.practice_circuit.completed.size()==2 and g.practice_circuit.completed[1].ex==1 and Guide.describe(g).text.contains("Круг 3/3"),"Second completed clean set advances to squat")
	ck(mount(g,22) and g.mass==20.,"Actual E at a valid empty squat bar")
	# A partial descent reversed before full depth should stay uncounted.
	tap(g,KEY_SPACE);step(g,12);key(g,KEY_SPACE,true);step(g,90);key(g,KEY_SPACE,false)
	ck(g.reps==0 and g.practice_circuit.completed.size()==2,"Partial squat cannot claim final step")
	finish(g);ck(g.practice_circuit.completed.size()==2,"Partial settled squat does not complete circuit")
	ck(mount(g,22) and g.max_fatigue()<.01,"Fully rested before actual target squat")
	reps(g,22,3)
	print("CIRCUIT_SQUAT clean=",g.reps," best=",g.records.get("22:40",0.)," before finish=",g.practice_circuit.completed.size())
	ck(g.reps>=3 and g.practice_circuit.completed.size()==2,"Three actual clean squats before settlement")
	finish(g)
	ck(g.practice_circuit.finished() and g.practice_circuit.completed.size()==3 and Guide.describe(g).text.contains("Круг 3/3 завершён"),"First circuit genuinely complete without extra action")
	ck(g.economy.balance==200 and g.economy.transactions.is_empty(),"Exact same zero currency payout as ordinary workouts")
	var claims:Dictionary=g.economy.claimed
	var ordinary:=Progress.completed(g.records)
	ck(claims.size()==1 and claims.has("squat20") and ordinary.squat20 and not ordinary.hang and not ordinary.push,"Only existing achievement naturally earned; no new circuit reward")
	var real_records:Dictionary=g.records.duplicate(true)
	var after_core:=snapshot(g)
	tap(g,KEY_J);await settle()
	book=g.record_book
	var repeat:Button=book.list.find_child("CircuitRepeat",true,false) as Button
	ck(is_instance_valid(repeat) and not is_instance_valid(book.list.find_child("CircuitStart",true,false)),"Real diary shows completed circle and an explicit repeat action")
	repeat.pressed.emit();await settle()
	ck(g.practice_circuit.active() and g.practice_circuit.completed.is_empty() and snapshot(g)==after_core,"Next circle starts at zero only on explicit action")
	book.hide();await settle()
	ck(g.save_game(),"Ordinary save succeeds while a new circuit is selected")
	var saved:Dictionary=app.store.read_slot(0)
	ck(not saved.has("practice_circuit") and not saved.has("completed_circuit") and saved.records==real_records,"No circuit field enters saved career")
	await g.leave_to_menu();await settle(5);await app.start_slot(0);await settle()
	g=app.game
	ck(is_instance_valid(g) and g.session_ready,"Normal menu reload returns to yard")
	if is_instance_valid(g):
		ck(g.practice_circuit.selected.is_empty() and g.practice_circuit.completed.is_empty() and g.records==real_records and g.economy.balance==200 and g.npc_crowd.profiles.size()==30,"Only circuit is cleared; real records, money and 30 NPC remain")
	app.queue_free();await settle()
	print("PRACTICE_CIRCUIT_SCENE ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
