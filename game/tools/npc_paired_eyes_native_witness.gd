extends "res://tools/npc_paired_eyes_test.gd"
## QA ONLY. Actual Game/Yard + genuine reciprocal resident presentation.
## Native hosted Windows Forward+/D3D12 software renderer; headless logic mode
## can validate the fixture/camera and must never produce an image.
const PCSettings=preload("res://pc_desktop.gd")
const SIZE:=Vector2i(1920,1080)
const STEP:=1.0/60.0
const CLOSE_FOV:=36.0
const WIDE_FOV:=48.0
var logic_only:=false
var shot_rows:Array=[]
var captured:Dictionary={}
var hud_layers:Array[CanvasLayer]=[]
var out:=""
var variant:=""
func p3(v:Vector3)->Array:return [v.x,v.y,v.z]
func p2(v:Vector2)->Array:return [v.x,v.y]
func source_safe()->bool:
	var data:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	var home:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	return data.is_absolute_path() and data.get_file().begins_with("paired-eyes-data-") and home.begins_with(data+"/") and out.is_absolute_path() and out.begins_with(data.get_base_dir()+"/")
func scene_camera(g:Game,who:Array,listener:int,wide:bool)->Dictionary:
	# Camera derives ONLY from the unmodified authoritative body anchors.
	# Do not frame from the changed cervical pose or corrected eye positions.
	var a:Vector3=g.npc_crowd.agents[who[0]].pos
	var b:Vector3=g.npc_crowd.agents[who[1]].pos
	var middle:Vector3=(a+b)*.5
	var line:=Vector3(b.x-a.x,0.,b.z-a.z).normalized()
	var sideways:=Vector3(line.z,0.,-line.x)
	var camera:=g.yard.camera
	var aim:=middle+Vector3.UP*(1.12 if wide else 1.53)
	var lateral:=3.6 if wide else 2.25
	var along:=0. if wide else (-.26 if listener==who[0] else .26)
	var eye:=aim+sideways*lateral+line*along+Vector3.UP*(.38 if wide else .055)
	camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	camera.fov=WIDE_FOV if wide else CLOSE_FOV
	camera.global_position=eye;camera.look_at(aim);camera.make_current()
	var detail:Array=[]
	for i:int in who:
		var r=g.npc_crowd.actors[i];var actual:=ray(r)
		if actual.is_empty():
			ck(false,"Original rendered opaque eye geometry unavailable");continue
		var point:Vector3=actual.at
		var pp:=camera.unproject_position(point)
		var in_frame:bool=camera.is_position_in_frustum(point)
		# Projected actual opaque pupils must remain comfortably inside Full HD.
		ck(in_frame and pp.x>96.0 and pp.x<1824.0 and pp.y>90.0 and pp.y<940.0,"Actual pupil inside matched camera")
		var rayq:=PhysicsRayQueryParameters3D.create(eye,point)
		var hit:=g.yard.get_world_3d().direct_space_state.intersect_ray(rayq)
		# A physical hit more than 22 cm from the eye would obscure this face;
		# a face/eye-adjacent actor collision is not a camera obstacle.
		var obstruction:=false
		if not hit.is_empty():
			obstruction=Vector3(hit.position).distance_to(point)>.22
		ck(not obstruction,"No physical wall or fixture obscuring actual face")
		detail.append({"slot":i,"height_cm":r.actor.height_cm,"position":p3(g.npc_crowd.agents[i].pos),"yaw":g.npc_crowd.agents[i].yaw,"pupil_px":p2(pp),"gaze_error_deg":draw_eyes[i].angular_error,"visible":r.visible,"quiet_seconds":float(obs[i].quiet),"speech_left":float(r.social_state.get("speech_left",0.0)),"occluded":obstruction})
	return {"position":p3(eye),"target":p3(aim),"rotation":p3(camera.global_rotation),"fov":camera.fov,"people":detail,"body_separation":a.distance_to(b)}
