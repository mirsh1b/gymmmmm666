extends "res://desktop_update.gd"
# Injected solely into a disposable Windows executable, never imported by the
# production gate. It cannot issue HTTP, launch a process, install or write saves.
var helper_requests:=0
var destination:=""
var asked:=Vector2i.ZERO
var candidate:=false
var stats:Dictionary={}
func setup(allowed:Callable,on_quit:Callable)->void:
	can_install=allowed;quit_game=on_quit
	set_process(false);request_state="release";call_deferred("run_witness")
# Do not override check_before_launch(): startup must yield on the real shipped gate.
# The terminal side effect is isolated; neither HTTP nor a helper process may run.
func install_update()->void:
	if not can_install.is_valid() or not can_install.call() or not update_ready:
		stop("Unexpected helper request");return
	helper_requests+=1
	install_started=true;launch_started=true
func stop(msg:String)->void:
	push_error("CLUB_PROBE_FAIL: "+msg)
	get_tree().quit(4)
func take(id:String)->bool:
	for k in 4:
		await get_tree().process_frame;await RenderingServer.frame_post_draw
	var app:=get_parent()
	var panel:=app.get_node_or_null("ClubDoor")
	if id=="03_offline_menu":
		if is_instance_valid(panel) or not is_instance_valid(app.menu) or not app.menu.visible:
			stop("Offline frame is not the profile menu");return false
	elif is_instance_valid(app.menu):
		stop("Menu appeared before update decision");return false
	elif candidate:
		var expected:Dictionary={"01_release":"Проверяем версию игры","02_manifest":"Сверяем список файлов","03_would_handoff":"Открываем обновлятор"}
		if not is_instance_valid(panel) or not panel.is_visible_in_tree() or panel.last_layout.get("status","")!=expected.get(id,""):
			stop("Door not drawn with the expected live phase: "+id);return false
	var img:=get_window().get_texture().get_image()
	if img==null or img.is_empty():
		stop("Empty frame "+id);return false
	var win:=get_window()
	var pixels:=img.get_size()
	print("CLUB_PROBE_FRAME ", id, " requested=",asked," win=",win.size," render=",pixels)
	if win.size!=asked:
		stop("Native client size mismatch: "+str(win.size)+" expected "+str(asked));return false
	# 'keep' may make a letterboxed render surface smaller than the Windows
	# client. Save it verbatim, then verify the exact dimensions separately.
	var fit_x:=absf(pixels.y-asked.x*9.0/16.0)<=1.0 and pixels.x==asked.x and pixels.y<=asked.y
	var fit_y:=absf(pixels.x-asked.y*16.0/9.0)<=1.0 and pixels.y==asked.y and pixels.x<=asked.x
	if pixels!=asked and not fit_x and not fit_y:
		stop("Unexplained render extent "+str(pixels)+" inside "+str(asked));return false
	var error:=img.save_png(destination.path_join(id+".png"))
	if error!=OK:
		stop("PNG write "+error_string(error));return false
	var thumb:Image=img.duplicate();thumb.resize(48,27,Image.INTERPOLATE_LANCZOS)
	var lo:=1.;var hi:=0.
	for x in 48:
		for y in 27:
			var lum:=thumb.get_pixel(x,y).get_luminance();lo=minf(lo,lum);hi=maxf(hi,lum)
	if hi-lo<.005:stop("Blank capture: "+id);return false
	stats[id]={"client":[win.size.x,win.size.y],"size":[img.get_width(),img.get_height()],"visible_main_menu":is_instance_valid(app.menu) and app.menu.visible,"scene":str(app.scene_file_path),"body":"fixture transport; production frame","range":[lo,hi]}
	return true
