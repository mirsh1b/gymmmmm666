extends SceneTree
# QA-only: inspect the actual seven instanced shop oak boxes; the optional
# native A/B uses a saved Game and switches only those meshes' shader material.
const Yard=preload("res://yard.gd")
const Raw=preload("res://workout_park.gd")
const Map=preload("res://district_map.gd")
const Slots=preload("res://save_slots.gd")
const Retail=preload("res://environment/retail_finish.gdshader")
const LegacySource="shader_type spatial;\nrender_mode diffuse_burley,specular_schlick_ggx;\nuniform sampler2D print_map:source_color,filter_linear_mipmap_anisotropic,repeat_disable;\nuniform sampler2D oak_grain:source_color,filter_linear_mipmap_anisotropic,repeat_enable;\nuniform sampler2D oak_surface:filter_linear_mipmap_anisotropic,repeat_enable;\nuniform int kind=13;uniform float detail=1.;uniform float weather=0.;uniform float wetness=0.;uniform float night=0.;\nvarying vec3 metres;\nvoid vertex(){metres=VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));}\nvoid fragment(){\n\tif(kind==15){\n\t\tvec2 uv=vec2(metres.x+metres.y,metres.z)*vec2(.90,.73);\n\t\tvec3 sample_col=texture(oak_grain,uv).rgb;vec3 pack=texture(oak_surface,uv).rgb;\n\t\tALBEDO=sample_col;ROUGHNESS=clamp(pack.b,.40,.73);NORMAL_MAP=vec3(pack.rg,1.);NORMAL_MAP_DEPTH=.34;METALLIC=0.;SPECULAR=.42;\n\t}else if(kind==16){\n\t\tvec2 g=metres.zy/.066;vec2 q=fract(g)-.5;\n\t\tfloat dist=length(q);float aa=clamp(max(fwidth(g.x),fwidth(g.y)),.01,.18);\n\t\tfloat holes=1.-smoothstep(.119-aa,.129+aa,dist);\n\t\tALBEDO=mix(vec3(.047,.054,.051),vec3(.012,.016,.015),holes);\n\t\tROUGHNESS=mix(.63,.86,holes);METALLIC=.19;SPECULAR=.38;\n\t}else{\n\t\tvec3 ink=texture(print_map,UV).rgb;\n\t\tALBEDO=ink;METALLIC=0.;float lid=1.-smoothstep(.035,.11,UV.y);\n\t\tROUGHNESS=kind==13?mix(.46,.61,lid):.82;SPECULAR=kind==13?.40:.23;\n\t}\n}\n"
const LegacyHash="f996e87a10ab8a57fac141fc177a3b25931ce5e646a7d7b282323f7f93ef6a86"
var checks:=0
var bad:=0
var out:=""
var end_triangles:=0
var other_triangles:=0
var lost_area:=0.
var mesh_set:Array[PrimitiveMesh]=[]
var normal_samples:=0
var max_normal_error:=0.
var wrong_sign_error:=0.
var max_frame_dot:=0.
# From the 4.7.2-stable primitive_meshes.cpp front/back chart and
# scene_forward_clustered.glsl normal_map/TBN implementation (tag commit
# ed1daf0bf001b61586d9930840f2f1394092c079). Atlas V increases downward;
# GL tangent-space +Y is the opposite of the chart's dP/dv.
func isolated_profile()->bool:
	var data:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if data.is_empty() or not data.is_absolute_path() or not folder.begins_with(data+"/"):return false
	for part in data.split("/",false):
		if part=="dvor-oak-qa" or part.begins_with("dvor-oak-qa."):return true
	var audit:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	var name:=folder.get_file();var project:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
	return (audit.search(name)!=null and data.get_file()=="data"
		and data.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and project==data.get_base_dir().path_join("project")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==name)
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<=16:push_error(msg)
func _initialize()->void:call_deferred("go")
func old_uv(p:Vector3)->Vector2:
	return Vector2(p.x+p.y,p.z)*Vector2(.90,.73)
func end_uv(p:Vector3,end_face:bool)->Vector2:
	return (Vector2(p.x,p.y) if end_face else Vector2(p.x+p.y,p.z))*Vector2(.90,.73)
func jacobian(p:Vector3,q:Vector3,r:Vector3,a:Vector2,b:Vector2,c:Vector2)->float:
	return absf((b-a).cross(c-a))/((q-p).cross(r-p)).length()
