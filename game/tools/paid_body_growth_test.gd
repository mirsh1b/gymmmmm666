extends SceneTree
## Mathematical/compatibility contracts for the fresh-dose morphology rule.
## Real gameplay and calorie gates are separately exercised by existing
## training_nutrition_gate_test and actual F/E/Space witnesses.
const Rule=preload("res://core/paid_body_growth.gd")
const Balance=preload("res://training_balance.gd")
const P=preload("res://anatomical_physique.gd")
const Composition=preload("res://career_composition.gd")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func _initialize()->void:call_deferred("run")
func run()->void:
	var zero:Array=[0.,0.,0.,0.,0.,0.,0.,0.]
	# Every historical physical/stored appearance form retains exact old shape,
	# height, fat and mass if no paid local dose is present. No load-time jump.
	for kg in [50.,80.,100.,125.,130.]:
		for cm in range(167,196):
			for fat in range(9,29):
				var growth:Array=[];growth.resize(6);growth.fill((kg-50.)/50.)
				var profile:=P.clean({},growth);profile.fat=float(fat)
				var comp:=Composition.project({},cm,growth,profile)
				var change:=Rule.advance(growth,profile,zero,0)
				ck(change.growth==growth and change.groups==profile.groups,"idle/legacy exact morphology")
				ck(Composition.stats(comp,cm,growth,profile)==Composition.stats(comp,cm,change.growth,{"tone":profile.tone,"fat":profile.fat,"groups":change.groups}),"existing stats exactly unchanged during migration")
	# Hard local exclusion: input vectors correspond to explicit, paid region
	# doses. Only matching source anatomical slots may be changed.
	for region in range(8):
		var g:Array=[0.,0.,0.,0.,0.,0.];var p:=P.clean({},g)
		var fresh:=zero.duplicate();fresh[region]=1.7
		var q:=Rule.advance(g,p,fresh,0)
		for other in range(8):
			for idx in P.REGION_CHANNELS[other]:ck(float(q.groups[idx])>0. if other==region else q.groups[idx]==p.groups[idx],"paid dose only changes its own anatomical region")
		ck(Balance.body_mass(q.growth)>=50. and Balance.body_mass(q.growth)<50.2,"small fresh local dose creates only bounded physical mass")
		ck(g==[0.,0.,0.,0.,0.,0.] and p.groups.all(func(x):return float(x)==0.),"pure rule never mutates input or stored save")
	# No extreme single muscle specialization can exceed regional mass gate.
	# Next actual undertrained local work opens capacity without paying any
	# suppressed past dose, and no existing group/physical mass is reduced.
	var g:Array=[0.,0.,0.,0.,0.,0.];var profile:=P.clean({},g)
	var upper:Array=[10.,10.,10.,0.,10.,10.,10.,0.]
	for i in range(900):
		var prior:=Balance.body_mass(g)
		var q:=Rule.advance(g,profile,upper,6);g=q.growth;profile.groups=q.groups
		var weak:float=P.region_values(profile).min()
		ck(Balance.body_mass(g)>=prior-1.e-8 and Balance.body_mass(g)<=Rule.max_mass_for_weakest(weak)+1.e-7,"strict gate computed from actual saved morphology")
	ck(absf(Balance.body_mass(g)-65.)<1.e-7 and P.region_values(profile)[7]==0.,"upper-only cap65 with exactly untrained legs")
	var prev:=g.duplicate();var saved_profile:=profile.duplicate(true)
	var idle:=Rule.advance(g,profile,zero,6)
	ck(idle.growth==prev and idle.groups==saved_profile.groups,"no unlocked backlog on idle")
	var recovered:=false
	for i in range(700):
		var prior:=Balance.body_mass(g)
		var q:=Rule.advance(g,profile,[4.,3.,3.,1.,3.,4.,1.,2.],22);g=q.growth;profile.groups=q.groups
		var weak:float=P.region_values(profile).min()
		ck(Balance.body_mass(g)>=prior-1.e-8 and Balance.body_mass(g)<=maxf(prior,Rule.max_mass_for_weakest(weak))+1.e-7,"local recovery actual saved form gate")
		if Balance.body_mass(g)>80.:recovered=true
	ck(recovered and Balance.body_mass(g)>120. and Balance.body_mass(g)<=130.,"genuine new varied local work recovers formerly held mass")
	# Existing asymmetrical body higher than the new weak-region threshold is
	# preserved; it cannot receive a bulk adjustment during loading or foodless work.
	var old:Array=[1.,1.,1.,1.,1.,1.]
	var old_p:=P.clean({},old);old_p.groups[5]=.02;old_p.groups[6]=.02;old_p.groups[7]=.02;old_p.groups[8]=.02
	var held:=Rule.advance(old,old_p,upper,6)
	ck(held.growth==old and Balance.body_mass(held.growth)==100.,"grandfather existing 100kg with neglected legs")
	ck(held.groups[5]==old_p.groups[5] and held.groups[8]==old_p.groups[8],"no leg shape from upper-only work")
	var bad:=Rule.advance(old,old_p,[NAN,INF,-7.,"fake",0.,0.,0.,0.],6)
	ck(bad.growth==old and bad.groups==old_p.groups,"invalid/negative dose cannot mint mass or shape")
	# Six paid vectors for the same total dose: splitting must not multiply
	# physical gain. Tiny current-stage differences may only reduce growth.
	var start:Array=[.75,.75,.75,.75,.75,.75];var start_p:=P.clean({},start)
	start_p.groups.fill(.75)
	var one:=Rule.advance(start,start_p,[18.,15.,12.,6.,14.,21.,5.,8.],0)
	var many:=start.duplicate();var many_p:=start_p.duplicate(true)
	for i in range(6):
		var q:=Rule.advance(many,many_p,[3.,2.5,2.,1.,14./6.,3.5,5./6.,8./6.],0);many=q.growth;many_p.groups=q.groups
	ck(Balance.body_mass(many)<=Balance.body_mass(one.growth)+1.e-7,"splitting equivalent paid dose cannot inflate physical mass")
	print("Paid body morphology: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
