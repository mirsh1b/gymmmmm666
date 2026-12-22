extends SceneTree
# Reference morphs versus an actual old-save migration; no personal slot, file or textures.
const C=preload("res://body_composition.gd")
const P=preload("res://anatomical_physique.gd")
const Movement=preload("res://core/movement.gd")
const Game=preload("res://game.gd")
var checks:=0
var bad:=0
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		bad+=1
		push_error(what)
func _initialize()->void:
	var g:=Game.new()
	g.growth=[.5,.5,.5,.5,.5,.5]
	g.physique=P.clean({"fat":14.,"tone":3},g.growth)
	var career:=g.physique.duplicate(true)
	for cm in [167,178,195]:
		var expected_mass:=0.
		g.height_cm=cm
		for stage in C.PREVIEW_KG.size():
			g.preview_stage=stage
			Movement.update_inspection(g,2.)
			var p:Dictionary=g.inspect_draw_profile
			var d:=C.describe(cm,g.inspect_draw_growth,p)
			check(d.total_kg==C.PREVIEW_KG[stage] and d.total_kg>=expected_mass,"all stated anchors map to exact nondecreasing kilograms")
			check(absf(d.total_kg-d.muscle_kg-d.fat_kg-d.other_kg)<.00001,"no disappearing or double-counted tissue")
			for leg in [5,6,7,8]: check(is_equal_approx(p.groups[leg],p.groups[0]),"balanced F2 legs are not a 0.62 legacy estimate")
			expected_mass=d.total_kg
		var lean:=C.preview_profile(3,3,cm)
		var soft:=C.preview_profile(4,3,cm)
		var a:=C.describe(cm,g.growth,lean)
		var b:=C.describe(cm,g.growth,soft)
		check(is_equal_approx(lean.groups[0]/soft.groups[0],a.muscle_kg/b.muscle_kg),"same height/mass preserves actual skeletal-muscle ratio")
		check(absf((a.muscle_kg-b.muscle_kg)-(b.fat_kg-a.fat_kg))<.00001,"same weight: fat displaces muscle, not bone/frame")
	g.preview_stage=0
	var last_mass:=130.
	var biggest:=0.
	for i in 180:
		Movement.update_inspection(g,1./120.)
		var mass:=C.Balance.body_mass(g.inspect_draw_growth)
		check(mass<=last_mass+.00001,"largest preview wrap has no reversal")
		biggest=maxf(biggest,last_mass-mass)
		last_mass=mass
	check(absf(last_mass-50.)<.00001 and biggest<5.,"largest morph step is <5 kg equivalent, not a 10kg jump")
	g.preview_stage=3;Movement.update_inspection(g,2.)
	g.preview_stage=4;Movement.update_inspection(g,1./240.)
	var fat:float=g.inspect_draw_profile.fat
	var bins:int=g.inspect_last_sample
	Movement.update_inspection(g,1./240.)
	check(g.inspect_draw_profile.fat>fat and g.inspect_last_sample==bins,"fat interpolates between expensive shape samples")
	var historic:=P.clean({},[1.,1.,1.,1.,1.,1.])
	check(is_equal_approx(historic.groups[6],.62),"unknown legacy athletic history is intentionally NOT rewritten")
	check(g.physique==career and g.growth==[.5,.5,.5,.5,.5,.5],"entire inspection never overwrites career")
	g.free()
	print("COMPOSITION BALANCE %d checks, %d failures; max sampled delta %.2f kg-equivalent"%[checks,bad,biggest])
	quit(1 if bad else 0)
