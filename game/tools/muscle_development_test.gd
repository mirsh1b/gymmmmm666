extends SceneTree
# Real player and resident ledgers, not a second implementation of their maths.
const Game = preload("res://game.gd")
const NPC = preload("res://npc_training.gd")
const P = preload("res://anatomical_physique.gd")
const B = preload("res://training_balance.gd")
var errors := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func _initialize() -> void: call_deferred("_run")

func same_values(a: Array, b: Array) -> bool:
	if a.size() != b.size(): return false
	for i in a.size():
		if absf(float(a[i]) - float(b[i])) > 0.000000001: return false
	return true

func match_actors(ex: int, grip: int, phase: bool, prototype: Dictionary) -> void:
	var g := Game.new()
	g.exercise = ex
	g.grip = grip
	g.reset_set()
	g.mass = 32.5 if ex in [6, 22] else (5.0 if B.max_weight(ex) > 0.0 else 0.0)
	g.transitioned = phase
	g.fatigue = [56., 37., 20., 64., 43., 18.]
	g.recent_dose = [8., 4., 1., 9., 7., 11.]
	g.technique = 0.92
	g.sway = 0.26
	g.form = 0.96
	g.active = true
	var n := prototype.duplicate(true)
	n.strength = g.strength.duplicate()
	n.endurance = g.endurance.duplicate()
	n.growth = g.growth.duplicate()
	n.fatigue = g.fatigue.duplicate()
	n.recent = g.recent_dose.duplicate()
	n.grip = g.grip_strength
	n.grip_endurance = g.grip_endurance
	n.physique = P.clean({}, n.growth)
	var a := {"ex": ex, "kg": g.mass, "grip": grip, "reps": 0}
	NPC.reset_set(a)
	a.transition = phase
	a.form = g.form
	a.technique = g.technique
	a.sway = g.sway
	for _frame in 12:
		g.consume(1.0/60, g.weights(), 1.0, true)
		NPC.consume(n, a, 1.0/60, 1.0, true)
		if g.uses_grip():
			check(g.grip_step(1.0/60, true) == NPC.grip_step(n, a, 1.0/60, true), "Shared grip limit")
	check(same_values(g.pending_work, a.pending_s) and same_values(g.pending_growth, a.pending_g)
		and same_values(g.pending_endurance, a.pending_e), "Same productive phase: %d / %d / %s" % [ex, grip, phase])
	g.credit_work(3.2)
	NPC.credit(n, a, 3.2, 1.0)
	check(same_values(g.earned_growth, a.earned_g) and same_values(g.recent_dose, n.recent),
		"Same adaptive dose and debt: %d" % ex)
	g.finish_set()
	NPC.apply_earned(n, a)
	var regions := P.region_values(g.physique)
	check(same_values(regions, P.region_values(n.physique)) and same_values(g.strength, n.strength)
		and same_values(g.endurance, n.endurance) and same_values(g.growth, n.growth), "Same lasting adaptation: %d" % ex)
	var loads := P.region_loads(ex, grip)
	for region in 8:
		if loads[region] == 0:
			check(regions[region] == 0., "Excluded region stayed unchanged: %d / %d" % [ex, region])
	var packet := P.packet(g.physique, P.zero6(), 0.0)
	check(packet.size() == 25 and same_values(P.region_values(P.unpack(packet, g.growth)), regions),
		"Eight existing scores in the unchanged wire/legacy schema")
	g.free()

# A value is the actually earned local growth dose, before set-end adaptation.
func pull(seconds: float, extra_kg: float = 0.0, opts: Dictionary = {}) -> Dictionary:
	var g := Game.new()
	g.exercise = 0
	g.reset_set()
	g.mass = extra_kg
	g.technique = opts.get("technique", 1.0)
	g.sway = opts.get("sway", 0.0)
	g.fatigue[0] = opts.get("back_fatigue", 0.0)
	g.recent_dose[0] = opts.get("back_debt", 0.0)
	g.growth.fill(float(opts.get("growth", 0.0)))
	var rest := float(opts.get("rest", 0.0))
	if rest > 0.0:
		g.resting = true
		g.recover_step(rest)
		g.decay_training_dose(rest)
	# Exercise.dynamic_step charges more effort for sway, even on a clean rep.
	var effort := (1.0 + extra_kg / 65.0) * (1.0 + g.sway * 0.4)
	for _rep in int(opts.get("reps", 1)):
		g.consume(seconds, g.weights(), effort, true)
		g.credit_work(3.2)
	var result := {"dose": g.earned_growth.duplicate(), "spent": g.work.duplicate()}
	g.free()
	return result

func _run() -> void:
	var prototype: Dictionary = NPC.create_roster()[0]
	for ex in B.EXERCISE_COUNT:
		for grip in (range(3) if ex == 0 else [0]):
			match_actors(ex, grip, false, prototype)
			if B.has_transfer(ex): match_actors(ex, grip, true, prototype)
	var clean := pull(0.35)
	var sway := pull(0.35, 0.0, {"sway": 0.6})
	check(sway.spent[0] > clean.spent[0] and sway.dose[0] < clean.dose[0], "Wobble costs more but cannot farm growth")
	check(pull(0.35, 0.0, {"technique": 0.82}).dose[0] < clean.dose[0], "Less tidy accepted pull earns less")
	check(pull(0.70).dose[0] > clean.dose[0] and pull(0.35, 0, {"reps": 2}).dose[0] > clean.dose[0], "Tension time and clean volume accumulate")
	check(pull(0.35, 10.0).dose[0] > clean.dose[0] and pull(0.35, 0, {"growth": 0.35}).dose[0] > clean.dose[0],
		"External and body load independently affect a bodyweight rep")
	var tired := pull(0.35, 0, {"back_fatigue": 85.0, "back_debt": 25.0})
	check(tired.dose[0] < clean.dose[0] and tired.dose[3] == clean.dose[3], "Local back exhaustion doesn't punish biceps")
	check(pull(0.35, 0, {"back_fatigue": 85.0, "back_debt": 25.0, "rest": 20.0}).dose[0] > tired.dose[0], "An actual rest restores productive capacity")
	var beginner := P.clean({}, P.zero6())
	var seasoned := P.clean({}, [0.8, 0.8, 0.8, 0.8, 0.8, 0.8])
	var old: float = P.region_values(seasoned)[4]
	P.growth_step(beginner, clean.dose, 0, 0, false)
	P.growth_step(seasoned, clean.dose, 0, 0, false)
	check(float(P.region_values(seasoned)[4]) - old < float(P.region_values(beginner)[4]), "Seasoned local muscle progresses more slowly for the same work")
	print("Muscle development: %d checks, %d failures" % [checks, errors])
	quit(1 if errors else 0)
