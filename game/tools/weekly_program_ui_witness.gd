extends SceneTree
## Actual journal inputs, synthetic slot, canonical controller settlement.
## Set isolated user data dir containing dvor-weekly-ui-qa before running.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Book=preload("res://record_book.gd")
const Layout=preload("res://station_layout.gd")
const Guide=preload("res://ui/walking_guidance.gd")
const DT=1./60.
var app:Node
var g:Node
var book:Book
var checks:=0
var bad:=0
var client:=Vector2i.ZERO
var native:=OS.get_environment("WEEKLY_UI_NATIVE")=="1"
var output:=OS.get_environment("WEEKLY_UI_OUT")
func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func spin(n:=5)->void:
	for i in n:await process_frame
func ui_key(k:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=down
		root.push_input(e,true);await spin(1)
func world_key(k:Key,down:bool)->void:
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events();g._physics_process(DT)
func world_tap(k:Key)->void:world_key(k,true);world_key(k,false)
func world_step(n:int)->void:
	for i in n:g._physics_process(DT)
func joy(k:JoyButton)->void:
	for pressed in [true,false]:
		var e:=InputEventJoypadButton.new();e.device=0;e.button_index=k;e.pressed=pressed
		Input.parse_input_event(e);Input.flush_buffered_events();await spin(1)
func item(name:String)->Control:
	if name=="CompactPagePicker":return book.jump_to_page
	return book.list.find_child(name,true,false) as Control
func click(c:Control)->void:
	ck(is_instance_valid(c),"live UI control exists")
	if not is_instance_valid(c):return
	if book.list.is_ancestor_of(c):book.scroll.ensure_control_visible(c);await spin()
	var pos:=c.get_global_rect().get_center()
	var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await spin(2)
	var hover:=root.gui_get_hovered_control()
	ck(hover==c or (is_instance_valid(hover) and c.is_ancestor_of(hover)),"actual pointer hit "+str(c.name))
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=pressed;e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(e,true)
	await spin()
func press(name:String)->void:
	var c:=item(name)
	ck(is_instance_valid(c) and c is BaseButton and not c.disabled,"enabled actual action "+name)
	if is_instance_valid(c) and c is BaseButton and not c.disabled:await click(c)
# PopupMenu's opening-release guard reads the Input singleton held mask,
# unlike ordinary direct Viewport.push_input. Follow native Window delivery
# through Input.parse_input_event, using the exact logical-to-client transform.
func abort_popup(reason:String)->void:
	ck(false,reason)
	print("WEEKLY_PROGRAM_UI_RESULT ",checks," checks ",bad," failures")
	quit(1)
	# Do not resume a caller with a stale editor/selector after failed input.
	while true:await process_frame
func native_popup_mouse(pos:Vector2,pressed:bool)->void:
	var e:=InputEventMouseButton.new()
	e.window_id=root.get_window_id();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=pressed;e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(e);Input.flush_buffered_events()
func open_popup(c:OptionButton,observed:Array[int])->void:
	if not is_instance_valid(c) or c.disabled:await abort_popup("actual popup missing or disabled");return
	var name:=str(c.name)
	if book.list.is_ancestor_of(c):book.scroll.ensure_control_visible(c);await spin()
	if int(Input.get_mouse_button_mask())!=0:await abort_popup("unexpected already-held mouse button before opening "+name);return
	var original:int=c.selected
	c.item_selected.connect(func(i:int):observed.append(i))
	var logical:Vector2=c.get_global_rect().get_center()
	var physical:Vector2=root.get_final_transform()*logical
	if not Rect2(Vector2.ZERO,Vector2(root.size)).has_point(physical):await abort_popup("actual client pointer outside root "+name);return
	var m:=InputEventMouseMotion.new()
	m.window_id=root.get_window_id();m.position=physical;m.global_position=physical;m.button_mask=0
	Input.parse_input_event(m);Input.flush_buffered_events();await spin(2)
	var hover:Control=root.gui_get_hovered_control()
	var hit:bool=is_instance_valid(c) and c.is_inside_tree() and c.is_hovered() and (hover==c or (is_instance_valid(hover) and c.is_ancestor_of(hover)))
	if not hit:await abort_popup("actual transformed client pointer missed "+name);return
	var started:int=Time.get_ticks_msec()
	native_popup_mouse(physical,true)
	var down_mask:int=int(Input.get_mouse_button_mask())
	var open_on_down:bool=is_instance_valid(c) and c.is_inside_tree() and c.get_popup().visible
	# Release promptly in the same actual client position, never click a row
	# merely by opening a long overlapping popup.
	native_popup_mouse(physical,false)
	var up_mask:int=int(Input.get_mouse_button_mask())
	var elapsed:int=Time.get_ticks_msec()-started
	await spin()
	var kept:bool=is_instance_valid(c) and c.is_inside_tree() and c.get_popup().visible and c.selected==original
	print("WEEKLY_POPUP_OPEN ",name," logical=",logical," client=",physical," window=",root.get_window_id()," down_mask=",down_mask," up_mask=",up_mask," elapsed_ms=",elapsed," open_on_down=",open_on_down," kept=",kept," selection_signals=",observed)
	var ok:bool=down_mask==int(MOUSE_BUTTON_MASK_LEFT) and up_mask==0 and elapsed<400 and open_on_down and kept and observed.is_empty()
	if not ok:await abort_popup("actual opening pointer changed/lost popup "+name);return
	ck(ok,"actual popup opens without unintended selection "+name)
func choose(name:String,target:int)->void:
	var c:=item(name) as OptionButton
	var legal:bool=is_instance_valid(c) and target>=0 and target<c.item_count
	if not legal:await abort_popup("legal visual selector "+name+" index="+str(target));return
	ck(legal,"legal visual selector "+name+" index="+str(target))
	var original:int=c.selected
	var observed:Array[int]=[]
	await open_popup(c,observed)
	if not is_instance_valid(c) or not c.get_popup().visible:await abort_popup("actual popup lost before keyboard selection "+name);return
	var popup:=c.get_popup()
	for i in range(c.item_count+2):
		if not is_instance_valid(popup) or not popup.visible:await abort_popup("actual popup lost during keyboard focus "+name);return
		var focused:=popup.get_focused_item()
		if focused==target:break
		await ui_key(KEY_UP if focused>target else KEY_DOWN)
	var focused_ok:bool=is_instance_valid(popup) and popup.visible and popup.get_focused_item()==target
	if not focused_ok:await abort_popup("real keyboard failed to focus item "+name+" "+str(target));return
	ck(focused_ok,"real keyboard focuses item "+name+" "+str(target))
	await ui_key(KEY_ENTER);await spin()
	c=item(name) as OptionButton
	var signals_ok:bool=observed.is_empty() if target==original else observed.size()==1 and int(observed[0])==target
	var selected_ok:bool=is_instance_valid(c) and not c.get_popup().visible and c.selected==target and signals_ok
	print("WEEKLY_POPUP_SELECT ",name," original=",original," target=",target," selection_signals=",observed," selected_ok=",selected_ok)
	if not selected_ok:await abort_popup("real item_selected failed "+name+" "+str(target));return
	ck(selected_ok,"real item_selected delivered "+name+" "+str(target))
func nav(page:int)->void:
	if book.jump_to_page.visible:await choose("CompactPagePicker",page)
	else:await click(book.tabs[page])
	ck(book.page==page and book.visible,"actual journal page "+str(page))
func open_book()->void:
	world_tap(KEY_J);await spin()
	book=g.record_book
	ck(book.visible and book.page==Book.OVERVIEW,"actual J opens fresh Overview")
func close_book()->void:
	await ui_key(KEY_ESCAPE);await spin()
	ck(not book.visible,"actual Escape closes journal")
func show_program()->void:
	if not book.visible:await open_book()
	if book.page!=Book.PROGRAM:await press("ProgramOverview")
	ck(book.page==Book.PROGRAM,"actual Overview → Program")
func view()->Dictionary:return g.practice_circuit.weekly_view()
func stable()->String:
	return JSON.stringify([g.records,g.physique,g.strength,g.endurance,g.growth,g.mastery,g.nutrition.status(),g.economy.snapshot(),g.total_training,g.mass,g.exercise,g.grip,g.station_id,g.walk_pos,g.mounted]).sha256_text()
func geometry()->void:
	var actual_index:int=g.hud_text_index
	var actual_preference:float=book.text_preference
	var expected_preferences:Array=[1.15,1.0,1.30]
	ck(actual_index>=0 and actual_index<expected_preferences.size() and is_equal_approx(actual_preference,float(expected_preferences[actual_index])),"actual selected HUD text preference maps to journal")
	var px:=root.get_stretch_transform().get_scale().y
	var sc:Rect2=book.scroll.get_global_rect();var li:Rect2=book.list.get_global_rect()
	ck(book.get_global_rect().grow(2.).encloses(book.shell.get_global_rect()) and book.shell.get_global_rect().grow(2.).encloses(sc),"journal shell and scroll fit "+str(client))
	ck(book.scroll.follow_focus and sc.size.y*px>=90.,"actual focus scrolling, useful content region")
	for node in book.list.find_children("*","Control",true,false):
		var c:Control=node
		if not c.is_visible_in_tree() or not (c is Label or c is BaseButton):continue
		var rr:Rect2=c.get_global_rect()
		ck(rr.position.x>=li.position.x-2. and rr.end.x<=sc.end.x+2.,"no horizontal clipping "+str(c.name)+" "+str(client))
		ck(c.get_theme_font_size("font_size")*px>=12.5,"physical font "+str(c.name))
		if c is BaseButton:
			ck(c.size.y*px>=32.,"physical touch/keyboard target "+str(c.name))
			ck(not c.accessibility_name.is_empty(),"accessible action "+str(c.name))
			if not c.disabled:ck(c.focus_mode==Control.FOCUS_ALL,"focusable "+str(c.name))
		if c is OptionButton and c.has_meta("weekly_choice"):
			ck(c.get_popup().get_theme_font_size("font_size")*px>=15.,"actual popup font "+str(c.name))
			ck(c.get_popup().get_theme_constant("v_separation")*px>=4.,"actual popup row spacing "+str(c.name))
	print("WEEKLY_UI_GEOMETRY client=",client," hud_index=",actual_index," pref=",actual_preference," content_px=",sc.size*px," scale=",px," checks=",checks)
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
		ck(DisplayServer.window_get_size()==sz,"native exact physical client")
	client=sz
func capture(tag:String)->void:
	if not native:return
	await spin(12);root.grab_focus();RenderingServer.force_draw(true,DT);await spin(3);RenderingServer.force_draw(true,DT)
	var actual:=DisplayServer.window_get_size();var canvas:=root.get_visible_rect();var stretch:=root.get_stretch_transform().get_scale();var content:=Vector2i((canvas.size*stretch).round())
	var im:Image=root.get_texture().get_image()
	var hud_index:int=g.hud_text_index
	var preference:float=book.text_preference
	var selected_pref:bool=(hud_index==1 and is_equal_approx(preference,1.0)) if tag=="preview-primary" else (hud_index==2 and is_equal_approx(preference,1.30))
	ck(selected_pref,"actual journal native requested text preference "+tag)
	var ok:=selected_pref and actual==client and root.size==client and im!=null and not im.is_empty() and im.get_size()==content
	ck(ok,"unaltered native root framebuffer "+tag)
	if not ok:return
	var low:=1.;var high:=0.
	for x in range(3,im.get_width(),19):
		for y in range(3,im.get_height(),19):
			var l:=im.get_pixel(x,y).get_luminance();low=minf(low,l);high=maxf(high,l)
	ck(high-low>.3,"nonblank native program "+tag)
	var path:=output.path_join("weekly-%s-client%dx%d-root%dx%d.png"%[tag,actual.x,actual.y,content.x,content.y])
	ck(im.save_png(path)==OK,"actual original PNG "+path)
	print("WEEKLY_UI_NATIVE ",tag," client=",actual," content=",content," letterbox=",actual-content," hud_index=",hud_index," preference=",preference," SHA256=",FileAccess.get_sha256(path)," adapter=",RenderingServer.get_video_adapter_name())
func check_focus_scroll()->void:
	var start:=item("ProgramStart") as Button
	var custom:=item("ProgramCustomize") as Button
	if not is_instance_valid(start) or not is_instance_valid(custom):ck(false,"program actions available");return
	book.scroll.ensure_control_visible(start);start.grab_focus();await spin();ck(start.has_focus(),"actual program action focus")
	await ui_key(KEY_TAB);var owner:=root.gui_get_focus_owner();ck(is_instance_valid(owner) and owner!=start and book.is_ancestor_of(owner),"actual Tab traverses program")
	var prior:=root.gui_get_focus_owner();await joy(JOY_BUTTON_DPAD_DOWN)
	owner=root.gui_get_focus_owner();ck(is_instance_valid(owner) and owner!=prior and book.is_ancestor_of(owner),"actual D-pad traverses program")
	book.scroll.scroll_vertical=0;await spin();var scrollbar:=book.scroll.get_v_scroll_bar()
	if scrollbar.max_value>scrollbar.page+1.:
		var p:=book.scroll.get_global_rect().end-Vector2(12.,16.)
		# Native Windows Godot emits a matching release for each wheel notch.
		# A press-only witness leaves Viewport mouse_focus_mask captured by the
		# scroller and incorrectly sends the next distinct button to that owner.
		var wheel_mask:int=1 << (int(MOUSE_BUTTON_WHEEL_DOWN)-1)
		for j in range(5):
			for pressed in [true,false]:
				var e:=InputEventMouseButton.new();e.position=p;e.global_position=p;e.button_index=MOUSE_BUTTON_WHEEL_DOWN;e.factor=1.;e.pressed=pressed;e.button_mask=wheel_mask if pressed else 0;root.push_input(e,true)
		await spin();ck(book.scroll.scroll_vertical>0,"actual wheel scrolls overflowing program")
		print("WEEKLY_WHEEL paired_notches=5 press_mask=",wheel_mask," release_mask=0 actual_scroll=",book.scroll.scroll_vertical)
	else:ck(client.x>800,"compact program has scroll content")
# Observe an actual ordinary BaseButton click after Tab/D-pad/wheel.  This
# is a diagnostic of input delivery, not a second authority/control path.
func focus_name()->String:
	var owner:Control=root.gui_get_focus_owner()
	return str(owner.name) if is_instance_valid(owner) else "none"
func hover_name()->String:
	var owner:Control=root.gui_get_hovered_control()
	return str(owner.name) if is_instance_valid(owner) else "none"
func observe_button(b:Button)->Dictionary:
	var counts:Dictionary={"down":0,"up":0,"pressed":0}
	b.button_down.connect(func():counts["down"]=int(counts["down"])+1)
	b.button_up.connect(func():counts["up"]=int(counts["up"])+1)
	b.pressed.connect(func():counts["pressed"]=int(counts["pressed"])+1)
	return counts
func diagnostic_customize()->bool:
	var c:Button=item("ProgramCustomize") as Button
	ck(is_instance_valid(c) and not c.disabled,"enabled actual diagnostic Customize")
	if not is_instance_valid(c) or c.disabled:return false
	book.scroll.ensure_control_visible(c);await spin()
	var counts:=observe_button(c)
	var pos:Vector2=c.get_global_rect().get_center()
	var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await spin(2)
	var over:Control=root.gui_get_hovered_control()
	var initial_hit:bool=is_instance_valid(c) and c.is_inside_tree() and c.is_hovered() and (over==c or (is_instance_valid(over) and c.is_ancestor_of(over)))
	ck(initial_hit,"actual pointer and BaseButton hover Customize")
	print("WEEKLY_CUSTOMIZE before pos=",pos," rect=",c.get_global_rect()," scroll=",book.scroll.scroll_vertical," hover=",hover_name()," internal_hover=",c.is_hovered()," focus=",focus_name())
	if not initial_hit:return false
	var down:=InputEventMouseButton.new();down.position=pos;down.global_position=pos;down.button_index=MOUSE_BUTTON_LEFT;down.pressed=true;down.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(down,true);await spin(1)
	var live:Button=item("ProgramCustomize") as Button
	var actual_hover:Control=root.gui_get_hovered_control()
	var still_target:bool=is_instance_valid(live) and live==c and live.is_inside_tree() and live.get_global_rect().has_point(pos) and live.is_hovered() and (actual_hover==live or (is_instance_valid(actual_hover) and live.is_ancestor_of(actual_hover)))
	print("WEEKLY_CUSTOMIZE down counts=",counts," rect=",live.get_global_rect() if is_instance_valid(live) else Rect2()," scroll=",book.scroll.scroll_vertical," hover=",hover_name()," internal_hover=",live.is_hovered() if is_instance_valid(live) else false," focus=",focus_name()," still_target=",still_target)
	ck(still_target,"actual Customize retains physical pointer through down/focus/scroll")
	# Always release at the original physical pointer. If the target moved
	# away this is a genuine failed click, never relocate or force activation.
	var up:=InputEventMouseButton.new();up.position=pos;up.global_position=pos;up.button_index=MOUSE_BUTTON_LEFT;up.pressed=false;up.button_mask=0
	root.push_input(up,true);await spin()
	print("WEEKLY_CUSTOMIZE up counts=",counts," scroll=",book.scroll.scroll_vertical," hover=",hover_name()," focus=",focus_name()," draft_days=",book.weekly_draft.size())
	var delivered:bool=initial_hit and still_target and int(counts["down"])==1 and int(counts["pressed"])==1
	ck(delivered,"actual Customize physical down and pressed exactly once")
	ck(book.weekly_draft.size()==3 and view().phase=="none","actual custom draft copied, not saved")
	if delivered and book.weekly_draft.size()==3 and view().phase=="none":return true
	# If pointer activation failed while still in preview, independently
	# diagnose real keyboard activation. A keyboard pass never erases the
	# failed pointer gate or permits the remainder of this acceptance run.
	if book.weekly_draft.is_empty() and view().phase=="none":
		var key_button:Button=item("ProgramCustomize") as Button
		if is_instance_valid(key_button) and not key_button.disabled:
			var key_counts:=observe_button(key_button)
			book.scroll.ensure_control_visible(key_button);key_button.grab_focus();await spin()
			var key_focus:bool=key_button.has_focus()
			if key_focus:await ui_key(KEY_SPACE);await spin()
			print("WEEKLY_CUSTOMIZE keyboard diagnostic focus=",key_focus," counts=",key_counts," draft_days=",book.weekly_draft.size()," phase=",view().phase)
	return false
func stop_ui_failure(reason:String)->void:
	ck(false,reason)
	print("WEEKLY_PROGRAM_UI_RESULT ",checks," checks ",bad," failures")
	if is_instance_valid(app):app.queue_free()
	await spin()
	quit(1)

func configure(day:int,ex:int,target:float,sets:int)->void:
	await choose("ProgramSession",day)
	while book.weekly_draft[day].size()>1:
		var n:int=book.weekly_draft[day].size()
		await press("ProgramRemove%d"%(n-1))
		if book.weekly_draft[day].size()>=n:ck(false,"row removal failed");return
	await press("ProgramEdit0");await choose("ProgramExercise",ex)
	var limits:Dictionary=g.practice_circuit.weekly_target_limits(ex)
	var index:=roundi((target-float(limits.min))/float(limits.step))
	await choose("ProgramTarget",index);await choose("ProgramSets",sets-1)
	await press("ProgramSaveRow")
	var row:Dictionary=book.weekly_draft[day][0]
	ck(int(row.ex)==ex and float(row.target)==target and int(row.sets)==sets and g.practice_circuit.weekly_validate_row(row),"actual draft day "+str(day)+" saved exact row")
func rest()->void:
	g.resting=true
	for i in range(500):
		g.recover_step(.2)
		if not g.resting:break
func mount(ex:int)->bool:
	if g.mounted:world_tap(KEY_E);world_step(100)
	rest()
	if ex==1:
		var p:Vector3=Layout.FLOOR_POINTS[1]
		if not g.floor_training_safe(p):
			for mat in Layout.FLOOR_POINTS:
				if g.floor_training_safe(mat):p=mat;break
		g.walk_pos=p;g.athlete.position=p;g.refresh_hud();world_tap(KEY_F)
	else:
		var sid:=-1
		for i in range(Layout.TYPES.size()):
			if Layout.station_type(i)==Layout.family(ex) and not g.all_occupied_stations().has(i) and not g.npc_crowd.meet_lane_reserved(i):sid=i;break
		if sid<0:return false
		var p:=Layout.center(sid)+Vector3(0,0,1.05);g.walk_pos=p;g.athlete.position=p;g.refresh_hud();world_tap(KEY_E)
	world_step(100)
	return g.mounted and g.exercise==ex
func hang(seconds:float)->void:
	world_tap(KEY_SPACE)
	for i in range(900):
		if g.best_hold>=seconds or not g.mounted or g.failed:break
		g._physics_process(DT)
func reps(ex:int,count:int)->void:
	if ex==22:world_tap(KEY_SPACE)
	var held:=false
	for i in range(2000):
		if not g.mounted or g.failed or g.reps>=count:break
		var effort:bool=(g.dip_lowered or (g.height<1. and held)) if ex==22 else not g.reached_top
		if effort!=held:world_key(KEY_SPACE,effort);held=effort
		else:g._physics_process(DT)
		if effort and g.sway>.28 and g.control_cooldown<=0.:world_tap(KEY_SHIFT)
	if held:world_key(KEY_SPACE,false)
func finish()->void:
	if g.mounted:world_tap(KEY_E);world_step(100)
	g.refresh_hud()
func disable_game()->void:
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
func go()->void:
	if not OS.get_user_data_dir().contains("dvor-weekly-ui-qa"):quit(2);return
	if native and (DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or output.is_empty()):quit(3);return
	if native:DirAccess.make_dir_recursive_absolute(output)
	root.gui_embed_subwindows=true;root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	await resize(Vector2i(800,600));seed(42872)
	# Standalone historical diary consumers must still work without authority.
	var standalone:=Book.new();root.add_child(standalone);standalone.open_book({}, {}, [], [], [], {}, Book.PROGRAM);await spin()
	ck(standalone.page==Book.PROGRAM and standalone.list.find_child("ProgramStart",true,false)==null,"standalone diary gracefully unavailable, no fake authority")
	standalone.queue_free();await spin()
	app=Start.new();var d:="user://weekly-ui-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await spin();await app.start_slot(0,"Спортсмен");await spin();g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"actual game loaded");quit(1);return
	disable_game();book=g.record_book
	ck(view().phase=="none" and g.economy.balance==200,"fresh career has no automatic program")
	var prior_save:Dictionary=app.store.read_slot(0);var prior_core:=stable()
	for sz in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		await resize(sz)
		for pref in [0,1,2]:
			g.hud_text_index=pref;g.apply_hud_text_scale();g.refresh_hud();await spin()
			await open_book()
			for page in range(Book.TAB_NAMES.size()):
				await nav(page)
				ck(book.shell.get_global_rect().grow(2.).encloses(book.scroll.get_global_rect()),"all six actual pages fit "+str(page))
			geometry()
			if sz==Vector2i(1920,1080) and pref==1:await capture("preview-primary")
			if pref==2:await capture("preview-%d"%sz.x)
			await close_book()
	ck(stable()==prior_core and app.store.read_slot(0)==prior_save,"all actual page viewing preserves career and durable save")
	await resize(Vector2i(800,600));g.hud_text_index=2;g.apply_hud_text_scale();await spin();await open_book()
	await press("CircuitStart");ck(g.practice_circuit.active(),"actual old quick circuit still starts")
	await press("ProgramOverview")
	ck((item("ProgramStart") as Button).disabled and item("ProgramQuickLink")!=null,"quick blocks new weekly start visibly")
	await press("ProgramQuickLink");await press("CircuitCancel");ck(not g.practice_circuit.active(),"old quick cancellation still actual")
	await press("ProgramOverview");await choose("ProgramPreset",1);await choose("ProgramSession",2)
	ck(book.weekly_preset_choice==1 and book.weekly_day_choice==2 and view().phase=="none","actual preset/day preview no authority mutation")
	var picker:=item("ProgramPreset") as OptionButton;var escape_signals:Array[int]=[];await open_popup(picker,escape_signals);await ui_key(KEY_ESCAPE)
	var escaped:bool=is_instance_valid(picker) and book.visible and not picker.get_popup().visible and escape_signals.is_empty()
	if not escaped:await abort_popup("first Escape did not dismiss only actual popup");return
	ck(escaped,"first Escape dismisses only actual popup")
	# Independent fresh pointer proof, before any wheel event. Discard using
	# the actual UI, then repeat the same pointer check after realistic wheel
	# down/up delivery. Neither branch may save or start a plan.
	print("WEEKLY_CUSTOMIZE fresh pointer before wheel")
	var fresh_customize_ok:bool=await diagnostic_customize()
	if not fresh_customize_ok:await stop_ui_failure("fresh actual pointer Customize failed before wheel");return
	ck(app.store.read_slot(0)==prior_save and view().phase=="none","fresh pointer draft does not persist or start")
	await press("ProgramDiscard")
	ck(book.weekly_draft.is_empty() and app.store.read_slot(0)==prior_save and view().phase=="none","actual discard leaves no draft or saved program")
	if not book.weekly_draft.is_empty():await stop_ui_failure("actual ProgramDiscard failed");return
	await check_focus_scroll()
	print("WEEKLY_CUSTOMIZE actual pointer after paired wheel")
	var customize_ok:bool=await diagnostic_customize()
	if not customize_ok:await stop_ui_failure("actual pointer Customize failed; independent keyboard diagnostic above if applicable");return
	await press("ProgramEdit0")
	if book.weekly_editor.is_empty():await stop_ui_failure("actual ProgramEdit0 did not create its editor");return
	await choose("ProgramExercise",29)
	ck(float(book.weekly_editor.kg)==2.5 and (item("ProgramLoad") as OptionButton).get_item_text(0).contains("2.5"),"weighted rings legal minimum, no zero")
	await choose("ProgramExercise",27);ck((item("ProgramLoad") as OptionButton).get_item_text(0).contains("одна гантель"),"single triceps implement wording")
	await choose("ProgramExercise",7);ck((item("ProgramTarget") as OptionButton).item_count==1 and float(book.weekly_editor.target)==1.,"trick target exactly one")
	await choose("ProgramExercise",9);ck((item("ProgramTarget") as OptionButton).get_item_text(0).ends_with(" с"),"credited hold units")
	geometry();await capture("editor");await close_book();await open_book();await press("ProgramOverview")
	ck(book.weekly_draft.is_empty() and view().phase=="none" and app.store.read_slot(0)==prior_save,"closing unsaved editor discards draft without save/start")
	await choose("ProgramPreset",0);await press("ProgramCustomize")
	if book.weekly_draft.size()!=3:await stop_ui_failure("actual ordinary Customize did not create 3-day draft");return
	await configure(0,9,6.,2);await configure(1,1,3.,1);await configure(2,22,3.,1)
	await choose("ProgramSession",0);await press("ProgramAdd");await choose("ProgramExercise",9)
	ck((item("ProgramSaveRow") as Button).disabled and item("ProgramEditorError")!=null,"real duplicate exact row rejected in draft")
	await choose("ProgramTarget",1);ck(not (item("ProgramSaveRow") as Button).disabled,"same exercise different target legal")
	await press("ProgramAbortEdit");ck(book.weekly_draft[0].size()==1,"abandoned new row never inserted")
	var before_begin:=stable();await press("ProgramStart")
	ck(view().phase=="active" and view().session==0 and view().total_sets==4 and view().done_sets==0,"custom form begins exact 3-day 4-set persisted plan")
	ck(stable()==before_begin and app.store.read_slot(0).has("weekly_program_v1"),"start changes only durable planner, no load/record/body/wallet mutation")
	await nav(Book.OVERVIEW);ck(item("CircuitStart")==null and item("ProgramFromQuick")!=null,"weekly visibly excludes new quick circuit")
	await press("ProgramFromQuick");await capture("active-first");await close_book()
	ck(mount(9),"actual E hang station");hang(1.2);ck(g.best_hold<2. and g.credited_hold<2.,"actual short hold");finish()
	ck(view().done_sets==0,"short canonical finish cannot advance")
	ck(mount(9),"actual second E hang station");hang(6.12);ck(not g.failed and g.best_hold>=6. and g.credited_hold>=6. and view().done_sets==0,"real clean hold before canonical settlement");finish()
	ck(view().phase=="active" and view().done_sets==1 and view().current.done_sets==1,"one real settled approach credited, still same row")
	g.finish_set();ck(view().done_sets==1,"repeated empty settlement does not re-credit")
	await open_book();await press("ProgramOverview")
	ck((item("ProgramCycleProgress") as Label).text.contains("1 / 4") and (item("ProgramCurrent") as Label).text.contains("2 из 2"),"real actual UI progress and next set")
	geometry();await capture("active-progress");await close_book()
	ck(mount(9),"actual third E hang station");hang(6.12);ck(not g.failed and g.credited_hold>=6.,"second real clean target");finish()
	ck(view().phase=="between" and view().session==0 and view().done_sets==2,"manual phase after two actual settled sets")
	await open_book();await press("ProgramOverview");ck(item("ProgramNextSession")!=null and view().phase=="between","actual J does not start next session")
	await capture("between");await press("ProgramNextSession");ck(view().phase=="active" and view().session==1,"explicit actual next action begins B")
	await close_book();ck(mount(1),"actual F push-ups mat");reps(1,3);ck(g.reps>=3 and not g.failed,"actual clean push-ups");finish()
	ck(view().phase=="between" and view().session==1 and view().done_sets==3,"actual B done, not automatically C")
	var before_reload:Dictionary=view().duplicate(true);var actual_records:Dictionary=g.records.duplicate(true)
	await g.leave_to_menu();await spin();await app.start_slot(0);await spin();g=app.game;disable_game();book=g.record_book
	g.hud_text_index=2;g.apply_hud_text_scale();g.refresh_hud();await spin()
	ck(view().phase==before_reload.phase and view().session==before_reload.session and view().done_sets==before_reload.done_sets and g.records==actual_records,"normal menu reload retains real plan/marks and ordinary records")
	await open_book();await press("ProgramOverview");ck(book.weekly_day_choice==1,"reopen fresh current B selected")
	await press("ProgramNextSession");await close_book()
	ck(mount(22) and g.mass==20.,"actual E empty squat bar exact overall load");reps(22,3);ck(g.reps>=3 and not g.failed,"three actual clean squats");finish()
	ck(view().phase=="complete" and view().done_sets==4,"full manual real set cycle complete")
	await open_book();await press("ProgramOverview")
	ck(item("ProgramNextCycle")!=null and item("ProgramRepeat")!=null and item("ProgramRestart")==null,"complete has only valid next/repeat actions")
	await press("ProgramNextToggle");ck(book.weekly_show_next and view().phase=="complete","advice preview does not start next cycle")
	await capture("complete");var before_repeat:=stable();await press("ProgramRepeat")
	ck(view().phase=="active" and view().done_sets==0 and not view().previous.is_empty() and stable()==before_repeat,"repeat keeps real prior marks, resets only planner")
	await press("ProgramHistoryToggle");ck(book.weekly_show_previous,"real previous cycle display toggle")
	await press("ProgramCancel");ck(item("ProgramConfirmNo")!=null and item("ProgramNextSession")==null,"explicit confirmation state")
	await press("ProgramConfirmNo");ck(view().phase=="active","declining cancel preserves plan")
	await press("ProgramCancel");var before_cancel:=stable();await press("ProgramConfirmYes")
	ck(view().phase=="none" and stable()==before_cancel,"confirmed cancel clears planner only")
	ck(g.economy.balance==200,"no new program payout or cost")
	await close_book();app.queue_free();await spin()
	print("WEEKLY_PROGRAM_UI_RESULT ",checks," checks ",bad," failures")
	quit(0 if bad==0 else 1)