func chart_derivatives(p:Vector3,q:Vector3,r:Vector3,a:Vector2,b:Vector2,c:Vector2)->Array[Vector3]:
	var dq:=q-p;var dr:=r-p;var u:=b-a;var v:=c-a;var determinant:=u.cross(v)
	return [(dq*v.y-dr*u.y)/determinant,(dr*u.x-dq*v.x)/determinant]
func normal_contract(basis:Basis,n:Vector3,t:Vector3,w:float,local:Array[Vector3],atlas:Array[Vector2],chart:Array[Vector2])->void:
	var N:Vector3=(basis.inverse().transposed()*n).normalized()
	# Forward+ transforms both actual local tangent vectors by modelview_normal.
	var T:Vector3=(basis.inverse().transposed()*t).normalized()
	var B:Vector3=(basis.inverse().transposed()*(n.cross(t)*w)).normalized()
	var p:=basis*local[0];var q:=basis*local[1];var r:=basis*local[2]
	var original:=chart_derivatives(p,q,r,atlas[0],atlas[1],atlas[2]);var mapped:=chart_derivatives(p,q,r,chart[0],chart[1],chart[2])
	# Independent physical derivative of actual BoxMesh UV establishes GL +Y.
	ck(T.dot(original[0].normalized())>.99998 and B.dot(original[1].normalized())<-.99998,"BoxMesh tangent follows atlas U and GL binormal opposes atlas V")
	var frame_dot:=maxf(absf(N.dot(T)),maxf(absf(N.dot(B)),absf(T.dot(B))))
	max_frame_dot=maxf(max_frame_dot,frame_dot)
	# Godot's returned stock BoxMesh axes carry a 1/65535 quantization
	# (e.g. +Z=(-.000015,-.000015,1)). Inverse-transpose of these very
	# thin boards amplifies it by their actual aspect ratio; it is not a
	# shader error. Bound by two quantization units times that ratio.
	var scales:=basis.get_scale();var aspect:=maxf(scales.x,maxf(scales.y,scales.z))/minf(scales.x,minf(scales.y,scales.z))
	ck(frame_dot<2.0/65535.0*aspect+.000002,"Inherited transformed BoxMesh TBN within its quantization bound")
	var U:=basis.x.normalized();var V:=basis.y.normalized()
	# Read the implemented shader sign, so the prior V1 mutation actually
	# fails this independent triangle-derivative witness rather than passing
	# a reconstruction constructed from the same assumed physical slope.
	var positive:=Retail.code.contains("oak_v_view=normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[1].xyz,0.)).xyz);")
	var negative:=Retail.code.contains("oak_v_view=-normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[1].xyz,0.)).xyz);")
	ck(positive!=negative,"Exactly one recognized GL sign in actual shader")
	var shader_v:=V*(-1. if negative else 1.)
	for slope in [Vector2.ZERO,Vector2(.21,-.37),Vector2(-.45,.32),Vector2(.68,.35)]:
		# Expected physical slope arises from the independently solved new
		# triangle Jacobian and the observed original GL relation above.
		var expected:Vector3=mapped[0].normalized()*float(slope.x)-mapped[1].normalized()*float(slope.y)
		var shader_slope:Vector3=U*float(slope.x)+shader_v*float(slope.y)
		var encoded:=Vector2(shader_slope.dot(T),shader_slope.dot(B))
		var reconstructed:=T*encoded.x+B*encoded.y
		var e:=reconstructed.distance_to(expected);max_normal_error=maxf(max_normal_error,e);normal_samples+=1
		ck(e<.00002 and is_equal_approx(encoded.length_squared(),slope.length_squared()),"Physical normal direction matches independently solved chart derivative")
		var packed:=encoded*.5+Vector2(.5,.5)
		var expected_packed:=Vector2(slope.x*signf(n.z),-slope.y)*.5+Vector2(.5,.5)
		ck(packed.distance_to(expected_packed)<.00002,"Opposite end packed RG has the independently verified GL Y sign")
		wrong_sign_error=maxf(wrong_sign_error,(U*slope.x+V*slope.y).distance_to(expected))
