extends RefCounted
# Compressed training adaptation for a game, not a medical model.
# Progress is earned from clean, local workload rather than elapsed time,
# level points or the number of times "finish set" is pressed.
const BASE_STRENGTH = [32.0, 30.0, 28.0, 30.0, 28.0, 30.0]
const BASE_ENDURANCE = [32.0, 42.0, 32.0, 32.0, 42.0, 26.0]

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

static func strength_gain(current: float, base: float, dose: float) -> float:
	var progress := maxf(current - base, 0.0)
	return maxf(dose, 0.0) * (0.009 + 0.070 / (1.0 + progress / 17.0))

static func endurance_gain(current: float, base: float, dose: float) -> float:
	return maxf(dose, 0.0) * (0.012 + 0.060 / (1.0 + maxf(current - base, 0.0) / 30.0))

static func muscle_gain(current: float, dose: float) -> float:
	return maxf(dose, 0.0) * 0.00016 * pow(maxf(1.0 - current, 0.0), 0.85)

static func attribute_gain(current: float, base: float, dose: float, rate: float, scale: float) -> float:
	return maxf(dose, 0.0) * rate / (1.0 + maxf(current - base, 0.0) / scale)

static func dose_decay(current: float, dt: float) -> float:
	# Recover adaptation capacity gradually during play, not by reload.
	return maxf(0.0, current - dt * 0.075)

# Stable IDs preserve old saves and multiplayer.
const EXERCISE_COUNT = 22
const MUSCLE_UPS = [17, 18, 2, 19]
const FRONT_VARIANTS = [10, 11, 12, 13, 4]
const FLOOR_STATICS = [14, 15, 16]
const STATICS = [3, 4, 10, 11, 12, 13, 14, 15, 16, 20]

# Exercise-specific skill: 100 clean reps, 200 seconds of holds, or 20 tricks.
static func mastery_gain(exercise: int) -> float:
	return 5.0 if exercise in [7, 8] else 1.0

static func mastery_ratio(points: float) -> float:
	return clampf(points / 100.0, 0.0, 1.0)

static func max_weight(exercise: int) -> float:
	match exercise:
		0, 2, 5: return 80.0
		1, 3, 4: return 50.0
		6: return 300.0
		_: return 0.0
