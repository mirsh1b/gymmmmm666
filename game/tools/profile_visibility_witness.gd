extends SceneTree
var build:=""
var out:=""
var checks:=0
var fails:=0
var results:=[]
func _initialize():call_deferred("go")
func settle(n:=3):
	for i in n:await process_frame
func verify(valid:bool,what:String):
	checks+=1
	if not valid:
		fails+=1
		printerr("FAIL ",what)
func bb(n:Control)->Rect2:return n.get_global_rect()
func go():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--build="):build=arg.trim_prefix("--build=")
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	if out.is_empty() or build.is_empty():quit(2);return
	print("ENGINE ",Engine.get_version_info().string," DISPLAY ",DisplayServer.get_name()," RENDER ",RenderingServer.get_current_rendering_method()," ADAPTER ",RenderingServer.get_video_adapter_name())
	var zz=load("res://pc_desktop.gd");var Start=load("res://startup.gd");var Slots=load("res://save_slots.gd")
	if Start==null or Slots==null:quit(3);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	seed(42872);var app=Start.new();var d:="user://wrap-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await settle();await app.start_slot(0,"ТестРост");var g=app.game
	verify(is_instance_valid(g) and g.session_ready,"real solo session");g.set_process(false);g.set_physics_process(false)
	for sz:Vector2i in [Vector2i(1280,720),Vector2i(800,600),Vector2i(1920,1080)]:
		root.size=sz;await settle()
		for idx in [1,0,2]:
			var zoom:int=roundi(zz.HUD_TEXT[idx]*100.)
			g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud();await settle()
			g.open_pause_menu();await settle();verify(g.pause_profile_button.is_visible_in_tree() and not g.pause_profile_button.disabled,"actual pause action");g.pause_profile_button.pressed.emit();await settle();verify(g.character_panel.is_visible_in_tree(),"actual profile")
			var tabs=[0,1] if g.card_buttons.visible else [0]
			for tab in tabs:
				if g.card_buttons.visible:(g.card_buttons.get_child(tab) as Button).pressed.emit();await settle()
				var key:="%s-%sx%s-%d-%d"%[build,sz.x,sz.y,zoom,tab];var labels:=[];var px:float=root.get_stretch_transform().get_scale().y;var clip_rect:Rect2=bb(g.card_scroll)
				var rows:Array=[];var stats:Array=[]
				for bar in g.character_bars:
					var n:Label=bar.get_parent().get_child(0)
					if n.is_visible_in_tree():rows.append(n)
				for n in g.profile_sheets[1].find_children("*","Label",true,false):
					if n.is_visible_in_tree() and n.text in ["Сила","Выносливость"]:stats.append(n)
				verify(rows.size()==(8 if g.profile_sheets[0].visible else 0),key+" eight region names");verify(stats.size()==(2 if g.profile_sheets[1].visible else 0),key+" both numeric headings")
				for n:Label in rows+stats:
					var fs:=n.get_theme_font_size("font_size");var drawn:=n.get_theme_font("font").get_string_size(n.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
					var linecount:=n.get_line_count();var inside:=clip_rect.grow(1.).encloses(bb(n));var enough:=n.size.x+1>=drawn
					labels.append({"text":n.text,"lines":linecount,"font_px":fs*px,"width_px":n.size.x*px,"glyph_width_px":drawn*px,"visible_in_clip":inside,"label_rect":str(bb(n)),"clip_rect":str(clip_rect),"scroll_v":g.card_scroll.scroll_vertical})
					if build=="659" and sz==Vector2i(1280,720) and n.text in ["Предплечья","Выносливость"]:
						verify(linecount>1,key+" reproduces release wrap: "+n.text)
					if build!="659":
						var expected_below:bool=build=="660" and sz==Vector2i(800,600) and zoom==130 and n.text in ["Сила","Выносливость"]
						verify(linecount==1 and enough and (not inside if expected_below else inside),key+" label "+n.text+" lines "+str(linecount)+" width "+str(enough)+" clip "+str(inside));verify(fs*px>=13.,key+" actual font px "+str(fs*px))
					if n.text in ["Предплечья","Выносливость"]:print(key," ",n.text," lines=",linecount," font_px=",fs*px," glyph_width=",drawn*px," allocation=",n.size.x*px," clip=",inside)
				if DisplayServer.get_name()!="headless":
					await settle(2);await RenderingServer.frame_post_draw
					# The 16:9 root texture deliberately excludes 4:3 window letterboxing.
					# Read the actual X11 screen pixels within the real client rect instead.
					var screen:=DisplayServer.window_get_current_screen();var desktop:=DisplayServer.screen_get_image(screen)
					var box:=Rect2i(DisplayServer.window_get_position()-DisplayServer.screen_get_position(screen),DisplayServer.window_get_size())
					var im:Image=null
					if desktop!=null and box.size==sz and Rect2i(Vector2i.ZERO,desktop.get_size()).encloses(box):im=desktop.get_region(box)
					print("CAPTURE ",key," window=",box," canvas=",root.get_texture().get_size())
					verify(im!=null and not im.is_empty() and im.get_size()==sz and im.save_png(out.path_join(key+".png"))==OK,key+" full native window")
				results.append({"key":key,"rows":labels})
				if build=="candidate" and g.profile_sheets[1].visible:
					for cell:Control in g.character_stats+g.character_strength+g.character_endurance:
						g.card_scroll.ensure_control_visible(cell);await settle(1)
						verify(bb(g.card_scroll).grow(2.).encloses(bb(cell)),key+" scroll reaches value "+cell.text)
					g.card_scroll.scroll_vertical=0;await settle()
			g.close_character_menu();await settle();if g.pause_panel.visible:g.close_pause_menu();await settle()
	var f:=FileAccess.open(out.path_join(build+".json"),FileAccess.WRITE);f.store_string(JSON.stringify({"checks":checks,"failures":fails,"cases":results},"  "));f.close()
	print("PROFILE FINAL ",build," checks=",checks," failures=",fails);app.queue_free();await settle();quit(1 if fails else 0)
