extends RefCounted
# Game balance model, not clinical or biomechanical measurements.
# All movement velocities are in normalized exercise range per second.
const BASE_GRIP = 78.0
const BASE_GRIP_ENDURANCE = 32.0
const BASE_POWER = 32.0

static func grip_ratio(max_grip: float, tired: float, load: float) -> float:
	return max_grip * (1.0 - 0.0075 * clampf(tired, 0.0, 100.0)) / maxf(load, 1.0)

static func grip_cost(max_grip: float, grip_endurance: float, load: float) -> float:
	var relative_load := clampf(load / maxf(max_grip, 1.0), 0.0, 2.5)
	return 7.5 * pow(relative_load, 1.7) * BASE_GRIP_ENDURANCE / maxf(grip_endurance, 1.0)

static func power_factor(power: float, tired: float) -> float:
	return clampf(pow(maxf(power, 1.0) / BASE_POWER, 0.45), 0.65, 1.65) * (1.0 - 0.0045 * clampf(tired, 0.0, 100.0))

static func concentric_speed(ratio: float, power: float, tired: float, position: float, extra_load: float) -> float:
	# Greater strength reserve yields faster motion. Close to failure the
	# sticking point (middle of the motion) becomes much more pronounced.
	var reserve := maxf(ratio - 0.90, 0.0)
	var base := 0.19 + 1.65 * pow(reserve, 0.85)
	var sticking := exp(-pow((position - 0.50) / 0.21, 2.0)) * clampf((1.60 - ratio) / 0.70, 0.0, 1.0)
	return clampf(base * power_factor(power, tired) * (1.0 - 0.38 * sticking) / (1.0 + maxf(extra_load, 0.0)), 0.10, 2.55)

static func acceleration(power: float, tired: float) -> float:
	return 5.2 * power_factor(power, tired)

static func fatigue_factor(relative_load: float) -> float:
	# The same movement costs less at a lower fraction of maximum strength.
	return 0.28 + 0.72 * pow(clampf(relative_load, 0.0, 1.5), 1.7)
