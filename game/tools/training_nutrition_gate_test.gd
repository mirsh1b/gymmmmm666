extends SceneTree
## Direct real-controller regression with isolated slots (no overrides of body mass or progression).
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const DT=1./60.
var checks:=0
var failures:=0
func check(ok:bool,detail:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(detail)

func career(fuel:float,ex:int,tag:String)->Game:
	var g:=Game.new()
	var folder:="user://training_nutrition_gate_%d_%s"%[OS.get_process_id(),tag]
	g.save_store=Slots.new(folder,folder.path_join("unused.json"))
	g.nickname="Оплата QA"
	g.slot_index=0
	g.height_cm=167
	g.growth.fill(.25)
	g.physique=Game.Physique.clean({},g.growth)
	g.strength.fill(70.0)
	g.endurance.fill(90.0)
	g.grip_strength=145.0
	g.grip_endurance=100.0
	g.nutrition.restore({"kcal":fuel})
	g.exercise=ex
	g.mass=20.0 if ex==22 else 0.0
	g.reset_set()
	g.active=true
	return g

func rep(g:Game,goal:int)->bool:
	# Drive the same motion and clean-unit gates used by the live controls.
	for tick in range(3600):
		if g.failed:return false
		if g.reps>=goal:return true
		g.control_cooldown=maxf(0.0,g.control_cooldown-DT)
		g.decay_training_dose(DT)
		var effort:=g.dip_lowered if g.exercise==22 else not g.reached_top
		if g.uses_grip() and not g.grip_step(DT,effort or (g.height>0.0 and not g.reached_top)):return false
		if g.exercise==22:g.squat_step(DT,effort,false)
		else:g.dynamic_step(DT,effort,g.sway>=.34 and g.control_cooldown<=0.0)
	return false

func numerically_same(a:Array,b:Array)->bool:
	if a.size()!=b.size():return false
	for i in range(a.size()):
		if absf(float(a[i])-float(b[i]))>1.e-9:return false
	return true

func same_profile(a:Dictionary,b:Dictionary)->bool:
	return int(a.tone)==int(b.tone) and absf(float(a.fat)-float(b.fat))<1.e-9 and numerically_same(a.groups,b.groups)

func verify_durable(g:Game,expected:Dictionary)->void:
	var reader:=Game.new()
	reader.save_store=g.save_store
	reader.slot_index=0
	reader.load_game()
	check(numerically_same(reader.growth,g.growth) and same_profile(reader.physique,g.physique) and reader.height_cm==167,"save roundtrip preserves body and fixed fixture height")
	check(is_equal_approx(reader.body_mass(),float(expected.total_kg)),"save roundtrip preserves mass")
	check(absf(reader.nutrition.kcal-g.nutrition.kcal)<1.e-8,"save roundtrip preserves charged reserve")
	reader.free()

func _initialize()->void:
	for ex in [0,22]:
		for fuel in [0.0,1.0,1000.0]:
			var g:=career(fuel,ex,"%d_%d"%[ex,int(fuel)])
			var initial_growth:=g.growth.duplicate()
			var initial_profile:=g.physique.duplicate(true)
			var initial_body:=Game.Composition.describe(g.height_cm,g.growth,g.physique)
			var start_strength:=g.strength.duplicate()
			check(rep(g,2),"two real clean repetitions ex=%d fuel=%.1f"%[ex,fuel])
			var paid_regions:=Game.Physique.region_doses(g.earned_growth,g.earned_visual_grip,g.exercise,g.grip)
			var completed:=g.reps
			g.finish_set()
			var final_body:=Game.Composition.describe(g.height_cm,g.growth,g.physique)
			if fuel<1.5:
				check(g.growth==initial_growth and g.physique==initial_profile,"unfunded work preserves growth, fat and all regional groups")
				check(paid_regions.all(func(x):return float(x)==0.0),"unfunded units award no visual region dose")
				check(final_body==initial_body,"unfunded work leaves every derived body quantity unchanged")
			else:
				check(float(final_body.total_kg)-float(final_body.fat_kg)>float(initial_body.total_kg)-float(initial_body.fat_kg) and g.physique.fat<initial_profile.fat,"fully paid work grows lean while the low reserve spends fat; scale weight may fall")
			check(g.strength!=start_strength,"strength training still works without food")
			check(g.nutrition.kcal<fuel if fuel>0.0 else g.nutrition.kcal==0.0,"only real available food is debited")
			verify_durable(g,final_body)
			var saved_growth:=g.growth.duplicate()
			var saved_profile:=g.physique.duplicate(true)
			g.finish_set()
			check(g.growth==saved_growth and g.physique==saved_profile,"repeat close cannot pay again")
			print("NOURISH_QA ex=%d fuel=%.1f clean=%d body %.9f -> %.9f fat %.9f -> %.9f"%[ex,fuel,completed,initial_body.total_kg,final_body.total_kg,initial_profile.fat,g.physique.fat])
			g.free()
	# A partially funded unit after full ones cannot increase the paid ledger.
	var mixed:=career(1000.,0,"mixed")
	check(rep(mixed,1),"funded first dynamic unit")
	var growth_paid:=mixed.earned_growth.duplicate()
	var endurance_paid:=mixed.nourished_endurance.duplicate()
	var grip_paid:=mixed.earned_visual_grip
	var debit:=1000.0-mixed.nutrition.kcal
	mixed.nutrition.kcal=1.0
	check(rep(mixed,2),"second dynamic unit reaches real rep gate despite partial funding")
	check(mixed.earned_growth==growth_paid and mixed.nourished_endurance==endurance_paid and mixed.earned_visual_grip==grip_paid,"later partial payment cannot inflate fully paid ledger")
	mixed.finish_set()
	var single:=career(debit+1.e-8,0,"exact")
	check(rep(single,1) and single.nutrition.kcal<1.e-6 and single.earned_growth==growth_paid,"exactly funded last clean rep earns its fully paid dose")
	single.finish_set()
	check(numerically_same(mixed.growth,single.growth) and same_profile(mixed.physique,single.physique),"same funded rep gives same composition with or without later unpaid rep")
	mixed.free();single.free()
	print("NOURISH_QA %d checks, %d failures"%[checks,failures])
	quit(0 if failures==0 else 1)