func actual_shot(g:Game,who:Array,tag:String,listener:int,frame:int,wide:bool)->void:
	for layer:CanvasLayer in hud_layers:layer.visible=wide
	var meta:=scene_camera(g,who,listener,wide)
	var row:Dictionary={"label":tag,"frame":frame,"listener":listener,"wide":wide,"camera":meta,"hud_visible":wide,"hud_percent":100,"time_mode":g.yard.weather.time_mode,"hour":g.yard.weather.hour,"weather":g.yard.weather.mode,"climate":g.yard.weather.climate.snapshot(),"quality":g.yard.weather.quality,"render_scale":float(g.yard.weather.SCALE_VALUES[g.yard.weather.scale_index])}
	ck(meta.people.size()==2 and meta.body_separation>=.35 and meta.body_separation<=2.6,"Real reciprocal talk pair in scene")
	if not logic_only:
		# The actual native root framebuffer only. No desktop focus, no fallback
		# screenshots from another surface, and never reconstruct an image.
		await process_frame
		RenderingServer.force_draw(true,STEP)
		var image:=root.get_texture().get_image()
		ck(DisplayServer.window_get_size()==SIZE and image!=null and not image.is_empty() and image.get_size()==SIZE,"Real Full HD 1920x1080 root/client")
		if image==null or image.is_empty() or image.get_size()!=SIZE:return
		var lo:=1.0;var hi:=0.0
		for x in range(3,SIZE.x,29):
			for y in range(3,SIZE.y,29):
				var l:=image.get_pixel(x,y).get_luminance();lo=minf(lo,l);hi=maxf(hi,l)
		ck(hi-lo>.12,"Actual nonblank native frame")
		var name:=tag+".png";var path:=out.path_join(name)
		ck(image.save_png(path)==OK,"Save original native PNG")
		row.merge({"file":name,"sha256":FileAccess.get_sha256(path),"width":image.get_width(),"height":image.get_height(),"raster_source":"actual root client framebuffer"},true)
	else:
		row["raster_source"]="not rendered; logic-only camera preflight"
	shot_rows.append(row);print("NPC_NATIVE_SHOT ",tag," frame=",frame," listener=",listener," camera=",meta.position," target=",meta.target," fov=",meta.fov)
