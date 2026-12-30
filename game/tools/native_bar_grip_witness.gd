extends SceneTree
## Diagnostic only: real Game/Yard/D7, physical inputs, exact native pixels.
## --logic-only is a synthetic headless preflight and can never produce images.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
const DT=1.0/60.0
const Visible=preload("res://tools/d7_render_contract.gd")
var comparison_side:=OS.get_environment("GRIP_SIDE")
# Fixed real station IDs/camera offsets make future before/after runs comparable.
const CASES=[{"name":"bar_pullup","exercise":0,"station":0},{"name":"parallel_dip","exercise":5,"station":1}]
var g
var camera:Camera3D
var output:=""
var logic_only:=false
var checks:=0
var failures:=0
var tick_id:=0
var frames:Array=[]
var cases:Array=[]
var observed:Array=[]
var current_case:=""
var frame_index:=0
var case_start:=0
var captured_hashes:Dictionary={}
var dip_trace:Array=[]
const DipGeometry=preload("res://tools/d7_parallel_dip_export.gd")
func trace_dip()->void:
	if current_case!="parallel_dip" or OS.get_environment("DVOR_GRIP_CONTRACT").is_empty():return
	var m=g.athlete.anatomical_model;var cz=m.cz_d7_visual;var rr:Skeleton3D=cz.render_rig
	var rotations:Array=[];var anchors:Array=[]
	for i in 2:
		var hand:=rr.find_bone("Hand."+["L","R"][i]);var ctl:int=[4,10][i]
		var raw:Transform3D=cz.primary(hand,ctl);var actual:Transform3D=cz.face_turn*rr.get_bone_global_pose(hand)
		var rot:Quaternion=(actual.basis.orthonormalized()*raw.basis.orthonormalized().transposed()).get_rotation_quaternion()
		rotations.append([rot.x,rot.y,rot.z,rot.w]);anchors.append(actual.origin.distance_to(raw.origin)*1000.)
	dip_trace.append({"tick":tick_id-case_start,"mounted":g.mounted,"dismount":g.dismounting,"motion":g.athlete.motion_mode,"contact":m.d7_grip_contact,"correction":rotations,"anchor_mm":anchors})


func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error(what)
	return ok

func safe_profile()->bool:
	var name:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var raw:=OS.get_environment(name)
	if raw.is_empty():return false
	var data:=raw.replace("\\","/").simplify_path().trim_suffix("/")
	var user_path:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	var qa:=data.get_base_dir()
	output=OS.get_environment("DVOR_NATIVE_MOUNT_OUT").replace("\\","/").simplify_path().trim_suffix("/")
	return data.is_absolute_path() and data.get_file()=="data" and qa.get_file().begins_with("dvor-native-mount-qa.") and user_path.begins_with(data+"/") and output.is_absolute_path() and output.begins_with(qa+"/")

func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func tick()->void:
	g._physics_process(DT);g._process(DT)
	g.athlete.anatomical_model.finish_pose_frame();g.athlete.anatomical_model.wait_tissue()
	tick_id+=1
	trace_dip()

func frames_wait(n:int)->void:
	for i in n:await process_frame

func sole_min()->float:
	var model=g.athlete.anatomical_model;var cz=model.cz_d7_visual;var rig:Skeleton3D=model.shoes.get_node(model.shoes.skeleton)
	var low:=INF
	for n in 2:
		var f:Transform3D=model.shoes.global_transform*rig.get_bone_global_pose(n)
		for v:Vector3 in cz.shoe_neutral_points[[7,13][n]]:low=minf(low,(f*v).y*1000.)
	return low