func check_box(mesh:PrimitiveMesh,t:Transform3D)->void:
	var a:=mesh.surface_get_arrays(0)
	var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var norm:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var tan:PackedFloat32Array=a[Mesh.ARRAY_TANGENT];var ii:PackedInt32Array=a[Mesh.ARRAY_INDEX];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	ck(mesh is BoxMesh and ii.size()==36,"Existing 12-triangle unit BoxMesh only")
	var scale:=t.basis.get_scale();var local_end_faces:=0
	for k in range(0,ii.size(),3):
		var i:=ii[k];var j:=ii[k+1];var l:=ii[k+2];var n:=norm[i]
		var end_face:=absf(n.z)>.5
		var p:=pos[i]*scale;var q:=pos[j]*scale;var r:=pos[l]*scale
		var old:=jacobian(p,q,r,old_uv(p),old_uv(q),old_uv(r))
		var new:=jacobian(p,q,r,end_uv(p,end_face),end_uv(q,end_face),end_uv(r,end_face))
		ck(absf(new-.657)<.0002,"Physical two-dimensional UV Jacobian (.90 x .73), nonzero on every face")
		if end_face:
			ck(old<.000002 and new>.65,"Old end face collapses to one texel row; new chart is full rank")
			end_triangles+=1;local_end_faces+=1;lost_area+=(q-p).cross(r-p).length()*.5
			var tangent:=Vector3(tan[i*4],tan[i*4+1],tan[i*4+2]);var w:=tan[i*4+3]
			var triangle:Array[Vector3]=[pos[i],pos[j],pos[l]];var atlas:Array[Vector2]=[uv[i],uv[j],uv[l]];var chart:Array[Vector2]=[end_uv(p,true),end_uv(q,true),end_uv(r,true)]
			normal_contract(t.basis,n,tangent,w,triangle,atlas,chart)
			# Additional independent camera rotation, not an actual new object.
			normal_contract(Basis(Vector3(1.,.2,.7).normalized(),.83)*t.basis,n,tangent,w,triangle,atlas,chart)
		else:
			ck(end_uv(p,false)==old_uv(p) and end_uv(q,false)==old_uv(q) and end_uv(r,false)==old_uv(r) and is_equal_approx(old,new),"Exact existing UV on all four other faces")
			other_triangles+=1
	ck(local_end_faces==4,"Two opposite end faces, two triangles each")
func boxes(y:Node3D)->void:
	var p=y.park;var counts:={}
	for batch in p.render_batches:
		var id:=str(batch.name).trim_prefix("Park_").split("_0_")[0]
		if not id in ["retail_oak","grocer_board"]:continue
		var mm:MultiMesh=batch.multimesh
		counts[id]=int(counts.get(id,0))+mm.instance_count
		var mesh:=mm.mesh as PrimitiveMesh
		ck(mesh!=null and mesh.material.shader==Retail and int(mesh.material.get_shader_parameter("kind"))==15,"Actual store oak shader bound")
		ck(mesh.material.get_shader_parameter("oak_grain")==preload("res://assets/retail/oak-color.jpg") and mesh.material.get_shader_parameter("oak_surface")==preload("res://assets/retail/oak-surface.jpg"),"Existing exact CC0 oak pigment and surface maps")
		if not mesh_set.has(mesh):mesh_set.append(mesh)
	ck(counts.get("retail_oak")==4 and counts.get("grocer_board")==3 and mesh_set.size()==1,"Seven actual instances retain one shared source mesh")
	# The headless renderer discards instance transforms. Exercise the exact
	# District.shop source before its twelve-triangle boxes are uploaded.
	var raw:=Raw.new();Map.shop(raw,1.,"sports");Map.shop(raw,-1.,"grocery")
	var centers:={}
	for key in raw.batches:
		var id:=str(key).split(":")[0]
		if not id in ["retail_oak","grocer_board"]:continue
		for e in raw.batches[key]:
			var t:Transform3D=e[0];var size:=t.basis.get_scale()
			centers[t.origin]=size
			if not mesh_set.is_empty():check_box(mesh_set[0],t)
	raw.free()
	var checkout:=false
	for center in centers:
		if center.distance_to(Vector3(13.4,.47,19.))<.00002 and centers[center].is_equal_approx(Vector3(.78,.94,3.1)):checkout=true
	ck(centers.size()==7 and checkout,"Actual checkout and six fixed shelf boxes")
	ck(end_triangles==28 and other_triangles==56 and absf(lost_area-1.89348)<.00002,"28 formerly flat-textured triangles, 1.89348 m2, other 56 unchanged")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29 and p.retail_spots.size()==2,"Original world collision, camera and lighting registries")
	ck(LegacySource.sha256_text()==LegacyHash,"Byte-exact pre-candidate shader fixture")
	ck(Retail.code.contains("chart=oak_end>.5?metres.xy") and Retail.code.contains("dot(in_view,normalize(BINORMAL))"),"Live shader uses the measured end-face chart and actual TBN remap")
	ck(normal_samples==224 and max_normal_error<.00002 and wrong_sign_error>.73 and wrong_sign_error<.75,"All 28 actual end triangles/two rotations have correct normal sign; old V1 sign has .74 error")
	print("OAK_GL_NORMAL samples=",normal_samples," max_error=",max_normal_error," old_wrong_y_error=",wrong_sign_error," max_frame_dot=",max_frame_dot)
	print("OAK_END_GEOMETRY counts=",counts," old_rank1_triangles=",end_triangles," unchanged_triangles=",other_triangles," original_area_m2=",lost_area," det_old=0 det_new=.657")