func run_witness()->void:
	if not OS.has_feature("windows") or OS.has_feature("editor") or DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null:stop("Exported Windows and real visible renderer required");return
	destination=OS.get_environment("CLUB_REVIEW_OUT");var sizes:=OS.get_environment("CLUB_REVIEW_SIZE").split("x")
	if sizes.size()!=2 or destination.is_empty():stop("Missing independent capture environment");return
	asked=Vector2i(int(sizes[0]),int(sizes[1]));candidate=OS.get_environment("CLUB_REVIEW_SIDE")=="candidate"
	if asked not in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(526,360)]:stop("Unrecognized proof size");return
	destination=destination.replace("\\","/")
	var made:=DirAccess.make_dir_recursive_absolute(destination)
	if made!=OK:stop("Artifact directory: "+error_string(made));return
	print("CLUB_PROBE_START ", OS.get_environment("CLUB_REVIEW_SIZE"), " ", OS.get_environment("CLUB_REVIEW_RESULT"), " ",RenderingServer.get_current_rendering_method())
	var app:=get_parent()
	var win:=get_window();win.mode=Window.MODE_WINDOWED
	# Unmodified production cold capture precedes this deterministic gate pass.
	# Decorations on hosted machines can otherwise cap a 720p client at 718px.
	win.borderless=true;win.unresizable=false
	win.min_size=Vector2i.ZERO;win.max_size=Vector2i.ZERO
	win.position=Vector2i.ZERO
	var screen:=DisplayServer.screen_get_size(win.current_screen)
	if screen==asked:
		win.mode=Window.MODE_EXCLUSIVE_FULLSCREEN
	else:
		var outer_request:=asked
		for attempt in 5:
			win.size=outer_request
			for _i in 5:
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			var residual:=asked-win.size
			print("CLUB_PROBE_WINDOW ",attempt," set=",outer_request," actual=",win.size," remaining=",residual)
			if residual==Vector2i.ZERO:break
			# Window chrome on this runner consumed two vertical pixels in
			# every non-fullscreen case. Correct from observed geometry only.
			# Refuse an unavailable physical mode rather than stretching pixels.
			if absi(residual.x)>32 or absi(residual.y)>32:break
			outer_request+=residual
	for _i in 4:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	if app.scene_file_path!="res://main.tscn" or app.menu!=null or not can_install.call():stop("Wrong entry or gate ownership before decision");return
	var panel:=app.get_node_or_null("ClubDoor")
	if candidate!=(panel!=null) or (panel!=null and not panel.is_visible_in_tree()):stop("Wrong candidate presentation");return
	if not await take("01_release"):return
	request_state="manifest"
	if not await take("02_manifest"):return
	var handoff:=OS.get_environment("CLUB_REVIEW_RESULT")=="handoff"
	if handoff:
		update_ready=true;request_state="idle"
		for _i in 120:
			await get_tree().process_frame
			if launch_started:break
		if helper_requests!=1 or not launch_started:stop("Real gate did not request exactly one helper");return
		if not await take("03_would_handoff"):return
		await get_tree().process_frame
		if app.menu!=null:stop("Helper handoff displayed menu");return
	else:
		# Production transport-failure callback clears request_state. The
		# inherited gate returns false and the actual startup builds SaveMenu.
		checked(HTTPRequest.RESULT_CANT_CONNECT,0,PackedStringArray(),PackedByteArray())
		for _i in 120:
			await get_tree().process_frame
			if is_instance_valid(app.menu):break
		if helper_requests!=0:stop("Offline gate requested helper");return
		if not await take("03_offline_menu"):return
		if not is_instance_valid(app.menu) or not app.menu.visible:stop("Offline gate failed to reach actual menu");return
	var result:={"receipt":"simulated transport only / actual exported main.tscn, GUI+Windows platform path","sha":OS.get_environment("CLUB_REVIEW_SHA"),"screens":stats,"helper_requests":helper_requests,"inherited_gate":true,"native_method":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,"mode":"handoff, no helper process launched" if handoff else "offline, real profile menu opened"}
	var f:=FileAccess.open(destination.path_join("witness.json"),FileAccess.WRITE)
	if not f:stop("Receipt write: "+error_string(FileAccess.get_open_error()));return
	f.store_string(JSON.stringify(result,"  "));f.close();print("CLUB_PROBE_PASS ",result.mode);get_tree().quit(0)
