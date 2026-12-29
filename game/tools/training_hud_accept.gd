extends SceneTree
# Isolated presentation witness for the release and the candidate. A and B use identical states and viewport.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
var base:=false
var output:=""
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(msg)
func frames(n:=3)->void:
	for i in n:await process_frame
func snap(name:String)->void:
	if output.is_empty():return
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	ck(pic!=null and not pic.is_empty() and pic.save_png(output.path_join(name+".png"))==OK,"Authentic Vulkan frame "+name)
func set_ratio(g:Node,ratio:float)->void:
	g.grip_fatigue=33.
	g.grip_strength=ratio*float(g.grip_load())/(1.-.0075*33.)
	g.refresh_hud()
func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--before":base=true
		if arg.begins_with("--png="):output=arg.trim_prefix("--png=")
	if not output.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
			push_error("A real Forward+ display is required for photographs");quit(2);return
		DirAccess.make_dir_recursive_absolute(output)
		print("RENDERING: ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	seed(1988)
	var dir:="user://training_hud_fixture_%d"%Time.get_ticks_usec()
	var g:Node=Game.new();g.save_store=Slots.new(dir,dir.path_join("legacy.json"));g.slot_index=1
	root.add_child(g);await frames(8);g.set_physics_process(false);g.set_process(false)
	var Mark=preload("res://station_layout.gd")
	g.station_id=0;g.station=0;g.exercise=0;g.mounted=true;g.active=true;g.mass=0.;g.reps=3;g.last_ascent_time=.82
	g.walk_pos=Mark.center(0);g.athlete.position=g.walk_pos
	for win in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=win;await frames()
		for zoom in range(3):
			g.hud_text_index=zoom;g.apply_hud_text_scale();set_ratio(g,1.119);await frames()
			for l in [g.fatigue_title,g.reserve_title,g.motion_label]:
				ck(l.is_visible_in_tree() and l.size.x>0 and l.size.y>0,"visible metric "+l.name)
				if not base:
					ck(l.get_visible_line_count()>=l.get_line_count(),"all lines visible: %s %s %.0f"%[l.name,win,zoom])
					var rr:Rect2=l.get_global_rect()
					ck(g.hud_root.get_global_rect().grow(1.0).encloses(rr),"metric within HUD: %s %s"%[l.name,win])
			# The old release exposed grip fatigue in place of muscle fatigue.
			# New HUD must retain both actual controller values independently.
			if "grip_fatigue_meter" in g:
				var hand_meter:ProgressBar=g.get("grip_fatigue_meter")
				var hand_caption:Label=g.get("grip_fatigue_title")
				ck(is_instance_valid(hand_meter) and is_instance_valid(hand_caption) and hand_meter.is_visible_in_tree() and hand_caption.is_visible_in_tree(),"independent actual grip cell is visible")
				ck(is_equal_approx(g.fatigue_meter.value,float(g.fatigue.max())) and is_equal_approx(hand_meter.value,33.),"muscle and exact 33 grip fatigue remain independent")
				ck(hand_caption.get_visible_line_count()>=hand_caption.get_line_count() and g.hud_root.get_global_rect().grow(1.0).encloses(hand_caption.get_global_rect()),"every line of new grip caption visible in actual HUD")
			else:ck(is_equal_approx(g.fatigue_meter.value,33.),"old release spent grip remains exactly 33")
			if not base:
				ck(g.motion_label.text.contains("на грани") and g.motion_label.text.contains("11%"),"11.9% is not presented as a safe twelve")
				ck(g.motion_label.get_global_rect().end.y<=g.fatigue_strip.get_global_rect().position.y+1,"situation precedes fatigue and power")
			if zoom==2 and win.x!=1920:await snap("grip-%dx%d"%[win.x,win.y])
	for v in [.94,.999,1.0,1.001,1.119,1.12,1.53]:
		set_ratio(g,v);await frames(1)
		var m:=str(g.motion_label.text)
		if not base:
			ck(m.contains("не держит") if v<1.0 else (m.contains("на грани") if v<1.12 else m.contains("держит") and not m.contains("грани")),"threshold %.3f => %s"%[v,m])
		print("GRIP ",v," / 33%: ",m)
	g.station_id=1;g.station=5;g.exercise=5;g.active=true;g.mass=10.;g.reps=3;g.refresh_hud()
	print("IN-SET PLUS DISABLED ",g.plus.disabled)
	ck(g.plus.disabled!=base,"No accidental end of ordinary weighted dip set when using the plus button")
	g.station_id=2;g.station=6;g.exercise=6;g.active=false;g.failed=false;g.bench_stack=[];g.mass=20.;g.refresh_hud()
	g.bench_plate_select.selected=0;g.refresh_hud();await frames()
	print("BENCH ",g.bench_add.text," / ",g.goal.text)
	if not base:
		ck(g.bench_add.text.contains("22,5"),"2 × 1.25 means total 22.5 kg, not +1.25 kg")
		ck(g.goal.text.contains("525 кг") and not g.goal.text.contains("Цель: 200"),"Forecast and physical set limit are distinct")
	root.size=Vector2i(1280,720);g.hud_text_index=1;g.apply_hud_text_scale();g.refresh_hud();await frames()
	await snap("bench-1280x720")
	g.queue_free();await frames()
	print("TRAINING HUD ","BEFORE" if base else "AFTER",": ",checks," checks, ",failures," failures");quit(1 if failures else 0)
