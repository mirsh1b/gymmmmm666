extends "res://tools/physique_field_review.gd"
# Both columns use 85 kg, 178 cm, 14% fat, same tone and the same camera;
# long-term development of one owner-facing group is the only variable.
const RGS:=[[0],[1,2],[9,10],[3,4],[11,12],[13,14],[15],[5,6,7,8]]
const RUS:=["Грудь","Спина","Плечи","Пресс","Бицепс","Трицепс","Предплечья","Ноги"]
func _report_summary()->void:print("Independent muscle group render: native fixed-weight comparisons, failures=",failures)
func _render_weight_sheets()->void:
	var g:=_growth_level(0.7)
	var base:Array=[];base.resize(16);base.fill(0.50)
	_check(is_equal_approx(Balance.body_mass(g),85.0),"reference weight")
	var profiles:=OS.get_environment("DVOR_REGION_IDS")
	var ids:=PackedInt32Array()
	if profiles.is_empty():
		for i in 8:ids.append(i)
	else:
		for id in profiles.split(","):ids.append(int(id))
	for id in ids:
		var angle:float=[25.0,161.0,42.0,10.0,43.0,139.0,47.0,35.0][id]
		var target_y:float=[1.33,1.31,1.34,1.20,1.25,1.26,1.13,0.48][id]
		var size_m:float=[1.34,1.37,1.36,0.82,1.23,1.24,1.25,1.18][id]
		_field_view(angle,target_y,size_m)
		var sheet:=_new_sheet(2)
		for frame in 2:
			var groups:=base.duplicate()
			for i:int in RGS[id]:groups[i]=0.10 if frame==0 else 1.6
			actor.walk(0,0,g)
			actor.anatomical_model.set_physique({"tone":3,"fat":14.0,"groups":groups},g)
			actor.anatomical_model.update_growth(g)
			actor.anatomical_model.set_physiology(Appearance.zero6(),0.0)
			actor.anatomical_model.set_visual_pump(0.0)
			actor.anatomical_model.refresh_muscle_uniforms(true)
			_place(sheet,await _capture("%s  ·  %.2f" % [RUS[id],groups[RGS[id][0]]]),frame)
		_dump(sheet,"region_%02d.png"%id)
func _render_profile_sheets()->void:pass
func _render_relief_comparison()->void:pass
