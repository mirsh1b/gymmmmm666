extends RefCounted
## Career morphology uses only freshly credited, fully nourished local work.
## Independent regional growth, not time, levels, unearned body mass or a
## multiplier on strength/mastery. Existing six physical growth channels and
## sixteen appearance slots remain the saved/wire source of truth (<=1.6).
const Balance=preload("res://training_balance.gd")
const Physique=preload("res://anatomical_physique.gd")
# Calibrated against the measured exact-source varied plan, not real nutrition
# or a timer. 0.6 is the legacy body-growth marker at an actual 80 kg.
# Legs use a dedicated local rate because heavier real squat load reduced the
# usable leg dose in the closed-loop holdout, not because body mass rose.
const REFERENCE_80=[427.889804499751,334.201766289281,308.46317416767,114.535701319165,380.594365241875,512.695286388942,115.220188916285,144.784147144152]
const LATE_RATE:=.79

static func finite_positive(value:Variant)->float:
	return maxf(0.,float(value)) if (value is int or value is float) and is_finite(float(value)) else 0.

# Keep the existing left/right and legs' authored proportions, redistributing
# only the residual within the same trained region. Never reduce existing
# appearance on migration or create growth in an untouched anatomical group.
static func credit_region(groups:Array,region:int,amount:float,ceiling:float,exercise:int,identity:int=-1)->void:
	var slots:Array=Physique.REGION_CHANNELS[region]
	var remaining:=amount*slots.size()
	if remaining<=0.:return
	var limits:Array=[];var bias:Array=[]
	for slot:int in slots:
		limits.append(maxf(float(groups[slot]),ceiling))
		var shape:=1.
		match slot:
			1:shape=1.15
			2:shape=.78
			5,6,7,8:shape=[1.20,1.45,.90,.40][slot-5]
			9,10,11,12,13,14:
				var dominant:bool=(slot%2==0)==(identity<0 or identity%3!=0)
				shape=1.025 if dominant else .975
				if exercise==19 and slot>=11:shape*=1.40 if slot%2==0 else .48
		bias.append(shape)
	for _pass in range(slots.size()):
		if remaining<=0.:break
		var total:=0.
		for k in range(slots.size()):
			if float(groups[slots[k]])<float(limits[k]):total+=float(bias[k])
		if total<=0.:break
		var budget:=remaining;var used:=0.
		for k in range(slots.size()):
			var slot:int=slots[k]
			var delta:=minf(float(limits[k])-float(groups[slot]),budget*float(bias[k])/total)
			groups[slot]=minf(float(limits[k]),float(groups[slot])+delta)
			used+=delta
		remaining=maxf(0.,remaining-used)

static func max_mass_for_weakest(weakest:float)->float:
	return minf(Balance.MAX_BODY_MASS,65.+15.*smoothstep(0.,.35,weakest)+50.*smoothstep(.35,1.28,weakest))

static func advance(old_growth:Array,profile:Dictionary,fresh_regions:Array,exercise:int,identity:int=-1)->Dictionary:
	var growth:=old_growth.duplicate();var groups:Array=profile.groups.duplicate()
	if growth.size()!=6 or groups.size()!=16 or fresh_regions.size()!=8:return {"growth":growth,"groups":groups}
	var mass:=Balance.body_mass(growth)
	var stage:=lerpf(1.,LATE_RATE,smoothstep(80.,125.,mass))
	var dose:Array=[]
	for k in range(8):dose.append(finite_positive(fresh_regions[k])*.60/float(REFERENCE_80[k])*stage)
	if not dose.any(func(x):return float(x)>0.):return {"growth":growth,"groups":groups}
	# A region can recover through actual local work while the global body
	# mass is capped; cap its appearance around current physical development.
	# An upper-only career cannot turn into a giant detached torso or exceed
	# the weakest-region body limit, and existing old shape is not reduced.
	var ceiling:=minf(Balance.MAX_GROWTH,(mass-50.)/50.+.45)
	for k in range(8):credit_region(groups,k,float(dose[k]),ceiling,exercise,identity)
	var visual:=profile.duplicate();visual.groups=groups
	var weakest:=Balance.MAX_GROWTH
	for value in Physique.region_values(visual):weakest=minf(weakest,float(value))
	# Legacy channels: back, chest, shoulder, biceps, triceps, core/legs.
	# Forearm morphology comes from actual paid grip and is separately required
	# by the weakest-region gate. No earned forearm dose is minted for a curl.
	var delta:Array=[dose[1],dose[0],dose[2],dose[4],dose[5],.40*float(dose[3])+.60*float(dose[7])]
	var fresh_mass:=0.
	for k in range(6):
		delta[k]=minf(float(delta[k]),Balance.MAX_GROWTH-float(growth[k]))
		fresh_mass+=float(delta[k])*float(Balance.MASS_WEIGHTS[k])*50.
	# Current saved mass is grandfathered. Only the current paid dose can use
	# newly unlocked capacity; suppressed past mass is not paid out in a jump.
	var allowed:=maxf(mass,max_mass_for_weakest(weakest))
	var scale:=minf(1.,maxf(0.,allowed-mass)/maxf(fresh_mass,1.e-12))
	for k in range(6):growth[k]=minf(Balance.MAX_GROWTH,float(growth[k])+float(delta[k])*scale)
	return {"growth":growth,"groups":groups}
