extends SceneTree
# Matched fixture using the native game HUD: one credited pull-up, unchanged simulated metrics.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
var checks:=0
var bad:=0
func ck(v:bool,n:String)->void:
	checks+=1
	if not v:bad+=1;push_error(n)
func _initialize()->void:call_deferred("run")
func frames()->void:
	for i in 4:await process_frame
func run()->void:
	var before:=false;var dir:=""
	for arg in OS.get_cmdline_user_args():
		if arg=="--before":before=true
		if arg.begins_with("--png="):dir=arg.trim_prefix("--png=")
	if not dir.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(dir)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	var g:Node=Game.new();var d:="user://compact_field_%s"%Time.get_ticks_usec()
	g.save_store=Slots.new(d,d+"/unused.json");g.slot_index=1
	root.add_child(g);await frames();g.set_process(false);g.set_physics_process(false)
	g.station_id=0;g.station=0;g.exercise=0;g.grip=0;g.mounted=true;g.active=true;g.mass=0.;g.reps=3;g.last_ascent_time=.82
	g.mount_blend=1.;g.grip_fatigue=33.;g.grip_strength=1.119*float(g.grip_load())/(1.-.0075*33.);g.message="WASD / левый стик — идти относительно камеры  ·  Shift — бег  ·  F2 — осмотр"
	for wh in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=wh;await frames()
		for zoom in [1,0,2]:
			g.hud_text_index=zoom;g.apply_hud_text_scale();g.refresh_hud();await frames()
			var px:float=root.get_stretch_transform().get_scale().y
			var br:Rect2=g.bottom_panel.get_global_rect()
			var top:Rect2=g.hud_tools.get_global_rect()
			var aw:float=root.get_visible_rect().get_area()
			var font:float=g.motion_label.get_theme_font_size("font_size")*px
			ck(g.hud_root.get_global_rect().grow(1).encloses(br) and g.hud_root.get_global_rect().grow(1).encloses(top),"panels within screen")
			ck(g.motion_label.is_visible_in_tree() and g.motion_label.text.contains("11%") and is_equal_approx(g.fatigue_meter.value,33.),"real warning and actual fatigue distinct")
			for b in [g.effort_button,g.finish_attempt,g.set_plan_panel.latch]:
				ck(b.is_visible_in_tree() and br.grow(1).encloses(b.get_global_rect()),"pointer targets contained")
			if not before:
				ck(not g.status.visible and not g.hint.visible,"stale walking text and repeated tutorial not covering training")
				ck(font>=13.0,"readable live margin")
				var help:Button=g.active_set_actions.get_node("FieldHelp")
				ck(help.focus_mode==Control.FOCUS_ALL and br.grow(1).encloses(help.get_global_rect()),"focusable help")
				help.button_pressed=true;await frames();ck(g.hint.visible and g.hint.text.contains("Пробел"),"full text accessible without hover")
				help.button_pressed=false;await frames()
			print("FIELD ",("B" if before else "A")," ",wh," ",Game.PCSettings.HUD_TEXT[zoom]," W/H ",br.size*px," TOP ",top.size*px," PANELS % ",100*(br.get_area()+top.get_area())/aw," MARGIN_FONT ",font)
			if not dir.is_empty() and wh.x!=1920 and zoom==2:
				await RenderingServer.frame_post_draw;var im:=root.get_texture().get_image();ck(im.save_png(dir.path_join("field-%dx%d.png"%[wh.x,wh.y]))==OK,"native frame")
	if not before:
		g.message="Хват сорвался";g.failed=true;g.refresh_hud();ck(g.status.visible and g.status.text==g.message,"failure stays visible")
		g.failed=false;g.reps=0;g.refresh_hud();ck(g.hint.visible,"first move still taught")
		g.reps=3;g.control_cooldown=.3;g.refresh_hud();ck(g.recovery_label.visible,"cooldown retained")
		g.exercise=9;g.refresh_hud();ck(g.hint.visible,"hold instructions not hidden")
	g.queue_free();await frames();print("COMPACT FIELD ",checks," checks, ",bad," failures");quit(1 if bad else 0)
