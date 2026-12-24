extends SceneTree
# Native game input and pose. Only the starting location is fixed to a real, clear outdoor mat.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const PC=preload("res://pc_desktop.gd")
var bad:=0;var checks:=0;var before:=false;var dir:="";var game:Node
func _initialize()->void:call_deferred("run")
func ck(value:bool,what:String)->void:
	checks+=1
	if not value:bad+=1;push_error("FIELD INPUT: "+what)
func key(code:Key,pressed:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.keycode=code;e.pressed=pressed
	Input.parse_input_event(e);Input.flush_buffered_events()
func step(n:int)->void:
	for tick in n:game._physics_process(1./60.)
func frames(n:=4)->void:
	for f in n:await process_frame
func snap(stage:String)->void:
	var old_reps:int=game.reps;var old_height:float=game.height
	for z in [0,2]:
		game.hud_text_index=z;game.apply_hud_text_scale();game.refresh_hud();await frames()
		var shell:Rect2=game.hud_root.get_global_rect();var bottom:Rect2=game.bottom_panel.get_global_rect()
		ck(shell.grow(1).encloses(bottom) and shell.grow(1).encloses(game.hud_tools.get_global_rect()),"real HUD fits "+stage)
		ck(game.mounted and game.exercise==1 and game.effort_button.is_visible_in_tree(),"floor controls in actual HUD "+stage)
		if stage=="floor-F-preparation":
			ck(not game.active,"physical F prepares, not starts")
			if not before:ck(not game.status.visible and game.effort_button.text.contains("Начать"),"settled floor mount has no obsolete entry status")
		elif stage=="floor-space-start":ck(game.active and game.reps==0 and game.hint.visible,"Space starts and teaches before first rep")
		else:
			ck(game.active and game.reps==1,"one actual complete repetition")
			if not before:
				var help:Button=game.active_set_actions.get_node("FieldHelp")
				ck(help.is_visible_in_tree() and not game.hint.visible,"only repeated coaching collapsed")
		ck(game.reps==old_reps and is_equal_approx(game.height,old_height),"switching font does not modify exercise state")
		var f:=""+stage+"-1280x720-%d.png"%roundi(float(PC.HUD_TEXT[z])*100)
		if not dir.is_empty():
			await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image();ck(im.get_size()==Vector2i(1280,720) and im.save_png(dir.path_join(f))==OK,"native exact-size "+f)
		print("FLOOR ",("FRAME " if not dir.is_empty() else "STATE ONLY " ),f," actual=",game.exercise," active=",game.active," reps=",game.reps," relative_height=",game.height," bottom=",bottom.size*root.get_stretch_transform().get_scale())
func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--before":before=true
		if arg.begins_with("--png="):dir=arg.trim_prefix("--png=")
	if not dir.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(dir);print("RENDERING: ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	seed(42872)
	var app:=Start.new();var d:="user://field-entry-%s"%Time.get_ticks_usec()
	app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await frames()
	await app.start_slot(0,"Мария");game=app.game
	ck(is_instance_valid(game) and game.session_ready,"new playable fresh solo career")
	if not is_instance_valid(game):quit(1);return
	game.set_process(false);game.set_physics_process(false)
	var mat:Vector3=Stations.FLOOR_POINTS[1]
	game.walk_pos=mat;game.athlete.position=mat;game.refresh_hud()
	ck(game.floor_training_safe(mat) and not game.mounted,"original court's playable floor mat")
	key(KEY_F,true);step(1);key(KEY_F,false);step(120)
	ck(game.mounted and not game.active and is_equal_approx(game.mount_blend,1.0),"F reached finished mounting animation")
	await snap("floor-F-preparation")
	key(KEY_SPACE,true);step(7)
	ck(game.active and game.reps==0 and not game.failed,"physical Space starts the set")
	await snap("floor-space-start")
	for t in 300:
		if game.reached_top or game.failed:break
		step(1)
	key(KEY_SPACE,false)
	for t in 300:
		if game.reps>0 or game.failed:break
		step(1)
	await snap("floor-first-clean-rep")
	key(KEY_SPACE,false);key(KEY_F,false);app.queue_free();await frames()
	print("FLOOR INPUT ",("BEFORE " if before else "AFTER "),checks," checks, ",bad," failures");quit(1 if bad else 0)
