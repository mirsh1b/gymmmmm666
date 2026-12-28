extends SceneTree
const Game = preload("res://game.gd")
const Layout = preload("res://station_layout.gd")
const Balance = preload("res://training_balance.gd")
const PlateLoad = preload("res://plate_load.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
func _run() -> void:
	var g := Game.new()
	root.add_child(g)
	g.set_physics_process(false)
	check(g.yard.rack_bars.size() == 3, "Three independent bench racks")
	check(not g.floor_training_safe(Vector3(0,0,11.3)),"Floor pose may not cross courtyard curb")
	check(not g.floor_training_safe(Layout.center(2)),"Floor pose may not intersect bench")
	check(g.floor_training_safe(Layout.FLOOR_POINTS[1]),"Clear level rubber court accepts floor training")
	for id in range(Layout.CENTERS.size()):
		var pos := Layout.center(id)
		check(g.yard.park.constrain(pos).is_equal_approx(pos), "Station inside park")
		check(Layout.nearest(pos) == id, "Distinct interaction target")
		check(not g.yard.park.blocked(pos), "Station not obstructed")
		g.athlete.position = pos + Vector3(0,0,1.1)
		g.toggle_mount()
		check(g.mounted and g.station_id == id, "Mount exact apparatus")
		check(g.station == Layout.station_type(id), "Correct exercise family")
		if g.station==Balance.SQUAT:
			check(g.yard.squat_bars[id-9].visible,"Reserved rack retains bar before pickup")
			g.athlete.pose(Balance.SQUAT,1.0,0.0,1.0,20.0,g.growth,0,false,0.3)
			check(not g.athlete.bar.visible,"No floating bar on early mount")
			g.mount_blend=1.0
			g.athlete.position=pos
			g.athlete.pose(Balance.SQUAT,1.0,0.0,1.0,20.0,g.growth)
			g.update_racks()
			check(g.athlete.bar.visible and not g.yard.squat_bars[id-9].visible,"Exactly one bar after pickup")
		if g.station == 6:
			var row := Layout.rack_index(id)
			check(g.yard.rack_bars[row].visible and not g.athlete.bar.visible,"Reservation retains the real bench bar before rendered pickup")
			g.athlete.pose(6,0.0,0.0,1.0,g.mass,g.growth,0,false,0.3)
			g.update_racks()
			check(g.yard.rack_bars[row].visible and not g.athlete.bar.visible,"Partial entry does not hide the only rod")
			g.mount_blend=1.0
			g.athlete.position=pos
			g.athlete.pose(6,0.0,0.0,1.0,g.mass,g.growth)
			g.update_racks()
			check(g.athlete.bar.visible and not g.yard.rack_bars[row].visible,"Only the physically carried bench bar replaces its parked rod")
			for other in range(3):
				if other!=row:
					check(g.yard.rack_bars[other].visible, "Other bench remains available")
		g.toggle_mount()
		# Dismount is intentionally animated; keep the reservation until the
		# athlete has physically cleared the apparatus before checking release.
		for dismount_frame in range(8):
			if g.dismounting:
				g.dismount_step(0.10)
		check(not g.dismounting and not g.mounted and g.station_id == -1, "Dismount releases exact station")
		check(g.athlete.position.is_equal_approx(pos+Vector3(0,0,1.25)), "Dismount stays at same apparatus")
		check(g.yard.rack_bars[0].visible and g.yard.rack_bars[1].visible and g.yard.rack_bars[2].visible, "Racks restored")
	var snapshot := [Layout.center(3).x,0,Layout.center(3).z,0,1,9,0,0,1,0,0,0,1,[0,0,0,0,0,0],2,-1,0,0,0]
	check(Layout.remote_station(snapshot) == 3, "Remote uses second pull-up bar")
	snapshot[4] = 0
	check(Layout.remote_station(snapshot) == -1, "Walking player does not occupy equipment")
	check(Layout.blocked(Layout.center(3)+Vector3(1.22,0,0)), "Second bar posts are solid")
	g.yard.update_bench_racks([2,5,8])
	check(not g.yard.rack_bars[0].visible and not g.yard.rack_bars[1].visible and not g.yard.rack_bars[2].visible, "All three benches can be occupied")
	check(Layout.nearest(Layout.center(6))==6 and Layout.number(8)==3, "Third row has stable IDs")
	# Mastery is local to an exercise and accumulates productive time on a 90-minute scale.
	g.exercise = 0
	g.mastery.fill(0.0)
	g.mastery_work_seconds.fill(0.0)
	g.reset_set()
	g.consume(0.5, g.weights(), 1.0, true)
	check(float(g.mastery[0]) == 0.0, "Uncredited partial effort does not change mastery")
	g.credit_mastery()
	check(is_equal_approx(float(g.mastery[0]),Balance.mastery_gain(0,0.5)) and float(g.mastery[1]) == 0.0, "Mastery is specific to the exercise and based on productive seconds")
	g.pending_mastery_seconds=Balance.MASTERY_FULL_SECONDS
	g.credit_mastery()
	check(is_equal_approx(float(g.mastery[0]),100.0) and is_equal_approx(float(g.mastery_work_seconds[0]),Balance.MASTERY_FULL_SECONDS), "Mastery is capped at 90 minutes of productive work (seconds=%s mastery=%s pending=%s)" % [g.mastery_work_seconds[0],g.mastery[0],g.pending_mastery_seconds])
	g.exercise = 3
	g.hold_time = 1.0
	g.pending_mastery_seconds=1.0
	g.credit_hold()
	check(float(g.mastery[3]) == 0.0, "Short hold grants no mastery")
	g.hold_time = 2.0
	g.pending_mastery_seconds=2.0
	g.credit_hold()
	g.credit_hold()
	check(is_equal_approx(float(g.mastery[3]),Balance.mastery_gain(3,2.0)), "Continuous hold credits mastery once per two seconds")
	check(Balance.max_weight(0) == 80.0 and Balance.max_weight(1) == 50.0 and Balance.max_weight(6) == PlateLoad.MAX_TOTAL, "Extended weight limits")
	var actor = g.athlete
	actor.show_weights(0, 80.0, Vector3(0,1.3,0), Vector3.ZERO, false)
	var hanging_count := 0
	for plate in actor.hang_plates:
		if plate.visible:
			hanging_count += 1
	check(hanging_count == 4, "80 kg belt shows three 25 kg plates and one 5 kg")
	actor.show_weights(1, 50.0, Vector3.ZERO, Vector3.ZERO, false)
	var vest_count := 0
	for block in actor.vest_blocks:
		if block.visible:
			vest_count += 1
	check(vest_count == 20, "50 kg vest shows all 20 weight pockets")
	actor.show_weights(6, 300.0, Vector3.ZERO, Vector3.ZERO, false)
	var bench_count := 0
	for plate in actor.plates:
		if plate.visible:
			bench_count += 1
			var mesh:Mesh=plate.mesh
			check(absf(plate.position.x) + mesh.get_aabb().size.y * 0.5 <=1.180001, "Plate fits sleeve with retaining collar reserve")
	check(bench_count <= 10, "300 kg bench uses at most ten physical plates")
	for step in range(113):
		var kg := 20.0+2.5*float(step)
		var stack := PlateLoad.for_weight(kg)
		check(PlateLoad.matches(stack,kg),"Every legacy bench weight is representable")
	check(PlateLoad.can_add([1.25,1.25,1.25,1.25,1.25],1.25),"Sixth thin pair fits exposed sleeve")
	check(PlateLoad.can_add([50.0,50.0,40.0],1.25),"More than 300 kg fits if sleeve has space")
	actor.set_bench_stack([10.0,5.0],50.0)
	actor.show_weights(6,50.0,Vector3.ZERO,Vector3.ZERO,false)
	check(actor.plates[0].visible and actor.plates[1].visible and not actor.plates[2].visible,"Manual stack stays intact")
	check(actor.plates[0].mesh.get_aabb().size.x>actor.plates[1].mesh.get_aabb().size.x,"Larger plates have larger radius")
	check(actor.plates[5].visible and actor.plates[6].visible,"Symmetric pair geometry")
	actor.set_bench_stack([15.0],50.0)
	actor.show_weights(6,50.0,Vector3.ZERO,Vector3.ZERO,false)
	check(not actor.plates[1].visible,"Same weight different combination refreshes geometry")
	check(PlateLoad.restore([10.0,5.0],50.0)==[10.0,5.0],"Save preserves manual loading")
	# New statics must be reachable and use independent record IDs.
	g.station = 0
	check(g.station_options().has(10) and g.station_options().has(13), "Front lever progressions on both bars")
	g.station = 1
	check(g.station_options().has(14) and g.station_options().has(15) and g.station_options().has(16), "Floor statics accessible")
	var last_demand := 0.0
	for ex in Balance.FRONT_VARIANTS:
		g.exercise = ex
		g.mass = 0.0
		check(g.demand() > last_demand, "Front lever progressions increase demand")
		last_demand = g.demand()
		check(g.uses_grip(), "Front lever requires grip")
		g.update_record(5.0)
		check(g.records.has("%d:0" % ex), "Independent static record")
	for ex in [14,15,16]:
		g.exercise = ex
		check(not g.uses_grip(), "Floor supports use palms, not hanging grip")
	for ex in [10,11,12,13,14,15,16]:
		for step in range(11):
			g.athlete.pose(ex,float(step)/10.0,0.0,1.0,0.0,g.growth)
			check(Vector3(g.athlete.last_pose["hip"]).is_finite(), "Finite new pose")
		check(g.athlete.last_pose["hands"].size() == 2, "Two hand targets")
	# Readiness uses the actual exercise demand, both muscle-up phases and fatigue.
	g.exercise = 7
	g.mass = 0.0
	g.growth.fill(0.0)
	g.fatigue.fill(0.0)
	g.grip_fatigue = 0.0
	g.power_fatigue = 0.0
	var requirements: Array = g.readiness_rows()
	check(requirements.size() == 6, "180 requires four muscle groups, grip and power")
	var back: Dictionary = requirements[0]
	check(is_equal_approx(float(back["target"]),48.0*1.15), "180 target derives from actual demand")
	g.fatigue[0] = 50.0
	var tired_rows: Array = g.readiness_rows()
	check(float(tired_rows[0]["now"]) < float(back["now"]) and is_equal_approx(float(tired_rows[0]["fresh"]),float(back["fresh"])), "Rest and training deficits are separate")
	g.exercise = 8
	check(float(g.readiness_rows()[0]["target"]) > float(back["target"]), "360 requires more strength")
	g.exercise = 2
	var muscle_up: Array = g.readiness_rows()
	var has_press := false
	for row in muscle_up:
		if row["name"] == "Трицепсы":
			has_press = true
	check(has_press, "Muscle-up requirements include press phase")
	for ex in range(Balance.EXERCISE_COUNT):
		g.exercise = ex
		g.mass = 50.0 if ex == 6 else 0.0
		check(not g.readiness_rows().is_empty(), "Every exercise has a readiness estimate")
	g.exercise = 7
	g.mass = 0.0
	g.mounted = true
	g.refresh_readiness()
	check(g.readiness_panel.visible and g.readiness_timing.visible, "Readiness UI visible for tricks")
	g.mounted = false
	g.refresh_readiness()
	check(not g.readiness_panel.visible, "Readiness UI hidden during walking")
	# Four muscle-up variants have distinct demand, timing and records.
	g.station = 0
	var previous_demand := 0.0
	g.mass = 0.0
	g.growth.fill(0.0)
	g.fatigue.fill(0.0)
	for ex in Balance.MUSCLE_UPS:
		g.exercise = ex
		g.reset_set()
		check(g.station_options().has(ex) and g.uses_grip(),"Muscle-up available at pull-up bar")
		check(g.demand(0)>previous_demand,"Muscle-up difficulty increases")
		previous_demand = g.demand(0)
		check(g.readiness_rows().size() >= 4,"Both muscle-up phases have readiness targets")
		g.update_record(1.0)
		check(g.records.has("%d:0" % ex),"Distinct muscle-up record")
		g.athlete.pose(ex,0.5,0.0,1.0,0.0,g.growth)
		check(Vector3(g.athlete.last_pose["hip"]).is_finite(),"Muscle-up pose finite")
		if ex == 19:
			check(Vector3(g.athlete.last_pose["hands"][0]).distance_to(Vector3(-0.32,2.65,0))>0.15,"One arm stays free")
	g.exercise = 18
	g.reset_set()
	g.dynamic_step(0.1,true,false)
	check(g.kip_charge>0.0 and g.height==0.0 and g.reps==0,"Kip must wind up before lifting")
	g.exercise = 17
	g.reset_set()
	g.strength.fill(100.0)
	g.height = 0.40
	g.velocity = 0.5
	g.dynamic_step(0.01,true,true)
	check(g.transitioned and not g.failed,"Assisted crossover accepts early transfer")
	g.exercise = 19
	g.reset_set()
	g.height = 0.40
	g.velocity = 0.5
	g.dynamic_step(0.01,true,true)
	check(g.failed and not g.transitioned,"One-arm crossover requires tighter timing")
	# New advanced exercises must use the existing apparatus and record units.
	g.station = 0
	g.mass = 0.0
	for ex in [20,21]:
		g.exercise = ex
		g.reset_set()
		check(g.station_options().has(ex) and g.uses_grip(),"Advanced move is on the bar")
		check(not g.readiness_rows().is_empty(),"Advanced move readiness")
		g.athlete.pose(ex,1.0,0.0,1.0,0.0,g.growth)
		check(Vector3(g.athlete.last_pose["hip"]).is_finite(),"Advanced pose finite")
		g.update_record(5.0)
		check(g.records.has("%d:0" % ex),"Advanced move record")
	g.exercise = 21
	g.reset_set()
	g.strength.fill(200.0)
	g.fatigue.fill(0.0)
	g.dynamic_step(0.1,true,false)
	check(g.form>0.0 and g.height==0.0 and g.reps==0,"Front pull enters lever first")
	# Detailed records must count measured clean units only.
	g.record_details.clear()
	g.exercise = 0
	g.mass = 10.0
	g.reset_set()
	g.last_ascent_time = 0.9
	g.record_clean_rep()
	g.last_ascent_time = 1.1
	g.record_clean_rep()
	g.finish_record_details()
	var measured: Dictionary = g.record_details["0"]
	check(float(measured["reps"])==2.0 and float(measured["volume"])==20.0,"Clean repetition count and tonnage")
	check(is_equal_approx(float(measured["fastest"]),0.9),"Fastest measured rep")
	check(float(measured["sets"])==1.0,"One measured set")
	g.exercise = 20
	g.reset_set()
	g.record_clean_hold(0.5)
	g.record_clean_hold(0.5)
	check(is_equal_approx(float(g.record_details["20"]["hold"]),1.0),"Hold time counted incrementally")
	var Book = preload("res://record_book.gd")
	var ranking: Array = Book.rank_records([{"name":"Ты","records":{"0:0:0":5,"0:20:0":100}},{"name":"NPC","records":{"0:0:0":7,"0:0:2":99}}],0,0.0,0)
	check(ranking.size()==2 and ranking[0]["name"]=="NPC" and float(ranking[1]["value"])==5.0,"Board compares same grip and load")
	g.record_book.open_book(g.records,g.record_details,[{"name":"Ты","records":g.records}])
	g.record_book.select_page(Book.RECORDS)
	g.record_book.open_exercise(0)
	check(g.record_book.detail_ex==0 and g.record_book.list.get_child_count()>0,"Detailed record view renders")
	g.record_book.select_page(Book.RANKING)
	check(g.record_book.list.get_child_count()>0,"Competition view renders")
	g.progress_history.clear()
	g.record_history.clear()
	g.total_training=0.0
	g.capture_progress(true)
	g.total_training=61.0
	g.strength[0]+=2.0
	g.capture_progress()
	check(g.progress_history.size()==2 and g.progress_history[0].size()==16+Balance.EXERCISE_COUNT,"Measured progress snapshots")
	g.exercise=0
	g.mass=0.0
	g.reset_set()
	g.records.erase(g.record_key())
	g.update_record(1.0)
	g.update_record(2.0)
	g.commit_record_notice()
	check(g.record_history.size()==1 and float(g.record_history[0][4])==2.0,"One notice per improved set")
	g.record_book.open_book(g.records,g.record_details,[],g.progress_history,g.record_history)
	g.record_book.select_page(Book.HISTORY)
	g.record_book.history_metric.select(1)
	g.record_book.rebuild_loads()
	check(g.record_book.list.get_child_count()>0,"History chart renders")
	check(g.record_book.visible,"Detailed and competition views render")
	g.record_book.hide()
	check_hang_entry(g)
	check_transfer_prompt(g)
	g.queue_free()
	await process_frame
	if failures == 0:
		print("Equipment tests OK")
	quit(0 if failures == 0 else 1)

# Use the same offline session and normal mount/effort paths as the HUD.
func check_hang_entry(g: Game) -> void:
	g.athlete.position = Layout.center(0) + Vector3(0, 0, 1.1)
	g.walk_pos = g.athlete.position
	g.grip_fatigue = 0.0
	var before := g.total_training
	var records_before := g.records.duplicate(true)
	var dt := 1.0 / 60.0
	g.toggle_mount()
	check(g.mounted and g.exercise == 9, "Enter bar in the default dead-hang pose")
	g.mount_blend = 1.0
	g._physics_process(dt)
	g.refresh_hud()
	check(not g.active and g.left_panel.visible, "Bar entry keeps the exercise picker open")
	check(g.hold_time == 0.0 and g.total_training == before and g.records == records_before, "Bar selection alone grants no time or records")
	g.choose(0)
	check(g.exercise == 0 and not g.active, "Pull-ups selectable without starting a hang")
	g.choose(9)
	g._physics_process(dt)
	check(g.exercise == 9 and not g.active, "Selecting a dead hang does not start it")
	g.effort_touch = true
	g._physics_process(dt)
	g.effort_touch = false
	g._physics_process(dt)
	check(g.active and g.hold_time > dt, "A deliberate press starts the hang and release does not end it")
	g.effort_touch = true
	g.finish_set()
	var after := g.total_training
	g._physics_process(dt)
	check(not g.active and g.total_training == after, "Held effort must not restart a finished hang")
	g.effort_touch = false
	g._physics_process(dt)
	g.effort_touch = true
	g._physics_process(dt)
	check(g.active, "Releasing and pressing again starts a fresh hang")
	g.effort_touch = false


# Keep all other prerequisites satisfied to exercise the exact Shift power gate.
func check_transfer_prompt(g: Game) -> void:
	g.exercise = 2
	g.station = 0
	g.mounted = true
	g.mount_blend = 1.0
	g.mass = 0.0
	g.grip_strength = 180.0
	g.strength.fill(200.0)
	var threshold := Balance.muscle_up_min_power(g.exercise)
	var cue := "SHIFT — ПЕРЕХОД!"
	for points: float in [32.0, threshold - 0.01, threshold, 64.0]:
		g.reset_set()
		g.fatigue.fill(0.0)
		g.grip_fatigue = 0.0
		g.power_fatigue = 20.0
		g.explosive_power = points
		g.active = true
		g.height = 0.5
		g.velocity = 0.9
		g.previous_control = false
		g.effort_touch = false
		g.refresh_readiness()
		check(g.readiness_timing.text != cue, "No transition without an active pull")
		g.effort_touch = true
		g.velocity = Balance.muscle_up_min_speed(g.exercise) - 0.01
		g.refresh_readiness()
		check(g.readiness_timing.text != cue, "No transition below the speed threshold")
		g.velocity = 0.9
		g.refresh_readiness()
		var available := points >= threshold
		check((g.readiness_timing.text == cue) == available, "Shift follows raw power: %s" % points)
		check((g.readiness_meter.theme_type_variation == &"DvorFatigue") != available, "Warn on unmet raw power gate")
		if points == threshold - 0.01:
			check(g.readiness_timing.text.contains(Game.power_text(points)) and Game.power_text(points) != Game.power_text(threshold), "Never round an unmet threshold up")
		g.dynamic_step(1.0 / 60.0, true, true)
		g.refresh_hud()
		check(g.readiness_meter.visible == available, "No green readiness meter after failure")
		check((g.finish_attempt.theme_type_variation == &"DvorPrimary") == g.failed, "Primary action follows attempt state")
		check(g.transitioned == available and g.failed != available, "Prompt agrees with the actual transfer: %s" % points)
		check(g.readiness_timing.text != cue, "No stale Shift in press or failure state")
	g.effort_touch = false
