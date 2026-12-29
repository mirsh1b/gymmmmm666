extends "res://tools/gym_goal_scene_test.gd"
## Real mounted, loaded, clean E/Space sets for every added advanced milestone.
## The private fixture starts trained, but no records or achievement claims are seeded.
const Plates := preload("res://plate_load.gd")
const Iron := preload("res://free_weights.gd")
const Physique := preload("res://anatomical_physique.gd")
const Composition := preload("res://career_composition.gd")
const TARGETS := [
	[22,100.0,5,"squat100",140.0,3,"squat140"],
	[23,35.5,5,"scott35_5",48.0,3,"scott48"],
	[24,24.0,8,"dbpress24",32.0,5,"dbpress32"],
	[25,28.0,8,"dbrow28",36.0,5,"dbrow36"],
	[26,12.0,8,"dbraise12",18.0,5,"dbraise18"],
	[27,20.0,8,"dbtriceps20",28.0,5,"dbtriceps28"],
]

func train_fixture(g:Node)->void:
	g.strength.fill(195.0)
	g.endurance.fill(210.0)
	g.grip_strength=220.0
	g.grip_endurance=205.0
	g.explosive_power=100.0
	g.growth.fill(1.2) # 110 kg, within the career's existing 130 kg limit.
	g.physique=Physique.clean({},g.growth)
	g.physique.groups.fill(1.35) # Independently trained groups, each <= 1.6.
	g.composition_v1=Composition.project(g.composition_v1,g.height_cm,g.growth,g.physique)
	g.athlete.anatomical_model.set_physique(g.physique,g.growth)
	g.save_game()

func load_goal(g:Node,ex:int,kg:float)->bool:
	if not mount(g,ex):
		check(false,"Physical E did not mount advanced iron exercise %d"%ex)
		return false
	var w=g.load_workbench
	w.trigger.pressed.emit()
	if not w.visible or w.selected_ex!=ex:
		check(false,"Actual workbench failed to open for exercise %d"%ex)
		return false
	if ex in [22,23]:
		# Known concrete plate pairs, *not* an injected total or synthesized load.
		var stack:Array=[40.] if kg==100. else [40.,20.] if ex==22 else [10.,2.5,1.25] if kg==35.5 else [15.,5.]
		var raw:Array=Plates.VALUES if ex==22 else Iron.SCOTT_VALUES
		var n:int=(g.squat_stack if ex==22 else g.scott_stack).size()
		for i in range(n):w.previous.pressed.emit()
		for value in stack:w.chips[raw.find(value)].pressed.emit()
		var actual:Array=g.squat_stack if ex==22 else g.scott_stack
		check(actual==stack and (Plates.matches(actual,kg) if ex==22 else Iron.scott_total(actual)==kg and Iron.scott_used_mm(actual)<=Iron.SCOTT_SLEEVE_MM),"Actual workbench physical disk stack %s kg"%kg)
	else:
		var ix:=Iron.DB_LOADS.find(kg)
		var current:=Iron.DB_LOADS.find(g.mass)
		for i in range(absi(ix-current)):
			(w.up if ix>current else w.down).pressed.emit()
		check(g.bell_loads[ex-24]==kg and w.mass.text.contains("одна гантель"),"Actual per-bell workbench selection %d %.1f"%[ex,kg])
	w.close.pressed.emit()
	check(not w.visible and g.mass==kg and Progress.valid_new_load(ex,kg),"Physical selected load exact %.1f"%kg)
	return g.mass==kg and not w.visible

func finish_loaded(g:Node)->void:
	tap(g,KEY_E)
	step(g,100)
	check(not g.mounted and not g.active,"E ends real loaded set and returns its equipment")

