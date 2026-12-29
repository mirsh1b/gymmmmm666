extends SceneTree
## Same immutable A/B witness; real playable startup and the old room on baseline.
## Native execution belongs ONLY to an isolated hosted runner, never owner desktop.
const Yard=preload("res://yard.gd")
const District=preload("res://district_map.gd")
const Park=preload("res://workout_park.gd")
const Layout=preload("res://station_layout.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
const Dressing=preload("res://campus_dressing.gd")
const NAMES=["HallFoldedVentilation","HallVentilationCollars","HallVentilationHangers","HallSteelIColumns","HallAcousticCassette","HallAcousticTimberSlats"]
const COUNTS=[1,5,5,8,12,12]
const TRIANGLES=[668,48,48,44,12,112]
const SKY_COUNTS={"FarSkyline_0_0":46,"FarSkyline_0_1":10,"FarSkyline_0_2":78,"FarSkyline_1_0":48,"FarSkyline_1_1":10,"FarSkyline_1_2":86,"FarSkyline_2_0":47,"FarSkyline_2_1":10,"FarSkyline_2_2":86,"FarSkyline_3_0":48,"FarSkyline_3_1":10,"FarSkyline_3_2":83}
var side:="after"
var output:=""
var native:=false
var checks:=0
var failures:=0
func _initialize()->void:
	call_deferred("run")

func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=24:push_error("HALL_STAGE_B "+why)

func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--side="):side=arg.trim_prefix("--side=")
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
		if arg=="--native":native=true
	ck(side in ["before","after"],"Known baseline or candidate side")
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

func old_box_transforms()->Array[Transform3D]:
	var old:Array[Transform3D]=[]
	for x:float in [-8.78,12.78]:
		for z:float in [-18.6,-14.1,-9.6,-6.0]:
			old.append(Transform3D(Basis.from_scale(Vector3(.16,5.15,.20)),Vector3(x,2.70,z)))
	old.append(Transform3D(Basis.from_scale(Vector3(.52,.38,12.6)),Vector3(-7.24,4.10,-12.35)))
	for z:float in [-17.9,-15.15,-12.4,-9.65,-6.9]:
		old.append(Transform3D(Basis.from_scale(Vector3(.56,.41,.075)),Vector3(-7.24,4.10,z)))
		old.append(Transform3D(Basis.from_scale(Vector3(.045,.70,.05)),Vector3(-7.24,4.65,z)))
	return old

func old_panel_origins()->Array[Vector3]:
	var at:Array[Vector3]=[]
	for x:float in [-3.6,.6,4.8,9.0]:
		for z:float in [-17.2,-11.8,-6.8]:
			at.append(Vector3(x,4.88,z+.40))
	return at

func match_transform(t:Transform3D,origin:Array[Transform3D])->int:
	for i in origin.size():
		if t.is_equal_approx(origin[i]):return i
	return -1

func sheet_matches(p)->Array:
	var remaining:Array=[];var panel_hits:Dictionary={};var signs:=0
	var old_panels:Array[Vector3]=old_panel_origins()
	for n in p.get_children():
		if n is MeshInstance3D and n.material_override is ShaderMaterial:
			var mat:ShaderMaterial=n.material_override
			if mat.shader.resource_path!="res://environment/hall_finish.gdshader":continue
			var idx:int=old_panels.find(n.position)
			if idx>=0 and n.mesh is BoxMesh and n.mesh.size.is_equal_approx(Vector3(2.23,.14,.42)):
				ck(not panel_hits.has(idx) and int(mat.get_shader_parameter("surface_kind"))==1,"Exactly one old flat oak panel in each known envelope")
				panel_hits[idx]=true;continue
			remaining.append(["finish",n.transform,n.mesh.get_aabb(),int(mat.get_shader_parameter("surface_kind")),mat.get_shader_parameter("finish_color"),
				String(mat.get_shader_parameter("pigment").resource_path),String(mat.get_shader_parameter("surface_map").resource_path)])
		elif n is Label3D:
			if n.position.is_equal_approx(Vector3(-8.67,2.21,-10.65)):
				signs+=1
				var words:String="01  /  ЖИМ\n02  /  НОГИ" if side=="before" else "ЖИМ  /  01–03\nПРИСЕД  /  01–03\nГАНТЕЛИ  •  СКОТТ"
				ck(n.text==words and is_equal_approx(n.rotation.y,PI*.5) and is_equal_approx(n.pixel_size,.26/56.),"Exact old/accurate new station chart; same position, orientation and text scale")
				continue
			remaining.append(["lettering",n.transform,n.text,n.pixel_size,n.font_size,n.modulate,n.visibility_range_end])
	ck(signs==1,"Exactly the one intended training route chart")
	ck(panel_hits.size()==(12 if side=="before" else 0),"Twelve actual old suspended panels replaced, never duplicated")
	return [remaining,panel_hits.size()]

func authored_original_hash()->String:
	# Use the genuine existing hall author to test all old rows even on Dummy.
	var author=Park.new()
	Dressing.hall(author)
	var old:Array[Transform3D]=old_box_transforms()
	var seen:Dictionary={};var rows:Array=[]
	for name in author.batches:
		var rest:Array=[]
		for row in author.batches[name]:
			var k:int=match_transform(row[0],old) if String(name).begins_with("box:") else -1
			if k>=0:
				ck(not seen.has(k),"One exact original box authored at each intended position")
				seen[k]=true
			else:rest.append(row)
		rows.append([String(name),rest])
	ck(seen.size()==(19 if side=="before" else 0),"All and only 19 old column/duct/collar/hanger box rows")
	var panels:Array=sheet_matches(author)
	rows.append(panels[0])
	var result:=digest(rows)
	author.free()
	return result

func native_original_hash(p)->String:
	var old:Array[Transform3D]=old_box_transforms()
	var seen:Dictionary={};var rows:Array=[];var meshes:Dictionary={}
	for b in p.render_batches:
		if NAMES.has(String(b.name)):continue
		var m:MultiMesh=b.multimesh
		ck(not m.buffer.is_empty(),"Actual old world multimesh is readable")
		var mesh:PrimitiveMesh=m.mesh
		var key:=mesh.get_instance_id()
		if not meshes.has(key):meshes[key]=digest(mesh.get_mesh_arrays())
		var entries:Array=[]
		for i in m.instance_count:
			var t:=m.get_instance_transform(i)
			var k:int=match_transform(t,old) if String(b.name).begins_with("Park_box_") else -1
			if k>=0:
				ck(not seen.has(k),"One actual original box at each exact old transform")
				seen[k]=true
			else:entries.append([t,m.get_instance_color(i)])
		if entries.is_empty():continue
		rows.append([String(b.name),mesh.get_aabb(),meshes[key],mesh.material.shader.resource_path,b.cast_shadow,b.visible,digest(entries)])
	ck(seen.size()==(19 if side=="before" else 0),"Actual rendered old transforms selectively replaced")
	rows.append(sheet_matches(p)[0])
	return digest(rows)

func named(p,name:String)->MultiMeshInstance3D:
	for b in p.render_batches:
		if String(b.name)==name:return b
	return null

func arch_checks(p,readback:bool)->void:
	var actual:Dictionary={};var sky:Dictionary={};var original:=0;var total:=0
	for b in p.render_batches:
		var name:=String(b.name)
		if NAMES.has(name):actual[name]=b
		elif SKY_COUNTS.has(name):
			ck(not sky.has(name) and b.multimesh.instance_count==int(SKY_COUNTS[name]) and b.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Exact existing Skyline named sector class retained")
			sky[name]=true
		else:original+=1
		total+=b.multimesh.instance_count
	var expected_sky:=12 if ResourceLoader.exists("res://world/campus_skyline.gd") else 0
	ck(total==p.instance_count and original==222 and sky.size()==expected_sky and p.render_batches.size()==original+expected_sky+actual.size(),"Exact original park + StageA, separate tested Skyline count for source root, physical batch accounting")
	if side=="before":
		ck(actual.is_empty(),"Genuine original room has no Stage B meshes")
		return
	ck(actual.size()==6,"Six exact separate Stage B physical meshes")
	var design=load("res://world/hall_architecture.gd")
	var profile=load("res://environment/hall_architecture_mesh.gd")
	var parts:Array=[profile.Part.DUCT,profile.Part.FLANGE,profile.Part.HANGER,profile.Part.COLUMN,profile.Part.BAFFLE_BACK,profile.Part.BAFFLE_WOOD]
	var tri:=0;var instances:=0
	for i in NAMES.size():
		var b:=named(p,NAMES[i])
		ck(b!=null,"Named actual Stage B batch")
		if b==null:continue
		var m:MultiMesh=b.multimesh;var mesh:PrimitiveMesh=m.mesh
		var origins:Array[Vector3]=design.origins_for(parts[i])
		ck(origins.size()==COUNTS[i] and m.instance_count==COUNTS[i] and mesh.get_script()==profile and mesh.part==parts[i] and m.use_colors,"Exact physical authored profile and instance count")
		ck(b.visible and b.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON and not mesh.material in p.scenery_materials,"Static dry interior geometry, no new weather authors")
		var a:Array=mesh.surface_get_arrays(0)
		var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		ck(mesh.get_surface_count()==1 and ids.size()==TRIANGLES[i]*3,"Exact physical triangle count per source mesh")
		tri+=ids.size()/3*m.instance_count
		instances+=m.instance_count
		if readback:
			ck(not m.buffer.is_empty(),"Actual native architecture renderer buffer")
			for j in m.instance_count:
				ck(m.get_instance_transform(j).is_equal_approx(Transform3D(Basis.IDENTITY,origins[j])) and color_near(m.get_instance_color(j),Color.WHITE),"All actual authored native architecture transforms and tint")
	ck(tri==2988 and instances==43,"Exact physical 2,988 triangles/43 instances/6 grouped draws")
	print("HALL_STAGE_B_GEOMETRY triangles=",tri," groups=",actual.size()," actual_instances=",instances," native_readback=",readback)

func check_state(y,q:int,mode:int)->void:
	if side!="after":return
	for name in NAMES:
		var b:=named(y.park,String(name))
		if b==null:ck(false,"Actual architecture retained at every state");continue
		var mesh:PrimitiveMesh=b.multimesh.mesh
		var mat:ShaderMaterial=mesh.material
		ck(b.visible and not mat in y.park.scenery_materials,"Dry interior remains visible outside weather material registry")
		if name=="HallAcousticTimberSlats":
			ck(mat.shader.resource_path=="res://environment/hall_finish.gdshader" and int(mat.get_shader_parameter("surface_kind"))==4,"Actual oak slat material and tangent chart branch")
		else:
			ck(mat.shader.resource_path=="res://environment/gym_powder_coat.gdshader","Actual indoor coated metal")
func set_state(y,q:int,mode:int,time:int,focus:Vector3=Vector3(2,0,-12))->void:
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

func view_list()->Array:
	return [
		["clear-hall-wide",2,0,2,Vector3(0,1.8,-6.2),Vector3(2,2.4,-14.0),62.],
		["clear-west-vent-run",2,0,2,Vector3(-5.8,2.4,-7.2),Vector3(-7.24,4.10,-13.0),52.],
		["clear-vent-detail",2,0,2,Vector3(-5.4,2.8,-12.1),Vector3(-7.24,4.08,-13.75),52.],
		["clear-east-column",2,0,2,Vector3(8.7,1.9,-9.6),Vector3(12.6,2.1,-13.7),52.],
		["clear-acoustic-slats",2,0,2,Vector3(.6,2.6,-14.3),Vector3(4.8,4.88,-11.4),52.],
		["clear-reverse-wide",2,0,2,Vector3(1,1.9,-18.5),Vector3(2,2.5,-8.5),62.],
		["rain-ultra-wide",3,1,2,Vector3(0,1.8,-6.2),Vector3(2,2.4,-14.0),62.],
		["night-high-wide",2,0,4,Vector3(0,1.8,-6.2),Vector3(2,2.4,-14.0),62.]]

func view_state(y,view:Array)->void:
	var eye:Vector3=view[4];var target:Vector3=view[5]
	set_state(y,int(view[1]),int(view[2]),int(view[3]),target)
	y.weather.advance_time(96. if view[2]==1 else 600.)
	y._process(0.)
	y.weather.follow(target)
	y.sync_time_visuals()
	ck((y.weather.climate.wetness>.9 if view[2]==1 else y.weather.climate.wetness<.01),"Authoritative matched wet/dry state")
	check_state(y,int(view[1]),int(view[2]))
	ck(District.HALL.has_point(Vector2(eye.x,eye.z)) and District.HALL.has_point(Vector2(target.x,target.z)) and y.park.camera_distance(target,eye)>=eye.distance_to(target)-.001,"Actual clear Hall camera and aim inside roof")
	print("HALL_STAGE_B_VIEW_CHECK ",view[0]," water=",y.weather.climate.wetness," camera=",y.park.camera_distance(target,eye),"/",eye.distance_to(target))

func headless()->void:
	seed(270612)
	var y=Yard.new();root.add_child(y);y.set_process(false)
	var p=y.park
	arch_checks(p,false)
	var source:String=authored_original_hash()
	var panels:String=digest(sheet_matches(p)[0])
	var layout:String=layout_hash(p)
	var contacts:String=contact_hash(y)
	var rows:Array=[]
	for q:int in [0,2,1,3]:
		for mode in range(7):
			for time:int in [2,4]:
				set_state(y,q,mode,time)
				check_state(y,q,mode)
				rows.append([q,mode,time,light_hash(y)])
	for view:Array in view_list():view_state(y,view)
	var lamps:String=digest(rows)
	print("HALL_STAGE_B_HEADLESS side=",side," layout=",layout," lights=",lamps," originals=",source," panels=",panels," checks=",checks," errors=",failures)
	report("headless",{"side":side,"layout_sha":layout,"light_sha":lamps,"authored_sha":source,"static_panels_sha":panels,"contact_sha":contacts,"checks":checks,"errors":failures})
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

func software_adapter()->bool:
	var label:=RenderingServer.get_video_adapter_name().to_lower()
	return label.contains("microsoft basic") or label.contains("warp") or label.contains("llvmpipe") or label.contains("software")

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
	var path:="user://hall-stage-b-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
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
	arch_checks(p,true)
	var source:String=authored_original_hash()
	var original:String=native_original_hash(p)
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
	print("HALL_STAGE_B_CLIENT_INITIAL request=",request," client=",client," root=",initial_root)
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
	print("HALL_STAGE_B_CLIENT_FINAL request=",request," client=",client," root=",root.size)
	print("HALL_STAGE_B_RENDER side=",side," project=",ProjectSettings.globalize_path("res://")," version=",Engine.get_version_info().string," backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," display=",DisplayServer.screen_get_size()," root=",root.size)
	ck(root.size==wanted and client==wanted,"Actual OS client and game window reach requested FullHD; no upscale")
	if failures>0:quit(1);return
	# Same playable eye-level camera points and FOV, including the hall exit,
	# court, both walks and the gate. No staged models or alternate scene.
	var views:Array=view_list()
	var manifests:Array=[]
	var lights:Array=[]
	for view:Array in views:
		var eye:Vector3=view[4];var target:Vector3=view[5]
		view_state(y,view)
		lights.append([view[0],light_hash(y)])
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
			print("HALL_STAGE_B_FRAME side=",side," ",record," diagnostic_p50_ms=",(times[1]+times[2])*.5," draw_calls_median=",(dc[1]+dc[2])*.5," primitives_median=",(prim[1]+prim[2])*.5)
	ck(FileAccess.get_file_as_string(app.store.path_for(0))==raw,"Frozen visual witness never rewrites the real synthetic save")
	report("native",{"side":side,"layout_sha":layout_hash(p),"light_sha":digest(lights),"gameplay_sha":stable,"hud_scale":float(PC.HUD_TEXT[g.hud_text_index]),"software_adapter":software_adapter(),"original_batches_sha":original,"authored_sha":source,"contact_sha":contacts,"frames":manifests,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"checks":checks,"errors":failures})
	print("HALL_STAGE_B_NATIVE side=",side," checks=",checks," errors=",failures," originals=",manifests.size())
	app.queue_free()
	await frames(3)
	quit(1 if failures>0 else 0)
