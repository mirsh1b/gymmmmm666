extends SceneTree
# Baseline and candidate use the same new career and the real pause/settings buttons; no gameplay, save, graphics or network values changed.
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
	print("MODAL ",stage," ",("BEFORE" if old else "AFTER")," ",wh," ",PC.HUD_TEXT[idx]," PANEL ",r.size*px," FONT ",f)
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
			g.open_pause_menu();await settle()
			var frame:Control=g.pause_actions.get_parent().get_parent();await record("pause",g.pause_panel,frame,g.pause_resume,g.pause_journal_button)
			var settings:Button;var exit_choice:Button
			for b:Button in g.pause_actions.find_children("*","Button",true,false):
				if b.text=="Настройки":settings=b
				if b.text=="Выбрать персонажа":exit_choice=b
			check(settings!=null and exit_choice!=null,"real action labels")
			settings.pressed.emit();await settle();var tabs:TabContainer=g.visual_settings.find_child("SettingsPages",true,false)
			check(tabs.get_tab_count()>=3,"settings tabs");tabs.current_tab=tabs.get_tab_count()-1
			var btn:Button=tabs.get_parent().get_child(-1);var sc:ScrollContainer=tabs.get_child(tabs.current_tab)
			check(sc.follow_focus,"actual tab follows keyboard focus");await record("settings",g.visual_settings,tabs.get_parent().get_parent(),btn,btn)
			btn.pressed.emit();await settle();check(g.pause_panel.visible,"settings returns to pause")
			exit_choice.pressed.emit();await settle();check(g.pause_confirmation.visible and not g.pause_actions.visible,"switching characters asks before exiting")
			await record("cancel-exit",g.pause_panel,frame,g.pause_exit_text,g.pause_cancel_exit)
			g.pause_cancel_exit.pressed.emit();await settle();check(g.pause_actions.visible and not g.pause_confirmation.visible,"cancel preserves career")
			g.pause_resume.pressed.emit();await settle();check(not g.pause_panel.visible and not g.pause_settings_return,"resume game")
	check(before_save==g.physique and before_coins==g.economy.balance and g.session_ready,"no career/live-state mutation")
	app.queue_free();await settle();print("MODAL RESULT ",("BEFORE" if old else "AFTER")," ",k," checks, ",bad," failures");quit(1 if bad else 0)
