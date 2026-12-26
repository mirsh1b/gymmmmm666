extends RefCounted
# Compressed training adaptation for a game, not a medical model.
# Progress is earned from clean, local workload rather than elapsed time,
# level points or the number of times "finish set" is pressed.
# One adaptation multiplier at payout, never on raw dose, fatigue, or the real mastery clock.
# Shared by residents, player and each anatomical channel. No credit for idle/failed work.
const ADAPTATION_RATE = 1.25
const MAX_GROWTH=1.6
const MAX_BODY_MASS=130.0
const MASS_WEIGHTS=[0.23,0.20,0.15,0.11,0.13,0.18]

static func body_mass(growth: Array) -> float:
	var sum:=0.0
	for i in range(mini(6,growth.size())):
		sum+=clampf(float(growth[i]),0.0,MAX_GROWTH)*float(MASS_WEIGHTS[i])
	return minf(MAX_BODY_MASS,50.0+50.0*sum)

const BASE_STRENGTH = [32.0, 30.0, 28.0, 30.0, 28.0, 30.0]
const BASE_ENDURANCE = [32.0, 42.0, 32.0, 32.0, 42.0, 26.0]

# Once the athlete actually sustains 15 clean pull-ups, settling into a rhythm
# gradually reduces the *next* rep's fatigue cost. It never refunds fatigue,
# boosts the earned dose, or changes the first 15 reps of any set.
const LONG_PULL_FATIGUE_FLOOR := 0.70
static func pull_set_fatigue(completed_reps: int) -> float:
	if completed_reps <= 14:
		return 1.0
	var t := clampf(float(completed_reps - 14) / 16.0, 0.0, 1.0)
	return lerpf(1.0, LONG_PULL_FATIGUE_FLOOR, t * t * t)

static func strength_stimulus(relative: float) -> float:
	# Very easy movements are mainly endurance practice.
	return smoothstep(0.25, 0.90, relative)

static func endurance_stimulus(relative: float) -> float:
	# Moderate sustained loading develops endurance; extremely heavy
	# efforts have less endurance transfer per unit of work.
	return smoothstep(0.10, 0.55, relative) * (1.0 - 0.45 * smoothstep(0.85, 1.50, relative))

static func growth_stimulus(relative: float) -> float:
	return smoothstep(0.22, 0.75, relative) * (1.0 - 0.20 * smoothstep(1.0, 1.6, relative))

static func reserve_factor(recent: float) -> float:
	# A rolling local dose discourages endless same-muscle spam and
	# splitting a set into single repetitions for bonus gains.
	return 0.55 + 0.45 / (1.0 + maxf(recent, 0.0) / 18.0)

# Preserve the beginner curve. Gradually soften the late grind without
# changing exercise requirements or the clean-work / saturation rules.
static func late_progress_factor(progress: float, bonus: float) -> float:
	return 1.0+bonus*smoothstep(15.0,70.0,maxf(0.0,progress))

static func strength_gain(current: float, base: float, dose: float) -> float:
	var progress := maxf(current - base, 0.0)
	return ADAPTATION_RATE * maxf(dose, 0.0) * (0.009 + 0.070 / (1.0 + progress / 17.0))*late_progress_factor(progress,0.30)

static func endurance_gain(current: float, base: float, dose: float) -> float:
	var progress: float=maxf(current-base,0.0)
	return ADAPTATION_RATE * maxf(dose, 0.0) * (0.012 + 0.060 / (1.0 + progress / 30.0))*late_progress_factor(progress,0.18)

static func muscle_gain(current: float, dose: float) -> float:
	var reserve:=maxf(0.0,1.0-current/MAX_GROWTH)
	# Preserve the old beginner rate; late bodybuilding requires sustained work.
	var rate:=lerpf(0.00016,0.00011,smoothstep(0.6,1.25,current))
	return ADAPTATION_RATE*maxf(dose,0.0)*rate*pow(reserve,0.85)

static func attribute_gain(current: float, base: float, dose: float, rate: float, scale: float) -> float:
	var progress: float=maxf(current-base,0.0)
	return ADAPTATION_RATE * maxf(dose, 0.0) * rate / (1.0 + progress / scale)*late_progress_factor(progress*35.0/maxf(scale,1.0),0.25)

static func dose_decay(current: float, dt: float) -> float:
	# Recover adaptation capacity gradually during play, not by reload.
	return maxf(0.0, current - dt * 0.075)

# Stable IDs preserve old saves and multiplayer.
const Iron=preload("res://free_weights.gd")
const Rings=preload("res://ring_training.gd")
const Bars=preload("res://parallel_bars.gd")
const SQUAT = 22
const EXERCISE_COUNT = 37
const MUSCLE_UPS = [17, 18, 2, 19]
const FRONT_VARIANTS = [10, 11, 12, 13, 4]
const FLOOR_STATICS = [14, 15, 16]
const STATICS = [3, 4, 10, 11, 12, 13, 14, 15, 16, 20, 33, 34]