func grip_metrics()->Dictionary:
	var m=g.athlete.anatomical_model
	var ex:int=g.exercise
	var center:Vector3=Layout.center(g.station_id)
	var r:float=.034 if ex==0 else .035
	var owners:=Visible.owners(m);var points:=Visible.vertices(m,true)
	var palm_min:float=INF;var hand_min:float=INF;var palm_inside:=0;var hand_inside:=0;var samples:=0
	for i in points.size():
		var name:String=owners[i]
		var palm:=name.begins_with("Hand.")
		if not (palm or name.begins_with("Thumb") or name.begins_with("Index") or name.begins_with("Middle") or name.begins_with("Ring") or name.begins_with("Little")):continue
		var p:Vector3=m.to_global(points[i])-center
		var gap:float=(Vector2(p.y-2.65,p.z).length() if ex==0 else Vector2(absf(p.x)-.35,p.y-1.20).length())-r
		hand_min=minf(hand_min,gap);samples+=1
		if gap<-.003:hand_inside+=1
		if palm:
			palm_min=minf(palm_min,gap)
			if gap<-.003:palm_inside+=1
	return {"palm_min_mm":palm_min*1000.,"hand_min_mm":hand_min*1000.,"palm_inside_vertices":palm_inside,"hand_inside_vertices":hand_inside,"samples":samples}
func close_grip_view(ex:int,sid:int)->void:
	var at:Vector3=Layout.center(sid)+Vector3(-.35,2.65 if ex==0 else 1.20,0)
	camera.fov=38.;camera.global_position=at+Vector3(-.17,.23,.54);camera.look_at(at);camera.make_current()
func sample(phase:String,force:bool=false)->void:
	if not force:return
	var p:Vector3=g.athlete.position
	var row:Dictionary={"case":current_case,"phase":phase,"tick":tick_id-case_start,"seconds":(tick_id-case_start)*DT,"blend":g.mount_blend,"mounted":g.mounted,"dismounting":g.dismounting,"station":g.station_id,"exercise":g.exercise,"height":g.height,"reps":g.reps,"position":[p.x,p.y,p.z],"sole_floor_mm":sole_min(),"d7_held":g.athlete.anatomical_model.cz_d7_visual.held_frames}
	if phase in ["loaded_grip_full","loaded_grip_close","clean_grip_close"]:
		var metric:=grip_metrics();row.merge(metric,true)
		ck(metric.samples>1000 and row.d7_held==0,"Real D7 skin and no held frame required")
		var grip_contract:=OS.get_environment("DVOR_GRIP_CONTRACT")
		# Default retains the old pull-up workflow's before side (#771).
		# For the #778 A/B choose the actual expected feature set explicitly.
		var old_contact:bool=comparison_side=="before" if grip_contract.is_empty() else (g.exercise==5 and grip_contract=="pullup-only")
		if old_contact:ck(metric.palm_inside_vertices>0 and metric.palm_min_mm< -10.,"Known baseline palm penetration required")
		else:ck(metric.palm_inside_vertices==0 and metric.hand_inside_vertices==0 and metric.palm_min_mm>=-2. and metric.palm_min_mm<5. and metric.hand_min_mm>=-3.,"Actual bar support, palm contact and no deep palm/finger vertices")
	if g.exercise==5 and g.mounted and phase in ["loaded_grip_close","clean_grip_close","dip_bottom"] and OS.get_environment("DVOR_DIP_TRIANGLES")=="1":
		ck(DipGeometry.geometry(g,output,phase,OS.get_environment("DVOR_LANDING_SHA")),"Actual complete indexed D7 arm and two real tubes required")
	observed.append(row.duplicate(true))
	if logic_only:return
	await process_frame
	RenderingServer.force_draw(true,DT)
	var size:=DisplayServer.window_get_size();var im:=root.get_texture().get_image();var source:="root framebuffer"
	if im==null or im.is_empty() or im.get_size()!=size:
		var client:=Rect2i(DisplayServer.window_get_position(),size);var si:=DisplayServer.window_get_current_screen();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si))
		if not ck(screen.encloses(client) and DisplayServer.window_is_focused(),"No actual focused native framebuffer"):return
		im=DisplayServer.screen_get_image_rect(client);source="actual Windows client pixels"
	if not ck(im!=null and not im.is_empty() and im.get_size()==size and size.x>=800 and size.y>=450,"Missing actual native raster"):return
	var lo:=1.0;var hi:=0.0
	for x in range(3,size.x,31):
		for y in range(3,size.y,31):
			var l:=im.get_pixel(x,y).get_luminance();lo=minf(lo,l);hi=maxf(hi,l)
	if not ck(hi-lo>.12,"Native image is blank"):return
	var relative:="%s/%03d.png"%[current_case,frame_index]
	var path:=output.path_join(relative)
	if not ck(im.save_png(path)==OK,"Failed to save original PNG "+relative):return
	var digest:=FileAccess.get_sha256(path);captured_hashes[digest]=true
	row.merge({"file":relative,"sha256":digest,"width":size.x,"height":size.y,"source":source},true);frames.append(row);frame_index+=1