func loaded_reps(g:Node,ex:int,kg:float,target:int)->bool:
	if not load_goal(g,ex,kg):return false
	var before:float=float(g.record_details.get(str(ex),{}).get("volume",0.))
	var key_name:String=g.record_key()
	check(key_name=="%d:%d"%[ex,roundi(kg*2.)],"Exact record key, body/bar/bell units unchanged")
	if ex==22:tap(g,KEY_SPACE)
	var held:=false
	for i in range(2200):
		if g.failed or g.reps>=target:break
		var effort:bool=(g.dip_lowered or g.height<1.0 and held) if ex==22 else not g.reached_top
		if held!=effort:
			key(g,KEY_SPACE,effort);held=effort
		else:g._physics_process(DT)
		if effort and g.sway>.28 and g.control_cooldown<=0.0:
			key(g,KEY_SHIFT,true);key(g,KEY_SHIFT,false)
	if held:key(g,KEY_SPACE,false)
	var ok:bool=not g.failed and g.reps==target
	print("ADVANCED_GOAL_LIVE ex=",ex," kg=",kg," reps=",g.reps," best=",g.records.get(key_name,0.)," target=",target," failure=",g.failed," message=",g.message)
	check(ok and float(g.records.get(key_name,0.))>=target,"Actual clean reps at exact advanced weight")
	var unit:float=kg*(2. if ex in [24,25,26] else 1.)
	check(is_equal_approx(float(g.record_details.get(str(ex),{}).get("volume",0.))-before,unit*target),"Actual volume distinguishes whole bar, two bells and single bell")
	finish_loaded(g)
	return ok

func insufficient_grip(g:Node)->void:
	if not load_goal(g,23,35.5):return
	var records:Dictionary=g.records.duplicate(true)
	var claims:Dictionary=g.economy.claimed.duplicate(true)
	var old_grip:float=g.grip_strength
	g.grip_strength=1.0
	key(g,KEY_SPACE,true)
	for frame in range(250):
		if g.failed:break
		g._physics_process(DT)
	key(g,KEY_SPACE,false)
	check(g.failed and g.reps==0 and g.records==records,"Actual weak-grip first rep fails with no fictional result")
	print("ADVANCED_GOAL_FAILED ex=23 kg=35.5 message=",g.message)
	finish_loaded(g)
	check(g.economy.claimed==claims and g.records==records,"Failed set adds no claim or record")
	g.grip_strength=old_grip

# History rows are JSON numbers, not Godot Variant types. Require the exact
# order and sporting facts; only the serialized tenth-second timestamp may
# differ by floating-point representation (< one millionth of a tick).
func verify_history(original:Array,decoded:Array,where:String)->void:
	check(original.size()==decoded.size(),where+": identical PB event count")
	var time_error:=0.
	var type_changes:=0
	for i in range(mini(original.size(),decoded.size())):
		var a:Variant=original[i]
		var b:Variant=decoded[i]
		var valid:bool=a is Array and b is Array and a.size()==5 and b.size()==5
		check(valid,where+": history row width "+str(i))
		if not valid:continue
		for k in range(5):
			var numeric:bool=(a[k] is int or a[k] is float) and (b[k] is int or b[k] is float) and is_finite(float(a[k])) and is_finite(float(b[k]))
			check(numeric,where+": numeric history field "+str([i,k]))
			if not numeric:continue
			if typeof(a[k])!=typeof(b[k]):type_changes+=1
			if k==0:
				var drift:=absf(float(a[k])-float(b[k]))
				time_error=maxf(time_error,drift)
				check(drift<1.e-7,where+": same chronological tenth-second stamp "+str(i))
			else:
				check(float(a[k])==float(b[k]),where+": exact exercise/kg/grip/credited result "+str([i,k]))
	print("ADVANCED_GOAL_HISTORY ",where," rows=",decoded.size()," numeric_type_changes=",type_changes," max_time_error=",time_error)

