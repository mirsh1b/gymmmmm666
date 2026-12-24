extends "res://desktop_update.gd"
# Injected solely into a disposable Windows executable, never imported by the
# production gate. It cannot issue HTTP, launch a process, install or write saves.
signal allow_return(handoff:bool)
var destination:=""
var asked:=Vector2i.ZERO
var candidate:=false
var stats:Dictionary={}
func setup(allowed:Callable,on_quit:Callable)->void:
	can_install=allowed;quit_game=on_quit
	set_process(false);request_state="release";call_deferred("run_witness")
func check_before_launch()->bool:return await allow_return
func stop(msg:String)->void:push_error(msg);get_tree().quit(4)
func take(id:String)->bool:
	for k in 4:
		await get_tree().process_frame;await RenderingServer.frame_post_draw
	var app:=get_parent()
	var img:=get_window().get_texture().get_image()
	if img==null or img.get_size()!=asked or img.save_png(destination.path_join(id+".png"))!=OK:
		stop("Missing real Windows client framebuffer at "+str(asked));return false
	var thumb:Image=img.duplicate();thumb.resize(48,27,Image.INTERPOLATE_LANCZOS)
	var lo:=1.;var hi:=0.
	for x in 48:
		for y in 27:
			var lum:=thumb.get_pixel(x,y).get_luminance();lo=minf(lo,lum);hi=maxf(hi,lum)
	if hi-lo<.005:stop("Blank capture: "+id);return false
	stats[id]={"size":[img.get_width(),img.get_height()],"visible_main_menu":is_instance_valid(app.menu) and app.menu.visible,"scene":str(app.scene_file_path),"body":"fixture transport; production frame","range":[lo,hi]}
	return true
func run_witness()->void:
	if not OS.has_feature("windows") or OS.has_feature("editor") or DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null:stop("Exported Windows and real visible renderer required");return
	destination=OS.get_environment("CLUB_REVIEW_OUT");var sizes:=OS.get_environment("CLUB_REVIEW_SIZE").split("x")
	if sizes.size()!=2 or destination.is_empty():stop("Missing independent capture environment");return
	asked=Vector2i(int(sizes[0]),int(sizes[1]));candidate=OS.get_environment("CLUB_REVIEW_SIDE")=="candidate"
	if asked not in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(526,360)]:stop("Unrecognized proof size");return
	DirAccess.make_dir_recursive_absolute(destination);var app:=get_parent()
	var win:=get_window();win.mode=Window.MODE_WINDOWED
	win.min_size=Vector2i.ZERO;win.size=asked
	if app.scene_file_path!="res://main.tscn" or app.menu!=null or not can_install.call():stop("Wrong entry or gate ownership before decision");return
	var panel:=app.get_node_or_null("ClubDoor")
	if candidate!=(panel!=null) or (panel!=null and not panel.is_visible_in_tree()):stop("Wrong candidate presentation");return
	if not await take("01_release"):return
	request_state="manifest"
	if not await take("02_manifest"):return
	var handoff:=OS.get_environment("CLUB_REVIEW_RESULT")=="handoff"
	if handoff:
		request_state="idle";update_ready=true;launch_started=true
		if not await take("03_would_handoff"):return
		allow_return.emit(true)
		await get_tree().process_frame
		if app.menu!=null:stop("Helper handoff displayed menu");return
	else:
		request_state="idle";allow_return.emit(false)
		if not await take("03_offline_menu"):return
		if not is_instance_valid(app.menu) or not app.menu.visible:stop("Offline gate failed to reach actual menu");return
	var result:={"receipt":"simulated transport only / actual exported main.tscn, GUI+Windows platform path","sha":OS.get_environment("CLUB_REVIEW_SHA"),"screens":stats,"native_method":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"engine":Engine.get_version_info().string,"mode":"handoff, no helper process launched" if handoff else "offline, real profile menu opened"}
	var f:=FileAccess.open(destination.path_join("witness.json"),FileAccess.WRITE)
	if not f:stop("Failed to save receipt");return
	f.store_string(JSON.stringify(result,"  "));f.close();get_tree().quit(0)
