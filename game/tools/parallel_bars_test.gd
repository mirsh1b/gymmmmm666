extends SceneTree
## Focused regression test for parallel bars (5, 34, 35, 36):
## classic dip polish (tempo descent, sway rejection message, weighted leg tuck),
## L-sit static hold, knee raises dynamic reps, Russian dips weighted top-start,
## station mapping, journal/balance parity and 34->37 save compatibility.
const Game = preload("res://game.gd")
const Slots = preload("res://save_slots.gd")
const Balance = preload("res://training_balance.gd")
const Bars = preload("res://parallel_bars.gd")
const Stations = preload("res://station_layout.gd")
const Physique = preload("res://anatomical_physique.gd")
const Book = preload("res://journal/record_data.gd")
const Foley = preload("res://environment/district_foley.gd")

var checks := 0
var failures := 0

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("_run")

func _step(g: Node, effort: bool, tap: bool = false, dt: float = 1.0 / 60.0) -> void:
	g.effort_touch = effort
	g.control_touch = tap
	g.step_exercise(dt)

func _run() -> void:
	expect(Balance.EXERCISE_COUNT == 37, "EXERCISE_COUNT appended cleanly to 37")
	expect(Book.EXERCISES.size() == 37, "Record book covers all 37 exercises")
	expect(Physique.REGION_LOADS.size() == 37, "Anatomical map covers all 37 exercises")
	for ex in Bars.ALL:
		expect(Stations.family(ex) == 5, "Parallel bar exercise %d maps to station 5" % ex)
		expect(Foley.equipment_kind(ex, true, 0.0) == "bar_creak", "Parallel bar foley for %d" % ex)
	expect(Bars.L_SIT in Balance.STATICS, "Parallel bar L-sit is a static hold")
	expect(Bars.max_weight(Bars.RUSSIAN_DIP) == 40.0, "Russian dips allow belt weight up to 40 kg")

	var g := Game.new()
	var dir := "user://parallel_bars_test_%d" % Time.get_ticks_usec()
	g.save_store = Slots.new(dir, dir.path_join("unused.json"))
	g.slot_index = 1
	root.add_child(g)
	await process_frame
	g.set_process(false)
	g.set_physics_process(false)
	g.npc_crowd.set_process(false)

	g.walk_pos = Stations.center(1) + Vector3(0, 0, 1.05)
	g.athlete.position = g.walk_pos
	g.toggle_mount()
	for _i in 85:
		g._physics_process(1.0 / 60.0)
	expect(g.mounted and g.station == 5, "Mounted real parallel bars station")
	expect(g.station_options() == [5, 34, 35, 36], "Parallel bars offer all 4 exercises")

	# 1. Classic dips (5): tempo descent respected & sloppy sway message fixed
	g.choose(5)
	g.strength.fill(90.0)
	g.endurance.fill(90.0)
	g.fatigue.fill(0.0)
	g.set_plan.tempo = 1 # 2s up / 2s down
	for _i in 30:
		_step(g, false)
	expect(g.height > 0.45 and g.height < 0.85, "Dip tempo slows controlled descent")
	for _i in 180:
		_step(g, false)
	expect(g.dip_lowered and g.height <= 0.0, "Dip reaches bottom with tempo enabled")
	g.set_plan.tempo = 0
	g.sway = 0.90
	for _i in 120:
		_step(g, true)
		if not g.dip_lowered:
			break
	expect(g.reps == 0 and g.message.contains("не засчитан"), "Sloppy dip does not claim clean rep")

	# 2. Classic dip weighted pose keeps hands pinned on 1.20m rails
	for mass in [0.0, 20.0]:
		g.athlete.pose(5, 0.0, 0.0, 1.0, mass, g.growth)
		var h0: Vector3 = g.athlete.last_pose["hands"][0]
		expect(absf(h0.y - 1.20) < 0.001 and absf(absf(h0.x) - 0.35) < 0.001, "Dip bottom rail contact")
	g.athlete.pose(5, 0.0, 0.0, 1.0, 0.0, g.growth)
	var ankle_bw: Vector3 = g.athlete.last_pose["ankles"][0]
	g.athlete.pose(5, 0.0, 0.0, 1.0, 30.0, g.growth)
	var ankle_wt: Vector3 = g.athlete.last_pose["ankles"][0]
	expect(ankle_wt.z > ankle_bw.z, "Weighted dip tucks shins behind hanging belt")

	# 3. Parallel bar L-sit (34)
	g.choose(Bars.L_SIT)
	g.fatigue.fill(0.0)
	for _i in 240:
		_step(g, true, g.height >= 0.99 and g.form <= 0.94 and g.control_cooldown <= 0.0)
		if g.best_hold >= 2.1:
			break
	expect(g.best_hold >= 2.0 and g.records.get("34:0", 0.0) >= 2.0, "L-sit credits clean hold seconds")

	# 4. Parallel bar knee raises (35)
	g.choose(Bars.KNEE_RAISE)
	g.fatigue.fill(0.0)
	for _i in 120:
		_step(g, true)
		if g.reached_top:
			break
	for _i in 150:
		_step(g, false)
		if g.reps >= 1:
			break
	expect(g.reps == 1 and g.records.get("35:0", 0.0) >= 1.0, "Knee raises credit clean rep")

	# 5. Russian dips (36) with dip belt
	g.choose(Bars.RUSSIAN_DIP)
	g.fatigue.fill(0.0)
	g.refresh_hud()
	expect(g.weight_row.visible and g.weight_text.text.begins_with("Пояс +"), "Russian dips expose belt weight UI")
	g.change_weight(1)
	expect(is_equal_approx(g.mass, 2.5), "Russian dips accept 2.5 kg belt increment")
	for _i in 150:
		_step(g, false)
		if g.dip_lowered:
			break
	expect(g.dip_lowered and g.message.contains("предплечьях"), "Russian dip bottom prompt mentions forearms")
	for _i in 200:
		_step(g, true)
		if g.reps >= 1:
			break
	expect(g.reps == 1 and g.records.get("36:5", 0.0) >= 1.0, "Russian dips credit weighted rep")

	# 6. Legacy 34-slot progress_history migrates cleanly to 37-slot width
	var old_row := []
	old_row.resize(50)
	old_row.fill(0.0)
	old_row[0] = 10.0
	old_row[16] = 42.0
	var migrated := Book.clean_history([old_row], false)
	expect(migrated.size() == 1 and migrated[0].size() == 53 and float(migrated[0][16]) == 42.0, "34-exercise history row migrates cleanly to 37")

	g.queue_free()
	await create_timer(0.1).timeout
	print("PARALLEL_BARS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
