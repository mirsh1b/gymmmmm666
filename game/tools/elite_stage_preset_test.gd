extends SceneTree
const G=preload("res://game.gd")
const C=preload("res://body_composition.gd")
const P=preload("res://anatomical_physique.gd")
const Actor=preload("res://athlete.gd")
const M=preload("res://core/movement.gd")
var bad:=0
func ck(v:bool,msg:String)->void:
	if not v:push_error(msg);bad+=1
func _initialize()->void:call_deferred("_probe")
func _probe()->void:
	var g:=G.new();g.height_cm=178;g.growth=[.3,.7,.5,.5,.4,.6];g.physique=P.clean({"fat":18.8,"tone":4},g.growth)
	var old:=g.physique.duplicate(true);var gd:=g.growth.duplicate();var a:=Actor.new();root.add_child(a)
	g.preview_stage=C.PREVIEW_KG.size()-1;M.update_inspection(g,1.8);var m=a.anatomical_model
	m.set_physique(g.inspect_draw_profile,g.inspect_draw_growth);var skin:ShaderMaterial=m.material_slots[0]
	ck(is_equal_approx(float(skin.get_shader_parameter("body_fat")),5.0) and is_equal_approx(float(g.inspect_draw_profile.fat),5.) and C.Balance.body_mass(g.inspect_draw_growth)==130.,"genuine F2 at 130kg/5")
	ck(is_equal_approx(float(g.physique.fat),18.8) and old==g.physique and g.growth==gd,"career not modified")
	ck(is_equal_approx(float(P.unpack(m.physique_packet(),gd).fat),9.),"cosmetic 5% not serialized into career fat")
	var stage_mesh=m.source_body_mesh;var bones=m.rig.get_bone_count();var b:=C.preview_profile(8,3,178)
	for f:float in [5.,9.,12.,26.,5.]:
		b.fat=f;m.set_physique(b,g.inspect_draw_growth)
		ck(is_equal_approx(float(skin.get_shader_parameter("body_fat")),f) and m.rig.get_bone_count()==bones and m.source_body_mesh==stage_mesh,"stable mesh/skin film")
	m.set_physique(g.physique,g.growth);ck(is_equal_approx(float(skin.get_shader_parameter("body_fat")),18.8),"F2 exits to existing slot")
	print("F2 130kg/5%: visual=",g.inspect_draw_profile.fat,", career=",g.physique.fat,", fixed=5/9/12/26 same native mesh, ",bones," joints; failures=",bad);a.free();g.free();quit(bad)