# Full mastery takes 90 minutes of valid, productive work on each exercise.
# Rest, failed reps, incomplete holds and idle time are not included.
const MASTERY_FULL_SECONDS = 5400.0
const LEGACY_REP_SECONDS = 2.5
const LEGACY_HOLD_SECONDS = 2.0
const LEGACY_TRICK_SECONDS = 2.4

static func mastery_gain(exercise: int, productive_seconds: float) -> float:
	if exercise < 0 or exercise >= EXERCISE_COUNT:
		return 0.0
	return clampf(maxf(productive_seconds, 0.0) / MASTERY_FULL_SECONDS * 100.0, 0.0, 100.0)

static func mastery_ratio(points: float) -> float:
	return clampf(points / 100.0, 0.0, 1.0)

# Old saves counted reps, tricks and hold chunks. Convert their progress to
# a conservative estimate of the productive time already earned.
static func legacy_mastery_seconds(exercise: int, legacy_points: float) -> float:
	var points := clampf(legacy_points, 0.0, 100.0)
	if exercise in [7, 8]:
		return points / 5.0 * LEGACY_TRICK_SECONDS
	if exercise in STATICS or exercise == 9:
		return points * LEGACY_HOLD_SECONDS
	return points * LEGACY_REP_SECONDS

static func has_transfer(ex: int)->bool:return ex in MUSCLE_UPS or ex in [30,31]

static func max_weight(exercise: int) -> float:
	if exercise==23:return Iron.SCOTT_MAX
	if Iron.is_dumbbell(exercise):return float(Iron.DB_LOADS.back())
	if exercise==29:return 60.0
	if Bars.is_parallel_bar(exercise):return Bars.max_weight(exercise)
	match exercise:
		0, 2, 5: return 80.0
		1, 3, 4: return 50.0
		6, SQUAT: return 300.0
		_: return 0.0

static func exercise_weights(exercise: int, grip: int, transitioned: bool) -> Array:
	if Iron.is_iron(exercise):return Iron.weights(exercise)
	if Rings.is_ring(exercise):return Rings.weights(exercise,grip,transitioned)
	if Bars.is_parallel_bar(exercise):return Bars.weights(exercise)
	match exercise:
		0:
			match grip:
				1: return [1.0, 0.01, 0.37, 0.57, 0.01, 0.20]
				2: return [0.69, 0.04, 0.16, 1.0, 0.01, 0.18]
				_: return [0.90, 0.02, 0.22, 0.83, 0.02, 0.22]
		1: return [0.02, 0.77, 0.26, 0.02, 0.75, 0.30]
		2:
			if transitioned:
				return [0.10, 0.55, 0.48, 0.12, 0.98, 0.38]
			return [1.0, 0.04, 0.40, 0.95, 0.06, 0.48]
		17:
			return [0.15,0.65,0.60,0.20,1.0,0.45] if transitioned else [0.95,0.06,0.50,0.90,0.05,0.48]
		18:
			return [0.10,0.55,0.48,0.12,0.98,0.45] if transitioned else [1.0,0.04,0.45,0.88,0.06,0.75]
		19:
			return [0.20,0.70,0.85,0.30,1.0,0.80] if transitioned else [1.0,0.08,0.75,1.0,0.10,0.85]
		SQUAT: return [0.25,0.0,0.12,0.0,0.0,1.0]
		20: return [0.85,0.20,1.0,0.50,0.80,1.0]
		21: return [1.0,0.05,0.70,0.88,0.10,1.0]
		3: return [0.18, 0.01, 0.22, 0.08, 0.01, 1.0]
		4,10,11,12,13: return [1.0, 0.05, 0.60, 0.35, 0.10, 0.86]
		14,15: return [0.16, 0.77, 1.0, 0.30, 0.75, 0.90]
		16: return [0.24, 0.34, 1.0, 0.10, 0.85, 0.60]
		# A passive straight-arm hang is not the fallback pull/curl motion. Its
		# main load is handled by grip_step; only small postural support remains.
		9: return [0.32, 0.0, 0.34, 0.0, 0.0, 0.12]
		5: return [0.05, 0.80, 0.45, 0.04, 1.0, 0.27]
		6: return [0.04, 1.0, 0.50, 0.02, 0.85, 0.12]
		7,8: return [1.0, 0.04, 0.72, 0.80, 0.10, 0.85]
		_: return [0.82, 0.01, 0.40, 0.88, 0.01, 0.22]

