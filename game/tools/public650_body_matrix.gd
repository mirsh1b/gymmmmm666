extends "res://tools/composition_frame_review.gd"
## Capture-only probe of public F2 body geometry and materials, not a game patch.
## No enhanced muscle settings, shader substitution, photo filters or edited saves.
const PINNED:="3c454262c5cc565018ac60beaa2eb6fb46ce9434"
const MASSES:=[50,75,80,100,110,130]
const FATS:=[9.,14.,26.]
var folder:=OS.get_environment("DVOR_PUBLIC_BODY_OUT")
var rows:Array=[]
func _initialize()->void:
	if OS.get_cmdline_user_args().has("--verify-controls"):call_deferred("_controls")
	else:call_deferred("_run")
func _controls()->void:
	for kg in MASSES:
		var b:=at_mass(kg)
		for f in FATS:
			var p:Dictionary=b.phenotype.duplicate(true);p.fat=f
			var d:=C.describe(178,b.growth,p)
			_check(is_equal_approx(d.total_kg,kg) and is_equal_approx(p.fat,f),"Body state mismatch")
	print("6 masses x 3 fats, control data only; errors=",failures);specimen.free();quit(failures)
func _prepare_actor_geometry()->void:
	actor.anatomical_model.apply_skin_quality(3,true);actor.anatomical_model.set_high_geometry(true)
	actor.anatomical_model.head_accessories.set_process(false)
	_check(not folder.is_empty(),"Missing output folder")
	if not folder.is_empty():DirAccess.make_dir_recursive_absolute(folder)
func _apply_sculpt_preview()->void:pass
func stage_profile(i:int)->Dictionary:
	specimen.height_cm=178;specimen.growth=[0.,0.,0.,0.,0.,0.]
	specimen.physique=P.clean({"fat":14.,"tone":3},specimen.growth)
	specimen.inspect_stage=-1;specimen.preview_stage=i;Movement.update_inspection(specimen,2.)
	return {"growth":specimen.inspect_draw_growth.duplicate(),"phenotype":specimen.inspect_draw_profile.duplicate(true),"source":"F2 stage "+str(i)}
func at_mass(kg:int)->Dictionary:
	var exact:=C.PREVIEW_KG.find(kg)
	if exact>=0:return stage_profile(exact)
	var lo:=2 if kg==80 else 6;var hi:=5 if kg==80 else 7
	var a:=stage_profile(lo);var b:=stage_profile(hi)
	var k:=float(kg-int(C.PREVIEW_KG[lo]))/float(C.PREVIEW_KG[hi]-C.PREVIEW_KG[lo])
	for j in 6:a.growth[j]=lerpf(a.growth[j],b.growth[j],k)
	for j in 16:a.phenotype.groups[j]=lerpf(a.phenotype.groups[j],b.phenotype.groups[j],k)
	a.source="interpolation of actual F2 stages %d/%d"%[lo,hi];return a
func take(b:Dictionary,f:float,caption:String)->Image:
	var p:Dictionary=b.phenotype.duplicate(true);p.fat=f
	actor.idle_clock=0.
	await _set_growth(b.growth,f,p.groups)
	var observed:Dictionary=actor.anatomical_model.physique
	_check(observed.groups==p.groups and is_equal_approx(observed.fat,f),"Rendered appearance differs")
	var info:=C.describe(178,b.growth,observed)
	rows.append({"caption":caption,"input":b.source,"fat":observed.fat,"kg":info.total_kg,"groups":observed.groups,"pump":0.0})
	return await _capture(caption)
func _render_weight_sheets()->void:
	if RenderingServer.get_rendering_device()==null or OS.get_environment("DVOR_GAME_SHA")!=PINNED:
		push_error("A native rendering device and the pinned project are required");quit(2);return
	for az:int in [35,90]:
		camera.size=2.06;camera.position=Vector3(sin(deg_to_rad(az))*4.4,1.08,-cos(deg_to_rad(az))*4.4);camera.look_at(Vector3(0,.92,0))
		for kg:int in MASSES:
			var b:=at_mass(kg);var sheet:=_new_sheet(3)
			for j in 3:
				var f:float=FATS[j];var img:=await take(b,f,"%d кг  ·  %.0f%% жира"%[kg,f]);_place(sheet,img,j)
			_check(sheet.save_png(folder.path_join("mass_%03d_%02d.png"%[kg,az]))==OK,"Failed to write sheet")
func _render_profile_sheets()->void:
	# Two *unmodified* locker presets with real different muscle/fat composition;
	# unlike the grid above, body groups are permitted to vary here.
	camera.size=2.06;camera.position=Vector3(2.52,1.08,-3.60);camera.look_at(Vector3(0,.92,0))
	var sheet:=_new_sheet(2)
	for j in 2:
		var b:=stage_profile(3+j);var f:float=b.phenotype.fat
		_place(sheet,await take(b,f,"F2  ·  75 кг  ·  %.1f%% жира"%f),j)
	_check(sheet.save_png(folder.path_join("actual_F2_75.png"))==OK,"Could not record F2 comparison")
func _render_relief_comparison()->void:pass
func _report_summary()->void:
	var report:={"game_revision":OS.get_environment("DVOR_GAME_SHA"),"render_method":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"device":RenderingServer.get_video_adapter_name(),"height_cm":178,"cells":rows}
	var f:=FileAccess.open(folder.path_join("evidence.json"),FileAccess.WRITE);_check(f!=null and rows.size()==38,"Missing recorded states")
	if f!=null:f.store_string(JSON.stringify(report,"  "))
	specimen.free();print("PUBLIC BODY ",report.render_method,"/",report.driver,"/",report.device,"; actual states=",rows.size())
