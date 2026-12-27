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
# A neutral 50% is the original controller exactly. This is intended effort,
# not the athlete's earned explosive-power stat and not a direct payout.
var explosive_percent:=50
var active_explosive_percent:=-1

static func supports_explosive(ex:int)->bool:
	return ex>=0 and ex<Balance.EXERCISE_COUNT and ex!=9

func set_explosive(value:int)->bool:
	if active_explosive_percent>=0:return false
	explosive_percent=clampi(value,0,100)
	return true

func begin_explosive(scored:bool=false)->void:
	if active_explosive_percent<0:active_explosive_percent=50 if scored else explosive_percent

func explosive_fraction(ex:int)->float:
	if not supports_explosive(ex):return .5
	return float(active_explosive_percent if active_explosive_percent>=0 else explosive_percent)/100.

func explosive_speed(ex:int)->float:
	var p:=explosive_fraction(ex)
	return lerpf(.62,1.,p*2.) if p<=.5 else lerpf(1.,1.28,(p-.5)*2.)

func explosive_acceleration(ex:int)->float:
	var p:=explosive_fraction(ex)
	return lerpf(.75,1.,p*2.) if p<=.5 else lerpf(1.,1.25,(p-.5)*2.)

func explosive_fatigue(ex:int)->float:
	var p:=explosive_fraction(ex)
	return lerpf(.80,1.,p*2.) if p<=.5 else lerpf(1.,1.35,(p-.5)*2.)

# Any extra explosive dose is based on actual motion relative to the neutral
# speed limit at this load, fatigue, phase and chosen cadence, never the
# requested percentage alone. Squared velocity represents the realized
# explosive mechanical work. Neutral 50% is byte-for-byte unchanged.
func realized_power(ex:int,speed:float,neutral_speed:float)->float:
	var p:=explosive_fraction(ex)
	if p==.5 or neutral_speed<=0.0:return 1.0
	var realized:=clampf(maxf(speed,0.)/neutral_speed,0.,1.28)
	return pow(minf(realized,1.),2.) if p<.5 else pow(maxf(realized,1.),2.)

# Faster uncredited entry/charge should not be free: compensate the
# shorter travel time with realized speed and effort cost, without awarding
# a separate skill or power unit for reaching the start posture.
func entry_cost(ex:int,actual_speed:float,neutral_speed:float)->float:
	if explosive_fraction(ex)==.5 or neutral_speed<=0.0:return 1.0
	return maxf(0.,actual_speed/neutral_speed)*explosive_fatigue(ex)

# An explosive posture entry costs up to two reserve units per completed
# normalized range (scaled by actual progress). It never awards power.
func entry_power_cost(ex:int,progress:float)->float:
	return 2.0*maxf(0.,2.*(explosive_fraction(ex)-.5))*maxf(progress,0.)

func release_input(raw_effort:bool)->void:
	latched=false
	wait_release=raw_effort

func reset(raw_effort: bool) -> void:
	release_input(raw_effort)
	active_explosive_percent=-1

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
