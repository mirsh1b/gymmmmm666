extends SceneTree
# Same source runs against #778 and the candidate. Detached old-format test saves only.
const Startup = preload("res://startup.gd")
const Slots = preload("res://save_slots.gd")
const Shape = preload("res://anatomical_physique.gd")
const Stations = preload("res://station_layout.gd")
var side := OS.get_environment("MUSCLE_OVERVIEW_SIDE")
var out_dir := OS.get_environment("MUSCLE_OVERVIEW_OUT")
var native := OS.get_environment("MUSCLE_OVERVIEW_NATIVE") == "1"
var checks := 0
var failures: PackedStringArray = []
var cases: Array = []
var captures: Array = []
var play_trace: Array = []
var nested: Dictionary = {}
var app: Node
var g: Node
var board: Control
var store: RefCounted

func _initialize() -> void: call_deferred("go")
func ck(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL ", message)

func settle(n := 5) -> void:
	for i in n: await process_frame

func tap(code: Key, mods := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = mods
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func pad(button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func click(b: Control) -> void:
	var p := b.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	root.push_input(m, true)
	await settle(1)
	var hovered := root.gui_get_hovered_control()
	ck(hovered == b or (hovered != null and b.is_ancestor_of(hovered)), "actual pointer reaches " + str(b.name))
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.position = p
		e.global_position = p
		root.push_input(e, true)
	await settle()

func fixture(slot: int, percentages: Array) -> void:
	var channels: Array = Shape.channels(Shape.zero6())
	for i in Shape.REGION_CHANNELS.size():
		for k in Shape.REGION_CHANNELS[i]:
			channels[k] = float(percentages[i]) / 100.0 * 1.6
	var doc := {"version":9, "nickname":"ШМШМШМШМШМШМШМШМШМ" if slot==2 else "Спортсмен", "height_cm":177, "growth":[.12,.18,.24,.31,.41,.19],
		"physique":{"groups":channels,"tone":3,"fat":16.0}, "strength":[7,9,8,11,12,10],
		"endurance":[9,11,8,7,5,14], "records":{"9:0":17.5}, "training":17.0, "grip_strength":9.2, "grip_endurance":13.6}
	# Author a legacy fixture (not a new save transaction) identically on A and B.
	# write_slot would inject the current wall-clock time in saved_at.
	doc["saved_at"]="2026-11-18 17:00:00"
	ck(store.ensure_directory()==OK and store.write_document(store.path_for(slot),doc)==OK and not store.read_slot(slot).is_empty(),
		"wrote byte-stable, loader-validated pre-#778 v9 fixture " + str(slot))

func ordered_ids() -> Array:
	var result := []
	for tile in board.muscles.get_children(): result.append(board.region_shells.find(tile))
	return result

func core() -> Dictionary:
	return {"height":g.height_cm,"growth":g.growth.duplicate(),"physique":g.physique.duplicate(true),
		"strength":g.strength.duplicate(),"endurance":g.endurance.duplicate(),"grip":g.grip_strength,
		"wallet":g.economy.balance,"stock":g.economy.snapshot().duplicate(true),"records":g.records.duplicate(true),
		"reps":g.reps,"active":g.active,"exercise":g.exercise,"mounted":g.mounted,"nutrition":g.nutrition.status().duplicate(true)}

func rect_px(control: Control) -> Array:
	var r := control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
	var s := root.get_stretch_transform().get_scale()
	return [snappedf(r.position.x*s.x,.1),snappedf(r.position.y*s.y,.1),snappedf(r.size.x*s.x,.1),snappedf(r.size.y*s.y,.1)]

func check_label(l: Label, host: Control, context: String) -> void:
	var room: bool = host.get_global_rect().grow(1.0).encloses(l.get_global_rect())
	ck(bool(room) and l.get_line_count()==1 and l.get_visible_line_count()==1, context + ": one complete line " + l.text)
	var f := l.get_theme_font_size("font_size")
	ck(l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,f).x<=l.size.x+1.5, context + ": glyph width " + l.text)

func check_button(b: Button, host: Control, context: String) -> void:
	var font_size := b.get_theme_font_size("font_size")
	var skin := b.get_theme_stylebox("normal").get_minimum_size().x
	var icon_width := 0.0 if b.icon==null else float(mini(b.icon.get_width(),b.get_theme_constant("icon_max_width")))+float(b.get_theme_constant("h_separation"))
	var required := b.get_theme_font("font").get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x+skin+icon_width
	ck(host.get_global_rect().grow(1.0).encloses(b.get_global_rect()) and required<=b.size.x+1.5, context+": physical action fits "+b.text)

# Native QA-only: same focused Win32 client method as native_ui_witness.gd.
# Production stretch/content scale settings are not changed.
func resize_native(wanted: Vector2i) -> bool:
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.unresizable=false
	root.min_size=Vector2i.ZERO
	root.max_size=Vector2i.ZERO
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,false)
	var si:=DisplayServer.window_get_current_screen()
	var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si))
	root.position=screen.position
	root.grab_focus()
	await settle(3)
	var request:=wanted
	for i in 4:
		root.size=request
		await settle(5)
		RenderingServer.force_draw(true,1.0/60.0)
		var diff:=wanted-DisplayServer.window_get_size()
		if diff==Vector2i.ZERO:break
		if absi(diff.x)>4 or absi(diff.y)>4:break
		request+=diff
	var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
	var physical_match:=client.size.x==wanted.x and absi(client.size.y-wanted.y)<=4
	var ok:=physical_match and root.size==client.size and screen.encloses(client) and DisplayServer.window_is_focused()
	print("MUSCLE_NATIVE_GEOMETRY requested=",wanted," actual=",client.size," root=",root.size," screen=",screen," focus=",DisplayServer.window_is_focused()," scale=",root.content_scale_factor," ok=",ok)
	return ok

