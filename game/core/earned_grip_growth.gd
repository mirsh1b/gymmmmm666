extends RefCounted
## Independent forearm capacity adaptation from already credited real grip
## work. No body-weight argument, no strength/power/mastery bonus, and no free
## grip on loading an old save. Ordinary heavier/weighted loading still uses
## the unchanged real grip demand, fatigue and technical failure rules.
const Balance=preload("res://training_balance.gd")
const WorkoutPerformance=preload("res://performance.gd")
const STRENGTH_RATE:=.26
const STRENGTH_SCALE:=90.
const ENDURANCE_RATE:=.20
const ENDURANCE_SCALE:=75.

# A strictly smooth diminishing per-dose return based on earned progress.
# Holding/grinding partial moves cannot enter here: the actual exercise
# controller commits `earned_grip` only for full valid repetitions/holds.
static func gain(current:float,base:float,dose:float,rate:float,scale:float)->float:
	if not is_finite(current) or not is_finite(dose) or dose<=0.:return 0.
	return Balance.ADAPTATION_RATE*dose*rate/(1.+maxf(current-base,0.)/scale)

static func strength_gain(current:float,earned_grip:float)->float:
	return gain(current,WorkoutPerformance.BASE_GRIP,earned_grip,STRENGTH_RATE,STRENGTH_SCALE)

static func endurance_gain(current:float,earned_grip:float)->float:
	return gain(current,WorkoutPerformance.BASE_GRIP_ENDURANCE,earned_grip,ENDURANCE_RATE,ENDURANCE_SCALE)