func key(code:Key,unicode_value:=0)->void:
	for down in [true,false]:
		var e:=InputEventKey.new();e.pressed=down;e.keycode=code;e.physical_keycode=code;e.unicode=unicode_value if down else 0
		Input.parse_input_event(e);Input.flush_buffered_events()
func frames(n:int)->void:
	for i in n:await process_frame
# Supplementary GPU diagnostic, not a game screenshot: run the actual
# candidate remap on the real shared BoxMesh and actual checkout scale.
# Only substitute a known constant input pack and expose encoded RG in
# unshaded ALBEDO. Comparing R/G to blue=.5 bypasses display transfer curves.
func native_direction()->void:
	var viewport:=SubViewport.new();viewport.size=Vector2i(128,128);viewport.own_world_3d=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(viewport)
	var mesh:=MeshInstance3D.new();mesh.mesh=mesh_set[0];mesh.scale=Vector3(.78,.94,3.1);viewport.add_child(mesh)
	var camera:=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=1.5;viewport.add_child(camera);camera.current=true
	var source:=Retail.code
	var diagnostic_source:=source.replace("render_mode diffuse_burley,specular_schlick_ggx;","render_mode unshaded;").replace("vec3 pack=texture(oak_surface,uv).rgb;","vec3 pack=vec3(.605,.315,.5);").replace("NORMAL_MAP=vec3(normal_xy,1.);","ALBEDO=vec3(normal_xy,.5);NORMAL_MAP=vec3(normal_xy,1.);")
	ck(diagnostic_source.contains("ALBEDO=vec3(normal_xy,.5)") and diagnostic_source.contains("pack=vec3(.605,.315,.5)") and diagnostic_source.contains("render_mode unshaded;"),"Native normal-direction diagnostic substitutes only constant pack and displays actual remap")
	var wrong:=diagnostic_source.replace("oak_v_view=-normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[1].xyz,0.)).xyz);","oak_v_view=normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[1].xyz,0.)).xyz);")
	ck(wrong!=diagnostic_source,"Prior V1 GPU negative sign is a genuine source mutation")
	var output:=out.path_join("diagnostic");DirAccess.make_dir_recursive_absolute(output)
	for face in [-1,1]:
		camera.position=Vector3(0,0,float(face)*4.);camera.look_at(Vector3.ZERO,Vector3.UP)
		for label in ["v2","wrong-v1"]:
			var shader:=Shader.new();shader.code=diagnostic_source if label=="v2" else wrong
			var material:=ShaderMaterial.new();material.shader=shader;material.set_shader_parameter("kind",15);material.set_shader_parameter("oak_grain",preload("res://assets/retail/oak-color.jpg"));material.set_shader_parameter("oak_surface",preload("res://assets/retail/oak-surface.jpg"));mesh.material_override=material
			for frame in 5:await process_frame;await RenderingServer.frame_post_draw
			var im:=viewport.get_texture().get_image();var pixel:=im.get_pixel(64,64)
			ck(im.save_png(output.path_join("oak-normal-%d-%s.png"%[face,label]))==OK,"Original native GPU sign diagnostic readback")
			ck((pixel.r-pixel.b)*float(face)>.025,"Native GPU mirrored X direction matches actual opposite BoxMesh faces")
			ck((pixel.g-pixel.b)*(-1. if label=="wrong-v1" else 1.)>.025,"Native GPU Y direction in corrected shader and real V1 negative control")
			print("OAK_GPU_DIRECTION face=",face," variant=",label," pixel=",pixel)
	viewport.queue_free();await frames(2)