func capture(name: String) -> void:
	if not native: return
	await settle(2)
	RenderingServer.force_draw(true,1.0/60.0)
	var actual := DisplayServer.window_get_size()
	var frame := root.get_texture().get_image()
	var viewport_raster := Vector2i(root.get_texture().get_size())
	var source := "game viewport texture (not desktop composite)"
	var client:=Rect2i(DisplayServer.window_get_position(),actual)
	var si:=DisplayServer.window_get_current_screen()
	var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si))
	var focused_client:=actual==root.size and screen.encloses(client) and DisplayServer.window_is_focused()
	ck(focused_client,"exact focused native client "+name)
	if frame==null or frame.is_empty() or frame.get_size()!=actual or viewport_raster!=actual:
		if not focused_client:return
		frame=DisplayServer.screen_get_image_rect(client)
		source="actual focused Windows client pixels"
	var raster:=frame.get_size() if frame!=null else Vector2i.ZERO
	ck(raster==actual, "original raster must exactly equal measured physical client")
	ck(actual==root.size and frame!=null and not frame.is_empty() and raster==frame.get_size(), "actual native viewport framebuffer or focused native client " + name)
	if frame==null or frame.is_empty() or raster!=actual:return
	var thumb := frame.duplicate() as Image
	thumb.resize(32,18,Image.INTERPOLATE_BILINEAR)
	var low := 1.0
	var high := 0.0
	for x in thumb.get_width():
		for y in thumb.get_height():
			var lum := thumb.get_pixel(x,y).get_luminance()
			low = minf(low,lum)
			high = maxf(high,lum)
	ck(high-low>.15, "non-blank native UI raster")
	var filename := name + "-canvas.png"
	ck(frame.save_png(out_dir.path_join(filename))==OK,"wrote original native framebuffer")
	captures.append({"file":filename,"source":source,"os_client":[actual.x,actual.y],"root_client":[root.size.x,root.size.y],"viewport_raster":[viewport_raster.x,viewport_raster.y],"raster":[raster.x,raster.y],"sha256":FileAccess.get_sha256(out_dir.path_join(filename))})

