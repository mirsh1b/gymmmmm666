extends SceneTree
# Real fresh slot, physical E/Space, automatic records, actual journal and reload.
# Only station approach is positioned in the private fixture; no record injection.
const Startup := preload("res://startup.gd")
const Slots := preload("res://save_slots.gd")
const Layout := preload("res://station_layout.gd")
const Progress := preload("res://progression.gd")
const Book := preload("res://record_book.gd")
const PC := preload("res://pc_desktop.gd")
const DT := 1.0/60.0
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, msg: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", msg)

func key(g: Node, code: Key, pressed: bool) -> void:
	var input := InputEventKey.new()
	input.physical_keycode=code
	input.keycode=code
	input.pressed=pressed
	Input.parse_input_event(input)
	Input.flush_buffered_events()
	g._physics_process(DT)

func tap(g:Node, code:Key)->void:
	key(g,code,true)
	key(g,code,false)

func step(g:Node, count:int)->void:
	for frame in range(count):
		g._physics_process(DT)

func rest(g:Node)->void:
	# The real recovery routine, not zeroing earned fatigue/stats.
	g.resting=true
	for frame in range(500):
		g.recover_step(.2)
		if not g.resting:break

func mount(g:Node, ex:int)->bool:
	if g.mounted:
		tap(g,KEY_E)
		step(g,100)
	rest(g)
	var station := Layout.TYPES.find(Layout.family(ex))
	g.walk_pos=Layout.center(station)+Vector3(0,0,1.05)
	g.athlete.position=g.walk_pos
	g.refresh_hud()
	tap(g,KEY_E)
	step(g,90)
	if not g.mounted or g.station_id != station:return false
	if g.exercise!=ex:g.choose(ex)
	return g.exercise==ex

func exercise(g:Node, ex:int, target:int)->void:
	if not mount(g,ex):
		check(false,"Physical E did not mount exercise %s"%ex)
		return
	if ex==24 and g.mass>6.0:g.change_weight(-1)
	var kg:float=g.mass
	var key_name:String=g.record_key()
	check(Progress.valid_new_load(ex,kg),"Physical apparatus chose a legal mass for %d"%ex)
	var pre_records:Dictionary=g.records.duplicate(true)
	if ex==22:
		# Starting a set and reversing before its bottom cannot award a rep.
		key(g,KEY_SPACE,true)
		key(g,KEY_SPACE,false)
		step(g,12)
		key(g,KEY_SPACE,true)
		step(g,90)
		key(g,KEY_SPACE,false)
		check(g.reps==0 and g.records==pre_records, "Partial squat is not a record/goal")
	else:
		# A partial pull/press must also be rejected before the first full rep.
		key(g,KEY_SPACE,true)
		step(g,5)
		key(g,KEY_SPACE,false)
		step(g,90)
		check(g.reps==0 and g.records==pre_records,"Partial lift is not a record/goal")
	# Separate the failed-depth learning attempt from the target set.
	if not mount(g,ex):
		check(false,"Could not remount after partial attempt")
		return
	check(g.max_fatigue()<.01,"Fully rested before target set")
	if ex==22:tap(g,KEY_SPACE) # begin from the mounted standing pose
	var held:=false
	for i in range(2200):
		if g.failed or g.reps>=target:break
		var effort:bool=(g.dip_lowered or g.height<1.0 and held) if ex==22 else not g.reached_top
		if held!=effort:
			key(g,KEY_SPACE,effort)
			held=effort
		else:g._physics_process(DT)
		if effort and g.sway>.28 and g.control_cooldown<=0.0:
			key(g,KEY_SHIFT,true)
			key(g,KEY_SHIFT,false)
	if held:key(g,KEY_SPACE,false)
	var value:float=g.records.get(key_name,0.0)
	print("GYM_GOAL_LIVE ex=",ex," kg=",kg," reps=",g.reps," best=",value," message=",g.message," fatigue=",g.max_fatigue())
	check(not g.failed and value>=float(target),"Real clean set reaches first threshold for exercise %d"%ex)
	tap(g,KEY_E)
	step(g,100)

func hold(g:Node)->void:
	if not mount(g,33):
		check(false,"Physical E did not mount rings")
		return
	step(g,30)
	check(not g.records.has("33:0"),"Idle at rings never counts as a hold")
	key(g,KEY_SPACE,true)
	for frame in range(800):
		if g.failed or g.best_hold>=5.1:break
		if g.height>=.99 and g.form<=.944 and g.control_cooldown<=0.0:
			key(g,KEY_SHIFT,true)
			key(g,KEY_SHIFT,false)
		else:g._physics_process(DT)
	key(g,KEY_SPACE,false)
	print("GYM_GOAL_LIVE ex=33 kg=",g.mass," seconds=",g.best_hold," reps=",g.reps," msg=",g.message)
	check(g.best_hold>=5.0 and g.reps==0,"Real five-second support with no fictional reps")
	tap(g,KEY_E)
	step(g,100)

