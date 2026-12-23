extends "res://tools/composition_frame_review.gd"
## Real three-dimensional player model; no crops, colour grading or synthetic
## anatomy. Fixed original Godot studio lights and filmback for both revisions.
var outdir:=OS.get_environment("DVOR_E_BODY_OUT")
var checklist:Array=[]
const STAGES:=[0,6,8]
func _prepare_actor_geometry()->void:
	actor.anatomical_model.apply_skin_quality(3,true);actor.anatomical_model.set_high_geometry(true)
	actor.anatomical_model.head_accessories.set_process(false)
	_check(not outdir.is_empty(),"Specify native output");if not outdir.is_empty():DirAccess.make_dir_recursive_absolute(outdir)
func _apply_sculpt_preview()->void:pass
func ref_profile(stage:int)->Dictionary:
	specimen.height_cm=178;specimen.growth=[0.,0.,0.,0.,0.,0.];specimen.physique=P.clean({"fat":14.,"tone":3},specimen.growth)
	specimen.inspect_stage=-1;specimen.preview_stage=stage;Movement.update_inspection(specimen,2.)
	return {"groups":specimen.inspect_draw_profile.groups.duplicate(),"growth":specimen.inspect_draw_growth.duplicate()}
func framing(az:float,focus:Vector3,size:float)->void:
	camera.size=size;var a:=deg_to_rad(az);camera.position=focus+Vector3(sin(a)*4.4,.155,-cos(a)*4.4);camera.look_at(focus)
func neutral(stage:int,fat:float)->Dictionary:
	var b:=ref_profile(stage);actor.idle_clock=0.
	await _set_growth(b.growth,fat,b.groups)
	_check(is_equal_approx(C.describe(178,b.growth,actor.anatomical_model.physique).total_kg,C.PREVIEW_KG[stage]),"Wrong measured mass")
	return b
func frame_cell(stage:int,fat:float,mode:String,group:int=-1)->Image:
	var b:=await neutral(stage,fat)
	if group>=0:
		var g:Array=b.groups.duplicate()
		for q:int in P.REGION_CHANNELS[group]:g[q]=1.60
		await _set_growth(b.growth,fat,g)
	if mode=="bar_support":
		for k in 38:actor.pose(0,.27,0.0,1.0,0.,b.growth,0,false,1.,1./60,0,1.2)
	var label:="%s кг · %.0f%% жира"%[C.PREVIEW_KG[stage],fat]
	checklist.append({"view":mode,"body_mass":C.PREVIEW_KG[stage],"fat":fat,"height":178,"slot":stage,"group":group,"pump":0.0,"body_vertices":actor.anatomical_model.source_body_mesh.surface_get_array_len(0)})
	return await _capture(label)
func save_sheet(sheet:Image,n:String)->void:_check(sheet.save_png(outdir.path_join(n+".png"))==OK,"Cannot save "+n)
func _render_weight_sheets()->void:
	if RenderingServer.get_rendering_device()==null:push_error("A native rendering device is required");quit(2);return
	for spec in [["front",0.0],["three_quarter",35.0],["side",90.0],["back",160.0]]:
		framing(spec[1],Vector3(0,.92,0),2.06)
		var sheet:=_new_sheet(3)
		for j in 3:_place(sheet,await frame_cell(STAGES[j],12.,spec[0]),j)
		save_sheet(sheet,spec[0])
func _render_profile_sheets()->void:
	for spec in [["core_front",0.,Vector3(0,1.15,0),.80],["pec_arm",32.,Vector3(0,1.23,0),1.04],["legs",21.,Vector3(0,.49,0),.92]]:
		framing(spec[1],spec[2],spec[3])
		var sheet:=_new_sheet(3)
		for j in 3:_place(sheet,await frame_cell(STAGES[j],12.,spec[0]),j)
		save_sheet(sheet,spec[0])
	framing(35.,Vector3(0,1.12,0),.97)
	var types:=_new_sheet(3)
	for j in 3:_place(types,await frame_cell(6,[9.,14.,26.][j],"fat_control"),j)
	save_sheet(types,"fat_control")
	framing(33.,Vector3(0,1.91,0),1.75)
	var pose:=_new_sheet(3)
	for j in 3:_place(pose,await frame_cell(STAGES[j],12.,"bar_support"),j)
	save_sheet(pose,"bar_support")
func _render_relief_comparison()->void:pass
func _report_summary()->void:
	var r:={"revision":OS.get_environment("DVOR_E_SHA"),"render_method":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"camera":"same orthographic filmback, fixed production lights/skin, no photo substitution","cells":checklist}
	var f:=FileAccess.open(outdir.path_join("evidence.json"),FileAccess.WRITE);_check(f!=null and checklist.size()==27,"Missing captured states")
	if f!=null:f.store_string(JSON.stringify(r,"  "))
	specimen.free();print("CONTEST E DEVICE ",r.render_method,"/",r.driver,"/",r.gpu,"; states=",checklist.size()," revision=",r.revision)
