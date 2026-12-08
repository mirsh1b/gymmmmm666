extends SceneTree
# Run: godot --headless --path . --script res://tools/gameplay_test.gd
const Game = preload("res://game.gd")
const Progression = preload("res://progression.gd")
const PerformanceModel = preload("res://performance.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	# Do not mount Game into the scene tree: no real save file is loaded.
	var g := Game.new()
	check(is_equal_approx(PerformanceModel.grip_ratio(100.0,42.0,68.5),1.0),"Grip failure is relative to load, not a fixed fatigue percentage")
	check(PerformanceModel.grip_ratio(100.0,42.0,70.0)<1.0 and PerformanceModel.grip_ratio(100.0,42.0,60.0)>1.0,"Heavier load slips sooner at the same fatigue")
	g.exercise = 0
	g.reset_set()
	g.consume(0.5, g.weights(), 1.0, true)
	check(float(g.fatigue[0]) > 0.0, "Partial effort should fatigue muscles")
	check(float(g.pending_work[0]) > 0.0, "Productive movement should accumulate pending work")
	check(float(g.earned_work[0]) == 0.0, "Unfinished motion must not award training stimulus")
	g.reset_set()
	check(float(g.pending_work[0]) == 0.0, "Abandoned movement must discard pending work")
	g.consume(100.0, g.weights(), 1.0, true)
	g.credit_work(3.2)
	check(float(g.earned_work[0]) > 0.0 and float(g.earned_work[0]) <= 3.2, "Clean rep stimulus must be capped")
	check(float(g.pending_work[0]) == 0.0, "Credited work must not be awarded twice")
	g.credit_work(3.2)
	check(float(g.earned_work[0]) <= 3.2, "Empty credit must not duplicate stimulus")
	g.reset_set()
	g.consume(1.0, g.weights(), 1.0, false)
	check(float(g.pending_work[0]) == 0.0, "Unproductive time must not accumulate stimulus")

	g.fatigue = [80.0, 60.0, 40.0, 20.0, 0.0, 0.0]
	g.resting = true
	g.recover_step(1.0)
	check(is_equal_approx(float(g.fatigue[0]), 75.0), "Active rest should recover 5 points per second")
	g.resting = false
	g.recover_step(1.0)
	check(is_equal_approx(float(g.fatigue[0]), 73.5), "Passive recovery should be gradual")
	g.control_cooldown = 0.0
	check(not g.control_attempt(g.weights(), false), "Premature correction should fail")
	check(g.control_cooldown > 0.0, "Premature correction should incur cooldown")
	check(not g.control_attempt(g.weights(), true), "Rapid second correction should fail")
	g.control_cooldown = 0.0
	check(g.control_attempt(g.weights(), true), "Well-timed correction should work")

	g.reset_set()
	g.exercise = 3
	g.consume(1.0, g.weights(), 1.0, true)
	g.hold_time = 1.0
	g.credit_hold()
	check(float(g.earned_work[5]) == 0.0, "Short static attempt should award nothing")
	g.hold_time = 2.0
	g.credit_hold()
	check(float(g.earned_work[5]) > 0.0, "Valid continuous hold should award stimulus")

	var records := {"0:0:1": 8.0, "0:25:0": 8.0, "6:200": 5.0, "9:0": 15.0}
	var done := Progression.completed(records)
	check(bool(done["pull"]) and bool(done["hang"]), "Tree should recognize existing records and grip variants")
	check(bool(done["pullw"]), "Heavier weighted records should satisfy lower milestones")
	check(bool(done["bench100"]), "Bench records store total weight in half-kg units")
	check(not bool(done["mu"]), "Unachieved goals must remain incomplete")
	check(Progression.best({"0:20:0": 10.0}, 0, 0.0) == 0.0, "Weighted reps must not count as bodyweight records")
	check(not Progression.recommended({}).is_empty(), "Empty save must have a recommended goal")
	g.free()
	if failures == 0:
		print("Gameplay tests OK")
	quit(0 if failures == 0 else 1)
