extends SceneTree
const F=preload("res://core/paid_fat_balance.gd")
const B=preload("res://training_balance.gd")
const P=preload("res://anatomical_physique.gd")
const C=preload("res://career_composition.gd")
const N=preload("res://sport_nutrition.gd")
var checks:=0;var bad:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func near(a:float,b:float)->bool:return absf(a-b)<1.e-7
func _initialize()->void:
	for kg in [50.,80.,100.,130.]:
		for fat in range(9,29):
			var shape:=[0.,0.,0.,0.,0.,0.];shape.fill((kg-50.)/50.)
			var p:=P.clean({"fat":float(fat)},shape)
			for cm in [167,178,195]:
				var prior:=C.stats({},cm,shape,p);var anchor:=C.anchor_nutrition({},cm,shape,p)
				ck(C.stats(anchor,cm,shape,p)==prior,"anchor itself never edits old tissue")
				for delta in [-6.,0.,6.]:
					var result:=F.settle(shape,shape,float(fat),delta)
					var next:=p.duplicate(true);next.fat=result.fat
					var after:=C.stats(anchor,cm,result.growth,next)
					ck(near(prior.muscle_kg,after.muscle_kg) and near(prior.other_kg,after.other_kg),"fat-only movement cannot mint or destroy muscle/frame")
					ck(near(prior.total_kg-prior.fat_kg,after.total_kg-after.fat_kg) and near(after.total_kg,B.body_mass(result.growth)),"actual mass tracks fat, fixed lean")
					ck(after.total_kg>=50.-1.e-7 and after.total_kg<=130.+1.e-7 and next.fat>=9. and next.fat<=28.,"existing bounds")
					ck(next.groups==p.groups and result.growth.all(func(x):return float(x)>=0. and float(x)<=B.MAX_GROWTH),"unchanged regional morphology and legal mass channels")
					ck(near(after.total_kg-prior.total_kg,after.fat_kg-prior.fat_kg),"weight loss/gain exactly tracks adipose")
					ck(near(C.stats(C.project(anchor,cm,result.growth,next),cm,result.growth,next).muscle_kg,after.muscle_kg),"optional anchored snapshot reprojects exactly")
					if kg==50. and delta<0. or kg==130. and delta>0.:ck(near(after.total_kg,kg),"hard weight boundary")
					var invalid:=anchor.duplicate(true);invalid.nutrition_frame={"lean":NAN,"fat":1.}
					ck(C.stats(invalid,cm,result.growth,next)==C.stats({},cm,result.growth,next) and not C.project(invalid,cm,result.growth,next).has("nutrition_frame"),"invalid optional anchor discarded")
					ck(P.packet(next,P.zero6(),0.).size()==25,"wire form remains 25 numbers")
	var basic:=N.new();basic.restore({"kcal":0.});basic.consume("snack")
	var quality:=N.new();quality.restore({"kcal":0.});quality.consume("meal")
	var extra:=N.new();extra.restore(quality.status());ck(quality.status()==extra.status(),"quality reserve roundtrip")
	var a:=basic.pay_work(1.);var b:=quality.pay_work(1.)
	ck(a.composition_paid and b.composition_paid and b.growth>a.growth and b.fat_kg<a.fat_kg,"meal only enhances truly paid work")
	for fuel in [0.,1.,1.49]:
		quality.restore({"kcal":fuel,"quality_kcal":fuel});var q:=quality.pay_work(1.);ck(not q.composition_paid and q.growth==0. and q.fat_kg==0. and quality.quality_kcal<=quality.kcal,"unpaid no fat, no growth, no quality overflow")
	for fuel in [0.,1800.,2400.,3600.,4800.,6000.]:
		var left:=N.fat_rate(fuel-.001);var right:=N.fat_rate(fuel+.001);ck(absf(left-right)<1.e-6,"continuous fuel dial")
	print("PAID FAT MATRIX ",checks," checks ",bad," failures");quit(1 if bad else 0)
