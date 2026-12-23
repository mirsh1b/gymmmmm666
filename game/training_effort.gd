extends RefCounted
## Dimensionless game coefficients. Effort is an intention for the current rep,
## not stored explosive ability; the midpoint preserves the ordinary movement.
static func speed(percent: float) -> float:
	return 0.72+0.28*percent/50.0 if percent<=50.0 else 1.0+0.40*(percent-50.0)/50.0

# High effort increases the pull, not the speed at which a hand can safely
# transfer around a bar or ring. Trained explosive ability sets that ceiling.
static func movement_speed(percent:float, transfer:bool)->float:
	var x:=speed(percent)
	return minf(x,1.04) if transfer else x

static func cost(percent: float) -> float:
	return 0.60+0.40*percent/50.0 if percent<=50.0 else 1.0+1.50*(percent-50.0)/50.0

static func power_dose(percent: float) -> float:
	return lerpf(0.18,1.,percent/50.) if percent<50. else lerpf(1.,2.8,(percent-50.)/50.)

# Whole-body effort keeps accumulating past capped local fatigue in long sets.
# Full ROM, actual body/load and endurance govern the budget, not a hard rep cap.
# Opening a new set cannot clear it; actual recovery does. At zero speed the
# local isometric model continues charging; no distance means no work here.
static func excursion(ex:int, distance:float, kg:float, body:float, stamina:float, effort:float) -> float:
	if ex not in [0,2,5,17,18,19,21,28,29,30,31,32]:return 0.
	var ceiling := 136. if ex in [5,32] else (47. if ex in [2,17,18,19,30,31] else 78.0)
	var capacity := ceiling*(1.-.84*exp(-maxf(0.,stamina-26.)/40.))
	var effort_cost:=.80 if ex in [5,32] else (.62 if ex in [2,17,18,19,30,31] else .30)
	return 100.*distance*(body+kg)/50.*(1.+effort_cost*effort/100.)/maxf(5.,capacity)

# A beginner's hand first acquires tolerance to sustained loading; the full
# veteran strength conversion comes in smoothly as the grip itself develops.
static func grip_strength_rate(grip:float)->float:
	return lerpf(.083,.14,smoothstep(115.,165.,grip))

static func strength_transfer(groups:Array, weights:Array)->float:
	if groups.size()!=16 or weights.size()!=8:return 1.
	var regions:=[float(groups[0]),(float(groups[1])+float(groups[2]))*.5,(float(groups[9])+float(groups[10]))*.5,(float(groups[3])+float(groups[4]))*.5,(float(groups[11])+float(groups[12]))*.5,(float(groups[13])+float(groups[14]))*.5,float(groups[15]),(float(groups[5])+float(groups[6])+float(groups[7])+float(groups[8]))*.25]
	var weighted:=0.;var total:=0.
	for i in 8:
		weighted+=float(regions[i])*float(weights[i]);total+=float(weights[i])
	return 1.+.42*weighted/maxf(total,.001)

# growth is the lean-development equivalent at 14% game fat. A fixed lean
# athlete therefore has the same absolute bench when adipose weight is added.
static func career_mass(reference_kg:float,fat:float)->float:
	return reference_kg*.86/(1.-clampf(fat,9.,28.)*.01)