func settle(frames:int=5)->void:
	for frame in range(frames):await process_frame

func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=.85
	root.size=Vector2i(800,600)
	seed(42872)
	var app:=Startup.new()
	var home:="user://gym_goals_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(home,home.path_join("unused.json"))
	root.add_child(app)
	await settle()
	await app.start_slot(0,"Спортсмен")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		check(false,"Fresh slot failed to open the real yard")
		quit(1)
		return
	g.set_process(false)
	g.set_physics_process(false)
	g.npc_crowd.set_process(false)
	var balance:int=g.economy.balance
	check(g.records.is_empty() and Progress.recommended(g.records)=="Вис 15 с","First recommendation and virgin slot unchanged")
	exercise(g,22,3)
	exercise(g,23,5)
	exercise(g,24,5)
	# For the expert ring route, seed trained physical attributes only; the five
	# seconds below still have to be performed through the physical UI.
	g.strength.fill(105.0)
	g.endurance.fill(90.0)
	g.grip_strength=145.0
	g.explosive_power=85.0
	hold(g)
	var before:Dictionary=g.records.duplicate(true)
	var done:=Progress.completed(before)
	for id in ["squat20","scott8","dbpress6","ringsupport5"]:
		check(bool(done[id]) and g.economy.claimed.has(id),"First new goal visible and claimed from a genuine set: "+id)
	for id in ["squat60","scott23","dbpress16","ringsupport15"]:
		check(not bool(done[id]),"Higher tier remains locked until a genuine record: "+id)
	check(g.economy.balance==balance,"Four goals earn no money")
	g.hud_text_index=2
	g.apply_hud_text_scale()
	check(root.size==Vector2i(800,600) and is_equal_approx(float(PC.HUD_TEXT[g.hud_text_index]),1.3),"Actual compact 800x600/130% witness")
	tap(g,KEY_J)
	await settle(8)
	var bk=g.record_book
	check(bk.is_visible_in_tree() and bk.by_ex.has(22) and bk.by_ex.has(33),"Actual J opens records containing new movements")
	bk.tabs[Book.ACHIEVEMENTS].pressed.emit()
	bk.change_status(1)
	await settle(8)
	check(bk.category.item_count==6 and bk.completed_count==4,"Real UI shows exactly four earned new goals")
	var branches=bk.list.get_node_or_null("AchievementBranches")
	check(is_instance_valid(branches) and branches.get_child_count()==5,"All five branches visible in the actual diary")
	if is_instance_valid(branches):
		check(bk.scroll.get_global_rect().grow(2.).encloses(Rect2(branches.get_global_rect().position,Vector2(branches.get_global_rect().size.x,minf(branches.get_global_rect().size.y,bk.scroll.get_global_rect().size.y)))),"Branch summary fits horizontally at 800x600/130%")
	bk.category.select(4)
	bk.category.item_selected.emit(4)
	await settle()
	check(bk.category.selected==4 and bk.achievement_group==4,"Gym category can be selected")
	bk.category.select(5)
	bk.category.item_selected.emit(5)
	await settle()
	check(bk.category.selected==5 and bk.achievement_group==5,"Rings category can be selected")
	check(g.records==before and g.economy.balance==balance,"Journal does not alter career")
	bk.hide()
	var saved:Dictionary=app.store.read_slot(0)
	check(saved.records==before and saved.economy.balance==balance,"Actual set exit saved new records with no currency reward")
	var career:Dictionary=g.physique.duplicate(true)
	var strength:Array=g.strength.duplicate()
	await g.leave_to_menu()
	await settle(7)
	await app.start_slot(0)
	await settle()
	g=app.game
	check(is_instance_valid(g) and g.session_ready,"Normal menu reload returns to yard")
	if is_instance_valid(g):
		check(g.records==before and Progress.completed(g.records)==done,"Actual save/reload retains old record encoding and new goals")
		var group_error:=0.0
		for i in range(career.groups.size()):group_error=maxf(group_error,absf(float(career.groups[i])-float(g.physique.groups[i])))
		var strength_error:=0.0
		for i in range(strength.size()):strength_error=maxf(strength_error,absf(float(strength[i])-float(g.strength[i])))
		print("GYM_GOAL_RELOAD balance=",g.economy.balance," group_error=",group_error," strength_error=",strength_error," fat_error=",absf(g.physique.fat-career.fat))
		check(g.economy.balance==balance and group_error<1.e-7 and strength_error<1.e-7 and absf(g.physique.fat-career.fat)<1.e-7 and int(g.physique.tone)==int(career.tone),"Reopening has no unpaid stat, muscle or money grant (JSON precision only)")
		check(g.npc_crowd.profiles.size()==30,"All resident profiles survive save/reload")
	app.queue_free()
	await settle()
	print("GYM_GOAL_SCENE ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
