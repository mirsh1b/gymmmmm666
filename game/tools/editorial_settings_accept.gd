extends SceneTree
# The same script against actual before/after project code. Read only the
# shipping widgets and use actual keyboard route plus menu button pointer.
const Game=preload("res://game.gd")
const Menu=preload("res://save_menu.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
var checks:=0
var bad:=0
var side:=OS.get_environment("SETTINGS_SIDE")
var output:=OS.get_environment("SETTINGS_OUT")
var native:bool=OS.get_environment("SETTINGS_NATIVE")=="1"
var images:Array=[]
var states:Array=[]
func _initialize():call_deferred("go")
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:bad+=1;printerr("FAIL "+msg)
func settle(n:=8):
	for i in n:await process_frame
func tap(k:Key):
	for on in [true,false]:
		var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on
		Input.parse_input_event(e);Input.flush_buffered_events();await settle(1)
func click(c:Control):
	var pos:=c.get_global_rect().get_center()
	var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await settle(2)
	var hovered:=root.gui_get_hovered_control()
	ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"actual pointer reaches "+c.name)
	for on in [true,false]:
		var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=on;e.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0
		root.push_input(e,true)
	await settle()
func resize_to(wanted:Vector2i):
	if native:
		root.mode=Window.MODE_WINDOWED;root.borderless=true;root.unresizable=false;root.min_size=Vector2i.ZERO;root.max_size=Vector2i.ZERO
		root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await settle(4)
	root.size=wanted
	await settle()
	if native:
		# Windows initially includes the old title and borders during the
		# asynchronous switch to borderless. Adjust once size is observed.
		for i in 4:
			var diff:=wanted-DisplayServer.window_get_size()
			if diff==Vector2i.ZERO:break
			root.size+=diff;await settle(5);RenderingServer.force_draw(true,1./60.)
	if native:
		var actual:=DisplayServer.window_get_size()
		ck(actual.x==wanted.x and absi(actual.y-wanted.y)<=4,"native exact client "+str(wanted))
		root.size=actual;await settle()
func verify_pc(p:Control,who:String):
	var window:=p.get_viewport()
	var px:=window.get_stretch_transform().get_scale().y
	if window!=root and root.gui_embed_subwindows:px*=root.get_stretch_transform().get_scale().y
	var sc:Node=p.get_parent()
	while sc!=null and not sc is ScrollContainer:sc=sc.get_parent()
	ck(sc is ScrollContainer and sc.follow_focus,"actual "+who+" scroll follows focus")
	ck(p.fields.size()==8 and p.values==PC.load_values(),"actual settings controls and loaded data")
	var fsmin:=1000.0
	for key in p.fields:
		var b:=p.fields[key] as OptionButton
		var r:=b.get_global_rect()
		fsmin=minf(fsmin,b.get_theme_font_size("font_size")*px)
		ck(b.item_count>0 and b.focus_mode==Control.FOCUS_ALL,"actual option available "+who+" "+key)
		if side=="after":
			ck(r.position.x>=p.get_global_rect().position.x-2. and r.end.x<=p.get_global_rect().end.x+2.,"field within panel "+who+" "+key)
			ck(b.get_theme_font_size("font_size")*px>=13.,"physical font "+who+" "+key+" "+str(px))
			ck(b.get_theme_font_size("font_size")==b.get_popup().get_theme_font_size("font_size"),"matching actual popup font "+key)
	if side=="after":
		var compact:=root.get_visible_rect().size.y*root.get_stretch_transform().get_scale().y<650.
		ck(p.hero_art.texture!=null and p.hero_art.texture.resource_path.ends_with("desktop_control.webp") and p.hero_art.visible!=compact,"real artwork assigned and adapts to viewport "+who)
		ck(p.hero_readout.text.contains("%d FPS"%Engine.max_fps),"live limit shown "+who)
		if sc is ScrollContainer:ck(p.size.x<=sc.size.x+1.,"all fields are horizontally scrollable without horizontal overflow "+who)
	print("SETTINGS LAYOUT ",who," root=",root.size," viewport=",window.size," scale=",px," panel=",p.size," scroll=",sc.size if sc!=null else Vector2.ZERO," font=",fsmin)