func station_for(ex:int,sid:int)->int:
	if Layout.station_type(sid)!=Layout.family(ex) or g.all_occupied_stations().has(sid) or g.npc_crowd.meet_lane_reserved(sid):return -1
	var approach:=Layout.center(sid)+Vector3.BACK*1.05
	return sid if Layout.nearest(approach)==sid and not g.walk_blocked(approach) else -1

func camera_at(ex:int,sid:int)->void:
	var at:=Layout.center(sid)
	var aim:=at+Vector3(0,1.52,.35)
	var offset:=Vector3(-3.1,1.0,4.2)
	if ex==22:aim=at+Vector3(0,1.14,.28);offset=Vector3(-3.65,1.0,3.8)
	elif ex==29:offset=Vector3(3.35,1.15,4.2);aim.y=1.73
	camera.fov=52.;camera.global_position=aim+offset;camera.look_at(aim);camera.make_current()

func take_case(entry:Dictionary)->void:
	current_case=String(entry.name);frame_index=0;captured_hashes.clear()
	var ex:=int(entry.exercise)
	key(KEY_E,false);key(KEY_SPACE,false);key(KEY_SHIFT,false)
	g.resting=true
	for i in 500:
		g.recover_step(.2)
		if not g.resting:break
	g.resting=false
	var sid:=station_for(ex,int(entry.station))
	if not ck(sid>=0,"No actually free station for "+current_case):return
	var approach:=Layout.center(sid)+Vector3.BACK*1.05
	# Private fixture positioning BEFORE the witness, never during the mount arc.
	g.walk_pos=approach;g.athlete.position=approach;g.athlete.rotation.y=0.;g.refresh_hud()
	for i in 3:tick()
	camera_at(ex,sid)
	if not ck(DirAccess.make_dir_recursive_absolute(output.path_join(current_case))==OK,"Cannot create case directory"):return
	case_start=tick_id;await sample("before_E",true)
	key(KEY_E,true);tick();key(KEY_E,false)
	if not ck(g.mounted and g.station_id==sid and g.mount_blend<1.,"Physical E did not begin an actual mount"):return
	await sample("mount_first",true)
	for i in 90:
		tick();await sample("mount")
		if g.mount_blend>=1.0 or failures>0:break
	if not ck(g.mounted and g.mount_blend>=1. and g.athlete.position.distance_to(Layout.center(sid))<.02,"Mount did not complete at real apparatus"):return
	await sample("mount_complete",true)
	g.refresh_hud()
	if g.exercise!=ex:g.exercise_buttons[ex].pressed.emit()
	for i in 12:tick()
	if not ck(g.exercise==ex,"Actual exercise selection failed"):return
	await sample("exercise_ready",true)
	# Real weight-selection channel, not a direct mass write.
	for child in g.get_children():
		if child is CanvasLayer:child.show()
	g.refresh_hud()
	var workbench=g.load_workbench
	if not ck(workbench.trigger.is_visible_in_tree() and not workbench.trigger.disabled,"Workbench trigger unavailable"):return
	workbench.trigger.pressed.emit()
	if not ck(workbench.visible and workbench.selected_ex==ex,"Actual workbench failed to open"):return
	for n in 8:
		if not ck(workbench.up.is_visible_in_tree() and not workbench.up.disabled,"Weight button disabled"):return
		var load_before:float=g.mass;workbench.up.pressed.emit();tick();workbench.refresh()
		if not ck(is_equal_approx(g.mass,load_before+2.5),"Workbench + did not commit actual 2.5kg"):return
	workbench.close.pressed.emit()
	if not ck(not workbench.visible and is_equal_approx(g.mass,20.),"Actual workbench did not return 20kg"):return
	for child in g.get_children():
		if child is CanvasLayer:child.hide()
	for i in 12:tick()
	await sample("loaded_grip_full",true)
	close_grip_view(ex,sid);await sample("loaded_grip_close",true)
	camera_at(ex,sid)
	var before:Dictionary=g.records.duplicate(true);var record_key:String=g.record_key();var mass:float=g.mass
	if ex==22 and not ck(is_equal_approx(mass,35.) and g.squat_stack==[5.0,2.5],"Real loaded squat bar must retain the saved 35kg plate composition"):return
	if ex==29:
		key(KEY_SPACE,true)
		for i in 300:
			tick();await sample("exercise_partial")
			if g.height>=.39 or g.failed or failures>0:break
		if not ck(Input.is_physical_key_pressed(KEY_SPACE) and g.height>=.39 and g.height<.55 and g.reps==0 and not g.failed and g.records==before,"No real uncredited first ring stroke"):return
		await sample("partial_before_E",true)
	else:
		if ex==5:
			key(KEY_SPACE,true);tick();key(KEY_SPACE,false)
			for i in 360:
				tick()
				if g.height<=.00001 and g.dip_lowered:break
			if not ck(g.dip_lowered,"Real dip lower phase required"):return
			await sample("dip_bottom",true)
		var held:=false
		for i in 600:
			if g.failed or g.reps>=1 or failures>0:break
			var effort:bool=(g.dip_lowered or (g.height<1.0 and held)) if ex==22 else not g.reached_top
			if held!=effort:key(KEY_SPACE,effort);held=effort
			tick();await sample("exercise")
			if effort and g.sway>.28 and g.control_cooldown<=0.0:key(KEY_SHIFT,true);tick();key(KEY_SHIFT,false);tick()
		if held:key(KEY_SPACE,false);tick()
		if not ck(not g.failed and g.reps>=1 and float(g.records.get(record_key,0.))>=1.,"Real clean unit was not credited"):return
		await sample("clean_unit",true)
		close_grip_view(ex,sid);await sample("clean_grip_close",true)
		camera_at(ex,sid)
	var earned:Dictionary=g.records.duplicate(true)
	key(KEY_E,true);tick();key(KEY_E,false);key(KEY_SPACE,false)
	if not ck(g.dismounting and g.mounted and g.station_id==sid and not g.active,"E did not begin reserved physical release"):return
	await sample("exit_first",true)
	for i in 90:
		tick();await sample("exit")
		if not g.mounted or failures>0:break
		if not ck(g.station_id==sid,"Reservation released before the body"):return
	if not ck(not g.mounted and not g.dismounting and g.station_id==-1 and g.records==earned,"Exit did not release apparatus or changed earned records"):return
	# Matched close camera on the actual landing patch; fixed for all captures.
	var at:=Layout.center(sid)+Vector3(0,.27,1.25)
	camera.global_position=at+Vector3(1.05,.48,1.55);camera.look_at(at);camera.make_current()
	await sample("exit_complete",true)
	for n in 21:
		tick()
		if n in [0,2,5,8,11,15,20]:await sample("ground_return_%02d"%(n+1),true)
	if not ck(g.records==earned and not g.mounted,"Ground return changed earned records"):return
	if not logic_only and not ck(captured_hashes.size()>=8 and frame_index>=11,"Insufficient original changing animation frames"):return
	var cp:=camera.global_position;var cr:=camera.global_rotation
	cases.append({"case":current_case,"exercise":ex,"station":sid,"kg":mass,"clean_rep":ex!=29,"interrupted":ex==29,"completed_mount":true,"completed_exit":true,"frames":frame_index,"ticks":tick_id-case_start,"camera_position":[cp.x,cp.y,cp.z],"camera_rotation":[cr.x,cr.y,cr.z],"camera_fov":camera.fov})
	print("MOUNT_WITNESS ",current_case," station=",sid," kg=",mass," ticks=",tick_id-case_start," native_frames=",frame_index)

