extends SceneTree
## Same immutable script checks both source roots; no production hooks.
const Yard=preload("res://yard.gd")
const District=preload("res://district_map.gd")
const Park=preload("res://workout_park.gd")
const Layout=preload("res://station_layout.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
const PREFIX="FarSkyline_"
const COST_WARM:=16
const COST_SAMPLES:=32
var side:="after"
var output:=""
var native:=false
var cost_probe:=false
var checks:=0
var failures:=0

func _initialize()->void:
	call_deferred("run")

func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=24:push_error("SKYLINE "+why)

func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--side="):side=arg.trim_prefix("--side=")
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
		if arg=="--native":native=true
		if arg=="--cost-probe":cost_probe=true
	ck(side in ["before","after"],"Known baseline or candidate side")
	ck(not cost_probe or (native and side=="after"),"Direct render cost probe is only for actual candidate native runtime")
	if not output.is_empty():
		ck(output.is_absolute_path() and (DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)==OK),"Evidence directory")
	if failures>0:quit(1);return
	if native:await native_game()
	else:await headless()

func digest(value:Variant)->String:
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(value))
	return ctx.finish().hex_encode()

func report(label:String,data:Dictionary)->void:
	if output.is_empty():return
	var f:=FileAccess.open(output.path_join(label+".json"),FileAccess.WRITE)
	ck(f!=null,"Write evidence "+label)
	if f!=null:
		f.store_string(JSON.stringify(data,"",true,true))
		f.close()

func layout_hash(p)->String:
	# Ordered actual authored movement/eye boundaries, lamp registry and routes.
	return digest([p.obstacles,p.camera_solids,p.camera_padded,p.lamp_positions,
		p.path_bounds,p.path_local,p.path_half,p.road_bounds,p.paving_bounds,
		Layout.CENTERS,Layout.TYPES,Layout.FLOOR_POINTS,p.rng.state])

func light_row(light:Light3D)->Array:
	var row:Array=[light.get_class(),light.transform,light.visible,light.shadow_enabled,
		light.light_color,light.light_energy,light.light_indirect_energy,light.shadow_bias,light.shadow_normal_bias]
	if light is OmniLight3D:
		row.append([light.omni_range,light.omni_attenuation])
	elif light is SpotLight3D:
		row.append([light.spot_range,light.spot_attenuation,light.spot_angle,light.spot_angle_attenuation])
	elif light is DirectionalLight3D:
		row.append([light.light_angular_distance,light.directional_shadow_max_distance,light.directional_shadow_mode])
	return row

func light_hash(y)->String:
	var rows:Array=[]
	for child in y.park.get_children():
		if child is Light3D:rows.append(light_row(child))
	for lamp in y.weather.night_lights:
		rows.append(light_row(lamp))
	rows.append(light_row(y.weather.sun))
	rows.append(light_row(y.weather.bounce))
	return digest(rows)

func original_batches_hash(p,readback:bool=false)->String:
	var rows:Array=[]
	var known:Dictionary={}
	for b in p.render_batches:
		if String(b.name).begins_with(PREFIX):continue
		var m:PrimitiveMesh=b.multimesh.mesh
		var key:=m.get_instance_id()
		if not known.has(key):
			known[key]=digest(m.get_mesh_arrays())
		var mat:ShaderMaterial=m.material
		var row:Array=[String(b.name),b.multimesh.instance_count,m.get_aabb(),known[key],mat.shader.resource_path,b.cast_shadow]
		if readback:
			var transforms:Array=[]
			for i in b.multimesh.instance_count:
				transforms.append([b.multimesh.get_instance_transform(i),b.multimesh.get_instance_color(i)])
			row.append(digest(transforms))
		rows.append(row)
	return digest(rows)

func named_batch(p,value:String)->MultiMeshInstance3D:
	for b in p.render_batches:
		if String(b.name)==value:return b
	return null

func counts(p)->Array[int]:
	var old:=0;var new:=0;var batches:=0
	for b in p.render_batches:
		if String(b.name).begins_with(PREFIX):
			new+=b.multimesh.instance_count
			batches+=1
		else:old+=b.multimesh.instance_count
	ck(old+new==p.instance_count,"Complete physical instance accounting")
	var result:Array[int]=[old,new,batches]
	return result

