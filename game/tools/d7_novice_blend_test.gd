extends SceneTree
## The actual D7 source and garments must not change shape abruptly when
## the first paid rep takes the career just above 50kg. No project/user slot.
const Athlete=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const Game=preload("res://game.gd")
const P=preload("res://anatomical_physique.gd")
const C=preload("res://body_composition.gd")
const Slots=preload("res://save_slots.gd")
var actor;var model;var skin:MeshInstance3D;var briefs:MeshInstance3D
var skin_ids:Dictionary;var cloth_ids:Dictionary
var checks:=0;var bad:=0;var worst_skin:=0.;var worst_cloth:=0.
func _initialize()->void:call_deferred("run")
func ck(ok:bool,reason:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(reason)
func uniform_growth(kg:float)->Array:
	var g:=P.zero6();g.fill((kg-50.)/50.);return g
func apply_profile(g:Array,p:Dictionary)->void:
	actor.walk(0.,0.,g);model.set_physique(p,g);model.finish_pose_frame()
func balanced(kg:float,fat:float)->void:
	var g:=uniform_growth(kg);var groups:Array=[];groups.resize(16);groups.fill(g[0])
	apply_profile(g,{"tone":2,"fat":fat,"groups":groups})
func actual_points(m:MeshInstance3D)->PackedVector3Array:
	var points:=PackedVector3Array()
	for s in m.mesh.get_surface_count():
		var base:PackedVector3Array=m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var v:=base.duplicate();var targets:Array=m.mesh.surface_get_blend_shape_arrays(s)
		for k in m.get_blend_shape_count():
			var weight:=m.get_blend_shape_value(k)
			if absf(weight)<.00000001:continue
			var to:PackedVector3Array=targets[k][Mesh.ARRAY_VERTEX]
			for i in v.size():v[i]+=(to[i]-base[i])*weight
		points.append_array(v)
	return points
func displacement(a:PackedVector3Array,b:PackedVector3Array)->float:
	var d:=0.
	if a.size()!=b.size() or a.is_empty():return INF
	for i in a.size():d=maxf(d,a[i].distance_to(b[i]))
	return d
func active_weights_exact(kg:float,source_fat:float)->void:
	var fat:=clampf(source_fat,5.,26.);var expected:=0.
	if kg>=60.:expected=1.
	elif is_equal_approx(kg,55.):expected=.5
	elif is_equal_approx(kg,52.5):expected=.103515625
	elif is_equal_approx(kg,57.5):expected=.896484375
	var signed_fat:float=expected*(fat-12.)/14.
	ck(absf(skin.get_blend_shape_value(skin_ids.Adipose)-signed_fat)<.000001,"skin developed adipose")
	ck(absf(briefs.get_blend_shape_value(cloth_ids.Adipose)-signed_fat)<.000001,"garment developed adipose")
	for f in range(5,27):
		var expected_weight:=0. if f==12 else maxf(0.,1.-absf(f-fat))*(1.-expected)
		ck(absf(skin.get_blend_shape_value(skin_ids["Low50_Fat%02d"%f])-expected_weight)<.000001,"novice source shape %d at %.3fkg / %.2f%%"%[f,kg,fat])
func same_numbers(a:Array,b:Array)->bool:
	if a.size()!=b.size():return false
	for i in a.size():
		if absf(float(a[i])-float(b[i]))>1.e-12:return false
	return true
func real_credit()->void:
	var game:=Game.new();var slot:="user://d7_novice_paid_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	game.save_store=Slots.new(slot,slot+"/unused.json");game.slot_index=0;game.nickname="D7 novice QA"
	game.height_cm=167;game.growth=P.zero6();game.physique=P.clean({"fat":14.},game.growth)
	game.exercise=C.Balance.SQUAT;game.mass=20.;game.strength[5]=85.;game.nutrition.kcal=5100.
	actor.set_height_cm(167);apply_profile(game.growth,game.physique)
	var before:=actual_points(skin);var before_cloth:=actual_points(briefs)
	game.reset_set();game.active=true
	for i in 150:game.squat_step(1./60.,false,false)
	for i in 180:game.squat_step(1./60.,true,false)
	ck(game.reps==1 and game.earned_growth[5]>0.,"one genuine full-depth credited squat")
	game.finish_set()
	var kg:float=game.body_mass();ck(kg>50.001 and kg<51. and float(game.physique.groups[6])>0.,"paid movement really crossed the original discontinuity")
	var state:Array=[game.growth.duplicate(),game.physique.duplicate(true),game.records.duplicate(true),game.fatigue.duplicate(),game.nutrition.kcal]
	apply_profile(game.growth,game.physique);var after:=actual_points(skin);var after_cloth:=actual_points(briefs)
	var moved:=displacement(before,after);var cloth_move:=displacement(before_cloth,after_cloth)
	ck(moved>0. and moved<.003 and cloth_move<.003,"first paid set is visible without jumping more than 3mm")
	ck(state==[game.growth,game.physique,game.records,game.fatigue,game.nutrition.kcal],"view does not change paid physiology, fatigue, records or food")
	var restored:=Game.new();restored.save_store=game.save_store;restored.slot_index=0;restored.load_game()
	ck(absf(restored.body_mass()-kg)<1.e-12 and restored.physique.tone==game.physique.tone and absf(float(restored.physique.fat)-float(game.physique.fat))<1.e-12 and same_numbers(restored.physique.groups,game.physique.groups) and same_numbers(restored.growth,game.growth),"original paid career shape survives real disk reload")
	apply_profile(restored.growth,restored.physique)
	ck(displacement(after,actual_points(skin))<.000001 and displacement(after_cloth,actual_points(briefs))<.000001,"reloaded actual skin and garment match")
	print("D7 novice paid squat ",kg," kg; skin/briefs mm ",moved*1000.," / ",cloth_move*1000.)
	restored.free();game.free()
	for file in DirAccess.get_files_at(slot):DirAccess.remove_absolute(ProjectSettings.globalize_path(slot.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
func run()->void:
	actor=Athlete.new();root.add_child(actor);model=actor.anatomical_model
	ck(model.d7_ready(),"ordinary active D7");if not model.d7_ready():quit(1);return
	skin=D7.skin(model);skin_ids=D7.names(skin)
	for m:MeshInstance3D in model.cz_d7_visual.render_meshes:
		if String(m.name).contains("briefs"):briefs=m
	ck(is_instance_valid(briefs) and briefs.mesh.get_surface_count()==3,"all three actual garment surfaces")
	if not is_instance_valid(briefs):quit(1);return
	cloth_ids=D7.names(briefs)
	var fats:Array=range(9,27);fats.append_array([9.5,11.5,12.5,23.75,28.])
	for cm in [167,178,195]:
		actor.set_height_cm(cm)
		for fat in fats:
			for kg in [50.,52.5,55.,57.5,60.,75.,100.,130.]:
				balanced(kg,float(fat));active_weights_exact(kg,float(fat))
		for fat in [9.,14.,26.]:
			for kg in [50.,59.999]:
				balanced(kg,fat);var a:=actual_points(skin);var b:=actual_points(briefs)
				balanced(kg+.002,fat);var skin_move:=displacement(a,actual_points(skin));var cloth_move:=displacement(b,actual_points(briefs))
				ck(skin_move<=.00002 and cloth_move<=.00002,"no jump over a 2g step across either endpoint")
				worst_skin=maxf(worst_skin,skin_move);worst_cloth=maxf(worst_cloth,cloth_move)
	real_credit()
	print("D7 novice morph bridge: ",checks," checks, ",bad," failures; worst 2g skin/briefs mm ",worst_skin*1000.," / ",worst_cloth*1000.)
	actor.queue_free();await process_frame;quit(1 if bad else 0)
