extends RefCounted
## Shared productive-work ledger. Exercise code owns motion and failure; only
## an accepted rep/hold commits the temporary channels. No timers or save keys.
const Balance = preload("res://training_balance.gd")

static func form_quality(exercise: int, technique: float, form: float, sway: float, timed_variant: bool=false) -> float:
	if exercise in [7, 8, 9]:
		# A turn's winding swing and a straight-arm hang aren't bad rep form.
		# Their existing catch/grip/continuous-hold gates decide validity.
		return 1.0
	if timed_variant or exercise in Balance.STATICS:
		return clampf(form, 0.0, 1.0)
	var quality := minf(technique, 1.0 - clampf(sway, 0.0, 1.0) * 0.5)
	if exercise == 21:
		quality = minf(quality, form) # a moving front lever must also stay level
	return clampf(quality, 0.0, 1.0)

static func effective_work(work: float, quality: float, local_fatigue: float) -> float:
	# Sway increases the *cost* of both raising and lowering the load. It
	# must not mint more useful work at equal time, load and range.
	var efficiency := quality * quality
	var readiness := 1.0 - 0.20 * smoothstep(35.0, 95.0, local_fatigue)
	return maxf(0.0, work) * efficiency * readiness

static func accumulate(i: int, work: float, relative_load: float, quality: float, local_fatigue: float,
		pending_s: Array, pending_e: Array, pending_g: Array) -> void:
	var dose := effective_work(work, quality, local_fatigue)
	pending_s[i] += dose * Balance.strength_stimulus(relative_load)
	pending_e[i] += dose * Balance.endurance_stimulus(relative_load)
	pending_g[i] += dose * Balance.growth_stimulus(relative_load)

static func commit_unit(cap: float, recent: Array, pending_s: Array, pending_e: Array, pending_g: Array,
		earned_s: Array, earned_e: Array, earned_g: Array, strength_mod: float = 1.0, growth_mod: float = 1.0) -> void:
	# Recent local load recovers during active play. Current local development
	# determines the eventual diminishing return; do not apply either twice.
	for i in range(6):
		var sd := clampf(float(pending_s[i]), 0.0, cap)
		var ed := clampf(float(pending_e[i]), 0.0, cap)
		var gd := clampf(float(pending_g[i]), 0.0, cap)
		var reserve := Balance.reserve_factor(float(recent[i]))
		earned_s[i] += sd * reserve * strength_mod
		earned_e[i] += ed * reserve
		earned_g[i] += gd * reserve * growth_mod
		recent[i] = minf(48.0, float(recent[i]) + maxf(sd, maxf(ed, gd)))

static func adapt(strength: Array, endurance: Array, growth: Array, earned_s: Array, earned_e: Array, earned_g: Array) -> void:
	for i in range(6):
		strength[i] += Balance.strength_gain(float(strength[i]), float(Balance.BASE_STRENGTH[i]), float(earned_s[i]))
		endurance[i] += Balance.endurance_gain(float(endurance[i]), float(Balance.BASE_ENDURANCE[i]), float(earned_e[i]))
		growth[i] = minf(Balance.MAX_GROWTH, float(growth[i]) + Balance.muscle_gain(float(growth[i]), float(earned_g[i])))