func shot(page:String):
	if not native:return
	await settle(20);RenderingServer.force_draw(true,1./60.);await settle(2)
	var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
	var screen:=Rect2i(DisplayServer.screen_get_position(DisplayServer.window_get_current_screen()),DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()))
	ck(screen.encloses(client),"actual native client onscreen")
	var im:=root.get_texture().get_image();var source:="root framebuffer"
	if page=="main-menu":im=DisplayServer.screen_get_image_rect(client);source="actual client pixels with dialog"
	if im==null or im.is_empty() or im.get_size()!=client.size:
		im=DisplayServer.screen_get_image_rect(client);source="actual client pixels"
	if im==null or im.is_empty() or im.get_size()!=client.size:ck(false,"actual unscaled raster missing");return
	var filename:="%s-%s-%dx%d.png"%[side,page,client.size.x,client.size.y]
	var path:=output.path_join(filename)
	ck(im.save_png(path)==OK,"native saved "+filename)
	images.append({"page":page,"file":filename,"width":im.get_width(),"height":im.get_height(),"sha256":FileAccess.get_sha256(path),"source":source,"os":OS.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name()})
func go():
	if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-editorial-settings-qa"):quit(2);return
	if native and (OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	await resize_to(Vector2i(800,600))
	var initial:=PC.DEFAULTS.duplicate();initial.window=0;initial.fps=2;initial.hud_text=2;initial.volume=71
	ck(PC.save_values(initial)==OK,"isolated actual preferences")
	PC.apply_values(initial,false)
	var menu:=Menu.new();var d:="user://settings-menu-%d"%Time.get_ticks_usec();menu.store=Slots.new(d,d+"/legacy.json");root.add_child(menu);await settle()
	var b:Button
	for node:Button in menu.find_children("*","Button",true,false):
		if node.text=="Настройки ПК" and node.is_visible_in_tree():b=node;break
	ck(is_instance_valid(b),"real main-menu settings action")
	if b==null:quit(1);return
	await click(b)
	var dialog:Node=menu.settings_dialog
	ck(dialog.visible,"real main menu dialog opens")
	var p:Control
	for node:Control in dialog.find_children("*","Control",true,false):
		if node.get_script()!=null and node.get_script().resource_path=="res://desktop_settings_panel.gd":p=node;break
	ck(is_instance_valid(p),"actual shared PC panel")
	if p==null:quit(1);return
	await settle();verify_pc(p,"menu")
	if side=="after":
		var effective:=root.get_stretch_transform().get_scale().y
		var actual_frame:=dialog.find_child("PCSettingsFrame",true,false) as PanelContainer
		ck(is_instance_valid(actual_frame) and actual_frame.size.x*effective>=600.,"main menu actual dialog width is readable")
		var n:=0
		var bounds:Rect2=dialog.scroll.get_global_rect()
		for value:OptionButton in p.fields.values():
			if bounds.encloses(value.get_global_rect()):n+=1
		ck(n>=4,"at least four actual fields visible on first menu screen, found "+str(n))
	await shot("main-menu")
	if side=="after":
		await tap(KEY_ESCAPE);await settle();ck(not dialog.visible and b.has_focus(),"Esc returns to real menu settings action")
	else:dialog.hide()
	menu.queue_free();await settle()
	seed(42872);var g:=Game.new();g.save_store=Slots.new(d+"/career",d+"/career/legacy.json");g.slot_index=1;root.add_child(g);await settle(12)
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	ck(g.session_ready,"actual fresh career")
	var mass:=g.body_mass();var money:int=g.economy.balance
	g.hud_text_index=2;g.apply_hud_text_scale();await tap(KEY_F3);await settle()
	ck(g.visual_settings.visible,"actual F3 opens settings")
	var tabs:TabContainer=g.visual_settings.find_child("SettingsPages",true,false)
	ck(tabs.get_tab_count()==6,"six existing actual settings tabs")
	var sizes:Array=[Vector2i(800,600)] if native else [Vector2i(800,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]
	for wanted:Vector2i in sizes:
		await resize_to(wanted);g.visual_settings.hide();g.toggle_visual_settings();await settle()
		for pref:int in ([2] if native else [0,1,2]):
			var v:=PC.load_values();v.hud_text=pref;PC.save_values(v);g.hud_text_index=pref;g.apply_hud_text_scale();g.pc_panel.refresh()
			tabs.current_tab=0;await settle();verify_pc(g.pc_panel,"F3")
			var frame:PanelContainer=tabs.get_parent().get_parent()
			if not g.visual_settings.get_global_rect().grow(2.).encloses(frame.get_global_rect()):
				print("FRAME OVERFLOW rect=",frame.get_global_rect()," minimum=",frame.get_combined_minimum_size()," body=",tabs.get_parent().get_combined_minimum_size()," tab=",tabs.get_combined_minimum_size()," PC=",g.pc_panel.get_combined_minimum_size())
				for row in g.pc_panel.get("rows") if side=="after" else []:print("ROW OVERFLOW ",row.name," min=",row.get_combined_minimum_size()," size=",row.size)
			ck(g.visual_settings.get_global_rect().grow(2.).encloses(frame.get_global_rect()),"F3 frame in viewport")
			if side=="after":
				var actual:=root.get_visible_rect()
				var px:=root.get_stretch_transform().get_scale().y
				ck(actual.encloses(frame.get_global_rect()) and (actual.end.x-frame.get_global_rect().end.x)*px>=4.,"actual visible frame right margin "+str((actual.end.x-frame.get_global_rect().end.x)*px))
			var close:Button=tabs.get_parent().get_child(-1)
			ck(frame.get_global_rect().grow(2.).encloses(close.get_global_rect()),"close action accessible")
			ck(close.focus_mode==Control.FOCUS_ALL,"close focus")
			if side=="after":
				var physical_font:=tabs.get_theme_font_size("font_size")*root.get_stretch_transform().get_scale().y
				ck(physical_font>=13.,"actual settings tab font "+str(physical_font))
				if wanted==Vector2i(800,600) and pref==2:
					var available:Rect2=(tabs.get_child(0) as ScrollContainer).get_global_rect()
					var count:=0
					for choice:OptionButton in g.pc_panel.fields.values():
						if available.encloses(choice.get_global_rect()):count+=1
					ck(count>=4,"at least four actual compact F3 fields before scrolling, found "+str(count))
	if native:await shot("f3-screen")
	# Real OptionButton action with actual engine limiter and ConfigFile.
	var fps:=g.pc_panel.fields.fps as OptionButton
	fps.select(4);fps.item_selected.emit(4);await settle()
	ck(Engine.max_fps==300 and PC.load_values().fps==4,"real 300 cap saved through actual control")
	if side=="after":ck(g.pc_panel.hero_readout.text.contains("300 FPS"),"hero readout updates actual cap")
	fps.select(2);fps.item_selected.emit(2);await settle()
	ck(Engine.max_fps==144 and PC.load_values().fps==2,"real restored cap")
	tabs.current_tab=2;await settle()
	ck(g.quality_select.is_visible_in_tree() and g.graphics_options.has("shadows"),"actual graphics controls retained")
	if native:await shot("f3-graphics")
	for i in range(1,6):
		tabs.current_tab=i;await settle();ck(tabs.get_child(i).is_visible_in_tree() and tabs.get_child(i).follow_focus,"real tabs "+str(i))
	await tap(KEY_F3);await settle()
	ck(not g.visual_settings.visible and g.session_ready and is_equal_approx(g.body_mass(),mass) and g.economy.balance==money,"F3 closes returning to live career unchanged")
	states.append({"fps":Engine.max_fps,"saved":PC.load_values(),"mass":mass,"money":money})
	var f:=FileAccess.open(output.path_join(side+"-settings.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"bad":bad,"checks":checks,"images":images,"states":states}, "\t"));f.close()
	g.queue_free();await settle();print("EDITORIAL SETTINGS ",side,": ",checks," checks, ",bad," failures");quit(int(bad>0))
