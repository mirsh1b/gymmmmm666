extends "res://tools/physique_weight_preview.gd"
## Capture ONLY game-material pixels produced by the real F2 interpolation logic.
## Both cells in each row use the same height, rig, identity, pose, light and camera.
const C=preload("res://body_composition.gd")
const Game=preload("res://game.gd")
const Movement=preload("res://core/movement.gd")
const P=preload("res://anatomical_physique.gd")
const HEIGHTS:=[167,178,195]
const OUT:="composition-preview/"
var specimen:=Game.new() # Deliberately never enters the tree: no slot/world I/O.
var manifest:Array=[]
var checkpoint_frames:=0
func _initialize()->void:
	print("F2_NATIVE initialize cpu_usec=",Time.get_ticks_usec())
	super._initialize()
func _run()->void:
	print("F2_NATIVE preparing live actor/scene cpu_usec=",Time.get_ticks_usec())
	await super._run()
func _capture(label_text:String)->Image:
	print("F2_NATIVE before frame ",checkpoint_frames+1," ",label_text," cpu_usec=",Time.get_ticks_usec())
	var im:=await super._capture(label_text)
	checkpoint_frames+=1
	print("F2_NATIVE after frame ",checkpoint_frames," ",label_text," cpu_usec=",Time.get_ticks_usec())
	if im!=null and checkpoint_frames in [1,6,18,39]: im.save_png(OUT+"milestone_%02d.png"%checkpoint_frames)
	return im
func _apply_sculpt_preview() -> void:
	# The older artistic review overrides muscle_scale. This acceptance run must not.
	pass

func _prepare_actor_geometry() -> void:
	print("F2_NATIVE live actor ready cpu_usec=",Time.get_ticks_usec())
	actor.anatomical_model.apply_skin_quality(3,true)
	actor.anatomical_model.set_high_geometry(true)
	actor.anatomical_model.set_face_identity(7)
	actor.anatomical_model.set_hairstyle(2)
	actor.anatomical_model.set_outfit([0,0,0,0])
	actor.anatomical_model.head_accessories.set_process(false)
	var err:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://"+OUT))
	_check(err==OK,"Unable to create test output")
	specimen.growth=[.5,.5,.5,.5,.5,.5]
	specimen.physique=P.clean({"fat":14.0,"tone":3},specimen.growth)

func configure_camera(angle:float)->void:
	camera.size=2.4
	camera.position=Vector3(sin(deg_to_rad(angle))*4.4,1.05,-cos(deg_to_rad(angle))*4.4)
	camera.look_at(Vector3(0,.96,0))

func game_frame(cm:int,index:int,camera_angle:float,sample:float=1.0)->Image:
	print("F2_NATIVE configure ",cm," cm stage ",index," angle ",camera_angle," cpu_usec=",Time.get_ticks_usec())
	specimen.height_cm=cm
	specimen.inspect_stage=-1
	specimen.preview_stage=index
	Movement.update_inspection(specimen,sample)
	var g:Array=specimen.inspect_draw_growth
	var p:Dictionary=specimen.inspect_draw_profile
	var description:=C.describe(cm,g,p)
	actor.set_height_cm(cm)
	actor.idle_clock=0.
	actor.walk(0.,0.,g)
	var model=actor.anatomical_model
	model.set_physique(p,g)
	model.set_physiology(P.zero6(),0.0)
	model.set_visual_pump(0.0)
	model.refresh_muscle_uniforms(true)
	_check(is_equal_approx(description.total_kg,75.0),"Actual rendered growth must still weigh 75 kg")
	var caption:="%d см · %.0f кг · %.1f%%"%( [cm,description.total_kg,p.fat] )
	var frame:=await _capture(caption)
	manifest.append({"height_cm":cm,"stage":index,"azimuth":camera_angle,"blend_seconds":sample,
		"fat_percent":p.fat,"muscle_kg":description.muscle_kg,"fat_kg":description.fat_kg,
		"total_kg":description.total_kg,"visual_groups":p.groups.duplicate(),"growth":g.duplicate()})
	return frame

