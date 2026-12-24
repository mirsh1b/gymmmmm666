extends SceneTree
# Exercises are the six existing playable-process showcase clips, not new animations.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
var old:=false;var dir:="";var k:=0;var bad:=0
func _initialize()->void:call_deferred("go")
func settle(n:=4)->void:
	for i in n:await process_frame
func check(ok:bool,msg:String)->void:
	k+=1
	if not ok:bad+=1;printerr("FAIL "+msg)
func snap(name:String,wh:Vector2i)->void:
	if dir.is_empty():return
	await settle(12);await RenderingServer.frame_post_draw;var im:=root.get_texture().get_image()
	var actual:=im.get_size() if im!=null else Vector2i.ZERO
	var dimensional:=actual==wh or (wh==Vector2i(800,600) and actual.x==800 and actual.y>=448 and actual.y<=600)
	print("FRAME ",name," window=",wh," native_pixels=",actual)
	var ok:=im!=null and not im.is_empty() and im.save_png(dir.path_join(name+".png"))==OK
	check(ok and dimensional,"unaltered native framebuffer "+name+" "+str(actual))
func go()->void:
	for a in OS.get_cmdline_user_args():
		if a=="--before":old=true
		if a.begins_with("--png="):dir=a.trim_prefix("--png=")
	if not dir.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(dir);print("RENDERING: ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	seed(42872);var app:=Start.new();var d:="user://atlas-qa-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await settle();var m=app.menu
	for wh:Vector2i in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=wh;await settle()
		for j in [1,0,2]:
			var zoom:=roundi(100.*PC.HUD_TEXT[j])
			if not old:m.menu_text_preference=PC.HUD_TEXT[j];m.sync_showcase_layout()
			await settle(6)
			var sc:ScrollContainer=m.slot_scroll;var region:Rect2=sc.get_global_rect();var full:=0
			for c in m.cards.get_children():
				if region.grow(1.).encloses(c.get_global_rect()):full+=1
			var px:=root.get_stretch_transform().get_scale().y;var marker:=m.showcase.screen as Control
			check(m.cards.get_child_count()==4,"four real slots")
			if not old:
				check(full==4,"four fully visible slots "+str(wh)+" "+str(zoom)+" "+str(full))
				check(m.get_global_rect().grow(1).encloses(m.profile_count.get_global_rect()) and m.get_global_rect().grow(1).encloses(m.landing_action.get_global_rect()),"primary entry usable")
				check(m.profile_count.get_theme_font_size("font_size")*px>=14.5,"readable count")
			print("ATLAS ",("before" if old else "after")," ",wh," ",zoom," slots ",full,"/4 atlas ",marker.is_visible_in_tree()," preview ",marker.size*px)
			if not dir.is_empty() and ((wh.x==800 and j==2) or (wh.x==1280 and j in [1,2]) or (wh.x==1920 and j==1)):await snap("profiles-%d-%d"%[wh.x,zoom],wh)
			if not old:
				var switch_needed:=wh.x<1010
				check(m.atlas_switch.visible==switch_needed,"visible atlas or entry")
				if switch_needed:m.atlas_switch.pressed.emit();await settle()
				check(m.showcase.is_visible_in_tree() and not m.showcase.suspended and marker.size.x*px>=300 and marker.size.y*px>=135,"actual atlas usable "+str(wh))
				check(m.get_global_rect().grow(1).encloses(m.showcase.pause_button.get_global_rect()),"pause reachable "+str(wh)+" "+str(zoom))
				for n in range(6):
					var b:Button=m.showcase.clip_buttons[n];b.grab_focus();b.pressed.emit();await settle(1)
					check(b.has_focus() and m.showcase.clip_index==n and m.showcase.title_label.text==m.showcase.CLIPS[n].title,"real accessible exercise "+str(n))
				m.showcase.clip_buttons[0].pressed.emit()
				if switch_needed and j==2:await snap("atlas-800-130",wh)
				if switch_needed:m.atlas_switch.pressed.emit();await settle();check(m.shelf_profiles.visible and not m.showcase.visible and m.landing_action.has_focus(),"return to save slots")
	app.queue_free();await settle();print("ATLAS RESULT ",("before" if old else "after")," ",k," checks, ",bad," failures");quit(int(bad>0))
