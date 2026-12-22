extends SceneTree
# Headless, entirely in memory. Uses the real public scene and F2 interpolation path.
const Composition = preload("res://body_composition.gd")
const Physique = preload("res://anatomical_physique.gd")
const Movement = preload("res://core/movement.gd")
const Game = preload("res://game.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	var g := Game.new()
	var shape := [0.5,0.5,0.5,0.5,0.5,0.5]
	var lean := Physique.clean({"fat":11.5},shape)
	var soft := Physique.clean({"fat":23.0},shape)
	var a := Composition.describe(178,shape,lean)
	var b := Composition.describe(178,shape,soft)
	check(is_equal_approx(a.total_kg,75.0) and is_equal_approx(b.total_kg,a.total_kg),"same calibrated mass")
	check(is_equal_approx(a.muscle_kg+a.fat_kg+a.other_kg,a.total_kg),"distinct components sum to total weight")
	check(a.muscle_kg>b.muscle_kg and a.fat_kg<b.fat_kg and a.muscularity>b.muscularity,"same-weight athletes differ in muscle and fat")
	check(a.definition>b.definition and a.vascularity>b.vascularity and a.softness<b.softness,"composition changes surface independently")
	var pumped := Composition.describe(178,shape,lean,1.0)
	check(pumped.vascularity>a.vascularity and pumped.muscle_kg==a.muscle_kg and pumped.fat_kg==a.fat_kg,"transient pump adds no permanent mass")
	check(Composition.describe(195,shape,lean).muscularity < Composition.describe(167,shape,lean).muscularity,"height changes the build at equal mass")
	var stronger := Composition.describe(178,shape,lean,0.0,1.0)
	check(stronger.fitness>a.fitness and stronger.fat_kg==a.fat_kg,"conditioning independent of weight")
	var localized := lean.duplicate(true)
	localized.groups[0] = 1.5
	var trained := Composition.describe(178,shape,localized)
	check(trained.regions[0]>a.regions[0] and trained.regions[1]==a.regions[1] and trained.total_kg==a.total_kg,"selective local training keeps regional identity")
	for kg in Composition.LANDMARK_KG:
		check(absf(Composition.build_curve(kg+0.01)-Composition.build_curve(kg-0.01))<0.003,"continuous around landmark %s"%kg)
	var low := Composition.adapted_fat(14.0,200.0,0.2)
	var high := Composition.adapted_fat(14.0,200.0,0.9)
	check(low<14.0 and high>14.0 and Composition.adapted_fat(14.0,0.0,1.0)==14.0,"only paid movement and reserve adapt composition")
	check(is_equal_approx(Composition.adapted_fat(14.0,100.0,0.8),Composition.adapted_fat(Composition.adapted_fat(14.0,40.0,0.8),60.0,0.8)),"no benefit for splitting the same dose")
	check(is_finite(Composition.describe(999,[NAN,INF,null],{"fat":NAN}).total_kg),"invalid legacy data receives safe defaults")
	var wire := Physique.packet(lean,Physique.zero6(),0.0)
	check(wire.size()==25 and Physique.unpack(wire,shape)==lean,"unchanged wire and save form")
	g.growth = shape.duplicate()
	g.physique = lean.duplicate(true)
	g.preview_stage = 3
	Movement.update_inspection(g,1.0)
	check(is_equal_approx(Composition.Balance.body_mass(g.inspect_draw_growth),75.0),"first 75 kg anchor")
	var start_fat:float=g.inspect_draw_profile.fat
	g.preview_stage = 4
	Movement.update_inspection(g,0.30)
	check(g.inspect_draw_profile.fat>start_fat and g.inspect_draw_profile.fat<23,"smooth midpoint")
	var midway:float=g.inspect_draw_profile.fat
	Movement.update_inspection(g,0.31)
	check(is_equal_approx(g.inspect_draw_profile.fat,23) and g.inspect_draw_profile.fat>midway and is_equal_approx(Composition.Balance.body_mass(g.inspect_draw_growth),75),"second 75 kg anchor")
	check(g.physique==lean and g.growth==shape,"inspection doesn't mutate career")
	g.free()
	print("BODY COMPOSITION: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