func _render_weight_sheets()->void:
	for angle in [0.,39.,90.]:
		configure_camera(angle)
		var sheet:=Image.create(CELL.x*2,CELL.y*3,false,Image.FORMAT_RGBA8)
		for row in HEIGHTS.size():
			for col in 2:
				var rendered:=await game_frame(HEIGHTS[row],3+col,angle)
				if rendered!=null: sheet.blit_rect(rendered,Rect2i(Vector2i.ZERO,CELL),Vector2i(col*CELL.x,row*CELL.y))
		_check(sheet.save_png(OUT+"equal75_%02d.png"%int(angle))==OK,"equal-weight sheet")
func _render_profile_sheets()->void:
	configure_camera(90.0)
	var sheet:=_new_sheet(3)
	for col in 3:
		# The starting career fixture is the same 75 kg/14% on all three.
		var rendered:=await game_frame(178,4,90.,[0.,.30,.60][col])
		if rendered!=null: _place(sheet,rendered,col)
	_check(sheet.save_png(OUT+"transition_75.png")==OK,"F2 interpolation sheet")
func _render_relief_comparison()->void:
	# User's acceptance crop: chest/axilla/rib cage/abdominal planes. Isolate
	# adiposity only (do not lower the trained groups to manufacture a difference).
	specimen.height_cm=178;actor.set_height_cm(178)
	for angle in [0.,39.,90.]:
		camera.size=1.03
		camera.position=Vector3(sin(deg_to_rad(angle))*4.4,1.29,-cos(deg_to_rad(angle))*4.4)
		camera.look_at(Vector3(0,1.24,0))
		var sheet:=Image.create(CELL.x*3,CELL.y*2,false,Image.FORMAT_RGBA8)
		for row in 2:
			var stage:=6 if row==0 else 8
			specimen.inspect_stage=-1
			specimen.preview_stage=stage
			Movement.update_inspection(specimen,2.)
			var growth:Array=specimen.inspect_draw_growth
			var fixed_groups:Array=specimen.inspect_draw_profile.groups.duplicate()
			var last_definition:=Vector2(INF,INF)
			for col in 3:
				var fat:float=[9.,14.,23.][col]
				var appearance:=P.clean({"tone":3,"fat":fat,"groups":fixed_groups},growth)
				actor.idle_clock=0.
				actor.walk(0.,0.,growth)
				var model=actor.anatomical_model
				model.set_physique(appearance,growth)
				model.set_physiology(P.zero6(),0.);model.set_visual_pump(0.)
				model.refresh_muscle_uniforms(true)
				var actual:Vector2=model.material_slots[0].get_shader_parameter("core_definition")
				_check(actual.x<=last_definition.x and actual.y<=last_definition.y,"More fat must not add six-pack segmentation")
				last_definition=actual
				var kg:=C.Balance.body_mass(growth)
				var frame:=await _capture("%.0f кг · %.0f%% · %02d°"%[kg,fat,int(angle)])
				if frame!=null: sheet.blit_rect(frame,Rect2i(Vector2i.ZERO,CELL),Vector2i(col*CELL.x,row*CELL.y))
				manifest.append({"control":"torso-fat-only","height_cm":178,"fat_percent":fat,
					"azimuth":angle,"total_kg":kg,"visual_groups":fixed_groups.duplicate(),
					"core_definition":[actual.x,actual.y],"pump":0.0})
		_check(sheet.save_png(OUT+"torso_%02d.png"%int(angle))==OK,"comparative high-weight torso panel")
func _report_summary()->void:
	var metadata:={"revision":OS.get_environment("GITHUB_SHA"),"godot":Engine.get_version_info().string,
		"rendering_method":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),
		"adapter":RenderingServer.get_video_adapter_name(),"camera":"orthographic, size 2.40; identical rig/lighting/no pump",
		"frames":manifest}
	var file:=FileAccess.open(OUT+"evidence.json",FileAccess.WRITE)
	_check(file!=null and manifest.size()==39,"39 individually recorded game-state frames")
	if file!=null: file.store_string(JSON.stringify(metadata,"  "));file.close()
	specimen.free()
	print("Actual F2 composition: 75 kg at three heights, two compositions, three azimuths and a time sequence")
