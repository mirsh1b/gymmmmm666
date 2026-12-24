extends SceneTree
# Drive the actual save menu and registration sheet, with a temporary save location.
const Menu=preload("res://save_menu.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
var bad:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(value:bool,what:String)->void:
	checks+=1
	if not value:bad+=1;push_error(what)
func frames()->void:
	for i in 5:await process_frame
func run()->void:
	var before:=false;var dir:=""
	for arg in OS.get_cmdline_user_args():
		if arg=="--before":before=true
		if arg.begins_with("--png="):dir=arg.trim_prefix("--png=")
	if not dir.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(dir)
		print("RENDERING: ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=.85
	var menu:=Menu.new()
	var path:="user://reg-compact-%s"%Time.get_ticks_usec()
	menu.store=Slots.new(path,path+"/empty.json");menu.host_available=false;menu.desktop_online=false
	root.add_child(menu);await frames()
	var orig:=PC.load_values()
	for wh in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=wh;await frames()
		for zoom in [1,0,2]:
			var prefs:=orig.duplicate();prefs.hud_text=zoom;PC.save_values(prefs)
			menu.select_slot(0);await frames()
			var d=menu.nickname_dialog;var px:float=root.get_stretch_transform().get_scale().y
			var rect:Rect2=d.panel.get_global_rect()
			var f:float=d.error_label.get_theme_font_size("font_size")*px
			ck(d.visible and d.input.has_focus() and d.ok.disabled,"fresh focus and validation")
			ck(d.get_global_rect().grow(1).encloses(rect),"sheet stays inside")
			for control in [d.input,d.cancel,d.ok,d.title_label,d.error_label]:
				ck(rect.grow(1).encloses(control.get_global_rect()),"contained "+str(control))
			if not before:
				ck(f>=14.4,"smallest registration font "+str(f))
				ck(d.input.size.y*px>=41 and d.ok.size.y*px>=37,"usable targets")
				ck(rect.size.x*px<=495,"compact width "+str(rect.size*px))
				ck(d.input.get_node(d.input.focus_next)==d.cancel and d.cancel.get_node(d.cancel.focus_next)==d.ok,"focus path")
			print("REG ",("B" if before else "A")," ",wh," ",PC.HUD_TEXT[zoom]," W/H ",rect.size*px," screen ",root.get_visible_rect().size*px," FONT ",f," INPUT ",d.input.size.y*px)
			d.input.text="Mary";d.validate("Mary");ck(not d.ok.disabled,"valid name")
			d.input.text="a/";d.validate("a/");ck(d.ok.disabled,"invalid name")
			if not dir.is_empty() and ((wh.x==800 and zoom in [1,2]) or (wh.x==1280 and zoom==1)):
				d.input.text="";d.validate("");await frames();await RenderingServer.frame_post_draw
				var im:=root.get_texture().get_image()
				var fn:="registration-%dx%d-%d.png"%[wh.x,wh.y,roundi(float(PC.HUD_TEXT[zoom])*100)]
				ck(not im.is_empty() and im.save_png(dir.path_join(fn))==OK,"native screenshot")
				print("PNG ",fn," framebuffer=",im.get_size()," focus=",d.input.has_focus())
			d.dismiss();await frames();ck(not d.visible,"escape path returns to slots without making a save")
	PC.save_values(orig);menu.queue_free();await frames();print("REGISTRATION ",checks," checks, ",bad," failures");quit(1 if bad else 0)