func native_game()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		ck(false,"Native A/B requires genuine Forward+, not headless");return
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var path:="user://oak-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/unused.json");root.add_child(app);await frames(4)
	ck(is_instance_valid(app.menu) and app.menu.visible and not app.store.occupied(0),"Unoccupied new career / actual menu")
	key(KEY_1);await frames(2)
	ck(is_instance_valid(app.menu.nickname_dialog) and app.menu.nickname_dialog.visible,"1 opens new athlete dialog")
	if bad:return
	app.menu.nickname_input.grab_focus()
	for item in [[KEY_O,111],[KEY_A,97],[KEY_K,107]]:key(item[0],item[1])
	ck(app.menu.nickname_input.text=="oak","Actual typed nickname")
	await frames(2);app.menu.nickname_input.grab_focus();key(KEY_ENTER);await frames(2)
	var deadline:=Time.get_ticks_msec()+90000
	while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
	ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0),"Real saved solo career")
	if bad:return
	var g=app.game;var y=g.yard;var p=y.park
	var crowd_deadline:=Time.get_ticks_msec()+60000
	while g.npc_crowd.actors.size()<30 and Time.get_ticks_msec()<crowd_deadline:await process_frame
	ck(g.nickname=="oak" and p.render_batches.size()>100 and g.npc_crowd.actors.size()==30,"Actual live Game and 30 residents")
	boxes(y)
	if bad:return
	y.weather.set_quality(2);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();p.set_visuals(2,0)
	app.process_mode=Node.PROCESS_MODE_DISABLED
	var original:=mesh_set[0].material as ShaderMaterial
	var legacy:=Shader.new();legacy.code=LegacySource
	var before:=ShaderMaterial.new();before.shader=legacy
	for param in ["kind","detail","weather","wetness","night","oak_grain","oak_surface","print_map"]:
		var value=original.get_shader_parameter(param)
		if value!=null:before.set_shader_parameter(param,value)
	DirAccess.make_dir_recursive_absolute(out)
	root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
	await frames(4)
	print("OAK_NATIVE OS=",OS.get_name()," backend=",RenderingServer.get_current_rendering_method()," driver=",RenderingServer.get_current_rendering_driver_name()," adapter=",RenderingServer.get_video_adapter_name()," viewport=",root.size)
	# Opposite end faces of the actual sports checkout, plus the grocery deck.
	for view in [["checkout_minus",Vector3(12.95,1.05,16.75),Vector3(13.4,.47,17.45)],["checkout_plus",Vector3(12.85,1.05,21.25),Vector3(13.4,.47,20.55)],["grocery",Vector3(-14.35,1.19,22.58),Vector3(-15.05,1.,22.055)]]:
		y.camera.global_position=view[1];y.camera.look_at(view[2]);y.camera.current=true;y.camera.fov=52.
		for label in ["before","after"]:
			mesh_set[0].material=before if label=="before" else original
			for i in 10:
				await process_frame;await RenderingServer.frame_post_draw
			var times:Array[float]=[];var draws:Array[int]=[];var prim:Array[int]=[]
			for i in 12:
				var now:=Time.get_ticks_usec();await process_frame;await RenderingServer.frame_post_draw
				times.append((Time.get_ticks_usec()-now)/1000.);draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)));prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			times.sort();draws.sort();prim.sort()
			var im:Image=root.get_texture().get_image();var file:=out.path_join(str(view[0])+"-"+label+".png")
			ck(im!=null and not im.is_empty() and im.save_png(file)==OK and im.get_width()>=940 and im.get_height()>=530,"Actual unscaled original Game viewport")
			print("OAK_FRAME view=",view[0]," side=",label," camera=",y.camera.global_transform," size=",im.get_size()," p50_ms=",times[6]," p95_ms=",times[11]," draw_calls=",draws[6]," primitives=",prim[6])
	mesh_set[0].material=original
	app.queue_free();await frames(3)
	await native_direction()
func go()->void:
	if not isolated_profile():printerr("Dedicated dvor-oak-qa or project_audit private profile required");quit(2);return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--png="):out=a.trim_prefix("--png=")
	seed(270612)
	if not out.is_empty():await native_game()
	else:
		var y:=Yard.new();root.add_child(y);await process_frame;boxes(y);y.free();await process_frame
	print("OAK_END_FINISH checks=",checks," errors=",bad);quit(1 if bad else 0)
