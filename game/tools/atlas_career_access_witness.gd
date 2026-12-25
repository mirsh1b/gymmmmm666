extends SceneTree
const Start = preload("res://startup.gd")
const Slots = preload("res://save_slots.gd")
const PC = preload("res://pc_desktop.gd")
var checks:=0;var bad:=0;var out:="";var source:="stable";var observations:=[]
func _initialize():call_deferred("go")
func check(ok:bool,msg:String):
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func frames(n:=4):
	for i in n:await process_frame
func go():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--png="):out=a.trim_prefix("--png=")
		if a.begins_with("--source="):source=a.trim_prefix("--source=")
	if not out.is_empty() and (DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus"):quit(2);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var app:=Start.new();var d:="user://start-qa-"+str(Time.get_ticks_usec());app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await frames(6);var m=app.menu
	for occupied in [false,true]:
		for sz in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
			root.size=sz;await frames()
			for idx in [1,0,2]:
				var has_atlas:bool="menu_text_preference" in m
				if has_atlas:m.menu_text_preference=float(PC.HUD_TEXT[idx]);m.sync_showcase_layout()
				await frames(5);var key:="%s-%s-%dx%d-%d"%[source,"saved" if occupied else "empty",sz.x,sz.y,roundi(100.*PC.HUD_TEXT[idx])];var px:=root.get_stretch_transform().get_scale().y;var clip:Rect2=m.slot_scroll.get_global_rect();var full:=0
				for c:Control in m.cards.get_children():
					if clip.grow(1.).encloses(c.get_global_rect()):full+=1
				var atlas_visible:bool=m.showcase.visible;var font:float=m.profile_count.get_theme_font_size("font_size")*px;var record:={"case":key,"slots":full,"slot_font_px":font,"atlas":atlas_visible,"pref_applied":has_atlas}
				observations.append(record);print("STARTAUDIT ",JSON.stringify(record));check(m.cards.get_child_count()==4,"real four slots");check(m.get_global_rect().grow(1.).encloses(m.landing_action.get_global_rect()),"create/continue reachable")
				if has_atlas:
					check(font>=14.5,"readable selected count "+key)
					if not occupied:check(full==4,"all new slots visible "+key)
				if has_atlas:
					for c:Control in m.cards.get_children():
						var button:Button=null
						for b:Button in c.find_children("*","Button",true,false):
							if b.text in ["Создать","Продолжить"]:button=b;break
						check(button!=null,"each actual slot has non-destructive entry")
						if button!=null:
							button.grab_focus();m.slot_scroll.ensure_control_visible(button);await frames(2);var visible_region:Rect2=m.slot_scroll.get_global_rect()
							check(button.has_focus() and visible_region.grow(2.).encloses(button.get_global_rect()),"scroll/keyboard reaches slot entry "+key)
					m.slot_scroll.scroll_vertical=0;await frames()
				var empty_id:int=1 if occupied else 0;m.select_slot(empty_id);await frames(5);var n=m.nickname_dialog;check(n.visible and n.input.has_focus(),"actual create form and keyboard focus "+key);check(n.ok.disabled,"blank nickname refused");n.input.text="А";n.input.text_changed.emit("А");check(n.ok.disabled,"short nickname refused");n.input.text="Новый спортсмен";n.input.text_changed.emit(n.input.text);check(not n.ok.disabled,"valid nickname accepted");
				var r:Rect2=n.panel.get_global_rect();var view:Rect2=n.get_global_rect();var regfont:float=n.input.get_theme_font_size("font_size")*px;print("REGAUDIT ",key," font ",regfont," panel ",r.size*px," fits ",view.grow(1.).encloses(r));check(view.grow(1.).encloses(r) and r.grow(1.).encloses(n.input.get_global_rect()) and r.grow(1.).encloses(n.ok.get_global_rect()) and r.grow(1.).encloses(n.cancel.get_global_rect()),"full registration panel "+key)
				n.cancel.pressed.emit();await frames();check(not n.visible and m.store.occupied(empty_id)==false,"cancel does not create")
		if not occupied:
			m.select_slot(0);await frames();var n=m.nickname_dialog;n.input.text="Атлет проверка";n.input.text_changed.emit(n.input.text);n.ok.pressed.emit()
			for i in 200:
				await process_frame
				if is_instance_valid(app.game) and app.game.session_ready:break
			check(is_instance_valid(app.game) and app.game.session_ready and app.game.nickname=="Атлет проверка","career genuinely confirmed");if not is_instance_valid(app.game):quit(1);return
			app.game.save_game();app.end_game();await frames(8);check(m.store.occupied(0),"actual registered career persists")
	app.queue_free();await frames();print("STARTAUDIT RESULT ",checks," checks ",bad," failures");quit(1 if bad else 0)