func run()->void:
	logic_only=OS.get_cmdline_user_args().has("--logic-only")
	if OS.get_environment("DVOR_GRIP_CONTRACT") not in ["","pullup-only","both"] or comparison_side not in ["before","after"] or not safe_profile():push_error("Explicit synthetic dvor-native-mount-qa root only");quit(2);return
	if logic_only:
		if DisplayServer.get_name()!="headless":push_error("Logic-only must be headless; no pixels");quit(2);return
	else:
		if OS.get_environment("GITHUB_ACTIONS")!="true" or OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12" or not RenderingServer.get_video_adapter_name().to_lower().contains("microsoft basic render driver"):
			push_error("Native Windows CI Forward+ D3D12 software renderer required");quit(2);return
	if DirAccess.make_dir_recursive_absolute(output)!=OK:push_error("Missing private output");quit(2);return
	seed(42872)
	var app:=Startup.new();var dir:="user://native_mount_%d"%OS.get_process_id();app.store=Slots.new(dir,dir.path_join("unused.json"))
	var groups:Array=[];groups.resize(16);groups.fill(1.)
	var mastery:Array=[];mastery.resize(34);mastery.fill(5400.)
	var mastered:Array=[];mastered.resize(34);mastered.fill(false);mastered[0]=true;mastered[5]=true
	var fixture:={"version":11,"nickname":"Native QA","height_cm":178,"growth":[1.,1.,1.,1.,1.,1.],"physique":{"fat":14.,"tone":2,"groups":groups},"yard_population":30,"strength":[240,240,240,240,240,240],"endurance":[180,180,180,180,180,180],"explosive_power":180.,"grip_strength":450.,"grip_endurance":240.,"mastery_work_seconds":mastery,"mastered":mastered,"squat_weight":35.,"squat_plates":[5.0,2.5]}
	if not ck(app.store.write_slot(0,fixture)==OK,"Fresh diagnostic athlete only"):quit(1);return
	root.add_child(app);await frames_wait(5);await app.start_slot(0);await frames_wait(3)
	g=app.game
	if not ck(is_instance_valid(g) and g.session_ready and g.athlete.anatomical_model.d7_ready() and g.npc_crowd.profiles.size()==30,"Actual Game/Yard/D7 + 30 resident profiles required"):quit(1);return
	g.set_process(false);g.set_physics_process(false)
	g.yard.weather.set_quality(2)
	for child in g.get_children():
		if child is CanvasLayer:child.hide()
	if not logic_only:
		root.mode=Window.MODE_WINDOWED;root.borderless=true;root.unresizable=false;root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(960,540)
		root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await frames_wait(8)
	camera=Camera3D.new();g.add_child(camera);camera.fov=52.;camera.make_current()
	for entry in CASES:
		await take_case(entry)
		if failures>0:break
	ck(cases.size()==CASES.size(),"Missing full witness case")
	var receipt:={"passed":failures==0,"checks":checks,"failures":failures,"native":not logic_only,"source_sha":OS.get_environment("DVOR_LANDING_SHA"),"engine":Engine.get_version_info().string,"os":OS.get_name(),"renderer":"not_rendered" if logic_only else RenderingServer.get_current_rendering_method(),"driver":"none" if logic_only else RenderingServer.get_current_rendering_driver_name(),"adapter":"" if logic_only else RenderingServer.get_video_adapter_name(),"quality":g.yard.weather.quality,"fixture":"synthetic trained 178cm / 100kg / 30 NPCs, +20kg actual button selection","simulation_hz":60,"capture_every_ticks":"explicit physical stages","cases":cases,"frames":frames,"observed":observed,"dip_trace":dip_trace,"dip_trace_units":"60Hz; shortest quaternion step measures visual grip delta independent of existing arm motion"}
	var f:=FileAccess.open(output.path_join("receipt.json"),FileAccess.WRITE)
	if f==null:push_error("Missing witness receipt");quit(1);return
	f.store_string(JSON.stringify(receipt,"\t"));f.close();app.queue_free();await frames_wait(2)
	print("MOUNT_RESULT ",checks," checks, failures=",failures," cases=",cases.size()," native_frames=",frames.size()," logic_only=",logic_only);quit(1 if failures>0 else 0)
