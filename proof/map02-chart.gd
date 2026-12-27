extends RefCounted
# Test-only, private offscreen viewport: compare the game's REAL MultiMesh
# material to an explicit source_color control under identical flat diffuse
# white light. Neither painted screenshot nor post-process colour grading.
static func run(tree:SceneTree,out:String,side:String)->bool:
	var vp:=SubViewport.new();vp.size=Vector2i(640,128);vp.world_3d=World3D.new();vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	tree.root.add_child(vp)
	var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color.BLACK
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color.WHITE;env.ambient_light_energy=1.;env.ambient_light_sky_contribution=0.
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED;env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	vp.world_3d.environment=env
	var camera:=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=1.6;camera.position=Vector3(0,0,3);vp.add_child(camera);camera.current=true
	var source:=load("res://yard_scenery.gdshader") as Shader
	var swatches:Array[Color]=[Color("#202426"),Color("#2d4240"),Color("#557362"),Color("#385e70"),Color("#a77c51"),Color("#baaa94"),Color("#808080"),Color("#eeeeee")]
	var ref_shader:=Shader.new();ref_shader.code="shader_type spatial;render_mode diffuse_burley,specular_schlick_ggx;uniform vec4 reference:source_color;void fragment(){ALBEDO=reference.rgb;ROUGHNESS=.87;SPECULAR=.25;}"
	for i in 8:
		var x:float=float(i)-3.5;var box:=BoxMesh.new();box.size=Vector3(.80,.58,.08)
		var pm:=ShaderMaterial.new();pm.shader=source;pm.set_shader_parameter("kind",0);pm.set_shader_parameter("detail",.0);box.material=pm
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=box;mm.instance_count=1
		mm.set_instance_transform(0,Transform3D(Basis.IDENTITY,Vector3(x,.40,0)));mm.set_instance_color(0,swatches[i])
		var target:=MultiMeshInstance3D.new();target.multimesh=mm;vp.add_child(target)
		var control:=MeshInstance3D.new();var cm:=ShaderMaterial.new();cm.shader=ref_shader;cm.set_shader_parameter("reference",swatches[i])
		control.mesh=box;control.material_override=cm;control.position=Vector3(x,-.40,0);vp.add_child(control)
	for i in 8:
		await tree.process_frame;await RenderingServer.frame_post_draw
	var im:=vp.get_texture().get_image();var d:=out.path_join("calibration");DirAccess.make_dir_recursive_absolute(d)
	var result:=im!=null and not im.is_empty() and im.save_png(d.path_join("actual-vs-source_color.png"))==OK
	var errors:Array[float]=[]
	if result:
		for i in 8:
			var a:=im.get_pixel(40+80*i,32);var b:=im.get_pixel(40+80*i,96)
			var delta:=maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))*255.;errors.append(delta)
			print("PALETTE_CHIP side=",side," hex=",swatches[i].to_html(false)," actual=",a.to_html(false)," reference=",b.to_html(false)," max_channel_delta=",delta)
	var max_err:float=errors.max() if errors.size() else 255.
	print("PALETTE_CAL side=",side," n=",errors.size()," max_error=",max_err," native_adapter=",RenderingServer.get_video_adapter_name())
	vp.queue_free();return result and errors.size()==8