func contact_hash(y)->String:
	var rows:Array=[]
	for n in y.get_children():
		if n is MeshInstance3D and n.mesh is CylinderMesh:
			var m:CylinderMesh=n.mesh
			if (is_equal_approx(m.top_radius,.034) or is_equal_approx(m.top_radius,.035)) and absf(n.transform.basis.y.y)<.002:
				rows.append([n.transform,m.top_radius,m.bottom_radius,m.height,m.radial_segments,m.get_mesh_arrays()])
	ck(rows.size()==15,"All original contact rails")
	return digest(rows)

func color_near(actual:Color,wanted:Color)->bool:
	return absf(actual.r-wanted.r)<=.00393 and absf(actual.g-wanted.g)<=.00393 and absf(actual.b-wanted.b)<=.00393 and absf(actual.a-wanted.a)<=.00393

func materials_for(p,q:int)->Array[ShaderMaterial]:
	var mats:Array[ShaderMaterial]=[
		p.resource_pool.mesh_for("apartment_core" if q>=2 else "facade",2).material,
		p.resource_pool.mesh_for("box",2).material,
		p.resource_pool.mesh_for("apartment_glass" if q>=2 else "glass",2).material]
	return mats

func sky_checks(p,readback:bool)->void:
	var c:=counts(p)
	if side=="before":
		ck(c[1]==0 and c[2]==0,"True original source has no extra skyline")
		return
	ck(c[1]==562 and c[2]==12,"Exactly 562 physical entries, twelve sector draws")
	var design=load("res://world/campus_skyline.gd")
	var groups:Array=design.entries()
	const EXPECTED=[[46,10,78],[48,10,86],[47,10,86],[48,10,83]]
	var mats:Array[ShaderMaterial]=materials_for(p,p.current_quality)
	var source_rows:Array=[]
	for spec:Array in design.BLOCKS:
		var root_pos:Vector3=spec[1]
		ck(root_pos.length()>=75. and root_pos.length()<=105. and spec[3] in [7,8],"Eight real second-depth residential roots")
		source_rows.append(root_pos)
	ck(source_rows.size()==8,"Eight varied new blocks")
	var tris:=0;var surfaces:=0
	for sector in 4:
		for kind in 3:
			var group:Array=groups[sector][kind]
			var batch:=named_batch(p,"%s%d_%d"%[PREFIX,sector,kind])
			ck(batch!=null and group.size()==EXPECTED[sector][kind],"Exact independent sector/kind instance count")
			if batch==null or group.is_empty():continue
			var mm:MultiMesh=batch.multimesh
			var mesh:PrimitiveMesh=mm.mesh
			ck(mm.instance_count==group.size() and mm.use_colors and batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"True MultiMesh instances; no extra shadow processors")
			ck(batch.visible and not batch in p.detail_nodes and mesh.get_surface_count()==1 and mesh.material==mats[kind] and mats[kind] in p.scenery_materials,"One surface, existing per-world material, visible all qualities")
			ck(mesh is QuadMesh if kind==2 else mesh is BoxMesh,"True planar panes and physical structural boxes")
			var source:Array=mesh.get_mesh_arrays()
			var indices:PackedInt32Array=source[Mesh.ARRAY_INDEX]
			var verts:PackedVector3Array=source[Mesh.ARRAY_VERTEX]
			if kind==2:
				var normals:PackedVector3Array=source[Mesh.ARRAY_NORMAL]
				for n:Vector3 in normals:ck(n.z>.999,"Actual inward pane geometry has +Z unit face")
			var per:int=indices.size()/3 if not indices.is_empty() else verts.size()/3
			ck(per==(2 if kind==2 else 12),"Exact primitive triangle count")
			tris+=per*mm.instance_count;surfaces+=mesh.get_surface_count()
			var bounds:AABB=group[0][0]*mesh.get_aabb()
			for i in group.size():
				var wanted:Transform3D=group[i][0]
				var aabb:AABB=wanted*mesh.get_aabb()
				bounds=bounds.merge(aabb)
				var far:bool=false
				match sector:
					0:far=aabb.end.z<-70.
					1:far=aabb.position.x>70.
					2:far=aabb.position.z>70.
					3:far=aabb.end.x<-70.
				ck(far and wanted.is_finite() and aabb.position.y>=-.0001 and aabb.end.y<=25.0 and absf(aabb.position.x)<120. and absf(aabb.position.z)<120. and absf(aabb.end.x)<120. and absf(aabb.end.z)<120.,"Physical piece stays beyond site and inside existing ground/sky limits")
				if kind==2:
					ck(wanted.basis.z.normalized().dot(Vector3(-wanted.origin.x,0,-wanted.origin.z).normalized())>.85,"Window faces actual playable district")
				if readback:
					ck(mm.get_instance_transform(i).is_equal_approx(wanted),"Actual native sector transform")
					ck(color_near(mm.get_instance_color(i),group[i][1]),"Actual native authored tint")
			ck(mm.custom_aabb.is_equal_approx(bounds.grow(.02)),"Exact independently cullable sector envelope")
	ck(tris==3414 and tris<=5000 and surfaces==12,"Exact static geometry/draw budget")
	print("SKYLINE_GEOMETRY pieces=",c[1]," triangles=",tris," draws=",surfaces," roots=",source_rows)