func sample(size: Vector2i, zoom_index: int, variant: String) -> void:
	if native:
		if not await resize_native(size):
			ck(false,"Unsupported or unfocused physical client "+str(size))
			quit(4)
			return
	else:root.size = size
	g.hud_text_index = zoom_index
	g.apply_hud_text_scale()
	await settle()
	tap(KEY_TAB)
	await settle()
	var context := "%dx%d/%d/%s" % [size.x,size.y,roundi(100.*g.PCSettings.HUD_TEXT[zoom_index]),variant]
	var measured:=DisplayServer.window_get_size() if native else root.size
	var physical_ok:=root.size==measured and measured.x==size.x and absi(measured.y-size.y)<=4 and (not native or DisplayServer.window_is_focused())
	ck(board.is_visible_in_tree() and board.muscles.is_visible_in_tree() and physical_ok,context+": real Tab at exact requested client")
	var before := core()
	var raw_path: String = store.path_for(g.slot_index)
	var save_before := FileAccess.get_sha256(raw_path)
	var order_before := ordered_ids()
	ck(order_before==range(8),context+": original canonical order")
	var report := {"id":context,"size":[size.x,size.y],"scale":g.PCSettings.HUD_TEXT[zoom_index],"actual_client":[measured.x,measured.y],"root_client":[root.size.x,root.size.y],
		"panel":rect_px(board.panel),"scroll":rect_px(board.scroll),"art":rect_px(board.art_column) if board.art_column.visible else [],
		"title_box":rect_px(board.title),"close":rect_px(board.back),"tabs":[],
		"canvas":rect_px(board),"rows":[],"visible_rows":0,
		"old_save_sha256":save_before,"game_state":before,"saved_document":store.read_slot(g.slot_index)}
	var scored: Array = []
	for i in 8:
		var name_label: Label = board.muscle_names[i]
		var value_label: Label = board.muscle_values[i]
		var tile: Control = board.region_shells[i]
		var value := value_label.text.trim_suffix("%").to_float()
		scored.append(roundi(value*10))
		var from_career:float=100.0*float(Shape.region_values(g.physique)[i])/g.Balance.MAX_GROWTH
		ck(value_label.text=="%.1f%%"%from_career,context+": actual original career value "+Shape.REGION_NAMES[i])
		check_label(name_label,tile,context)
		check_label(value_label,tile,context)
		ck(absf(board.bars[i].value-value)<=.051,context+": actual text and bar "+name_label.text)
		ck(board.scroll.get_global_rect().grow(1.0).encloses(tile.get_global_rect()),context+": whole tile visible "+name_label.text)
		report.visible_rows+=int(board.scroll.get_global_rect().grow(1.0).encloses(tile.get_global_rect()))
		report.rows.append({"id":i,"label":name_label.text,"value":value_label.text,"name_font_px":snappedf(name_label.get_theme_font_size("font_size")*root.get_stretch_transform().get_scale().y,.1),"box":rect_px(tile),"name_bounds":rect_px(name_label),"value_bounds":rect_px(value_label),"bar_bounds":rect_px(board.bars[i])})
	for b in board.tabs.get_children():
		check_button(b,board.panel,context)
		report.tabs.append({"title":b.text,"box":rect_px(b)})
	check_button(board.back,board.panel,context)
	var label := "%dx%d-zoom%d-%s" % [size.x,size.y,roundi(100.*g.PCSettings.HUD_TEXT[zoom_index]),variant]
	var capture_case:=variant=="uneven" or (variant=="equal" and size==Vector2i(800,600)) or (variant=="same-tenths" and size==Vector2i(960,540))
	if capture_case: await capture(label+"-default")
	if side=="after":
		var comp=board.get("comparison")
		ck(board.title.text.contains(g.nickname) and board.title.accessibility_name.contains(g.nickname) and board.title.get_line_count()==board.title.get_visible_line_count(),context+": entire real nickname incl. maximal width")
		ck(board.panel.get_global_rect().grow(1.0).encloses(board.title.get_global_rect()),context+": title contained")
		check_label(comp.detail,comp,context)
		check_label(comp.headline,comp,context)
		check_button(comp.lagging,comp,context)
		check_button(comp.anatomical,comp,context)
		for b: Button in [comp.anatomical,comp.lagging]:
			ck(b.focus_mode==Control.FOCUS_ALL and rect_px(b)[3]>=30,context+": focusable button and target height")
		var low: int=scored.min()
		var mins: Array=[]
		for i in 8:
			if scored[i]==low: mins.append(i)
		var same: bool=low==scored.max()
		for i in 8:
			var skin:StyleBoxFlat=board.region_shells[i].get_theme_stylebox("panel")
			var marked:bool=skin.border_width_left>skin.border_width_right
			ck(marked==(not same and scored[i]==low),context+": only actual visible minima are accented")
		if comp.high_detail.is_visible_in_tree():
			check_label(comp.high_headline,comp,context)
			check_label(comp.high_detail,comp,context)
			ck(not same and comp.high_detail.text.contains(("%.1f%%"%(float(scored.max())/10.)).replace(".",",")),context+": actual maximum and full caption")
		if same: ck(not comp.high_detail.is_visible_in_tree(),context+": equality is not represented as a competition")
		if size.x==1920 and not same: ck(comp.high_detail.is_visible_in_tree(),context+": full-size view exposes both min and max")
		ck(comp.detail.text.contains(("%.1f%%"%(float(low)/10.)).replace(".",",")),context+": displayed minimum")
		ck(comp.detail.text.begins_with("Все группы") if same else (comp.detail.text.contains(Shape.REGION_NAMES[mins[0]]) if mins.size()==1 else comp.detail.text.contains("%d из 8"%mins.size())),context+": no fabricated winner or ignored ties")
		for i in 8:
			if not same and scored[i]==low: report.rows[i]["minimum"]=true
		var sorted_ids := range(8)
		sorted_ids.sort_custom(func(a,b): return a<b if scored[a]==scored[b] else scored[a]<scored[b])
		await click(comp.lagging)
		ck(ordered_ids()==sorted_ids and comp.lagging.button_pressed and not comp.anatomical.button_pressed,context+": click sorts real controls; anatomical ties")
		if capture_case: await capture(label+"-sorted")
		for i in 8: report.rows[i]["sorted_box"]=rect_px(board.region_shells[i])
		report["comparison"]={"maximum_shown":comp.high_detail.is_visible_in_tree(),"maximum":comp.high_detail.text,"maximum_box":rect_px(comp.high_detail),"minimum_box":rect_px(comp.detail),"anatomical":rect_px(comp.anatomical),"minimum":comp.detail.text,"tip":comp.tooltip_text,"box":rect_px(comp),"sort":rect_px(comp.lagging),"sorted_ids":ordered_ids()}
		tap(KEY_F6,true)
		ck(comp.lagging.button_pressed,context+": reserved modifier not stolen")
		tap(KEY_F6)
		ck(ordered_ids()==range(8) and comp.anatomical.button_pressed,context+": F6 restores exact canonical order")
		pad(JOY_BUTTON_Y)
		ck(ordered_ids()==sorted_ids and comp.lagging.button_pressed,context+": controller Y sorts without mounting or changing exercise")
		await click(comp.anatomical)
		ck(ordered_ids()==range(8),context+": real anatomical action")
		pad(JOY_BUTTON_LEFT_SHOULDER)
		ck(board.current_set.visible,context+": LB wraps backwards to current set")
		pad(JOY_BUTTON_RIGHT_SHOULDER)
		ck(board.muscles.visible,context+": RB wraps forwards to muscle page")
		tap(KEY_PAGEDOWN,true)
		ck(board.performance.visible,context+": Ctrl+PgDn navigates one page")
		tap(KEY_PAGEUP,true)
		ck(board.muscles.visible,context+": Ctrl+PgUp returns without scrolling unrelated controls")
		pad(JOY_BUTTON_B)
		ck(not board.visible and not g.pause_interface_active(),context+": controller B closes dashboard only")
		tap(KEY_TAB)
		await settle()
	await click(board.tabs.get_child(1))
	ck(board.performance.is_visible_in_tree() and not board.muscles.is_visible_in_tree(),context+": strength route")
	if side=="after": ck(not board.get("comparison").is_visible_in_tree(),context+": no new controls on strength")
	var action:Button=board.inspect_action
	var inside:Rect2=board.scroll.get_global_rect().grow(1.)
	report["inspect_visible_at_open"]=inside.encloses(action.get_global_rect())
	var center:=inside.get_center()
	for i in 12:
		if inside.encloses(action.get_global_rect()): break
		for on in [true,false]:
			var wheel:=InputEventMouseButton.new()
			wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN;wheel.pressed=on
			wheel.position=center;wheel.global_position=center
			root.push_input(wheel,true)
		await settle(2)
	check_button(action,board.scroll,context+": model inspection reachable by wheel")
	report["inspect_reachable"]=inside.encloses(action.get_global_rect())
	await click(board.tabs.get_child(2))
	ck(board.current_set.is_visible_in_tree() and not board.performance.is_visible_in_tree(),context+": actual set route")
	tap(KEY_ESCAPE)
	ck(not board.visible and FileAccess.get_sha256(raw_path)==save_before and before==core(),context+": untouched save bytes and career state")
	report["canonical_ids"]=order_before
	report["values_tenths"]=scored
	report["state_before_after_equal"]=before==core()
	report["save_before_after_equal"]=FileAccess.get_sha256(raw_path)==save_before
	cases.append(report)

