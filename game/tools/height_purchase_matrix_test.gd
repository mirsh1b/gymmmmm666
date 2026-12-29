extends SceneTree
# Real state/athlete height setter, full career save/read/readback and wallet transaction.
# Never add Game to the tree or access a personal slot.
const Game=preload("res://game.gd")
const C=preload("res://career_composition.gd")
const Legacy=preload("res://body_composition.gd")
const P=preload("res://anatomical_physique.gd")
const D=preload("res://body_dynamics.gd")
const Genetics=preload("res://genetics.gd")
const H=preload("res://core/height_purchase.gd")
const Shop=preload("res://campus_shop.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
const Athlete=preload("res://athlete.gd")
var checks:=0
var bad:=0
var fail_counts:Dictionary={}
var cases:=0
var old_loss_count:=0
var max_old_loss:=0.
var max_new_loss:=0.

func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		bad+=1
		fail_counts[what]=int(fail_counts.get(what,0))+1
		if fail_counts[what]==1:push_error(what)
func near(a:float,b:float)->bool:return absf(a-b)<0.0000001
func same_tissue(a:Dictionary,b:Dictionary)->bool:
	return near(a.total_kg,b.total_kg) and near(a.muscle_kg,b.muscle_kg) and near(a.fat_kg,b.fat_kg) and near(a.other_kg,b.other_kg) and near(a.fat_percent,b.fat_percent) and a.regions==b.regions
func _initialize()->void:
	var folder:="user://height_tx_matrix_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var store:=Slots.new(folder,folder.path_join("never_used.json"))
	var g:=Game.new();g.save_store=store;g.slot_index=0;g.nickname="Тест роста";g.session_ready=true
	g.athlete=Athlete.new();g.campus_shop=Shop.new();g.campus_shop.game=g;g.campus_shop.store="sports";g.campus_shop.visible=true
	g.athlete.position=Map.SHOP_POINTS.sports
	g.economy.stock={"drink":2,"meal":1};g.economy.owned={"1:1":true};g.strength=[77.,81.,90.,87.,79.,102.];g.endurance=[61.,45.,75.,49.,51.,65.];g.grip_strength=73.;g.explosive_power=42.
	var restored:=Game.new();restored.save_store=store;restored.slot_index=0
	for cm in range(Genetics.MIN_HEIGHT,Genetics.MAX_HEIGHT+1):
		for kg in [50.,80.,100.,130.]:
			var amount:float=(float(kg)-50.)/50.
			g.growth=[amount,amount,amount,amount,amount,amount]
			for fat in range(9,29):
				g.height_cm=cm;g.composition_v1={};g.athlete.set_height_cm(cm);g.physique=P.clean({"fat":float(fat)},g.growth);g.economy.balance=500;g.economy.transactions=[]
				# Unsupported/malformed optional snapshot cannot change the established mass or region state.
				var a:=C.stats({},cm,g.growth,g.physique)
				check(a==Legacy.describe(cm,g.growth,g.physique),"default migration parity")
				var corrupted:={"version":1,"mode":"legacy_projection","frame_cm":999,"lean_kg":1.e6,"fat_kg":-100.0,"paid_regions":[NAN,INF,-1.,0.,1.,2.,3.,4.]}
				var clean:=C.project(corrupted,cm,g.growth,g.physique)
				check(clean.frame_cm==cm and near(clean.lean_kg,a.muscle_kg+a.other_kg) and near(clean.fat_kg,a.fat_kg) and clean.paid_regions==[0.,0.,0.,0.,1.,2.,3.,4.],"corrupt optional mass cannot become authoritative")
				if cm==Genetics.MAX_HEIGHT:
					check(not H.available(g) and not H.purchase(g) and g.height_cm==cm and g.economy.balance==500,"cap guard")
					continue
				cases+=1
				var previous:=Legacy.describe(cm+1,g.growth,g.physique)
				var drift:float=a.muscle_kg-previous.muscle_kg
				if drift>0.00000001:old_loss_count+=1
				max_old_loss=maxf(max_old_loss,drift)
				var shape:=g.growth.duplicate();var p:=g.physique.duplicate(true);var stock:=g.economy.stock.duplicate();var owned:=g.economy.owned.duplicate();var strength:=g.strength.duplicate();var endurance:=g.endurance.duplicate();var fuel:=g.nutrition.status();var mass:=g.body_mass();var segments:=D.segment_masses(g.growth)
				check(H.available(g) and H.purchase(g),"actual purchase %d/%s/%d"%[cm,kg,fat])
				var b:=C.stats(g.composition_v1,g.height_cm,g.growth,g.physique)
				max_new_loss=maxf(max_new_loss,absf(a.muscle_kg-b.muscle_kg))
				check(g.height_cm==cm+1 and g.athlete.height_cm==cm+1 and g.athlete.scale.is_equal_approx(Vector3.ONE*Genetics.body_scale(cm+1)),"actual rig stature")
				check(g.economy.balance==0 and g.economy.transactions.size()==1 and int(g.economy.transactions[0].amount)==500 and not bool(g.economy.transactions[0].incoming),"exactly one 500 debit")
				check(g.economy.stock==stock and g.economy.owned==owned and g.nutrition.status()==fuel,"no item or calories consumed")
				check(g.body_mass()==mass and D.segment_masses(g.growth)==segments and g.growth==shape and g.physique==p and g.strength==strength and g.endurance==endurance and g.grip_strength==73. and g.explosive_power==42.,"actual controller, segment mass, regional morphology and strength unchanged")
				check(same_tissue(a,b) and g.composition_v1.frame_cm==cm,"exact unchanged projected tissue budgets")
				var raw:=store.read_slot(0)
				check(int(raw.height_cm)==cm+1 and int(raw.economy.balance)==0 and int(raw.economy.stock.get("drink",0))==int(stock.get("drink",0)) and int(raw.economy.stock.get("meal",0))==int(stock.get("meal",0)) and raw.economy.owned==owned and int(raw.composition_v1.frame_cm)==cm,"real durable atomic save")
				restored.load_game()
				var r:=C.stats(restored.composition_v1,restored.height_cm,restored.growth,restored.physique)
				check(restored.height_cm==cm+1 and restored.economy.balance==0 and restored.growth==shape and restored.physique==p and restored.body_mass()==mass and same_tissue(a,r) and D.segment_masses(restored.growth)==segments,"actual load preserves career and composition")
				check(not H.purchase(g) and g.height_cm==cm+1 and g.economy.balance==0,"repeat blocked with no money")
	# One career goes the full 28 cm, with fresh funds only, retaining the very first frame.
	g.height_cm=167;g.athlete.set_height_cm(167);g.composition_v1={};g.growth=[1.,1.,1.,1.,1.,1.];g.physique=P.clean({"fat":12.},g.growth);g.economy.balance=14000;g.economy.transactions=[]
	var initial:=C.stats({},167,g.growth,g.physique)
	for cm in range(167,195):
		check(H.purchase(g) and g.height_cm==cm+1 and g.composition_v1.frame_cm==167,"full financed path")
		check(same_tissue(initial,C.stats(g.composition_v1,g.height_cm,g.growth,g.physique)),"first composition anchor persists")
		restored.load_game();g.composition_v1=restored.composition_v1.duplicate(true)
	check(g.economy.balance==0 and g.height_cm==195 and not H.purchase(g),"full path charges 28*500")
	# Old version 11, height 191, with no ledger. No migration write or random roll.
	var old={"version":11,"nickname":"Старый атлет","strength":[77.,81.,90.,87.,79.,102.],"endurance":[61.,45.,75.,49.,51.,65.],"height_cm":191,"growth":[1.,1.,1.,1.,1.,1.],"physique":P.clean({"fat":17.},[1.,1.,1.,1.,1.,1.]),"economy":{"balance":499,"stock":{"drink":2},"owned":{"1:1":true}}}
	check(store.write_slot(0,old)==OK,"fixture writes genuine prior format")
	g.load_game();g.athlete.set_height_cm(g.height_cm)
	check(g.height_cm==191 and g.composition_v1.frame_cm==191 and g.economy.balance==499 and not store.read_slot(0).has("composition_v1"),"legacy 191 loads without rewriting or rerolling")
	var before:=g.economy.snapshot();var ledger:=g.composition_v1.duplicate(true)
	check(not H.purchase(g) and g.economy.snapshot()==before and g.composition_v1==ledger,"499 balance insufficient")
	g.economy.balance=500;before=g.economy.snapshot()
	g.slot_index=-1
	check(not H.purchase(g) and g.height_cm==191 and g.athlete.height_cm==191 and g.economy.snapshot()==before and g.composition_v1==ledger,"failed save rolls back both wallet and stature")
	g.slot_index=0
	for mode in ["outside","grocery","closed","mounted","active","preview","returning","duel_watch","fall"]:
		g.athlete.position=Vector3.ZERO if mode=="outside" else (Map.SHOP_POINTS.grocery if mode=="grocery" else Map.SHOP_POINTS.sports)
		g.campus_shop.store="grocery" if mode=="grocery" else "sports";g.campus_shop.visible=mode!="closed";g.mounted=mode=="mounted";g.active=mode=="active";g.preview_stage=0 if mode=="preview" else -1;g.returning_to_menu=mode=="returning";g.watch_id=0 if mode=="duel_watch" else -1;g.collision_fall_time=0. if mode=="fall" else -1.
		check(not H.purchase(g) and g.height_cm==191 and g.economy.snapshot()==before and g.composition_v1==ledger,"guard "+mode)
	# Fully paid training can accrue a real persistent regional stimulus; no credit for starvation/partial.
	g.athlete.free();g.athlete=null;g.campus_shop.free();g.campus_shop=null
	g.active=false;g.returning_to_menu=false;g.collision_fall_time=-1.;g.watch_id=-1;g.mounted=false;g.preview_stage=-1
	g.exercise=Legacy.Balance.SQUAT;g.mass=20.;g.strength[5]=85.
	for kcal in [0.,1.,1000.]:
		g.growth=[.25,.25,.25,.25,.25,.25];g.physique=P.clean({},g.growth);g.composition_v1=C.project({},191,g.growth,g.physique);g.nutrition.kcal=kcal;g.reset_set();g.active=true;g.fatigue.fill(0.)
		for tick in range(17):g.squat_step(1./60.,false,false)
		for tick in range(150):g.squat_step(1./60.,true,false)
		g.finish_set()
		check(g.composition_v1.paid_regions==[0.,0.,0.,0.,0.,0.,0.,0.],"partial no paid region")
		g.fatigue.fill(0.);g.active=true
		for tick in range(150):g.squat_step(1./60.,false,false)
		for tick in range(180):g.squat_step(1./60.,true,false)
		var reps:int=g.reps;var expected:=P.region_doses(g.earned_growth,g.earned_visual_grip,g.exercise,g.grip)
		g.finish_set()
		check(reps==1 and g.composition_v1.paid_regions==expected and (float(expected.max())>0. if kcal>1. else float(expected.max())==0.),"actual clean paid/unpaid region ledger")
		restored.load_game()
		var durable_paid:Array=restored.composition_v1.paid_regions
		var live_paid:Array=g.composition_v1.paid_regions
		var max_delta:=0.
		for k in range(8):max_delta=maxf(max_delta,absf(float(durable_paid[k])-float(live_paid[k])))
		if max_delta>0.:print("PAID_SERIAL_DECIMAL_DELTA ",max_delta)
		check(max_delta<1.e-12,"paid ledger durable within full precision JSON decimal rounding")
	var final_path:=ProjectSettings.globalize_path(folder)
	for file in DirAccess.get_files_at(folder):DirAccess.remove_absolute(final_path.path_join(file))
	DirAccess.remove_absolute(final_path);g.free();restored.free()
	print("FAIL COUNTS ",fail_counts)
	print("HEIGHT TRANSACTION: %d checks, %d failures; %d actual paid adjacent transitions; prior muscle loss %d, max %.9f kg; anchored max %.9f kg"%[checks,bad,cases,old_loss_count,max_old_loss,max_new_loss])
	quit(1 if bad else 0)