func check_state(y,q:int,mode:int)->void:
	if side!="after":return
	var mats:=materials_for(y.park,q)
	for b in y.park.render_batches:
		if not String(b.name).begins_with(PREFIX):continue
		var kind:=int(String(b.name).get_slice("_",2))
		var m:ShaderMaterial=b.multimesh.mesh.material
		ck(m==mats[kind],"Actual Low/Medium fallback or High/Ultra photo material")
		ck(b.visible and float(m.get_shader_parameter("weather"))==float(mode if mode<=2 else 0) and is_equal_approx(float(m.get_shader_parameter("detail")),[0.,.45,1.,1.][q]),"Actual skyline follows original quality and weather")
		ck(is_equal_approx(float(m.get_shader_parameter("night")),y.park.current_night),"Real per-world night uniform")
func set_state(y,q:int,mode:int,time:int,focus:Vector3=Vector3(0,0,5))->void:
	var w=y.weather
	w.set_quality(q)
	w.climate.choose(mode,.55 if mode==1 else 0.,0.)
	w.set_weather(mode)
	w.set_time_mode(time)
	w.update_surface_water()
	w.follow(Vector3(35,0,35))
	w.follow(focus)
	y.sync_time_visuals()
	y.park.set_visuals(q,w.mode if w.mode<=2 else 0)
	if District.sheltered_at(focus):
		for emitter in [w.rain,w.snow,w.rain_gpu,w.snow_gpu]:
			if is_instance_valid(emitter):ck(not emitter.visible,"Actual roof still shelters local precipitation")

func headless()->void:
	seed(270612)
	var y:=Yard.new()
	root.add_child(y)
	y.set_process(false)
	var p=y.park
	sky_checks(p,false)
	var rows:Array=[]
	var original:String=original_batches_hash(p)
	var layout:String=layout_hash(p)
	var contacts:String=contact_hash(y)
	for q:int in [0,2,1,3]:
		for mode in range(7):
			for time:int in [2,4]:
				set_state(y,q,mode,time)
				check_state(y,q,mode)
				rows.append([q,mode,time,light_hash(y)])
	var lamps:String=digest(rows)
	print("SKYLINE_HEADLESS side=",side," layout=",layout," lights=",lamps," originals=",original," checks=",checks," errors=",failures)
	report("headless",{"side":side,"layout_sha":layout,"light_sha":lamps,"original_batches_sha":original,"contact_sha":contacts,"checks":checks,"errors":failures})
	y.free();await process_frame
	quit(1 if failures>0 else 0)

func key(code:Key,unicode_value:=0)->void:
	for down:bool in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down;e.keycode=code;e.physical_keycode=code;e.unicode=unicode_value if down else 0
		Input.parse_input_event(e);Input.flush_buffered_events()

func frames(count:int)->void:
	for i in count:await process_frame

func rendered_frames(count:int)->void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw

func saved_gameplay(data:Dictionary)->String:
	# Compare the real, stable career fields across fresh runs; time-derived
	# generated career IDs, climate and current save timestamp are not conflated.
	var fields:Dictionary={}
	for k:String in ["nickname","height_cm","physique","composition_v1","strength","endurance","growth","records","record_details","training","bench_weight","squat_weight","bench_plates","squat_plates","scott_stack","dumbbells","ring_weight","outfit","weekly_program_v1","version"]:
		if data.has(k):fields[k]=data[k]
	return JSON.stringify(fields,"",true,true).sha256_text()

func median(xs:Array)->float:
	var sorted:Array=xs.duplicate();sorted.sort()
	var n:int=sorted.size();var mid:=floori(float(n)*.5)
	return float(sorted[mid]) if n%2 else .5*(float(sorted[mid-1])+float(sorted[mid]))
func software_adapter()->bool:
	var label:=RenderingServer.get_video_adapter_name().to_lower()
	return label.contains("microsoft basic") or label.contains("warp") or label.contains("llvmpipe") or label.contains("software")

func perf_sample()->Dictionary:
	var gpu:Array[float]=[];var cpu:Array[float]=[];var frames_ms:Array[float]=[]
	var dc:Array[int]=[];var prim:Array[int]=[]
	var rid:=root.get_viewport_rid()
	await rendered_frames(COST_WARM)
	for i in COST_SAMPLES:
		var tick:=Time.get_ticks_usec()
		await process_frame
		await RenderingServer.frame_post_draw
		var render_gpu:float=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var render_cpu:float=RenderingServer.viewport_get_measured_render_time_cpu(rid)
		# WARP is a real Forward+ software renderer, not an RTX GPU. Some
		# software drivers do not expose render timestamps; never fabricate them.
		ck(is_finite(render_gpu) and render_gpu>=0. and is_finite(render_cpu) and render_cpu>=0.,"Real finite nonnegative root render timestamps")
		if not software_adapter():
			ck(render_gpu>0. and render_cpu>0.,"Hardware adapter has actual positive renderer timings")
		gpu.append(render_gpu);cpu.append(render_cpu);frames_ms.append((Time.get_ticks_usec()-tick)/1000.)
		dc.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		ck(frames_ms[-1]>0. and dc[-1]>0 and prim[-1]>0,"Actual nonempty root scene contributes to renderer monitors")
	return {"gpu":gpu,"cpu":cpu,"wall":frames_ms,"draw":dc,"prim":prim,"gpu_p50":median(gpu),"cpu_p50":median(cpu),"wall_p50":median(frames_ms),"draw_p50":median(dc),"prim_p50":median(prim)}
func frozen_hash(g)->String:
	var y=g.yard;var actors:Array=[]
	for npc in g.npc_crowd.actors:
		actors.append([npc.global_transform,npc.actor.last_pose])
	return digest([layout_hash(y.park),light_hash(y),contact_hash(y),original_batches_hash(y.park,true),y.camera.transform,y.camera.fov,actors,g.athlete.global_transform,g.athlete.last_pose,root.scaling_3d_scale,y.weather.mode,y.weather.hour,y.weather.climate.wetness])
