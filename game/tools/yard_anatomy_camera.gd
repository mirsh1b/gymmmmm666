extends SceneTree
# Native A/B, full production courtyard and shaders. Only the camera and
# athlete input are scripted. No fabricated geometry, saves or free cameras
# passed off as a user's recording. Exactly identical inputs on both commits.
const Yard=preload("res://yard.gd")
const Actor=preload("res://athlete.gd")
const Layout=preload("res://station_layout.gd")
const Body=preload("res://anatomical_physique.gd")
var yard:Yard
var actor:Actor
var folder:=OS.get_environment("DVOR_CAPTURE_DIR")
var frame_count:=0
var failed:=false
func _initialize()->void:call_deferred("_run")
func shot(name:String)->void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	if image==null or image.is_empty() or image.get_size()!=root.size or image.save_png(folder.path_join(name+".png"))!=OK:
		push_error("No native frame: "+name);failed=true
func view(eye:Vector3,target:Vector3,fov:float)->void:
	yard.camera.fov=fov;yard.camera.position=eye;yard.camera.look_at(target)
	yard.weather.follow(target)
func setup_actor(u:float,cm:int)->Array:
	var g:Array=[u,u,u,u,u,u]
	actor.set_height_cm(cm);actor.anatomical_model.set_physique(Body.clean({"tone":3,"fat":14.0},g),g)
	actor.anatomical_model.apply_skin_quality(2,true)
	actor.walk(0,0,g);return g
func _run()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or folder.is_empty():
		push_error("Actual Forward+ viewport and explicit capture path required");quit(2);return
	var dev:=RenderingServer.get_rendering_device()
	if dev==null or RenderingServer.get_video_adapter_name().is_empty():
		push_error("Missing native rendering device");quit(2);return
	print("NATIVE DEVICE: ",RenderingServer.get_current_rendering_method()," / ",RenderingServer.get_current_rendering_driver_name()," / ",RenderingServer.get_video_adapter_name())
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.min_size=Vector2i.ZERO;root.size=Vector2i(640,384)
	yard=Yard.new();root.add_child(yard);yard.set_process(false)
	yard.weather.set_quality(2);yard.weather.set_weather(0);yard.weather.set_time_mode(2);yard.sync_time_visuals()
	actor=Actor.new();root.add_child(actor)
	var g:=setup_actor(.7,178)
	for scene in 4:
		var ex:int=[5,29,32,-1][scene]
		var at:=Layout.center(1 if scene==0 else 18) if scene<3 else Vector3(-2,0,13)
		actor.position=at;actor.rotation=Vector3.ZERO;actor.walk(0,0,g)
		var mass:=25.0 if scene==0 else (40.0 if scene==1 else 0.0)
		if ex>=0:
			for k in 24:actor.pose(ex,0,0.02,0.98,mass,g,0,false,1,1.0/60,ex,1.4)
		for frame in 60:
			var t:=float(frame)/12
			for i in 5:
				var tm:=t+float(i)/60
				if ex>=0:
					var ph:=0.5-0.5*cos(TAU*tm/2.5)
					actor.pose(ex,ph,0.02,0.98,mass,g,0,false,1,1.0/60,ex,1.4)
				else:
					var step_speed:=lerpf(0,1.45,smoothstep(0,0.45,tm))*(1-smoothstep(3.9,4.7,tm))
					actor.position.z-=step_speed/60;actor.walk(1.0/60,step_speed,g)
			if scene==0:view(at+Vector3(1.34,1.66,-2.16),at+Vector3(0,1.17,0),45)
			elif scene==1:view(at+Vector3(1.60,1.66,-2.87),at+Vector3(0,1.86,0),47)
			elif scene==2:view(at+Vector3(-1.48,1.66,-2.75),at+Vector3(0,2.50,0),48)
			else:view(actor.position+Vector3(2.07,1.66,-2.61),actor.position+Vector3(0,0.96,0),41)
			await shot("frame_%03d"%frame_count);frame_count+=1
			if scene==0 and frame in [0,15]:
				root.size=Vector2i(896,504)
				view(at+Vector3(0.90,1.51,-0.97),at+Vector3(0.24,1.22,0),36)
				await shot("grip_%02d"%frame);root.size=Vector2i(640,384)
	# Exact fixed camera for three mass profiles, two directions. True
	# skin/fabric/park lighting; isolated controls are not earned profiles.
	var place:=Vector3(-1.6,0,12.4)
	root.size=Vector2i(896,504)
	for i in 3:
		var u:float=[0.,.70,1.60][i]
		g=setup_actor(u,178);actor.position=place;actor.rotation=Vector3.ZERO
		for k in 35:actor.walk(1.0/60,0,g)
		for side in 2:
			var eye:=Vector3(2.68 if side==1 else 1.38,1.66,-0.16 if side==1 else -2.46)
			view(place+eye,place+Vector3(0,0.93,0),39)
			await shot("profile_%03d_%s"%[[50,85,130][i],["three_quarter","side"][side]])
	print("YARD ANATOMY frames=",frame_count," close-ups=2 physique images=6")
	quit(1 if failed or frame_count!=240 else 0)
