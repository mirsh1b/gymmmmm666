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
	print("SCENE_NPC ",stage," ",("BEFORE" if old else "AFTER")," ",wh," ",PC.HUD_TEXT[idx]," PANEL ",r.size*px," FONT ",f)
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
			var card=g.npc_info;var row:Dictionary={}
			# Wait the actual roster into active LOD. Pick the first real visible resident whoever it is, not a hardcoded invisible ID.
			for tick in 8:g.npc_crowd.step(1./30.,[])
			for resident in g.npc_crowd.actors.size():
				var candidate:Dictionary=g.npc_crowd.conversation_data(resident)
				if candidate.has("profile"):row=candidate;break
			check(not row.is_empty(),"actual active resident, not synthetic identity")
			if row.is_empty():printerr("NO_VISIBLE_RESIDENT ",g.npc_crowd.actors.size()," profiles=",g.npc_crowd.profiles.size());quit(2);return
			card.render(row,false);g.contact_panel.show();await settle();card.detail_button.button_pressed=true;card.detail_kind.select(0);card.show_detail_kind(0);await settle()
			var fully:=0
			for c in card.region_labels:
				if card.detail_scroll.get_global_rect().grow(1).encloses(c.get_global_rect()) and card.detail_scroll.get_global_rect().grow(1).encloses(c.get_parent().get_child(0).get_global_rect()) and c.get_line_count()==1:fully+=1
			var px:=root.get_stretch_transform().get_scale().y;print("NPC REGIONS ",wh," ",idx," ",fully,"/8 area ",roundi(card.size.x*card.size.y*px*px))
			if not old:check(fully==8,"all eight complete at once "+str(wh)+" "+str(idx)+" "+str(fully))
			await record("resident",g.hud_root,card,card.heading,card.detail_button)
			check(card.region_labels.size()==8 and card.region_labels[0].text.ends_with("%"),"real eight regions")
			card.hide();g.contact_panel.hide();await settle()
	check(before_save==g.physique and before_coins==g.economy.balance and g.session_ready,"no career/live-state mutation")
	if not old:
		# As on a slot change, detach the scene with an outstanding deferred layout.
		var card=g.npc_info
		card.fit_height.call_deferred()
		root.remove_child(app)
		check(not card.is_inside_tree() and card.get_parent_control()!=null,"detached nested HUD retains its parent control")
		await settle(2)
	app.queue_free();await settle();print("SCENE_NPC RESULT ",("BEFORE" if old else "AFTER")," ",k," checks, ",bad," failures");quit(1 if bad else 0)
