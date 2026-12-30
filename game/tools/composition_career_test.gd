extends SceneTree
# Exercise the real credit, regional growth, nutrition reserve and save/load path.
# Slot root is a unique fixture. No Game is ever added to the tree or to a personal career.
const Game=preload("res://game.gd")
const C=preload("res://body_composition.gd")
const P=preload("res://anatomical_physique.gd")
const Slots=preload("res://save_slots.gd")
const STEP:=1./60.
var bad:=0
var checks:=0
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		push_error(msg)
func _initialize()->void:
	var outcomes:Array=[]
	var starting:Array=[.25,.25,.25,.25,.25,.25]
	for fuel in [600.,5100.]:
		var folder:="user://composition_fixture_%d_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec(),int(fuel)]
		var g:=Game.new()
		g.save_store=Slots.new(folder,folder+"/never_used.json")
		g.slot_index=0
		g.nickname="Состав QA"
		g.height_cm=178;g.strength[5]=85.
		g.growth=starting.duplicate()
		g.physique=P.clean({},g.growth)
		g.exercise=C.Balance.SQUAT;g.mass=20.;g.nutrition.kcal=fuel
		g.reset_set();g.active=true
		var initial:Dictionary=g.physique.duplicate(true)
		# A reversal above full depth has work and fatigue but no clean movement.
		for tick in 17: g.squat_step(STEP,false,false)
		for tick in 150: g.squat_step(STEP,true,false)
		check(g.reps==0 and g.earned_growth[5]==0.,"partial squat earns no growth")
		g.finish_set()
		check(g.growth==starting and g.physique==initial and is_equal_approx(g.nutrition.kcal,fuel),"partial work and save did not change body")
		g.fatigue.fill(0.);g.active=true
		for tick in 150: g.squat_step(STEP,false,false)
		for tick in 180: g.squat_step(STEP,true,false)
		check(g.reps==1 and g.earned_growth[5]>0.,"complete range pays the actual squat")
		g.finish_set()
		var result:=C.describe(g.height_cm,g.growth,g.physique)
		check(g.physique.groups[6]>initial.groups[6] and g.physique.groups[0]==initial.groups[0],"quads gain from real set; chest is unchanged")
		check(float(result.total_kg)-float(result.fat_kg)>C.Balance.body_mass(starting)*(1.-float(initial.fat)*.01) and g.nutrition.kcal<fuel,"real paid lean and energy; cut can reduce scale weight")
		check((g.physique.fat<initial.fat) if fuel<1000. else (g.physique.fat>initial.fat),"reserve changes the sign, not just the label")
		var earned_groups:Array=g.physique.groups.duplicate()
		var earned_fat:float=g.physique.fat
		g.finish_set()
		check(g.physique.groups==earned_groups and g.physique.fat==earned_fat,"closing a settled set cannot pay twice")
		var restored:=Game.new()
		restored.save_store=g.save_store
		restored.slot_index=0
		restored.load_game()
		var restored_body:=C.describe(restored.height_cm,restored.growth,restored.physique)
		check(absf(restored_body.muscle_kg-result.muscle_kg)<.00001 and absf(restored_body.fat_kg-result.fat_kg)<.00001 and absf(restored.physique.groups[6]-earned_groups[6])<.000001,"real durable slot retains both tissue budgets and the actual region")
		var pump:=P.zero6()
		P.charge(pump,[0.,0.,0.,0.,0.,1.],1.0)
		var pulse:=C.describe(restored.height_cm,restored.growth,restored.physique,float(pump.max()))
		check(pulse.vascularity>result.vascularity and is_equal_approx(pulse.total_kg,result.total_kg),"temporary pump changes vascularity, not kilograms or career")
		outcomes.append([g.physique.fat,result.muscle_kg,result.fat_kg])
		for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(file)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
		restored.free();g.free()
	check(outcomes[0][0]<outcomes[1][0] and outcomes[0][2]<outcomes[1][2],"identical completed work can yield distinct fat storage without requiring lean conversion")
	print("COMPOSITION CAREER %d checks, %d failures; paid low/high reserve: "%[checks,bad],outcomes)
	quit(1 if bad else 0)
