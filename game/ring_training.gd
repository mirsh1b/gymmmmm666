extends RefCounted
# Technical demands of the two independently moving handles. Muscle and grip
# belong to the same athlete everywhere; their training history is not copied.
# Standalone by design: TrainingBalance and the NPC controller may both call it.
const FIRST:=28
const LAST:=33
const BASE_MOVES=[0,0,2,18,5,9]
const INITIAL_CONTROL=[0.89,0.89,0.82,0.85,0.86,0.84]
const BASE_UNSTEADINESS=[0.72,0.72,0.94,1.0,0.82,0.76]
const RELATED_TRANSFER:=0.20
static func is_ring(ex:int)->bool:
	return ex>=FIRST and ex<=LAST
static func base_exercise(ex:int)->int:
	return BASE_MOVES[ex-FIRST] if is_ring(ex) else -1
# Inputs are historical mastery percentages, not artificial record counts.
# Fully mastering the bar can cover one fifth of unfamiliar ring coordination;
# only actual credited ring work closes the remainder. No stacked veteran bonus.
static func familiarity(ring_mastery:float,bar_mastery:float)->float:
	var r:=clampf(ring_mastery,0.0,100.0)/100.0
	var b:=clampf(bar_mastery,0.0,100.0)/100.0
	return r+(1.0-r)*RELATED_TRANSFER*b
static func capacity_modifier(ex:int,ring_mastery:float,bar_mastery:float)->float:
	if not is_ring(ex):return 1.0
	return lerpf(float(INITIAL_CONTROL[ex-FIRST]),1.0,familiarity(ring_mastery,bar_mastery))
static func instability(ex:int,ring_mastery:float,bar_mastery:float)->float:
	if not is_ring(ex):return 0.0
	# Residual sway remains visible even to an expert; stability never becomes bar rigidity.
	return float(BASE_UNSTEADINESS[ex-FIRST])*lerpf(1.0,0.28,familiarity(ring_mastery,bar_mastery))
static func demand(ex:int,mass:float,body:float,transitioned:bool=false)->float:
	var base:float
	match ex:
		28,29:base=26.0
		30:base=43.0 if transitioned else 46.0
		31:base=34.0 if transitioned else 36.0
		32:base=28.5
		33:base=22.0
		_:return 0.0
	var extra:=maxf(0.0,mass) if ex==29 else 0.0
	return base*(1.0+(body-50.0)/105.0+extra/50.0)
static func weights(ex:int,_grip:int=0,transitioned:bool=false)->Array:
	# Legacy mechanical effort: back, chest, shoulder, biceps, triceps, core.
	match ex:
		28,29:return [0.92,0.02,0.32,0.84,0.02,0.36]
		30:return [0.12,0.64,0.62,0.12,1.0,0.58] if transitioned else [1.0,0.04,0.52,0.95,0.08,0.62]
		31:return [0.12,0.60,0.62,0.12,1.0,0.65] if transitioned else [1.0,0.04,0.54,0.88,0.08,0.80]
		32:return [0.09,0.86,0.62,0.06,1.0,0.46]
		33:return [0.12,0.36,0.80,0.08,0.90,0.66]
	return [0.0,0.0,0.0,0.0,0.0,0.0]
static func grip_load(ex:int,mass:float,body:float,velocity:float=0.0,transitioned:bool=false,sway:float=0.0)->float:
	var scale:float
	match ex:
		28,29:scale=1.12+0.08*maxf(velocity,0.0)
		30:scale=0.88 if transitioned else 1.24+0.1*maxf(velocity,0.0)
		31:scale=0.90 if transitioned else 1.20+0.12*maxf(velocity,0.0)
		32:scale=0.73
		33:scale=0.68
		_:return 0.0
	return (maxf(0.0,body)+(maxf(0.0,mass) if ex==29 else 0.0))*(scale+0.06*clampf(absf(sway),0.0,1.0))
