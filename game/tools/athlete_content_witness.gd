extends SceneTree
# Baseline and candidate use the same scene and real UI controls. No purchase/competition entry/save exit.
const Map=preload("res://district_map.gd")
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
var old:=false;var dir:="";var k:=0;var bad:=0;var wh:Vector2i;var idx:int
func _initialize()->void:call_deferred("go")
func settle(n:=4)->void:
	for i in n:await process_frame
func check(ok:bool,msg:String)->void:
	k+=1
	if not ok:bad+=1;printerr("FAIL "+msg)
func record(stage:String,overlay:Control,panel:Control,read:Control,action:BaseButton)->void:
	await settle(5);var r:Rect2=panel.get_global_rect();var px:=root.get_stretch_transform().get_scale().y;var f:=read.get_theme_font_size("font_size")*px
	check(overlay.is_visible_in_tree() and panel.is_visible_in_tree() and action.is_visible_in_tree(),"arrived "+stage)
	check(action.focus_mode==Control.FOCUS_ALL,"focusable "+stage)
	action.grab_focus();check(action.has_focus(),"keyboard can reach "+stage)
	if not old:
		check(overlay.get_global_rect().grow(2.).encloses(r),"inside "+stage)
		check(r.grow(2.).encloses(action.get_global_rect()) and r.grow(2.).encloses(read.get_global_rect()),"content inside "+stage)
		check(f>=12.5,"readable font "+stage+" "+str(f))
	print("SCENE_ATHLETE ",stage," ",("BEFORE" if old else "AFTER")," ",wh," ",PC.HUD_TEXT[idx]," PANEL ",r.size*px," FONT ",f)
	if not dir.is_empty() and wh==Vector2i(1280,720) and idx in [1,2]:
		# UI animations complete on a real frame when running native.
		await settle(15);await RenderingServer.frame_post_draw;var im:=root.get_texture().get_image();var key:="%s-%d.png"%[stage,roundi(100.*PC.HUD_TEXT[idx])]
		check(im!=null and not im.is_empty() and im.get_size()==Vector2i(1280,720) and im.save_png(dir.path_join(key))==OK,"native "+key)
func go()->void:
	for a in OS.get_cmdline_user_args():
		if a=="--before":old=true
		if a.begins_with("--png="):dir=a.trim_prefix("--png=")
	if not dir.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(dir);print("RENDERING: ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	seed(42872);var app:=Start.new();var d:="user://modal-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await settle();await app.start_slot(0,"Мария");var g=app.game
	check(is_instance_valid(g) and g.session_ready,"real game");g.set_process(false);g.set_physics_process(false)
	var before_save:Dictionary=g.physique.duplicate(true);var before_coins:int=g.economy.balance
	for sz:Vector2i in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		wh=sz;root.size=wh;await settle()
		for j in [1,0,2]:
			idx=j;g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud();await settle()
			g.open_character_menu();await settle()
			for tab_id in [0,1]:
				g.choose_profile_sheet(tab_id);await settle()
				if not old:
					for bar in g.character_bars:
						var title:Label=bar.get_parent().get_child(0)
						check(title.get_line_count()==1,"single line "+title.text+" "+str(wh))
					var complete:=0;var viewport_rect:Rect2=g.card_scroll.get_global_rect()
					if g.profile_sheets[1].visible:
						for value in g.character_strength:
							if viewport_rect.grow(1).encloses(value.get_global_rect()):complete+=1
						print("PROFILE ROWS ",wh," ",idx," ",complete,"/",g.character_strength.size())
						if wh.x>=1280:check(complete==g.character_strength.size(),"all six strength rows visible "+str(wh)+" "+str(idx)+" "+str(complete))
					for label in g.profile_sheets[1].find_children("*","Label",true,false):
						if label.text=="Выносливость":check(label.get_line_count()==1,"endurance heading stays in one piece")
				await record("muscles" if tab_id==0 else "stats",g.character_panel,g.card_shell,g.character_summary,g.character_summary.get_parent().get_child(-1))
			check(g.character_values.size()==8 and g.character_stats[1].text=="%.1f кг"%g.body_mass(),"real eight regions/actual mass")
			g.close_character_menu();await settle()
	check(before_save==g.physique and before_coins==g.economy.balance and g.session_ready,"no career/live-state mutation")
	app.queue_free();await settle();print("SCENE_ATHLETE RESULT ",("BEFORE" if old else "AFTER")," ",k," checks, ",bad," failures");quit(1 if bad else 0)