func direct_cost(g)->Array:
	var y=g.yard;var p=y.park;var skyline:Array[MultiMeshInstance3D]=[]
	for b in p.render_batches:
		if String(b.name).begins_with(PREFIX):skyline.append(b)
	var software:=software_adapter()
	ck(skyline.size()==12 and not RenderingServer.get_video_adapter_name().is_empty(),"Actual candidate direct cost with named adapter and 12 nonshadowing groups")
	if failures>0:return []
	var rid:=root.get_viewport_rid();RenderingServer.viewport_set_measure_render_time(rid,true)
	var records:Array=[]
	for time:int in [2,4]:
		var eye:=Vector3(0,2.15,31.5);var target:=Vector3(0,2.2,34.6)
		set_state(y,2,0,time,target);y.weather.advance_time(600.);y._process(0.);y.weather.follow(target);y.sync_time_visuals()
		y.camera.position=eye;y.camera.look_at(target);y.camera.fov=52.;y.camera.current=true
		var state:String=frozen_hash(g)
		var phases:Array=[]
		for visible:bool in [false,true,false]:
			for b in skyline:b.visible=visible
			for b in skyline:ck(b.visible==visible and b.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Only existing nonshadowing skyline display toggled")
			phases.append(await perf_sample())
			ck(frozen_hash(g)==state and root.size==Vector2i(1920,1080) and is_equal_approx(root.scaling_3d_scale,1.0),"Same actor poses, lights, camera, contact and existing renderer data; physical FullHD")
		var off0:Dictionary=phases[0];var on:Dictionary=phases[1];var off1:Dictionary=phases[2]
		ck(absf(float(off0.draw_p50)-float(off1.draw_p50))<=8. and absf(float(off0.prim_p50)-float(off1.prim_p50))<=10242.,"Stable same-scene negative controls")
		var draw_delta:=float(on.draw_p50)-maxf(float(off0.draw_p50),float(off1.draw_p50))
		var primitive_delta:=float(on.prim_p50)-maxf(float(off0.prim_p50),float(off1.prim_p50))
		ck(draw_delta>0. and primitive_delta>0.,"At least one real skyline group contributes to both measured renderer monitors")
		ck(draw_delta<=36. and primitive_delta<=10242.,"Direct cost within three passes of bounded geometry, no hidden extra draws")
		if not software:
			ck(float(on.gpu_p50)-maxf(float(off0.gpu_p50),float(off1.gpu_p50))<=1.0,"Actual hardware root GPU median overhead at most 1 ms")
		else:
			print("SKYLINE_SOFTWARE_TIMING_ONLY WARP/Software measurements do not certify GPU cost")
		for b in skyline:b.visible=true
		records.append({"time":time,"eye":str(eye),"target":str(target),"state_sha":state,"draw_delta":draw_delta,"primitive_delta":primitive_delta,"off_first":off0,"on":on,"off_last":off1})
		print("SKYLINE_DIRECT_COST time=",time," off/on/off draw=",off0.draw_p50,"/",on.draw_p50,"/",off1.draw_p50," primitives=",off0.prim_p50,"/",on.prim_p50,"/",off1.prim_p50," GPUms=",off0.gpu_p50,"/",on.gpu_p50,"/",off1.gpu_p50)
	for b in skyline:ck(b.visible,"Skyline restored after private diagnostic")
	RenderingServer.viewport_set_measure_render_time(rid,false)
	return records

func native_game()->void:
	ck(DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus" and not output.is_empty(),"Need actual non-headless Forward+ and evidence output")
	if failures>0:quit(1);return
	seed(270612)
	# Exercise the real shipping settings in the isolated QA profile only.
	var prefs:=PC.load_values()
	prefs["hud_text"]=1
	prefs["resolution"]=0
	prefs["window"]=0 # Never request exclusive/fullscreen for the private witness.
	prefs["volume"]=0 # Synthetic game profile only; CLI also uses Dummy.
	ck(PC.save_values(prefs)==OK and int(PC.load_values().hud_text)==1 and int(PC.load_values().window)==0 and int(PC.load_values().volume)==0,"Actual synthetic desktop settings use FullHD/100% HUD preference")
	if failures>0:quit(1);return
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var path:="user://skyline-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/unused.json")
	root.add_child(app)
	await frames(4)
	ck(is_instance_valid(app.menu) and app.menu.visible and not app.store.occupied(0),"Actual new-career menu with empty synthetic slot")
	if failures>0:quit(1);return
	key(KEY_1)
	await frames(2)
	ck(is_instance_valid(app.menu.nickname_dialog) and app.menu.nickname_dialog.visible,"Actual nickname dialog")
	if failures>0:quit(1);return
	app.menu.nickname_input.grab_focus()
	for item in [[KEY_M,109],[KEY_A,97],[KEY_P,112]]:key(item[0],item[1])
	ck(app.menu.nickname_input.text=="map","Actual keyboard nickname")
	if failures>0:quit(1);return
	await frames(2)
	app.menu.nickname_input.grab_focus()
	key(KEY_ENTER)
	await frames(2)
	var deadline:=Time.get_ticks_msec()+90000
	while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
	ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0),"Actual saved playable solo game")
	if failures>0:quit(1);return
	var g=app.game
	ck(g.hud_text_index==1 and is_equal_approx(float(PC.HUD_TEXT[g.hud_text_index]),1.0),"Actual owner FullHD/HUD100% preference")
	var y=g.yard
	var p=y.park
	var crowd_deadline:=Time.get_ticks_msec()+60000
	while g.npc_crowd.actors.size()<30 and Time.get_ticks_msec()<crowd_deadline:await process_frame
	ck(g.nickname=="map" and p.render_batches.size()>100 and g.npc_crowd.actors.size()==30,"Actual game and all 30 resident actors")
	await frames(10)
	var pose_deadline:=Time.get_ticks_msec()+90000
	var ready:=0
	while ready<30 and Time.get_ticks_msec()<pose_deadline:
		ready=0
		for npc in g.npc_crowd.actors:
			if is_instance_valid(npc) and npc.visual_ready and not npc.actor.last_pose.is_empty() and npc.actor.anatomical_model.pose_task<0:ready+=1
		if ready<30:await process_frame
	ck(ready==30,"Actual live residents finish complete first runtime pose")
	app.process_mode=Node.PROCESS_MODE_DISABLED
	sky_checks(p,true)
	var original:String=original_batches_hash(p,true)
	var contacts:String=contact_hash(y)
	var raw:=FileAccess.get_file_as_string(app.store.path_for(0))
	var stable:=saved_gameplay(app.store.read_slot(0))
	ck(not raw.is_empty() and not stable.is_empty(),"Existing synthetic career disk read")
	if failures>0:quit(1);return
	# Godot's Windows backend can report a two-pixel client-height deficit on
	# borderless MoveWindow. Keep this ONLY the private QA window, offset so
	# its outer rect cannot become auto-fullscreen, and measure real OS client.
	# No display mode, desktop setting, viewport scaling, or output resampling.
	var wanted:=Vector2i(1920,1080)
	var window_id:=root.get_window_id()
	root.mode=Window.MODE_WINDOWED
	await frames(4)
	root.min_size=Vector2i.ZERO
	root.unresizable=false
	root.borderless=false
	# Establish a small ordinary window first: the Windows backend treats
	# an exact screen-covering outer rectangle as fullscreen and refuses size/
	# position changes. Only the final measured FullHD client is captured.
	DisplayServer.window_set_size(Vector2i(960,540),window_id)
	await frames(4)
	ck(DisplayServer.window_get_mode(window_id)==DisplayServer.WINDOW_MODE_WINDOWED,"Own QA window can be resized without changing screen mode")
	if failures>0:quit(1);return
	var screen:=DisplayServer.window_get_current_screen(window_id)
	DisplayServer.window_set_position(DisplayServer.screen_get_position(screen)+Vector2i(16,16),window_id)
	await frames(2)
	root.borderless=true
	await frames(4)
	var request:=wanted
	DisplayServer.window_set_size(request,window_id)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED,window_id)
	Engine.max_fps=0
	await frames(4)
	var client:=DisplayServer.window_get_size(window_id)
	var initial_root:=root.size
	print("SKYLINE_CLIENT_INITIAL request=",request," client=",client," root=",initial_root)
	var delta:=wanted-client
	if client!=wanted:
		# One bounded correction based solely on measured actual client pixels.
		# Refuse anomalous deltas or stale root/OS size state.
		ck(client==initial_root and absi(delta.x)<=8 and absi(delta.y)<=8 and DisplayServer.window_get_mode(window_id)==DisplayServer.WINDOW_MODE_WINDOWED,"Measured own-window client delta within 8 pixels")
		if failures>0:quit(1);return
		request+=delta
		DisplayServer.window_set_size(request,window_id)
		await frames(4)
		client=DisplayServer.window_get_size(window_id)
	print("SKYLINE_CLIENT_FINAL request=",request," client=",client," root=",root.size)
	print("SKYLINE_RENDER side=",side," project=",ProjectSettings.globalize_path("res://")," version=",Engine.get_version_info().string," backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," display=",DisplayServer.screen_get_size()," root=",root.size)
	ck(root.size==wanted and client==wanted,"Actual OS client and game window reach requested FullHD; no upscale")
	if failures>0:quit(1);return
	# Same playable eye-level camera points and FOV, including the hall exit,
	# court, both walks and the gate. No staged models or alternate scene.
	var views:Array=[
		["clear-court-north",2,0,2,Vector3(4.6,2.35,5.1),Vector3(-.2,1.15,.1),52.],
		["clear-court-east",2,0,2,Vector3(-4.6,2.35,5.1),Vector3(.2,1.15,.1),52.],
		["clear-west-walk",2,0,2,Vector3(-24.4,2.9,14.4),Vector3(-29.8,1.65,5.0),52.],
		["clear-south-gate",2,0,2,Vector3(0,2.15,31.5),Vector3(0,2.2,34.6),52.],
		["clear-hall-exit",2,0,2,Vector3(0,2.15,-7.2),Vector3(0,2.15,-5.3),52.],
		["rain-ultra-south-gate",3,1,2,Vector3(0,2.15,31.5),Vector3(0,2.2,34.6),52.],
		["night-high-court",2,0,4,Vector3(4.6,2.35,5.1),Vector3(-.2,1.15,.1),52.],
		["night-high-south-gate",2,0,4,Vector3(0,2.15,31.5),Vector3(0,2.2,34.6),52.]]
	var manifests:Array=[]
	var lights:Array=[]
	for view:Array in views:
		var eye:Vector3=view[4];var target:Vector3=view[5]
		set_state(y,int(view[1]),int(view[2]),int(view[3]),target)
		y.weather.advance_time(96. if view[2]==1 else 600.)
		y._process(0.)
		y.weather.follow(target)
		y.sync_time_visuals()
		ck((y.weather.climate.wetness>.9 if view[2]==1 else y.weather.climate.wetness<.01),"Authoritative matched wet/dry state")
		check_state(y,int(view[1]),int(view[2]))
		lights.append([view[0],light_hash(y)])
		ck(District.contains_resident(eye) and District.contains_resident(target) and p.camera_distance(target,eye)>=eye.distance_to(target)-.001,"Actual clear camera and aim inside campus")
		y.camera.position=eye;y.camera.look_at(target);y.camera.fov=float(view[6]);y.camera.current=true
		await rendered_frames(8)
		ck(root.size==wanted and is_equal_approx(root.scaling_3d_scale,1.0),"Actual High/Ultra scene rendered at physical FullHD 3D scale")
		var times:Array[float]=[]
		var dc:Array[int]=[]
		var prim:Array[int]=[]
		for i in 4:
			var t:=Time.get_ticks_usec()
			await process_frame
			await RenderingServer.frame_post_draw
			times.append((Time.get_ticks_usec()-t)/1000.)
			dc.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		times.sort();dc.sort();prim.sort()
		var im:Image=root.get_texture().get_image()
		var filename:String=str(view[0])+".png"
		var real:bool=im!=null and not im.is_empty() and im.get_width()==1920 and im.get_height()==1080
		ck(real and im.save_png(output.path_join(filename))==OK,"Exact FullHD raw original root framebuffer "+filename)
		if real:
			var record:={ "file":filename,"width":im.get_width(),"height":im.get_height(),"eye":str(eye),"target":str(target),"fov":y.camera.fov,"render_scale":root.scaling_3d_scale }
			manifests.append(record)
			print("SKYLINE_FRAME side=",side," ",record," diagnostic_p50_ms=",(times[1]+times[2])*.5," draw_calls_median=",(dc[1]+dc[2])*.5," primitives_median=",(prim[1]+prim[2])*.5)
	if cost_probe:
		var cost:Array=await direct_cost(g)
		report("direct-cost",{"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"software_adapter":software_adapter(),"hardware_1ms_gate_applicable":not software_adapter(),"frames_per_phase":COST_SAMPLES,"warm_frames":COST_WARM,"records":cost,"errors":failures})
	ck(FileAccess.get_file_as_string(app.store.path_for(0))==raw,"Frozen visual witness never rewrites the real synthetic save")
	report("native",{"side":side,"layout_sha":layout_hash(p),"light_sha":digest(lights),"gameplay_sha":stable,"hud_scale":float(PC.HUD_TEXT[g.hud_text_index]),"software_adapter":software_adapter(),"original_batches_sha":original,"contact_sha":contacts,"frames":manifests,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"checks":checks,"errors":failures})
	print("SKYLINE_NATIVE side=",side," checks=",checks," errors=",failures," originals=",manifests.size())
	app.queue_free()
	await frames(3)
	quit(1 if failures>0 else 0)