static func exercise_demand(exercise: int, mass: float, body: float, transitioned: bool) -> float:
	if Iron.is_iron(exercise):return Iron.demand(exercise,mass)
	if Rings.is_ring(exercise):return Rings.demand(exercise,mass,body,transitioned)
	if Bars.is_parallel_bar(exercise):return Bars.demand(exercise,mass,body)
	var required := 0.0
	match exercise:
		0: required = 25.0
		1: required = 18.0
		2: required = 40.0 if transitioned else 42.0
		17: required = 29.0 if transitioned else 30.0
		18: required = 32.0 if transitioned else 34.0
		19: required = 76.0 if transitioned else 83.0
		3: required = 24.0
		4: required = 67.0
		5: required = 27.0
		6: return mass
		SQUAT: return mass+body*0.25
		7: required = 48.0
		8: required = 65.0
		9: required = 33.0
		10: required = 23.0
		11: required = 35.0
		12: required = 46.0
		13: required = 55.0
		14: required = 25.0
		15: required = 59.0
		16: required = 25.0
		20: required = 58.0
		21: required = 78.0
	return required * (1.0 + (body - 50.0) / 105.0 + mass / 50.0)

static func exercise_grip_load(exercise: int, mass: float, body: float, grip: int, velocity: float, transitioned: bool, sway: float) -> float:
	if Iron.is_iron(exercise):return Iron.grip_load(exercise,mass,velocity)
	if Rings.is_ring(exercise):return Rings.grip_load(exercise,mass,body,velocity,transitioned,sway)
	var multiplier := 1.0
	match exercise:
		0: multiplier = 1.08 + 0.08 * maxf(velocity, 0.0) + (0.06 if grip == 1 else 0.0)
		2: multiplier = 0.80 if transitioned else 1.20 + 0.10 * maxf(velocity, 0.0)
		17: multiplier = 0.90 if transitioned else 1.10 + 0.08 * maxf(velocity,0.0)
		18: multiplier = 0.85 if transitioned else 1.18 + 0.12 * maxf(velocity,0.0)
		19: multiplier = 1.45 if transitioned else 1.80 + 0.10 * maxf(velocity,0.0)
		20: multiplier = 1.30
		21: multiplier = 1.24 + 0.08*maxf(velocity,0.0)
		3: multiplier = 1.06
		4,13: multiplier = 1.17
		10,11: multiplier = 1.08
		12: multiplier = 1.13
		7,8: multiplier = 1.05 + absf(sway) * 0.22
	return (body + mass) * multiplier

# Planning/readiness use a conservative dynamic grip peak, unlike the
# instantaneous physics which still evaluate the actual frame velocity.
static func planned_grip_load(exercise: int, mass: float, body: float, grip: int) -> float:
	if exercise in [7,8]:
		return (body+mass)*1.38
	if has_transfer(exercise):
		var multiplier: float=1.95 if exercise==19 else (1.35 if exercise==18 else (1.22 if exercise==17 else 1.33))
		return maxf((body+mass)*multiplier,exercise_grip_load(exercise,mass,body,grip,1.3,false,0.2)) if Rings.is_ring(exercise) else (body+mass)*multiplier
	var velocity: float=1.3 if exercise in [0,21] else 0.0
	return exercise_grip_load(exercise,mass,body,grip,velocity,false,0.0)

static func exercise_uses_grip(exercise: int) -> bool:
	if Iron.is_iron(exercise) or Rings.is_ring(exercise):return true
	return exercise in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,20,21]

static func muscle_up_window(exercise: int) -> Vector2:
	if exercise in [30,31]:exercise=2 if exercise==30 else 18
	match exercise:
		17: return Vector2(0.35,0.69)
		18: return Vector2(0.39,0.64)
		19: return Vector2(0.48,0.57)
		_: return Vector2(0.43,0.61)

static func muscle_up_min_speed(exercise: int) -> float:
	if exercise in [30,31]:exercise=2 if exercise==30 else 18
	match exercise:
		17: return 0.34
		18: return 0.46
		19: return 0.72
		_: return 0.62

# A muscle-up needs trained rate of force development as well as raw strength.
# The assisted variant remains accessible; strict, kip and one-arm versions
# have progressively higher explosive-power requirements.
static func muscle_up_min_power(exercise: int) -> float:
	if exercise in [30,31]:exercise=2 if exercise==30 else 18
	match exercise:
		17: return 30.0
		18: return 38.0
		19: return 72.0
		_: return 44.0

static func muscle_up_pull_speed_cap(exercise: int) -> float:
	if exercise in [30,31]:exercise=2 if exercise==30 else 18
	match exercise:
		17: return 1.15
		18: return 1.10
		19: return 0.90
		_: return 1.05

static func muscle_up_press_speed_cap(exercise: int) -> float:
	if exercise in [30,31]:exercise=2 if exercise==30 else 18
	match exercise:
		17: return 0.92
		18: return 0.86
		19: return 0.62
		_: return 0.78

# Squat readiness is primarily determined by actual lower-body development.
static func squat_capacity(groups: Array,core_strength: float,tired: float) -> float:
	var legs: float=0.0
	if groups.size()==16:
		legs=0.45*float(groups[6])+0.27*float(groups[5])+0.20*float(groups[7])+0.08*float(groups[8])
	return minf(48.0+legs*145.0,52.0+maxf(0.0,core_strength-30.0)*2.5)*(1.0-clampf(tired,0.0,100.0)*0.0065)
