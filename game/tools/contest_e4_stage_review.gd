extends "res://tools/contest_e_body_review.gd"
## E4 photograph book. All fat-only rows use exactly the same mesh, 16
## regional coefficients, stance, skin tone and unaffected player rig.
const FAT_SLOTS:=[5.,9.,12.,26.]
var stage_manifest:Array=[]
func real_cell(stage:int,fat:float,series:String)->Image:
	var b:=await neutral(stage,fat)
	var skin:ShaderMaterial=actor.anatomical_model.material_slots[0]
	var actual:=float(skin.get_shader_parameter("body_fat"))
	_check(is_equal_approx(actual,fat),"Renderer did not show advertised fat")
	var mass:=C.Balance.body_mass(b.growth)
	var row:={"kg":mass,"fat":actual,"height":178,"regional_growth":b.groups,"pump":0.0,"view":series}
	stage_manifest.append(row)
	return await _capture("%d кг · %d%% жира"%[roundi(mass),roundi(actual)])
func _render_weight_sheets()->void:
	if RenderingServer.get_rendering_device()==null:push_error("Vulkan required");quit(2);return
	for spec in [["normal_front",0.],["normal_35",35.],["normal_back",160.]]:
		framing(spec[1],Vector3(0,.92,0),2.06);var sheet:=_new_sheet(3)
		for j in 3:_place(sheet,await real_cell(STAGES[j],12.,spec[0]),j)
		save_sheet(sheet,spec[0])
func _render_profile_sheets()->void:
	for spec in [["elite_front",0.,Vector3(0,.92,0),2.06],["elite_35",35.,Vector3(0,.92,0),2.06],["elite_back",180.,Vector3(0,.92,0),2.06],["elite_dorsal",164.,Vector3(0,1.23,0),.99],["elite_abdomen",15.,Vector3(0,1.16,0),.85],["elite_arm",36.,Vector3(.289,1.18,-.012),.68]]:
		framing(spec[1],spec[2],spec[3]);var sheet:=_new_sheet(4)
		for j in 4:_place(sheet,await real_cell(8,FAT_SLOTS[j],spec[0]),j)
		save_sheet(sheet,spec[0])
	framing(35.,Vector3(0,1.18,0),.99)
	var panel:=_new_sheet(3)
	for j in 3:_place(panel,await real_cell(STAGES[j],5.,"isolated_5"),j)
	save_sheet(panel,"isolated_5")
func _render_relief_comparison()->void:
	framing(0.,Vector3(0,1.16,0),.85)
	var b:=await neutral(8,5.);var sheet:=_new_sheet(3)
	for j in 3:
		var strength:float=[0.,.75,1.6][j];var groups:Array=b.groups.duplicate()
		for q:int in P.REGION_CHANNELS[3]:groups[q]=strength
		await _set_growth(b.growth,5.,groups)
		_place(sheet,await _capture("Пресс %.2f · 5%%"%strength),j)
		stage_manifest.append({"view":"abs_control","kg":130,"fat":5.,"regional_growth":groups,"height":178,"pump":0.})
	save_sheet(sheet,"abs_control")
func _report_summary()->void:
	var r:={"revision":OS.get_environment("DVOR_E_SHA"),"render_method":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"camera":"same original F2 lighting/filmback, native, fixed 178 cm","states":stage_manifest}
	var f:=FileAccess.open(outdir.path_join("evidence.json"),FileAccess.WRITE);_check(f!=null and stage_manifest.size()==39,"Missing photographed states")
	if f!=null:f.store_string(JSON.stringify(r,"  "))
	specimen.free();print("E4 STAGE DEVICE ",r.render_method,"/",r.driver,"/",r.gpu,"; states=",stage_manifest.size())
