extends SceneTree
# This script may also be copied into an unmodified DVOR checkout. It uses its actual yard
# lighting and ground, without changing its player or saves. A studio run is independent.
var out:=OS.get_environment("BODY_STUDY_OUT")
var src:=OS.get_environment("BODY_STUDY_SOURCE")
var field:=OS.get_cmdline_user_args().has("--yard")
var verify:=OS.get_cmdline_user_args().has("--verify")
var root3:=Node3D.new()
var sample:Node3D
var cam:Camera3D
var skeleton:Skeleton3D
var ap:AnimationPlayer
var pieces:Array[MeshInstance3D]=[]
var report:Array=[]
var fail:=0
func ck(t:bool,msg:String)->void:
	if not t:
		fail+=1
		push_error(msg)
func inspect(n:Node)->void:
	if n is Skeleton3D:skeleton=n
	if n is AnimationPlayer:ap=n
	if n is MeshInstance3D:pieces.append(n as MeshInstance3D)
	for ch in n.get_children():inspect(ch)
func _initialize()->void:go.call_deferred()
func scale_body(kg:int,fat:int)->void:
	var name0:="%dkg_fat%d"%[kg,fat]
	for p in pieces:
		var j:=p.find_blend_shape_by_name(name0);ck(j>=0,"missing "+name0)
		for i in p.get_blend_shape_count():p.set_blend_shape_value(i,1. if i==j else 0.)
func pose(clip:String,t:float)->void:
	ap.play(clip,0.0,1.0);ap.seek(t,true);ap.advance(0.0);ap.pause();skeleton.force_update_all_bone_transforms()
func bone_target(n:String)->int:
	for i in skeleton.get_bone_count():
		if String(skeleton.get_bone_name(i)).replace("_",".")==n:return i
	return -1
func aim(az:float,fo:Vector3,size:float)->void:
	var target:=sample.position+fo;var a:=deg_to_rad(az);cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=size
	cam.position=target+Vector3(sin(a)*4.4,.11,cos(a)*4.4);cam.look_at(target)
func save(k:int,f:int,angle:String,clip:String,t:float)->void:
	scale_body(k,f);pose(clip,t)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image();var key:="%s_%s_%s_%d_%d_%.1f"%["yard" if field else "studio",angle,clip,k,f,t]
	ck(im!=null and not im.is_empty() and im.save_png(out.path_join(key+".png"))==OK,"save "+key)
	report.append({"file":key,"kg":k,"fat":f,"clip":clip,"time":t,"lens":cam.size,"position":str(cam.position)})
