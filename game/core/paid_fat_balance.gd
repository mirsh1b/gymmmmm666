extends RefCounted
## Keep the existing six mass channels and explicit sixteen visual groups.
## The former fat % adaptation exchanged fat and lean at an unchanged total.
## Instead, charge actual clean work and adjust adipose mass separately.
const B=preload("res://training_balance.gd")

static func encode_mass(growth:Array,target:float)->Array:
	var old:=B.body_mass(growth)
	var result:=growth.duplicate()
	if absf(target-old)<1.e-10:return result
	# Scale available headroom or remaining channels uniformly. These six
	# channels encode gross mass; the independently earned anatomical group
	# ledger is never changed by fat storage or depletion.
	if target>old:
		var ratio:=clampf((target-old)/maxf(130.-old,1.e-12),0.,1.)
		for k in range(6):result[k]=lerpf(float(growth[k]),B.MAX_GROWTH,ratio)
	else:
		var ratio:=clampf((target-50.)/maxf(old-50.,1.e-12),0.,1.)
		for k in range(6):result[k]=float(growth[k])*ratio
	return result

static func settle(prior:Array,earned:Array,fat_percent:float,paid_delta:float)->Dictionary:
	var mass:=B.body_mass(prior)
	var ordinary:=B.body_mass(earned)
	var fraction:=clampf(fat_percent*.01,.09,.28)
	# Only the accepted paid training payout supplies lean. In the neutral
	# band, retain its existing fat split and mass rate exactly.
	var lean:=ordinary*(1.-fraction)
	var stored:=ordinary*fraction
	var min_fat:=maxf(lean*.09/.91,50.-lean)
	var max_fat:=minf(lean*.28/.72,130.-lean)
	var delta:=paid_delta if is_finite(paid_delta) else 0.
	var fat:=clampf(stored+delta,min_fat,max_fat)
	var target:=lean+fat
	var shape:=encode_mass(earned,target)
	return {"growth":shape,"fat":clampf(100.*fat/maxf(B.body_mass(shape),1.e-12),9.,28.),"lean":lean,"earned_lean":maxf(0.,ordinary-mass)*(1.-fraction)}