func go()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--logic-only":logic_only=true
		elif arg.begins_with("--side="):variant=arg.trim_prefix("--side=")
		elif arg.begins_with("--out="):out=arg.trim_prefix("--out=").replace("\\","/").simplify_path().trim_suffix("/")
	if not variant in ["before","after"] or not source_safe():printerr("Explicit private synthetic pair/capture roots and a variant required");quit(2);return
	after=ResourceLoader.exists("res://athlete_modules/paired_eye_focus.gd")
	if after!=(variant=="after"):printerr("Wrong production source for requested variant");quit(2);return
	if logic_only:
		if DisplayServer.get_name()!="headless":printerr("Logic-only cannot render");quit(2);return
	else:
		if OS.get_environment("GITHUB_ACTIONS")!="true" or OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12" or not RenderingServer.get_video_adapter_name().to_lower().contains("microsoft basic render driver"):
			printerr("Native hosted Windows Forward+ D3D12 WARP required; never owner GPU");quit(2);return
		# Explicit native no-focus window on isolated CI, not a desktop grab.
		root.set_flag(Window.FLAG_NO_FOCUS,true);root.mode=Window.MODE_WINDOWED;root.borderless=true
	root.min_size=Vector2i.ZERO;root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=SIZE;root.content_scale_factor=1.;root.size=SIZE
	if not logic_only:
		root.set_flag(Window.FLAG_NO_FOCUS,true);ck(root.get_flag(Window.FLAG_NO_FOCUS),"Native hosted window remains no-focus")
	if DirAccess.make_dir_recursive_absolute(out)!=OK:printerr("Private output missing");quit(2);return
	seed(627013)
	for h:HashingContext in [crew_hash,limb_hash,states_hash]:ck(h.start(HashingContext.HASH_SHA256)==OK,"Begin unchanged gameplay digests")
	var g:=Game.new();g.process_mode=Node.PROCESS_MODE_DISABLED;g.save_store=Slots.new("user://paired-eye-native","");g.slot_index=-1
	g.meet_career_key="career:qa-native-pair-constant"
	root.add_child(g)
	for n in 3:await process_frame
	var c:Crowd=g.npc_crowd;c.set_process(false);c.local_storage=false
	ck(c.authority and c.agents.size()==30 and c.profiles.size()==30 and c.navigation_ready,"Actual Game/Yard and thirty canonical NPC")
	if errors:quit(1);return
	g.hud_text_index=PCSettings.HUD_TEXT.find(1.0);ck(g.hud_text_index>=0,"Actual HUD100 setting");g.apply_hud_text_scale()
	for node in g.get_children():
		if node is CanvasLayer:hud_layers.append(node)
	g.yard.weather.set_quality(2);g.yard.weather.set_graphics_option("scale",2)
	g.yard.weather.climate.choose(0,0.,0.);g.yard.weather.set_weather(0);g.yard.weather.set_time_mode(2);g.yard.sync_time_visuals();g.yard.park.set_visuals(2,0)
	var who:Array=[0,7];var a:Dictionary=c.agents[0];var b:Dictionary=c.agents[7]
	for n in 30:
		var r:Dictionary=c.agents[n]
		r.phase="rest";r.timer=10000.;r.station=-1;r.social_kind="";r.social_target=-1;r.social_cooldown=0.;r.speech="";r.speech_left=0.;r.life.look_left=0.;r.collision_fall=-1.
		if n not in who:r.pos=Vector3(32.+float(n%6)*.8,0.,34.+float(n/6)*.8)
	a.pos=Vector3(0,0,5.);a.yaw=-.65;b.pos=Vector3(0,0,7.2);b.yaw=1.03
	c._render_local_roster(true)
	ck(is_instance_valid(c.actors[0]) and is_instance_valid(c.actors[7]),"Both actual production residents")
	for n:int in who:
		var r=c.actors[n];frozen_node(r);r.pose_interval=0.;r._process(STEP);r.actor.anatomical_model.finish_pose_frame()
	ck(c.actors[0].actor.height_cm==167 and c.actors[7].actor.height_cm==195,"Original genuine fixed pair 167/195cm")
	ck(c.seek_chat(who[0]) and a.social_target==who[1] and b.social_kind=="chat_wait","Real seek_chat reservation and approach")
	if errors:quit(1);return
	var turn:=0;var speakers:Array=[];var endframe:=-1;var frames:=0
	var send_every:=maxi(1,roundi(.35*60.0))
	for i in range(60*45):
		var left:=STEP
		while left>.000001:
			var step:=minf(left,Crowd.MAX_STEP);c.simulate(step,[]);left-=step
		var states:=c.snapshots();c._render_local_roster(false)
		for n:int in who:
			var r=c.actors[n];r.pose_interval=0.;r._process(STEP)
		sample_pair(c,who,i,STEP)
		digest(states_hash,states)
		if int(a.life.chat_turn)>turn:
			turn=int(a.life.chat_turn);speakers.append(who[0] if turn%2==1 else who[1])
		if i%send_every==0:digest(crew_hash,[c.profiles,c.checkpoint_data(),g.economy.balance,turn])
		for n:int in who:
			var peer:int=who[1] if n==who[0] else who[0]
			if captured.has(n) or not obs.has(n) or not draw_eyes.has(n):continue
			if float(obs[n].quiet)>1.15 and float(c.actors[peer].social_state.get("speech_left",0.))>0.:
				captured[n]=i
				await actual_shot(g,who,"listener-%d"%n,n,i,false)
				if not captured.has("wide"):
					captured["wide"]=i;await actual_shot(g,who,"wide",n,i,true)
		if turn==6 and a.social_target==-1 and b.social_target==-1 and endframe<0:
			endframe=i;a.timer=10000.;b.timer=10000.
		frames=i+1
		if endframe>=0 and i-endframe>=120:break
	ck(endframe>=0 and speakers==[0,7,0,7,0,7],"Six genuine turns and reciprocal release")
	ck(captured.has(0) and captured.has(7) and captured.has("wide") and shot_rows.size()==3,"Exactly two settled listeners and one wide actual scene")
	for k in ["quiet0","quiet1"]:
		var ar:Array=metrics.get(k,[])
		ck(ar.size()>=120,"Actual settled gaze metric")
		if after:ck(percentile(ar,.5)<6. and percentile(ar,.9)<10.,"Actual reciprocal gaze improvement")
	var receipt:Dictionary={"passed":errors==0,"checks":checks,"errors":errors,"variant":variant,"source_sha":OS.get_environment("DVOR_NPC_VISUAL_SOURCE_SHA"),"qa_sha":OS.get_environment("GITHUB_SHA"),"native":not logic_only,"logic_only":logic_only,"os":OS.get_name(),"engine":Engine.get_version_info().string,"renderer":"not_rendered" if logic_only else RenderingServer.get_current_rendering_method(),"driver":"none" if logic_only else RenderingServer.get_current_rendering_driver_name(),"adapter":"" if logic_only else RenderingServer.get_video_adapter_name(),"display":DisplayServer.get_name(),"audio":"Dummy per-process","no_focus":false if logic_only else root.get_flag(Window.FLAG_NO_FOCUS),"hz":60,"frames":frames,"speakers":speakers,"release_frame":endframe,"authority":crew_hash.finish().hex_encode(),"states":states_hash.finish().hex_encode(),"nonhead":limb_hash.finish().hex_encode(),"shots":shot_rows}
	var f:=FileAccess.open(out.path_join("receipt.json"),FileAccess.WRITE)
	if f==null:printerr("Missing actual receipt");quit(1);return
	f.store_string(JSON.stringify(receipt,"\t",true,true));f.close()
	print("NPC_NATIVE_RESULT ",variant," ",checks," checks, errors=",errors,", shots=",shot_rows.size(),", logic_only=",logic_only)
	g.free();quit(1 if errors else 0)
