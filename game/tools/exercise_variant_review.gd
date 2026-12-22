extends SceneTree
## Requires a real renderer. Set DVOR_CAPTURE_DIR to an existing empty output folder.
## Produces a numbered PNG per panel; panel names correspond to the real runtime techniques.
const Actor=preload("res://athlete.gd")
const Cases=[
 ["01-pull-narrow",0,1,.55],["02-floor-classic",1,0,.26],["03-floor-diamond",1,1,.26],
 ["04-floor-wide",1,2,.26],["05-floor-clap",1,3,1.0],["06-front-lever",4,0,1.0],
 ["07-back-lever",4,1,1.0],["08-dip-chest",5,1,.16],["09-dip-triceps",5,2,.16],
 ["10-l-sit",5,3,1.0],["11-support",5,4,1.0]]
var growth: Array=[.50,.50,.50,.50,.50,.50]
var scene:=Node3D.new()
func _initialize()->void: call_deferred("_run")

func rail(a:Vector3,b:Vector3)->MeshInstance3D:
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(.048,(b-a).length(),.048)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#4090a3")
	mesh.material=mat
	var bar:=MeshInstance3D.new()
	bar.mesh=mesh
	scene.add_child(bar)
	bar.position=(b+a)/2.0
	bar.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	return bar

func _run()->void:
	var out:=OS.get_environment("DVOR_CAPTURE_DIR")
	if out.is_empty() or not DirAccess.dir_exists_absolute(out) or DisplayServer.get_name()=="headless":
		printerr("Select an output directory and a non-headless renderer.")
		quit(2);return
	print("Technique review: ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO;root.size=Vector2i(336,300)
	root.add_child(scene)
	var we:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("#444f55")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#ffffff");env.ambient_light_energy=.60
	we.environment=env;scene.add_child(we)
	for direction in [Vector3(-44,-36,0),Vector3(-23,148,0)]:
		var light:=DirectionalLight3D.new()
		scene.add_child(light);light.rotation_degrees=direction;light.light_energy=1.1
	var camera:=Camera3D.new()
	scene.add_child(camera);camera.current=true;camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	var hbar:=rail(Vector3(-.84,2.65,0),Vector3(.84,2.65,0))
	var left:=rail(Vector3(-.35,1.20,-.61),Vector3(-.35,1.20,.61))
	var right:=rail(Vector3(.35,1.20,-.61),Vector3(.35,1.20,.61))
	var floor_node:=MeshInstance3D.new()
	var floor_mesh:=BoxMesh.new();floor_mesh.size=Vector3(10,.02,10)
	var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#536467");floor_mesh.material=mat
	floor_node.mesh=floor_mesh;floor_node.position.y=-.011;scene.add_child(floor_node)
	for row in Cases:
		var name_:String=row[0]
		var ex:int=row[1];var v:int=row[2];var phase:float=row[3]
		var actor:=Actor.new();scene.add_child(actor)
		actor.anatomical_model.apply_skin_quality(3,true);actor.training_variant=v
		actor.walk(0.,0.,growth)
		hbar.visible=ex in [0,4];left.visible=ex==5;right.visible=ex==5
		# Drive the actual persistent solver to the selected frame rather than posing a duplicate.
		for tick in range(35):
			actor.pose(ex,phase*float(tick)/34.0,0.,1.,0.,growth,0,false,1.,1./60.,ex)
		if ex==1 and v==3:
			for tick in range(5):actor.pose(ex,1.,0.,1.,0.,growth,0,false,1.,1./60.,ex)
		var pose:Dictionary=actor.last_pose
		var focus:Vector3=(Vector3(pose.head)+Vector3(pose.ankles[0]))*.5
		if ex==0:focus=focus.lerp(Vector3(0,2.65,0),.24)
		camera.size=2.15 if ex!=1 else 1.78
		var eye:=Vector3(2.4,.70,-3.3) if ex in [0,5] else Vector3(3.2,1.65,-1.80)
		if ex==4:eye=Vector3(4.5,.36,-1.80)
		camera.position=focus+eye;camera.look_at(focus,Vector3.UP)
		for frame in range(3):await process_frame
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		if im==null or im.is_empty() or im.save_png(out.path_join(name_+".png"))!=OK:
			printerr("Could not save ",name_);quit(3);return
		print("Captured ",name_);actor.free()
	scene.free();quit()
