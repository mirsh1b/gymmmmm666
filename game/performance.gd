extends RefCounted
# Game balance model, not clinical or biomechanical measurements.
# All movement velocities are in normalized exercise range per second.
const BASE_GRIP = 78.0
const BASE_GRIP_ENDURANCE = 32.0
const BASE_POWER = 32.0
const POWER_EXPONENT = 0.45
const POWER_FACTOR_MIN = 0.65
const POWER_FACTOR_MAX = 1.65

static func grip_ratio(max_grip: float, tired: float, load: float) -> float:
	return max_grip * (1.0 - 0.0075 * clampf(tired, 0.0, 100.0)) / maxf(load, 1.0)

static func grip_cost(max_grip: float, grip_endurance: float, load: float) -> float:
	var relative_load := clampf(load / maxf(max_grip, 1.0), 0.0, 2.5)
	return 7.5 * pow(relative_load, 1.7) * BASE_GRIP_ENDURANCE / maxf(grip_endurance, 1.0)

# Power is trained by fast, demanding dynamic work. Transfer weights differ
# by exercise; static holds do not award power. Existing dynamic coefficients
# are preserved, with newly eligible motions using the measured normal stimulus.
static func power_transfer(exercise: int) -> float:
	match exercise:
		0,28,29: return 0.80 # pull-ups
		1: return 0.18 # push-ups
		2,30: return 1.00 # strict muscle-up
		5,32: return 0.48 # dips
		6: return 0.30 # bench press
		24: return 0.24 # paired dumbbell press
		25: return 0.28 # paired row
		7: return 0.28 # 180-degree release
		8: return 0.38 # 360-degree release
		17: return 0.72 # assisted muscle-up
		18,31: return 0.82 # kipping muscle-up
		19: return 1.00 # one-arm muscle-up
		21: return 0.36 # front-lever pull-up
		22: return 0.42 # barbell squat
		23: return 0.10 # controlled preacher curl
		26: return 0.06 # controlled lateral raise
		27: return 0.09 # controlled triceps extension
		_: return 0.0

static func power_training_stimulus(exercise: int, ratio: float, speed: float) -> float:
	var transfer := power_transfer(exercise)
	if transfer <= 0.0:
		return 0.0
	# Slow grinding reps and very easy reps are deliberately poor power work.
	var speed_quality := smoothstep(0.65, 1.15, maxf(speed, 0.0))
	var load_quality := smoothstep(0.85, 1.05, maxf(ratio, 0.0)) * (1.0 - smoothstep(1.55, 1.95, maxf(ratio, 0.0)))
	return transfer * speed_quality * load_quality * 0.80

static func power_fatigue_rate(exercise: int, ratio: float, speed: float) -> float:
	if power_transfer(exercise) <= 0.0:
		return 0.0
	var speed_quality := smoothstep(0.65, 1.15, maxf(speed, 0.0))
	var intensity := clampf(1.0 / maxf(ratio, 0.1), 0.0, 1.4)
	return (1.3 + 3.2 * speed_quality) * intensity

static func power_factor(power: float, tired: float) -> float:
	return clampf(pow(maxf(power, 1.0) / BASE_POWER, POWER_EXPONENT), POWER_FACTOR_MIN, POWER_FACTOR_MAX) * (1.0 - 0.0045 * clampf(tired, 0.0, 100.0))

static func concentric_speed(ratio: float, power: float, tired: float, position: float, extra_load: float) -> float:
	# Strength reserve matters, but the curve no longer turns ordinary
	# strength into near-instant repetitions. Power and fatigue still matter.
	var reserve := maxf(ratio - 0.90, 0.0)
	var base := 0.19 + 1.65 * pow(reserve, 0.85)
	var sticking := exp(-pow((position - 0.50) / 0.21, 2.0)) * clampf((1.60 - ratio) / 0.70, 0.0, 1.0)
	return clampf(base * power_factor(power, tired) * (1.0 - 0.38 * sticking) / (1.0 + maxf(extra_load, 0.0)), 0.10, 2.55)

static func acceleration(power: float, tired: float) -> float:
	return 5.2 * power_factor(power, tired)

static func fatigue_factor(relative_load: float) -> float:
	# The same movement costs less at a lower fraction of maximum strength.
	return 0.28 + 0.72 * pow(clampf(relative_load, 0.0, 1.5), 1.7)
