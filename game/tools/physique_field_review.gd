extends "res://tools/physique_weight_preview.gd"
# Render actual native skin geometry/materials in a controlled camera. For A/B,
# run the identical review script on both revisions. No profile is saved.
const Appearance=preload("res://anatomical_physique.gd")
const KG: Array[int]=[50,75,100,130]
var selected:=OS.get_environment("DVOR_MODEL_CAPTURE_SET")
const FACTORS: Array[float]=[0.0,0.5,1.0,1.6]

# Software renderers may generate the original 4096^2 NoiseTexture off-line to
# avoid co-residency with LLVM. Its unmodified base pixels are loaded losslessly.
func _run()->void:
	var baked:=OS.get_environment("DVOR_BAKED_MICRO")
	if not baked.is_empty():
		var exact:=Image.load_from_file(baked)
		if exact==null or exact.get_size()!=Vector2i(4096,4096): quit(1);return
		exact.generate_mipmaps()
		Athlete.BodyModel.shared_skin_microdetail_map=ImageTexture.create_from_image(exact)
	await super._run()

# Source body at the regular game-camera subdivision; same native material,
# PBR maps, 4K microdetail and fixed Forward+ lighting on both A/B arms.
func _renderer_supported(method:String)->bool:
	return method in ["forward_plus","gl_compatibility"]

func _report_summary() -> void:
	print("Native physique field review: ",selected if not selected.is_empty() else "two weight views, core/fat control, tone control", "; failures=",failures)

func _prepare_actor_geometry() -> void:
	actor.anatomical_model.set_geometry_level(0)
	actor.anatomical_model.apply_skin_quality(2,true)
	print("Field rig ready, regular mesh / ",RenderingServer.get_current_rendering_method()," detail 2; 178 cm")

func _frame(growth: Array,groups: Array,fat: float,tone: int,caption: String) -> Image:
	actor.walk(0.0,0.0,growth)
	actor.anatomical_model.set_physique({"tone":tone,"fat":fat,"groups":groups},growth)
	actor.anatomical_model.set_physiology([0.0,0.0,0.0,0.0,0.0,0.0],0.0)
	actor.anatomical_model.set_visual_pump(0.0)
	actor.anatomical_model.refresh_muscle_uniforms(true)
	await process_frame
	print("Capturing ",caption)
	return await _capture(caption)

func _dump(img: Image,name: String) -> void:
	var folder:=OS.get_environment("DVOR_MODEL_CAPTURE_DIR")
	if folder.is_empty(): folder=ProjectSettings.globalize_path("res://ultimate-preview")
	DirAccess.make_dir_recursive_absolute(folder)
	_check(img.save_png(folder.path_join(name))==OK,"Could not save "+name)

func _field_view(angle: float,height: float,size_m: float)->void:
	camera.size=size_m
	camera.position=Vector3(sin(deg_to_rad(angle))*4.4,height+0.11,-cos(deg_to_rad(angle))*4.4)
	camera.look_at(Vector3(0,height,0))

func _render_weight_sheets() -> void:
	for angle in [0,39]:
		if not selected.is_empty() and selected!=str(angle): continue
		_field_view(angle,0.91,2.20)
		var sheet:=_new_sheet(KG.size())
		for i in KG.size():
			var g:=_growth_level(FACTORS[i])
			var groups:=_scaled_groups(MAIN_PROFILE_GROUPS,FACTORS[i])
			_check(is_equal_approx(Balance.body_mass(g),float(KG[i])),"Mass mismatch")
			_place(sheet,await _frame(g,groups,14.0,3,"%d кг · %s"%[KG[i],"анфас" if angle==0 else "3/4"]),i)
		_dump(sheet,"field_weight_%02d.png"%angle)

func _render_profile_sheets() -> void:
	if selected not in ["","core"]: return
	# Equal mass & otherwise identical: isolate actual trained abdominal and fat channels.
	_field_view(13,1.22,0.85)
	var sheet:=_new_sheet(4)
	for i in 4:
		var g:=_growth_level(1.0)
		var core:=0.0 if i%2==0 else 1.15
		var fat:=12.0 if i<2 else 26.0
		var groups:=_scaled_groups(MAIN_PROFILE_GROUPS,1.0)
		groups[3]=core;groups[4]=core
		_place(sheet,await _frame(g,groups,fat,3,"Кор %.2f · жир %.0f%%"%[core,fat]),i)
	_dump(sheet,"field_core.png")

func _render_relief_comparison() -> void:
	if selected not in ["","tones"]: return
	_field_view(27,1.44,0.88)
	var sheet:=_new_sheet(3)
	var g:=_growth_level(0.6)
	var groups:=_scaled_groups(MAIN_PROFILE_GROUPS,0.6)
	for i in 3:
		var tone: int=[1,4,7][i]
		_place(sheet,await _frame(g,groups,14.0,tone,Appearance.TONE_NAMES[tone]),i)
	_dump(sheet,"field_tones.png")
