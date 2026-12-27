extends SceneTree
# Run: godot --headless --path . --script res://tools/performance_test.gd
const Game = preload("res://game.gd")
const WorkoutPerformance = preload("res://performance.gd")
const Balance = preload("res://training_balance.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func pull_set(trained: bool) -> Array:
	# Exercise the actual game state machine without mounting the scene or
	# loading/writing the player's save. Automatic input mimics clean reps.
	var g := Game.new()
	if trained:
		g.strength = [42.0,42.0,42.0,42.0,42.0,42.0]
		g.endurance = [40.0,40.0,40.0,40.0,40.0,40.0]
		g.growth = [0.08,0.08,0.08,0.08,0.08,0.08]
		g.grip_strength = 105.0
		g.grip_endurance = 45.0
		g.explosive_power = 40.0
	g.exercise = 0
	g.reset_set()
	g.active = true
	var times := []
	var dt := 1.0 / 60.0
	for tick in range(60 * 90):
		g.control_cooldown = maxf(0.0, g.control_cooldown - dt)
		var effort: bool = not g.reached_top
		if not g.grip_step(dt, effort or g.height > 0.0):
			break
		var tap: bool = g.sway >= 0.27 and g.control_cooldown <= 0.0
		var was_top: bool = g.reached_top
		g.dynamic_step(dt, effort, tap)
		if g.reached_top and not was_top:
			times.append(g.last_ascent_time)
		if g.failed:
			break
	var result := [g.reps, times]
	g.free()
	return result

func muscle_up_attempt(power: float) -> Array:
	var g := Game.new()
	g.exercise = 2
	g.strength.fill(80.0)
	g.endurance.fill(80.0)
	g.grip_strength = 180.0
	g.explosive_power = power
	g.reset_set()
	g.height = 0.52
	g.velocity = 0.80
	g.dynamic_step(1.0 / 60.0, true, true)
	var result: Array = [g.transitioned, g.failed, g.message]
	g.free()
	return result

func check_trick_charge(ex: int) -> void:
	var g := Game.new()
	g.exercise = ex
	g.strength.fill(78.0 if ex == 8 else 62.0)
	g.endurance.fill(65.0)
	g.explosive_power = 52.0
	g.reset_set()
	g.active = true
	var dt := 1.0 / 60.0
	for tick in range(240):
		g.trick_step(dt, true, false)
		if g.trick_power == 1.0:
			break
	check(g.trick_power == 1.0 and g.pending_power > 0.0, "Actual spin-up earns pending explosive work")
	var powered := g.pending_power
	var productive := g.pending_mastery_seconds
	var tired := g.power_fatigue
	for tick in range(120):
		g.trick_step(dt, true, false)
	check(is_equal_approx(g.pending_power, powered), "No extra explosive work for waiting at full swing")
	check(is_equal_approx(g.pending_mastery_seconds, productive) and g.power_fatigue > tired, "Waiting is still tiring but not productive movement")
	check(g.earned_power == 0.0, "Pending swing work still requires a successful catch")
	g.free()

func _run() -> void:
	check_trick_charge(7)
	check_trick_charge(8)
	check(WorkoutPerformance.power_training_stimulus(0, 1.2, 0.5) == 0.0, "Slow reps must not train explosive power")
	check(WorkoutPerformance.power_training_stimulus(0, 1.2, 1.0) > 0.0, "Fast challenging pull-ups train explosive power")
	check(WorkoutPerformance.power_training_stimulus(9, 1.2, 1.4) == 0.0, "Static holds do not train explosive power")
	check(WorkoutPerformance.power_training_stimulus(0, 1.8, 1.2) < WorkoutPerformance.power_training_stimulus(0, 1.2, 1.2), "Very easy reps give less power stimulus")
	var eligible:=0
	for ex in range(Balance.EXERCISE_COUNT):
		var dynamic:=not ex in Balance.STATICS and ex!=9
		var stimulus:=WorkoutPerformance.power_training_stimulus(ex,1.2,1.15)
		check((stimulus>0.0)==dynamic,"Dynamic/static eligibility %d"%ex)
		check(WorkoutPerformance.power_training_stimulus(ex,1.2,.5)==0.0,"Slow motion cannot train power %d"%ex)
		check(WorkoutPerformance.power_training_stimulus(ex,2.1,1.15)==0.0,"Very easy work cannot train power %d"%ex)
		if dynamic:eligible+=1
	check(eligible==22,"Exactly the 22 completed dynamic exercises are power eligible")
	check(WorkoutPerformance.power_factor(1000.0, 0.0) <= WorkoutPerformance.POWER_FACTOR_MAX, "Explosive power has a controlled speed cap")
	check(Balance.muscle_up_min_power(2) > Balance.muscle_up_min_power(17), "Strict muscle-up needs more power than assisted")
	check(Balance.muscle_up_min_power(19) > Balance.muscle_up_min_power(2), "One-arm muscle-up needs much more power")
	var weak_attempt := muscle_up_attempt(32.0)
	check(bool(weak_attempt[1]) and not bool(weak_attempt[0]) and str(weak_attempt[2]).contains("взрывной"), "Player cannot muscle-up without trained explosive power")
	var trained_attempt := muscle_up_attempt(48.0)
	check(bool(trained_attempt[0]) and not bool(trained_attempt[1]), "Trained explosive power unlocks the strict muscle-up")
	check(WorkoutPerformance.concentric_speed(1.8, 40.0, 0.0, 0.5, 0.0) > WorkoutPerformance.concentric_speed(1.2, 32.0, 0.0, 0.5, 0.0), "Strength reserve should make easy repetitions faster")
	check(WorkoutPerformance.concentric_speed(1.2, 32.0, 0.0, 0.5, 0.0) < WorkoutPerformance.concentric_speed(1.2, 32.0, 0.0, 0.0, 0.0), "Sticking point should slow heavy repetitions")
	check(WorkoutPerformance.acceleration(60.0, 0.0) > WorkoutPerformance.acceleration(32.0, 0.0), "Power should improve acceleration")
	check(WorkoutPerformance.acceleration(60.0, 70.0) < WorkoutPerformance.acceleration(60.0, 0.0), "Fatigue should reduce acceleration")
	check(WorkoutPerformance.grip_cost(78.0, 32.0, 70.0) > WorkoutPerformance.grip_cost(78.0, 32.0, 50.0), "Additional weight should tire grip faster")
	check(WorkoutPerformance.grip_cost(78.0, 60.0, 50.0) < WorkoutPerformance.grip_cost(78.0, 32.0, 50.0), "Grip endurance should lower fatigue cost")
	check(WorkoutPerformance.grip_ratio(78.0, 80.0, 50.0) < 1.0, "Exhausted grip should fail independently of pulling muscles")
	var g := Game.new()
	g.exercise = 0
	g.reset_set()
	g.grip_step(0.5, true)
	g.power_work(0.5, 1.4, 1.4)
	check(g.pending_grip > 0.0 and g.pending_power > 0.0, "Productive movement should accumulate pending attributes")
	check(g.earned_grip == 0.0 and g.earned_power == 0.0, "Partial movement must not award attributes")
	g.credit_work(3.2)
	check(g.earned_grip > 0.0 and g.earned_power > 0.0, "Clean rep should credit grip and power")
	g.reset_set()
	check(g.pending_grip == 0.0 and g.pending_power == 0.0 and g.earned_grip == 0.0 and g.earned_power == 0.0, "Reset should discard set stimulus")
	g.grip_fatigue = 60.0
	g.power_fatigue = 30.0
	g.resting = true
	g.recover_step(1.0)
	check(is_equal_approx(g.grip_fatigue, 55.0) and is_equal_approx(g.power_fatigue, 25.0), "Rest must recover both attributes gradually")
	g.free()
	var beginner := pull_set(false)
	var trained := pull_set(true)
	print("Beginner reps/times: ", beginner, " trained: ", trained)
	check(int(beginner[0]) >= 2 and int(beginner[0]) <= 5, "Beginner should manage only a few clean reps")
	check(int(trained[0]) >= 9, "Trained athlete should be able to do about ten or more")
	if not beginner[1].is_empty() and trained[1].size() >= 5:
		check(float(trained[1][0]) < float(beginner[1][0]) * 0.85, "Trained first rep should be noticeably faster")
		check(float(trained[1][-1]) > float(trained[1][0]) * 1.15, "Last rep should slow with fatigue")
	else:
		check(false, "Not enough repetitions to verify tempo")
	quit(0 if failures == 0 else 1)
