extends SceneTree
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const Shape=preload("res://anatomical_physique.gd")
const Composition=preload("res://body_composition.gd")
var game:Node;var checks:=0;var bad:=0
var captures:=""
func configure_capture():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--png="):captures=a.trim_prefix("--png=")
	if not captures.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(captures)
		print("NATIVE ",DisplayServer.get_name()," ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
func snap(tag:String):
	if captures.is_empty():return
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image();var sz:=root.size
	# The captured native canvas excludes letterbox margins on the 800x600 display.
	var expected:=Vector2i(sz.x,roundi(sz.x*9./16.))
	var key:="%s-window%dx%d-canvas%dx%d.png"%[tag,sz.x,sz.y,im.get_width(),im.get_height()]
	ck(not im.is_empty() and im.get_size() in [sz,expected] and im.save_png(captures.path_join(key))==OK,"native image "+key)
func _initialize():call_deferred("go")
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func frames(n:=4):
	for i in n:await process_frame
func key(k:Key,on:bool):
	var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key):key(k,true);key(k,false)
func step(n:int):
	for i in n:game._physics_process(1./60.)
func go():
	configure_capture()
	# Startup may reject a name or save before the session ever enters the tree.
	# Constructing and freeing that candidate must not strand unattached UI controls.
	var career_type=load("res://game.gd");var orphan_count:=Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in 5:var unopened=career_type.new();unopened.free()
	ck(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)==orphan_count,"five unentered careers leave zero new orphans")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var app:=Startup.new();var d:="user://dashboard-"+str(Time.get_ticks_usec());app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await frames();await app.start_slot(0,"Дворовой атлет");game=app.game;game.set_process(false);game.set_physics_process(false);var board=game.status_board
	ck(game.session_ready and not board.visible,"new real session")
	for size in [Vector2i(800,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=size;await frames()
		for idx in [1,0,2]:
			game.hud_text_index=idx;game.apply_hud_text_scale();var before:Dictionary=game.physique.duplicate(true);var cash:int=game.economy.balance;tap(KEY_TAB);await frames(6)
			ck(board.is_visible_in_tree() and board.muscles.visible,"physical Tab opens muscles "+str(size));var temp:Dictionary=Composition.describe(game.height_cm,game.growth,game.physique)
			ck(board.summary.text.contains(str(game.height_cm)+" см") and board.summary.text.contains("%.1f кг"%game.body_mass()) and board.summary.text.contains("%.1f%%"%temp.fat_percent) and board.summary.text.contains(str(roundi(game.nutrition.kcal))+" ккал"),"live physique and nutrition")
			for i in 8:
				var label:Label=board.muscle_names[i];var rect:Rect2=board.scroll.get_global_rect();var px:=root.get_stretch_transform().get_scale().y
				ck(rect.grow(2).encloses(label.get_global_rect()) and label.text==Shape.REGION_NAMES[i] and label.get_line_count()==1 and label.get_theme_font_size("font_size")*px>=14.,"visible region: "+label.text+" "+str(size)+" "+str(idx));ck(board.muscle_values[i].text=="%.1f%%"%(100.*float(temp.regions[i])/game.Balance.MAX_GROWTH),"actual development")
			var px2:=root.get_stretch_transform().get_scale().y;var clip:Rect2=board.scroll.get_global_rect().grow(2);var regions:Dictionary={}
			for i in 8:
				var icon:TextureRect=board.region_icons[i];var texture:=icon.texture as AtlasTexture
				ck(icon.is_visible_in_tree() and clip.encloses(icon.get_global_rect()) and texture!=null and not regions.has(texture.region.position),"actual distinct generated muscle icon "+Shape.REGION_NAMES[i]);regions[texture.region.position]=true
				ck(absf(board.bars[i].value-100.*float(temp.regions[i])/game.Balance.MAX_GROWTH)<.001 and clip.encloses(board.bars[i].get_global_rect()),"real muscle bar value and view")
			var wide:bool=board.size.x*px2>=1000. and board.size.y*px2>=550.
			ck(board.art_column.visible==wide and board.metric_strip.visible==wide and board.summary.visible!=wide,"real responsive artist/data composition")
			ck(board.get_global_rect().grow(2).encloses(board.panel.get_global_rect()),"full actual dashboard within canvas")
			if wide:ck(board.art_caption.text.contains("не текущая внешность") and board.art_column.get_global_rect().grow(2).encloses(board.art_caption.get_global_rect()),"honest generated portrait caption fits")
			await snap("muscles-%d"%roundi(100.*game.PCSettings.HUD_TEXT[idx]));board.tabs.get_child(1).pressed.emit();await frames();await snap("function-%d"%roundi(100.*game.PCSettings.HUD_TEXT[idx]));ck(board.grip.text.contains("%.1f"%game.grip_strength) and board.grip.text.contains("%.1f"%game.explosive_power),"actual grip and burst")
			for i in 6:
				ck(board.cells[i][1].text=="%.1f"%game.strength[i] and board.cells[i][2].text=="%.1f"%game.endurance[i] and board.cells[i][4].text=="%.2f"%game.last_load[i],"strength, endurance and last work")
				ck(board.scroll.get_global_rect().grow(2).encloses(board.cells[i][4].get_global_rect()),"last column fits "+str(size)+" "+str(idx)+" "+str(i))
			tap(KEY_ESCAPE);ck(not board.visible and before==game.physique and cash==game.economy.balance,"close without career mutations")
	var mat:Vector3=Stations.FLOOR_POINTS[1];game.walk_pos=mat;game.athlete.position=mat;game.refresh_hud();key(KEY_F,true);step(1);key(KEY_F,false);step(120);ck(game.mounted and not game.active,"real floor mount")
	tap(KEY_TAB);ck(board.visible,"opens during exercise selection");tap(KEY_TAB);key(KEY_SPACE,true);step(7);ck(game.active and not game.failed,"real active push-up")
	tap(KEY_TAB);ck(board.visible and game.active and board.activity.text.contains("продолжается"),"live set preserved on Tab")
	for i in 300:
		if game.reached_top or game.failed:break
		step(1)
	key(KEY_SPACE,false)
	for i in 300:
		if game.reps>0 or game.failed:break
		step(1)
	ck(game.reps==1 and not game.failed and board.visible,"real rep completes during non-pausing dashboard");tap(KEY_TAB);game.finish_set();tap(KEY_TAB);board.tabs.get_child(1).pressed.emit();board.refresh();var nonzero:=false
	for i in 6:
		ck(board.cells[i][4].text=="%.2f"%game.last_load[i],"exact post-set load");nonzero=nonzero or game.last_load[i]>0.
	ck(nonzero,"completed push-up yielded real work");tap(KEY_ESCAPE);game.save_game();app.end_game();await frames();await app.start_slot(0);game=app.game;tap(KEY_TAB);ck(game.session_ready and game.status_board.visible and game.status_board.title.text.contains("Дворовой атлет"),"continued saved career opens via Tab")
	app.queue_free();await frames();print("EDITORIAL DASHBOARD RESULT ",checks," checks, ",bad," failures");quit(1 if bad else 0)
