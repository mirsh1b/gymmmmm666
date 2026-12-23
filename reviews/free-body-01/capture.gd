extends SceneTree
var scene:=Node3D.new()
var actor:MeshInstance3D
var cam:=Camera3D.new()
var out:=OS.get_environment("BODY_STUDY_OUT")
var src:=OS.get_environment("BODY_STUDY_SOURCE")
var verify_only:=OS.get_cmdline_user_args().has("--verify")
var failed:=false
func demand(ok:bool,msg:String)->void:
	if not ok:
		failed=true
		push_error(msg)
func _initialize()->void:
	start.call_deferred()
func get_actor(n:Node)->MeshInstance3D:
	if n is MeshInstance3D:return n as MeshInstance3D
	for ch in n.get_children():
		var a:=get_actor(ch)
		if a:return a
	return null
func start()->void:
	root.add_child(scene)
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	demand(doc.append_from_file(src.path_join("makehuman.glb"),state)==OK,"GLB import failed")
	var imported:=doc.generate_scene(state)
	demand(imported!=null,"Missing scene")
	if failed:quit(1);return
	scene.add_child(imported);actor=get_actor(imported)
	demand(actor!=null and actor.get_blend_shape_count()==9,"No 9 real imported blend shapes")
	if failed:quit(1);return
	var prof:Variant=JSON.parse_string(FileAccess.get_file_as_string(src.path_join("profiles.json")))
	var names:=[]
	for i in actor.get_blend_shape_count():
		names.append(actor.mesh.get_blend_shape_name(i))
		var kg:=int(prof[i].target_kg);var pct:=int(prof[i].fat_design_percent)
		demand(names[-1]==StringName("kg%d_fat%d"%[kg,pct]),"Shape name mismatch")
		demand(absf(float(prof[i].volume_estimated_kg)-kg)<.16 and absf(float(prof[i].height_m)-1.78)<.0001,"Profile volume or stature mismatch")
	demand(actor.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()>=13290,"Wrong stock surface")
	print("ENGINE IMPORT ",actor.mesh.get_surface_count()," surfaces; ",names," calibrated live controls, ",actor.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()," seam-split positions")
	if failed or verify_only:
		cam.free();scene.free();quit(1 if failed else 0);return
	demand(RenderingServer.get_rendering_device()!=null and RenderingServer.get_current_rendering_method()=="forward_plus","A real Forward+ device is required")
	if failed:quit(1);return
	var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("#202c3b")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#ced7e5");env.ambient_light_energy=.62
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	var we:=WorldEnvironment.new();we.environment=env;scene.add_child(we)
	scene.add_child(cam);cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=1.98;cam.current=true
	for cfg in [[Vector3(-3.1,4.0,3.8),Color("#ffefd9"),1.45],[Vector3(2.7,2.1,1.8),Color("#c1d9ff"),.55],[Vector3(1.7,3.5,-2.8),Color("#e6f4ff"),1.2]]:
		var light:=DirectionalLight3D.new();scene.add_child(light);light.position=cfg[0];light.look_at(Vector3(0,1.0,0));light.light_color=cfg[1];light.light_energy=cfg[2];light.shadow_enabled=true
	var floor_node:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(200,200);floor_node.mesh=plane;floor_node.position.y=-.003;var floor_mat:=StandardMaterial3D.new();floor_mat.albedo_color=Color("#414d5c");floor_node.material_override=floor_mat;scene.add_child(floor_node)
	var shader:=Shader.new()
	shader.code="""shader_type spatial;
	varying vec3 studpos;
	void vertex(){studpos=VERTEX;}
	void fragment(){
		float left=1.0-smoothstep(0.23,0.27,abs(studpos.x));
		float shorts=left*smoothstep(.679,.683,studpos.y)*(1.0-smoothstep(.981,.985,studpos.y));
		ALBEDO=mix(vec3(.47,.30,.21),vec3(.029,.044,.060),shorts);
		ROUGHNESS=mix(.60,.88,shorts);SPECULAR=.26;
	}"""
	var mat:=ShaderMaterial.new();mat.shader=shader;actor.material_override=mat
	DirAccess.make_dir_recursive_absolute(out)
	for view in [["front",0.0],["three_quarter",35.0],["side",90.0],["back",160.0]]:
		var angle:=deg_to_rad(float(view[1]));var face:=Vector3(0,.90,.04)
		cam.position=face+Vector3(sin(angle)*4.4,.15,cos(angle)*4.4);cam.look_at(face)
		for idx in range(-1,9):
			for i in 9:actor.set_blend_shape_value(i,1.0 if i==idx else 0.0)
			for k in 3:await process_frame
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			var key:="original" if idx==-1 else String(names[idx])
			demand(im!=null and im.get_width()==512 and im.get_height()==640 and im.save_png(out.path_join("%s_%s.png"%[view[0],key]))==OK,"PNG save failed")
	print("NATIVE SOURCE REVIEW ",RenderingServer.get_current_rendering_method(),"/",RenderingServer.get_current_rendering_driver_name(),"/",RenderingServer.get_video_adapter_name()," 40 captures")
	quit(1 if failed else 0)
