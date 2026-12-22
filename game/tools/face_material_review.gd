extends SceneTree
# Same scene is copied verbatim to both revisions by face-material-evidence.
const Athlete=preload("res://athlete.gd")
const Crowd=preload("res://npc_crowd.gd")
var actor:Athlete
var camera:Camera3D
var key:DirectionalLight3D
var rim:DirectionalLight3D
var output:=""
func _initialize()->void:call_deferred("run")
func shot(name:String,angle:int=0,backlit:bool=false)->void:
	camera.position=[Vector3(0.30,1.64,-1.0),Vector3(-0.02,1.65,-1.0),Vector3(0.84,1.66,-0.65)][angle]
	camera.look_at(Vector3(0,1.64,0))
	key.light_energy=.15 if backlit else 1.35;rim.light_energy=2.0 if backlit else .75
	for index in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image==null or image.is_empty() or image.save_png(output.path_join(name+".png"))!=OK:
		push_error("Face capture failed: "+name);quit(1)
func run()->void:
	if RenderingServer.get_current_rendering_method()!="forward_plus":push_error("Forward+ required");quit(1);return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):output=arg.trim_prefix("--output=")
	if output.is_empty() or DirAccess.make_dir_recursive_absolute(output)!=OK:quit(1);return
	seed(92176)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO;root.size=Vector2i(640,640)
	var world:=Node3D.new();root.add_child(world)
	var environment:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("#35383e")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#e2e8ef");env.ambient_light_energy=0.40
	environment.environment=env;world.add_child(environment)
	key=DirectionalLight3D.new();world.add_child(key);key.rotation_degrees=Vector3(-32,-32,0);key.light_color=Color("#fff0e4");key.shadow_enabled=true
	rim=DirectionalLight3D.new();world.add_child(rim);rim.rotation_degrees=Vector3(-17,145,0);rim.light_color=Color("#fff0e8")
	actor=Athlete.new();world.add_child(actor);actor.set_height_cm(178)
	var model=actor.anatomical_model;model.set_high_geometry(true);model.apply_skin_quality(3,true)
	camera=Camera3D.new();world.add_child(camera);camera.current=true;camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=.34
	var crowd:=Crowd.new();crowd.become_authority([])
	var head=model.head_accessories;head.set_process(false)
	for id in range(-1,30):
		var g:Array=[1.6,1.6,1.6,1.6,1.6,1.6] if id==-1 else crowd.profiles[id].growth
		model.set_outfit([0,0,0,0])
		model.set_hairstyle(2 if id==-1 else int(crowd.profiles[id].hair))
		model.set_physique({"tone":3,"fat":14.0} if id==-1 else crowd.profiles[id].get("physique",{}),g,id)
		actor.idle_clock=0.0;actor.walk(0.,0.,g)
		head.performance.clock=1.032
		# Never accidentally label a mid-blink image a neutral portrait.
		while head.performance.blink(head.performance.clock,id)>0.0:head.performance.clock+=.23
		head.performance.weights=Vector4.ZERO;head.apply_performance()
		var tag:="player" if id==-1 else "npc_%02d"%id
		await shot(tag)
		if id==-1 and OS.get_cmdline_user_args().has("--probe"):
			var probe=load("res://tools/face_lighting_probe.gd").new()
			await probe.run(self,model,head)
			crowd.free();quit();return
		if id in [-1,2,9,23]:
			model.apply_skin_quality(0,false)
			await shot(tag+"_low")
			model.apply_skin_quality(3,true)
			camera.size=.72;await shot(tag+"_distance");camera.size=.34
			await shot(tag+"_front",1)
			await shot(tag+"_profile",2)
			await shot(tag+"_rim",0,true)
			head.performance.weights=Vector4(0.,0.,1.,0.);head.apply_performance();await shot(tag+"_joy")
			head.performance.weights=Vector4(.8,.7,0.,0.);head.apply_performance();await shot(tag+"_strain")
			head.performance.weights=Vector4(0.,.45,0.,1.);head.apply_performance();await shot(tag+"_defeat")
			head.performance.weights=Vector4.ZERO
			head.performance.clock=fposmod(.08-float(id+2)*.819,4.+fposmod(float(id+2)*.721,1.8))
			head.apply_performance();await shot(tag+"_blink")
	crowd.free()
	print("Matched Forward+ face material portraits: 31 identities and four expression/lighting sets")
	quit(0)
