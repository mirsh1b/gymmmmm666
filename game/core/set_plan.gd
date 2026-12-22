extends RefCounted
## Local controls for one athlete. No save keys, network operations or passive rewards.
const Balance = preload("res://training_balance.gd")
const HOLD_LIMIT := 120
const TEMPO_NAMES := ["Свободный темп", "2 с вверх / 2 с вниз", "Быстрее вверх / 3 с вниз"]
const TEMPOS := [Vector2.ZERO, Vector2(2.0,2.0), Vector2(0.0,3.0)]
var tempo := 0
var hold_goal := 0
var auto_finish := false
var latched := false
var wait_release := false

func reset(raw_effort: bool) -> void:
	latched = false
	wait_release = raw_effort

func effort(raw: bool) -> bool:
	if wait_release:
		if not raw:wait_release=false
		return false
	return raw or latched

static func supports_pace(ex: int) -> bool:
	# Leave explosive turnover/catch windows and isometric clocks on real time.
	return ex not in [7,8,9] and ex not in Balance.STATICS and not Balance.has_transfer(ex)

func limit_speed(speed: float, ex: int) -> float:
	if tempo <= 0 or tempo>=TEMPOS.size() or not supports_pace(ex):return speed
	var times:Vector2=TEMPOS[tempo]
	var seconds := times.x if speed>=0.0 else times.y
	# A cadence ceiling can slow a limb but never lift a heavier load or accelerate it.
	if seconds<=0.0:return speed
	return signf(speed)*minf(absf(speed),1.0/seconds)

static func timed(g: Node) -> bool:
	return int(g.exercise)==9 or (bool(g.call("timed_technique")) if g.has_method("timed_technique") else int(g.exercise) in Balance.STATICS)

func extend_goal() -> void:
	if hold_goal>0:hold_goal=mini(HOLD_LIMIT,hold_goal+5)

func goal_reached(actual_hold: float) -> bool:
	return hold_goal>0 and actual_hold+0.000001>=float(hold_goal)

static func scored_attempt(g: Node) -> bool:
	return g.sport_meet.locked() or (is_instance_valid(g.npc_crowd) and g.npc_crowd.duel_active())

func should_stop(g: Node) -> bool:
	if not auto_finish or hold_goal<=0 or not g.mounted or not g.active or g.failed or g.hold_broken or g.dismounting or g.death_time>0.0 or g.slip_time>0.0 or not timed(g):
		return false
	# A target never forfeits a scored attempt on behalf of the player.
	if scored_attempt(g):
		return false
	return goal_reached(float(g.hold_time))
