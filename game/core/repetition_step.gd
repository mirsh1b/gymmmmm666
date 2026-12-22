extends RefCounted
## Bridge from the short-lived rep clock to the existing authoritative
## strength, movement and scoring logic. Does not write to the save or net state.
const State = preload("res://core/session_state.gd")
const Exercise = preload("res://core/exercise.gd")
const Rep = preload("res://repetition_biomechanics.gd")

static func advance(g: State, clock: Rep, dt: float, effort: bool, tap: bool, squat: bool) -> void:
	var weights := g.weights()
	var load := Rep.local_load(g.fatigue, weights, g.power_fatigue)
	var active_dt := clock.movement_dt(dt, g.exercise, effort, g.height, load)
	if active_dt <= 0.0:
		# A one-frame button edge during bracing must survive until movement.
		if tap and effort and clock.phase == Rep.Phase.PREPARE:
			clock.buffered_tap = true
		return
	var use_tap := tap or (effort and clock.buffered_tap)
	clock.buffered_tap = false
	var force := g.squat_capacity() if squat else (g.bench_limit() if g.exercise == 6 else g.capacity(weights))
	var ratio := force / maxf(1.0, g.demand())
	if effort and not g.reached_top and g.height < 0.999 and Rep.exhausted_stall(load, ratio, g.height):
		clock.phase = Rep.Phase.RETURN
		g.velocity = 0.0
		g.discard_pending()
		if g.exercise == 6:
			g.bench_failed = true
		g.fail("Усталость: не удалось завершить повтор.")
		return
	if effort and not g.reached_top:
		g.sway = clampf(g.sway + active_dt * Rep.stability_rate(load, ratio, g.height), 0.0, 1.0)
	var reps_before := g.reps
	if squat:
		Exercise.squat_step(g, active_dt, effort, use_tap)
	else:
		Exercise.dynamic_step(g, active_dt, effort, use_tap)
	clock.observe(g.height, effort, g.height >= 0.999 and (effort or g.velocity >= 0.0), g.reps > reps_before, load)