func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=.85
	root.size=Vector2i(800,600)
	seed(42872)
	var app:=Startup.new()
	var home:="user://advanced_iron_goals_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(home,home.path_join("unused.json"))
	root.add_child(app)
	await settle()
	await app.start_slot(0,"Спортсмен")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		check(false,"Fresh private career failed to enter actual yard");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	var before_wallet:Dictionary=g.economy.snapshot()
	train_fixture(g)
	check(g.records.is_empty() and g.economy.claimed.is_empty(),"Training fixture does not seed a result or achievement")
	# One clean rep shy of the exact threshold, with lower old thresholds counting.
	if loaded_reps(g,22,100.,4):
		check(not Progress.completed(g.records)["squat100"] and not g.economy.claimed.has("squat100"),"Actual 100 kg × 4 is not five reps")
	insufficient_grip(g)
	for row:Array in TARGETS:
		var ex:int=row[0]
		if loaded_reps(g,ex,float(row[1]),int(row[2])):
			var done:=Progress.completed(g.records)
			check(done[row[3]] and g.economy.claimed.has(row[3]),"Earned first advanced target "+str(row[3]))
			check(not done[row[6]] and not g.economy.claimed.has(row[6]),"Lighter actual set cannot satisfy heavier milestone "+str(row[6]))
		if loaded_reps(g,ex,float(row[4]),int(row[5])):
			check(Progress.completed(g.records)[row[6]] and g.economy.claimed.has(row[6]),"Earned second advanced target "+str(row[6]))
	var claims:Dictionary=g.economy.claimed.duplicate(true)
	var records:Dictionary=g.records.duplicate(true)
	var history:Array=g.record_history.duplicate(true)
	# An actual non-PB set and duplicate finish cannot mint an achievement or PB.
	loaded_reps(g,23,48.,1)
	var replay_strength:Array=g.strength.duplicate()
	var replay_growth:Array=g.growth.duplicate()
	g.finish_set()
	check(g.strength==replay_strength and g.growth==replay_growth,"Empty repeat finish adds no new strength or body development")
	check(g.records==records and g.record_history==history and g.economy.claimed==claims,"Real non-PB attempt/empty finish never duplicates record or claim")
	check(g.economy.balance==before_wallet.balance and g.economy.owned==before_wallet.owned and g.economy.transactions==before_wallet.transactions,"Twelve advanced goals have no cash or cosmetic rewards")
	# Existing real journal/category and its next-page control expose all the
	# new earned goals after the original twelve, at a compact HUD scale.
	g.hud_text_index=2;g.apply_hud_text_scale()
	tap(g,KEY_J)
	await settle(8)
	var bk=g.record_book
	check(bk.is_visible_in_tree(),"Actual J opens diary after the final trained set")
	bk.tabs[Book.ACHIEVEMENTS].pressed.emit()
	bk.change_status(1);bk.category.select(4);bk.category.item_selected.emit(4)
	await settle(4)
	check(bk.completed_count==24 and bk.summary.text.contains("24 из 88"),"Real 24 completed iron achievements out of 88 overall")
	var clicked:=false
	for candidate in bk.list.find_children("*","Button",true,false):
		if candidate.text=="Далее ›" and not candidate.disabled:
			candidate.pressed.emit();clicked=true;break
	await settle(4)
	check(clicked and bk.page_offset==Book.PAGE_SIZE,"Physical journal has an accessible second page of advanced gym thresholds")
	var labels:=[]
	for label in bk.list.find_children("*","Label",true,false):
		labels.append(label.text)
	for row:Array in TARGETS:
		for id in [row[3],row[6]]:
			check(labels.has("✓  "+bk.goal_titles[id]),"Actual second journal page renders completed goal "+str(id))
	bk.hide()
	check(g.records==records and g.economy.claimed==claims,"Journal read remains non-mutating")
	var saved:Dictionary=app.store.read_slot(0)
	check(saved.records==records,"Actual on-disk records exactly match gameplay")
	check(saved.economy.claimed==claims,"Actual on-disk claim IDs exactly match gameplay")
	verify_history(history,saved.record_history,"gameplay to disk")
	var saved_strength:Array=g.strength.duplicate()
	var saved_growth:Array=g.growth.duplicate()
	await g.leave_to_menu()
	await settle(7)
	await app.start_slot(0)
	await settle()
	g=app.game
	check(is_instance_valid(g) and g.session_ready,"Normal menu reload returns to yard")
	if is_instance_valid(g):
		check(g.records==records,"All twelve actual weighted records survive ordinary reload")
		check(g.economy.claimed==claims,"All twenty-four exact gym claim IDs survive ordinary reload")
		check(g.record_history==saved.record_history,"Decoded history remains byte-for-value identical across the ordinary reload")
		verify_history(history,g.record_history,"gameplay to reload")
		var drift:=0.
		for i in range(6):drift=maxf(drift,maxf(absf(float(g.strength[i])-float(saved_strength[i])),absf(float(g.growth[i])-float(saved_growth[i]))))
		check(drift<1.e-7 and g.economy.balance==before_wallet.balance and g.economy.owned==before_wallet.owned,"Reload gives no unearned body, ability, cosmetic or money gift")
		check(g.npc_crowd.profiles.size()==30,"All residents preserved")
	app.queue_free()
	await settle()
	print("ADVANCED_IRON_GOALS ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