func key_event(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode=code;ev.physical_keycode=code;ev.pressed=down
	Input.parse_input_event(ev);Input.flush_buffered_events()

func advance(count: int) -> void:
	for i in count: g._physics_process(1.0/60.0)

func trace(label: String) -> void:
	play_trace.append({"sample":label,"exercise":g.exercise,"active":g.active,"mounted":g.mounted,"reps":g.reps,
		"height":g.height,"earned":g.earned_growth.duplicate(),"growth":g.growth.duplicate(),"strength":g.strength.duplicate(),
		"fatigue":g.fatigue.duplicate(),"kcal":g.nutrition.kcal,"wallet":g.economy.balance,"dose":g.recent_dose.duplicate()})

func live_set() -> void:
	var mat:Vector3=Stations.FLOOR_POINTS[1]
	g.walk_pos=mat;g.athlete.position=mat;g.refresh_hud()
	key_event(KEY_F,true);advance(1);key_event(KEY_F,false);advance(120)
	ck(g.mounted and not g.active,"physical floor mount")
	key_event(KEY_SPACE,true);advance(7)
	ck(g.active and not g.failed and g.reps==0,"real partial ascent")
	tap(KEY_TAB);await settle()
	ck(board.visible and g.active,"Tab opens while live approach continues")
	trace("before-sort")
	tap(KEY_F6)
	if side=="after": ck(board.get("comparison").lagging.button_pressed,"F6 sorts during real partial ascent")
	pad(JOY_BUTTON_Y)
	if side=="after": ck(board.get("comparison").anatomical.button_pressed,"pad restores ordinary order during actual set")
	trace("after-sort")
	for i in 300:
		if g.reached_top or g.failed: break
		advance(1)
	key_event(KEY_SPACE,false)
	for i in 300:
		if g.reps>0 or g.failed: break
		advance(1)
	ck(board.visible and g.active and g.reps==1 and not g.failed,"one real clean repetition still credited on dashboard")
	trace("one-clean-rep")
	tap(KEY_ESCAPE);await settle()
	ck(not board.visible and g.active,"Esc returns to active approach")
	await click(g.finish_attempt)
	ck(not g.active,"real finish action returned to prep")
	trace("after-finish")

func nested_back() -> void:
	key_event(KEY_E,true);advance(1);key_event(KEY_E,false);advance(150)
	ck(not g.mounted,"left floor after physical set")
	var sid:=Stations.TYPES.find(6)
	g.walk_pos=Stations.center(sid)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos
	g.refresh_hud();key_event(KEY_E,true);advance(1);key_event(KEY_E,false);advance(120)
	g.refresh_hud();await settle()
	var w=g.load_workbench
	ck(g.mounted and g.exercise==6,"actual bench before nested controls")
	await click(w.trigger)
	ck(w.visible,"real workbench open")
	var mass:float=g.mass
	tap(KEY_TAB);await settle()
	ck(board.visible and w.visible and board.z_index>w.z_index,"read-only board on top of existing workbench")
	pad(JOY_BUTTON_B);await settle()
	nested={"board_open_after_B":board.visible,"workbench_open_after_B":w.visible,"mass_before":mass,"mass_after":g.mass}
	if side=="after":ck(not board.visible and w.visible and g.mass==mass,"B only dismisses top dashboard while preserving bench and weight")
	if board.visible:tap(KEY_ESCAPE)
	if w.visible:tap(KEY_ESCAPE)
	await settle()
	ck(not w.visible and not board.visible and g.mounted and g.mass==mass,"original return to prep unchanged")

func go() -> void:
	if side not in ["before","after"] or out_dir.is_empty() or not OS.get_user_data_dir().contains("dvor-ui-overview-qa"):
		printerr("Refusing non-isolated or unidentified capture");quit(2);return
	if native and (OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus"):
		printerr("Windows Forward+ required for native cards");quit(2);return
	DirAccess.make_dir_recursive_absolute(out_dir)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=.85
	root.size=Vector2i(800,600)
	seed(921034)
	app=Startup.new()
	if native:
		# Fail closed on unsupported physical desktop extents, never scale the requested sizes.
		for target in [Vector2i(800,600),Vector2i(960,540),Vector2i(1024,768),Vector2i(1152,648),Vector2i(1280,720),Vector2i(1366,768),Vector2i(1920,1080)]:
			if not await resize_native(target):
				printerr("Requested physical client unavailable: ",target)
				quit(4)
				return
		if not await resize_native(Vector2i(800,600)):
			quit(4)
			return
	var path:="user://overview-%d"%Time.get_ticks_usec()
	store=Slots.new(path,path+"/legacy.json")
	app.store=store
	root.add_child(app)
	await settle()
	fixture(0,[61.8,31.2,25.9,45.1,18.3,18.3004,7.2,76.8])
	fixture(1,[12.2,12.2,12.2,12.2,12.2,12.2,12.2,12.2])
	fixture(2,[50.0,12.3,28.0,39.0,12.2998,84.0,12.3001,78.0])
	for slot in 4:
		await app.start_slot(slot,"Новичок" if slot==3 else "")
		g=app.game
		if not is_instance_valid(g) or not g.session_ready: printerr("Actual slot load failed");quit(3);return
		g.set_process(false);g.set_physics_process(false)
		board=g.status_board
		var title:String=["uneven","equal","same-tenths","fresh-career"][slot]
		for spec in [[Vector2i(800,600),2],[Vector2i(960,540),2],[Vector2i(1024,768),2],[Vector2i(1152,648),2],[Vector2i(1280,720),2],[Vector2i(1366,768),1],[Vector2i(1920,1080),1],[Vector2i(1920,1080),2]]:
			await sample(spec[0],spec[1],title)
		if slot==3:
			await live_set()
			await nested_back()
		app.end_game()
		await settle()
	var data:={"side":side,"engine":Engine.get_version_info().string,"os":OS.get_name(),"display":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"checks":checks,"failures":failures,"cases":cases,"captures":captures,"live_trace":play_trace,"nested_back":nested}
	var file:=FileAccess.open(out_dir.path_join("results.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(data,"\t"));file.close()
	app.queue_free();await settle()
	print("MUSCLE OVERVIEW ",side," ",checks," checks, ",failures.size()," failures, ",cases.size()," real cases")
	quit(0 if failures.is_empty() else 1)