func go()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO;root.size=Vector2i(640,760);root.add_child(root3)
	var doc:=GLTFDocument.new();var st:=GLTFState.new();ck(doc.append_from_file(src.path_join("athlete.glb"),st)==OK,"load athlete")
	sample=doc.generate_scene(st);root3.add_child(sample);inspect(sample)
	ck(skeleton!=null and skeleton.get_bone_count()==163 and ap!=null,"missing animated skeleton")
	if fail:quit(1);return
	var clips:=ap.get_animation_list();print("CLIPS ",clips)
	ck(ap.has_animation("AthleteIdle") and ap.has_animation("ArmCurlCheck"),"source clips missing")
	if fail:quit(1);return
	var wr:=bone_target("wrist.L");var wr2:=bone_target("wrist.R");var head:=bone_target("head");ck(wr>=0 and wr2>=0 and head>=0,"joint names")
	if fail:quit(1);return
	pose("ArmCurlCheck",0.);var a0:=skeleton.get_bone_global_pose(wr).origin;var a1:=skeleton.get_bone_global_pose(wr2).origin
	pose("ArmCurlCheck",1.3);var b0:=skeleton.get_bone_global_pose(wr).origin;var b1:=skeleton.get_bone_global_pose(wr2).origin
	print("Wrist travel: ",a0.distance_to(b0)," / ",a1.distance_to(b1)," m; baseline ",a0," peak ",b0)
	ck(a0.distance_to(b0)>.19 and a1.distance_to(b1)>.19,"Imported arm animation not actually moving wrists")
	for k in [50,100,130]:
		for f in [5,9,12,14,26]:scale_body(k,f)
	if verify or fail:sample.queue_free();quit(1 if fail else 0);return
	ck(RenderingServer.get_rendering_device()!=null and RenderingServer.get_current_rendering_method()=="forward_plus","real Forward+ required")
	DirAccess.make_dir_recursive_absolute(out)
	if field:
		var res:=load("res://yard.gd") as GDScript;ck(res!=null,"DVOR yard unavailable")
		if fail:quit(1);return
		var yard=res.new();root3.add_child(yard);yard.set_process(false);yard.weather.set_quality(2);yard.weather.set_weather(0);yard.park.set_visuals(2,0)
		sample.position=Vector3(0,.017,1.5);cam=yard.camera;cam.current=true
		yard.weather.follow(sample.position)
	else:
		var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("#151b24");env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#ccd8ed");env.ambient_light_energy=.42;env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
		var we:=WorldEnvironment.new();we.environment=env;root3.add_child(we)
		for s in [[Vector3(-3.1,3.8,2.7),Color("#ffe5cc"),1.2],[Vector3(2.6,1.8,1.5),Color("#c4ddff"),.30],[Vector3(1.0,2.8,-3.0),Color("#eaf3ff"),1.1]]:
			var l:=DirectionalLight3D.new();root3.add_child(l);l.position=s[0];l.look_at(Vector3(0,1.,0));l.light_color=s[1];l.light_energy=s[2];l.shadow_enabled=true
		var fl:=MeshInstance3D.new();var pl:=PlaneMesh.new();pl.size=Vector2(70,70);fl.mesh=pl;fl.position.y=-.017;var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#313b49");fl.material_override=mat;root3.add_child(fl)
		cam=Camera3D.new();root3.add_child(cam);cam.current=true
	for entry in [[0.,"front"],[35.,"three_quarter"],[90.,"side"],[160.,"back"],[180.,"rear"]]:
		aim(float(entry[0]),Vector3(0,.88,.05),1.99)
		for k in [50,100,130]:
			await save(k,12,entry[1],"AthleteIdle",.4)
		if not field:
			for f in [5,9,26]:await save(100,f,entry[1],"AthleteIdle",.4)
	# Matching native close views, actual poses/light; never composited geometry.
	for a in [[145.,"lat"],[180.,"rear_detail"],[57.,"arm"]]:
		aim(float(a[0]),Vector3(0,1.24,.035),1.01)
		for f in ([5,9,12,26] if not field else [12]):
			await save(100,f,a[1],"AthleteIdle",.4)
	aim(12.,Vector3(0,.67,.04),.87);await save(130,12,"thigh","AthleteIdle",.4)
	aim(28.,Vector3(0,1.57,.055),.56);await save(100,12,"face","AthleteIdle",.4)
	aim(32.,Vector3(0,1.19,.06),1.03);await save(130,12,"chest","AthleteIdle",.4)
	aim(28.,Vector3(0,.46,.05),.97);await save(130,12,"legs","AthleteIdle",.4)
	aim(32.,Vector3(0,1.01,.04),1.66)
	for t in [0.,.6,1.3,1.9,2.6]:await save(100,12,"motion","ArmCurlCheck",t)
	var receipt:=FileAccess.open(out.path_join("yard.json" if field else "studio.json"),FileAccess.WRITE);receipt.store_string(JSON.stringify({"revision":OS.get_environment("GITHUB_SHA"),"native":Engine.get_version_info().string,"driver":RenderingServer.get_current_rendering_driver_name(),"mesh_count":pieces.size(),"rig":163,"travel_m":[a0.distance_to(b0),a1.distance_to(b1)],"frames":report},"  "));receipt.close()
	print("ATHLETE NATIVE ",RenderingServer.get_current_rendering_method(),"/",RenderingServer.get_current_rendering_driver_name()," ", "yard" if field else "studio"," ",report.size()," captures; failures=",fail)
	quit(1 if fail else 0)
