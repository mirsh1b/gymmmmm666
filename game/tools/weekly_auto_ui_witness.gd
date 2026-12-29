extends SceneTree
## Actual separate Auto screen and real executor handback/progress. Only a
## synthetic slot; no fake executor snapshots or direct credit/state writes.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Book=preload("res://record_book.gd")
const DT=1./60.
var app:Node
var g:Node
var book:Book
var checks:=0
var bad:=0
var client:=Vector2i.ZERO
var native:=OS.get_environment("WEEKLY_AUTO_UI_NATIVE")=="1"
var output:=OS.get_environment("WEEKLY_AUTO_UI_OUT")

func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func spin(n:int=5)->void:
	for i in range(n):await process_frame
func ui_key(k:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=down
		root.push_input(e,true);await spin(1)
func joy(k:JoyButton)->void:
	for down in [true,false]:
		var e:=InputEventJoypadButton.new();e.device=0;e.button_index=k;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await spin(1)
func world_key(k:Key,down:bool)->void:
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events();g._physics_process(DT)
func world_tap(k:Key)->void:world_key(k,true);world_key(k,false)
func node(name:String)->Control:return book.list.find_child(name,true,false) as Control
func click(name:String)->void:
	var c:Control=node(name)
	ck(is_instance_valid(c) and c is BaseButton and not c.disabled,"actual enabled Auto/journal action "+name)
	if not is_instance_valid(c) or not c is BaseButton or c.disabled:return
	book.scroll.ensure_control_visible(c);await spin()
	var p:Vector2=c.get_global_rect().get_center()
	var m:=InputEventMouseMotion.new();m.position=p;m.global_position=p;root.push_input(m,true);await spin(2)
	var hovered:Control=root.gui_get_hovered_control()
	ck(hovered==c or (is_instance_valid(hovered) and c.is_ancestor_of(hovered)),"actual pointer hit "+name)
	for down in [true,false]:
		var e:=InputEventMouseButton.new();e.position=p;e.global_position=p;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down;e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(e,true)
	await spin()
func open_auto()->void:
	world_tap(KEY_J);await spin();book=g.record_book
	ck(book.visible and book.page==Book.OVERVIEW,"actual J opens diary")
	await click("AutoOverview")
	ck(book.page==Book.PROGRAM and book.weekly_auto_menu and node("AutoBack")!=null,"actual separate Auto screen")
func close_diary()->void:
	await ui_key(KEY_ESCAPE);await spin()
	ck(not book.visible,"actual Escape closes diary")
func plan()->Dictionary:return g.practice_circuit.weekly_view()
func auto()->Dictionary:return g.practice_circuit.auto_view()
func stable()->String:
	return JSON.stringify([g.records,g.physique,g.strength,g.endurance,g.growth,g.mastery,g.nutrition.status(),g.economy.snapshot(),g.total_training,g.mass,g.exercise,g.grip,g.station_id,g.walk_pos,g.mounted]).sha256_text()
func resize(sz:Vector2i)->void:
	if native:
		root.mode=Window.MODE_WINDOWED;root.borderless=true;root.unresizable=false;root.min_size=Vector2i.ZERO;root.max_size=Vector2i.ZERO
		root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await spin(4)
	root.size=sz;await spin()
	if native:
		for i in range(4):
			var delta:=sz-DisplayServer.window_get_size()
			if delta==Vector2i.ZERO:break
			root.size+=delta;await spin(5);RenderingServer.force_draw(true,DT)
		ck(DisplayServer.window_get_size()==sz,"native actual Auto client "+str(sz))
	client=sz
func capture(tag:String)->void:
	if not native:return
	await spin(12);root.grab_focus();RenderingServer.force_draw(true,DT);await spin(3);RenderingServer.force_draw(true,DT)
	var actual:=DisplayServer.window_get_size();var canvas:=root.get_visible_rect();var stretch:=root.get_stretch_transform().get_scale();var size:=Vector2i((canvas.size*stretch).round())
	var im:Image=root.get_texture().get_image()
	var hud_index:int=g.hud_text_index
	var preference:float=book.text_preference
	var selected_100:bool=hud_index==1 and is_equal_approx(preference,1.0)
	ck(selected_100,"actual Auto journal native 100% preference "+tag)
	var ok:=selected_100 and actual==client and root.size==client and im!=null and not im.is_empty() and im.get_size()==size
	ck(ok,"actual unaltered Auto root framebuffer "+tag)
	if not ok:return
	var low:=1.;var high:=0.
	for x in range(3,im.get_width(),19):
		for y in range(3,im.get_height(),19):
			var l:=im.get_pixel(x,y).get_luminance();low=minf(low,l);high=maxf(high,l)
	ck(high-low>.3,"nonblank actual Auto root "+tag)
	var path:=output.path_join("auto-%s-client%dx%d-root%dx%d.png"%[tag,actual.x,actual.y,size.x,size.y])
	ck(im.save_png(path)==OK,"original Auto PNG "+path)
	print("WEEKLY_AUTO_NATIVE ",tag," client=",actual," content=",size," hud_index=",hud_index," preference=",preference," SHA256=",FileAccess.get_sha256(path)," adapter=",RenderingServer.get_video_adapter_name())
func geometry()->void:
	var actual_index:int=g.hud_text_index
	var actual_preference:float=book.text_preference
	var expected_preferences:Array=[1.15,1.0,1.30]
	ck(actual_index>=0 and actual_index<expected_preferences.size() and is_equal_approx(actual_preference,float(expected_preferences[actual_index])),"actual selected HUD text preference maps to journal")
	var px:float=root.get_stretch_transform().get_scale().y
	var sc:Rect2=book.scroll.get_global_rect()
	ck(book.shell.get_global_rect().grow(2.).encloses(sc) and sc.size.y*px>=90.,"Auto panel fits real journal")
	var visible_labels:=0;var visible_actions:=0;var all_useful:=0
	for entry in book.list.find_children("*","Control",true,false):
		var c:Control=entry
		if not c.is_visible_in_tree() or not (c is Label or c is Button):continue
		var b:Rect2=c.get_global_rect()
		var useful:bool=(c is Button) or (c is Label and not (c as Label).text.is_empty())
		if useful:
			all_useful+=1
			if sc.grow(2.).encloses(b):
				if c is Button:visible_actions+=1
				else:visible_labels+=1
		ck(b.position.x>=sc.position.x-2. and b.end.x<=sc.end.x+2.,"no Auto horizontal clip "+str(c.name))
		ck(c.get_theme_font_size("font_size")*px>=12.5,"actual readable Auto font "+str(c.name))
		if c is Button:
			ck(c.size.y*px>=32. and not c.accessibility_name.is_empty(),"physical accessible Auto button "+str(c.name))
			if not c.disabled:ck(c.focus_mode==Control.FOCUS_ALL,"focusable actual Auto "+str(c.name))
	print("WEEKLY_AUTO_GEOMETRY client=",client," hud_index=",actual_index," preference=",actual_preference," content_px=",sc.size*px," visible_labels=",visible_labels," visible_actions=",visible_actions," total_useful=",all_useful)
func go()->void:
	if not OS.get_user_data_dir().contains("dvor-weekly-auto-ui-qa"):quit(2);return
	if native and (DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or output.is_empty()):quit(3);return
	if native:DirAccess.make_dir_recursive_absolute(output)
	root.gui_embed_subwindows=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(800,600)
	seed(42872)
	var standalone:=Book.new();root.add_child(standalone);standalone.open_book({}, {}, [], [], [], {}, Book.PROGRAM);await spin()
	ck(standalone.list.find_child("ProgramAutoOpen",true,false)==null and Book.TAB_NAMES.size()==6,"unbound standalone exposes no phantom Auto menu/tab")
	standalone.queue_free();await spin()
	app=Start.new();var d:String="user://weekly-auto-ui-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await spin();await app.start_slot(0,"Авто");await spin();g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"actual fresh career");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	book=g.record_book
	if not g.practice_circuit.has_method("auto_view") or auto().is_empty():ck(false,"actual bound executor required");quit(1);return
	ck(not bool(auto().active) and plan().phase=="none" and g.economy.balance==200,"fresh career no automatic training or rewards")
	for sz in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(800,600)]:
		await resize(sz)
		for pref in [0,1,2]:
			g.hud_text_index=pref;g.apply_hud_text_scale();g.refresh_hud();await spin()
			await open_auto()
			var b:Button=node("AutoStart") as Button
			ck(is_instance_valid(b) and b.disabled and node("AutoStop")==null,"no program means actual Auto start unavailable")
			geometry()
			if client==Vector2i(1920,1080) and pref==1:await capture("preview")
			await click("AutoBack")
			ck(book.page==Book.PROGRAM and not book.weekly_auto_menu and node("ProgramAutoOpen")!=null,"actual Auto back returns manual program")
			await close_diary()
	await resize(Vector2i(1920,1080));g.hud_text_index=1;g.apply_hud_text_scale();await spin()
	await open_auto();await click("AutoBack");await click("ProgramStart")
	ck(plan().phase=="active" and plan().done_sets==0 and not bool(auto().active),"manual start never enables auto")
	await click("ProgramAutoOpen")
	ck(node("AutoStart")!=null and not (node("AutoStart") as Button).disabled,"active manual program offers opt-in auto")
	var back:Control=node("AutoBack");book.scroll.ensure_control_visible(back);back.grab_focus();await spin()
	ck(back.has_focus(),"actual Auto back focus");await ui_key(KEY_TAB)
	var owner:Control=root.gui_get_focus_owner()
	ck(is_instance_valid(owner) and owner!=back and book.is_ancestor_of(owner),"actual Tab traverses Auto actions")
	await joy(JOY_BUTTON_DPAD_UP)
	var after_pad:Control=root.gui_get_focus_owner()
	ck(is_instance_valid(after_pad) and after_pad!=owner and book.is_ancestor_of(after_pad),"actual D-pad traverses Auto actions")
	var before:String=stable()
	await click("AutoStart")
	ck(bool(auto().active) and auto().phase=="queued" and book.visible,"actual Start queues until journal closes")
	ck(node("AutoExitJournal")!=null and node("AutoStop")!=null and stable()==before and plan().done_sets==0,"queued Auto has no movement, load, record or reward mutation")
	geometry();await capture("queued")
	await click("AutoStop")
	ck(not bool(auto().active) and plan().done_sets==0 and stable()==before and node("AutoStart")!=null,"actual Stop cancels queued mode only, keeps manual prefix")
	await click("AutoStart");await click("AutoExitJournal")
	ck(not book.visible and bool(auto().active),"actual close resumes queued executor")
	for i in range(180):
		g._physics_process(DT)
		if auto().phase!="queued":break
	ck(bool(auto().active) and auto().phase!="queued" and plan().done_sets==0,"after closing real journal executor leaves queue, no fake credit")
	world_tap(KEY_W)
	ck(not bool(auto().active) and plan().done_sets==0,"actual manual movement stops executor, no forced settlement")
	if g.mounted:
		world_tap(KEY_E)
		for i in range(100):g._physics_process(DT)
	await open_auto()
	ck(node("AutoStatus")!=null and (node("AutoCanonicalProgress") as Label).text.contains("0 /"),"reopened Auto reports real retained prefix")
	await click("AutoStart");await click("AutoExitJournal")
	# Let the real ordinary controller settle at least one actual planned set.
	# Nothing here calls observe(), finish_set() or sets a mark/route position.
	var initial:int=int(plan().done_sets)
	for i in range(12000):
		g._physics_process(DT)
		if int(plan().done_sets)>initial or not bool(auto().active):break
	ck(int(plan().done_sets)>initial,"actual executor and canonical settlement produced a real plan mark")
	if bool(auto().active):world_tap(KEY_W)
	ck(not bool(auto().active),"actual handback stops after real prefix")
	if g.mounted:
		world_tap(KEY_E)
		for i in range(100):g._physics_process(DT)
	await open_auto()
	var live:Dictionary=plan()
	var progress:Label=node("AutoCanonicalProgress") as Label
	ck(is_instance_valid(progress) and progress.text.contains("%d / %d"%[int(live.done_sets),int(live.total_sets)]),"Auto screen displays actual canonical mark count")
	ck(g.economy.balance==200,"auto never grants a new prize or purchases stock")
	geometry();await capture("progress")
	await close_diary();app.queue_free();await spin()
	print("WEEKLY_AUTO_UI_RESULT ",checks," checks, ",bad," failures")
	quit(0 if bad==0 else 1)
