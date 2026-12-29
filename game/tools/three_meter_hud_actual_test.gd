extends SceneTree
# Actual E mounts, Space/Shift/Finish and real clean pull-up; three independent
# controller quantities. Boundary snapshots explicitly presentation-only, then
# exact values restored before any additional physics or save.
const Main=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const S=preload("res://core/session_state.gd")
const Stations=preload("res://station_layout.gd")
const Plates=preload("res://plate_load.gd")
const Readout=preload("res://ui/training_readout.gd")
const DT:=1./60.
const PREF_100:=1  # PCSettings.HUD_TEXT currently [1.15, 1.0, 1.30].
var app
var g
var candidate:=false
var native:=false
var native_size:=Vector2i(1920,1080)
var output:=""
var checks:=0
var bad:=0
var reports:Array=[]
var captures:Array=[]
var authority:Array=[]
var variant:=""
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<40:printerr("FAIL "+msg)
func isolated()->bool:
	var en:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var env:=OS.get_environment(en).replace("\\","/").simplify_path().trim_suffix("/")
	var data:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if not env.is_absolute_path() or not data.begins_with(env+"/"):return false
	if env.get_file().begins_with("dvor-three-meter-qa-"):return true
	# Actual project_audit.py sandbox and unique custom user directory.
	var name:=data.get_file()
	var audit:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
	var sandbox:=project.get_base_dir()
	var audit_data:=OS.get_environment("XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	return audit.search(name)!=null and project.get_file()=="project" and sandbox.get_file().begins_with("dvor-audit-project-") and audit_data==sandbox.path_join("data") and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false)) and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==name
func _initialize()->void:call_deferred("run")
func frames(n:=6)->void:
	for i in n:await process_frame
func key(k:Key,on:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
	ck(Input.is_physical_key_pressed(k)==on,"Actual physical key state "+str(k))
func step(n:int)->void:
	for i in n:g._physics_process(DT)
func e_tap()->void:
	key(KEY_E,true);step(1);key(KEY_E,false);step(1)
func click(c:Control)->void:
	var p:=c.get_parent()
	while p!=null:
		if p is ScrollContainer:p.ensure_control_visible(c)
		p=p.get_parent()
	await frames()
	var pos:=c.get_global_rect().get_center()
	var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await frames(1)
	var hovered:=root.gui_get_hovered_control()
	ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"Actual mouse reached "+str(c.name))
	for on in [true,false]:
		var x:=InputEventMouseButton.new();x.button_index=MOUSE_BUTTON_LEFT;x.position=pos;x.global_position=pos;x.pressed=on;x.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(x,true)
	await frames()
func at_station(sid:int)->void:
	# Synthetic start position only. Real input and movement branch own mounts.
	g.walk_pos=Stations.center(sid)+Vector3.BACK*1.05
	g.athlete.position=g.walk_pos
	g.refresh_hud()
	ck(Stations.nearest(g.athlete.position)==sid and not g.all_occupied_stations().has(sid),"Actual free nearby station "+str(sid))
	e_tap();step(60);g.refresh_hud()
	ck(g.mounted and g.station_id==sid and not g.active and g.mount_blend>=0.999,"Actual E mount "+str(sid))
func exit_station()->void:
	e_tap();step(65);g.refresh_hud()
	ck(not g.mounted and not g.dismounting and g.station_id==-1 and not g.fatigue_strip.visible,"Actual E release and hidden workout-only meters")
func dump_authority(stage:String)->void:
	ck(g.save_game(),"Actual private save at "+stage)
	var data:Dictionary=app.store.read_slot(0)
	ck(data.has("saved_at") and data.has("yard_climate") and data.get("height_cm")==178,"Actual persisted profile "+stage)
	data.erase("saved_at");data.erase("yard_climate")
	authority.append({"stage":stage,"saved":data,"controller":[g.station_id,g.exercise,g.mount_blend,g.active,g.failed,g.bench_failed,g.height,g.velocity,g.sway,g.form,g.technique,g.reps,g.best_hold,g.mass,g.fatigue.duplicate(),g.grip_fatigue,g.power_fatigue,g.work.duplicate(),g.pending_work.duplicate(),g.earned_work.duplicate(),g.earned_endurance.duplicate(),g.earned_growth.duplicate(),g.total_training,g.records.duplicate(true),g.economy.snapshot(),g.message]})
# Only this isolated test window, never desktop/display mode settings. FullHD
# client and framebuffer are measured, not inferred or scaled up. As in the
# accepted Hall witness, borderless Windows may have a two-pixel client deficit.
func configure_native_fullhd()->void:
	var wanted:=Vector2i(1920,1080)
	var window_id:=root.get_window_id()
	root.mode=Window.MODE_WINDOWED;await frames(4)
	root.min_size=Vector2i.ZERO;root.max_size=Vector2i.ZERO;root.unresizable=false;root.borderless=false
	DisplayServer.window_set_size(Vector2i(960,540),window_id);await frames(4)
	ck(DisplayServer.window_get_mode(window_id)==DisplayServer.WINDOW_MODE_WINDOWED,"Private native window is windowed")
	var screen:=DisplayServer.window_get_current_screen(window_id)
	DisplayServer.window_set_position(DisplayServer.screen_get_position(screen)+Vector2i(16,16),window_id);await frames(2)
	root.borderless=true;await frames(4)
	var request:=wanted
	DisplayServer.window_set_size(request,window_id)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED,window_id);Engine.max_fps=0
	await frames(4)
	var client:=DisplayServer.window_get_size(window_id)
	var delta:=wanted-client
	print("THREE_METER_NATIVE_CLIENT_INITIAL wanted=",wanted," client=",client," root=",root.size)
	if client!=wanted:
		var bounded:=client==root.size and absi(delta.x)<=8 and absi(delta.y)<=8 and DisplayServer.window_get_mode(window_id)==DisplayServer.WINDOW_MODE_WINDOWED
		ck(bounded,"Measured own-window client delta within 8 pixels")
		if not bounded:return
		request+=delta;DisplayServer.window_set_size(request,window_id);await frames(4)
		client=DisplayServer.window_get_size(window_id)
	print("THREE_METER_NATIVE_CLIENT_FINAL request=",request," client=",client," root=",root.size," physical_screen=",DisplayServer.screen_get_size(screen))
	ck(client==wanted and root.size==wanted and DisplayServer.window_get_mode(window_id)==DisplayServer.WINDOW_MODE_WINDOWED,"Primary actual FullHD client exactly 1920x1080")
func size_to(sz:Vector2i,pref:int)->void:
	if not native:root.size=sz
	else:ck(DisplayServer.window_get_size()==sz and root.size==sz,"Actual unchanged exact Windows native client "+str(sz))
	g.hud_text_index=pref;g.apply_hud_text_scale();g.refresh_hud();await frames()
	g.refresh_hud();await frames()
	ck(root.size==sz,"Actual client/root test size "+str(sz))
func meter_matches(b:ProgressBar,target:float)->bool:
	return absf(b.value-clampf(target,0.,100.))<=maxf(.001,b.step*.5+.0001)
func caption_width(l:Label)->float:
	return l.get_theme_font("font").get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,l.get_theme_font_size("font_size")).x
func verify(stage:String,synthetic:=false)->void:
	var px:=root.get_stretch_transform().get_scale().y
	var scale:=float(S.PCSettings.HUD_TEXT[g.hud_text_index])
	var hud:Rect2=g.hud_root.get_global_rect()
	var dock:Rect2=g.bottom_panel.get_global_rect()
	var tools:Rect2=g.hud_tools.get_global_rect()
	var strip:Rect2=g.fatigue_strip.get_global_rect()
	ck(hud.grow(2).encloses(dock) and hud.grow(2).encloses(tools) and dock.grow(1).encloses(strip),"Actual contained HUD and meter strip "+stage)
	ck(tools.end.y<=dock.position.y+1,"Actual top/bottom distinct %s %s %.2f tools=%s dock=%s"%[stage,root.size,scale,tools,dock])
	var hands:bool=g.uses_grip()
	ck(meter_matches(g.reserve_meter,100.-g.power_fatigue),"Exact live explosive reserve "+stage)
	var actual_muscle:float=float(g.fatigue.max())
	var expected_old:float=g.grip_fatigue if hands else g.max_fatigue()
	ck(meter_matches(g.fatigue_meter,actual_muscle if candidate else expected_old),"Correct per-variant actual fatigue meter "+stage)
	var labels:Array=[g.fatigue_title,g.reserve_title]
	var bars:Array=[g.fatigue_meter,g.reserve_meter]
	if candidate:
		var gl=g.get("grip_fatigue_title")
		var gm=g.get("grip_fatigue_meter")
		ck(is_instance_valid(gl) and is_instance_valid(gm),"Actual dedicated grip meter nodes")
		if not is_instance_valid(gl) or not is_instance_valid(gm):return
		ck(gl.is_visible_in_tree()==hands and gm.is_visible_in_tree()==hands,"Grip meter shown exactly for grip exercises")
		ck(meter_matches(gm,g.grip_fatigue),"Exact distinct live grip fatigue")
		ck(g.fatigue_title.accessibility_name.begins_with("Усталость мышц") and gl.accessibility_name.begins_with("Усталость кистей") and g.reserve_title.accessibility_name.begins_with("Взрывной запас") and g.fatigue_meter.accessibility_name=="Усталость мышц" and gm.accessibility_name=="Усталость кистей" and g.reserve_meter.accessibility_name=="Взрывной запас","Complete accessible independent labels and bar names")
		if hands:
			labels.insert(1,gl);bars.insert(1,gm)
		ck(g.fatigue_strip is GridContainer and g.fatigue_strip.get_child_count()==3,"Real three-cell layout, not combined values")
		if hands and root.size==Vector2i(1920,1080) and is_equal_approx(scale,1.0):
			ck(g.fatigue_strip.columns==3,"FullHD at 100%: all three actual metrics in a single row")
	if hands:
		var ratio:float=S.WorkoutPerformance.grip_ratio(g.grip_strength,g.grip_fatigue,g.grip_load())
		ck(g.motion_label.text==Readout.grip_words(ratio) and g.motion_label.is_visible_in_tree(),"Existing actual load-vs-grip margin retained")
	var observed:Array=[]
	for i in labels.size():
		var l:Label=labels[i]
		var b:ProgressBar=bars[i]
		var cell:=l.get_parent() as Control
		var cell_rect:=cell.get_global_rect()
		var rect:=l.get_global_rect()
		var brect:=b.get_global_rect()
		var fpx:=float(l.get_theme_font_size("font_size"))*px
		ck(l.is_visible_in_tree() and b.is_visible_in_tree() and cell_rect.grow(1).encloses(rect) and cell_rect.grow(1).encloses(brect) and strip.grow(1).encloses(cell_rect),"Actual caption and bar contained in individual cell "+stage)
		ck(l.get_visible_line_count()>=l.get_line_count() and fpx>=13.44*scale-.6,"Every caption line readable at the old physical font floor "+stage)
		if candidate:
			var pct:="%d%%"%roundi(b.value)
			ck(l.text.ends_with(pct) and l.accessibility_name.ends_with(pct),"Actual displayed/accessibility percentage matches its own meter "+stage)
		if candidate and l.autowrap_mode==TextServer.AUTOWRAP_OFF:
			ck(l.get_line_count()==1 and caption_width(l)<=rect.size.x+.5,"Measured actual individual cell width fits entire label "+stage)
		ck(brect.size.y>0.0 and brect.size.x>0.0 and rect.end.y<=brect.position.y+1.0,"Actual readable bar under its corresponding caption")
		for prior in observed:
			var pr:Rect2=prior.rect
			ck(not cell_rect.grow(-.4).intersects(pr.grow(-.4)),"Zero individual meter-cell overlap "+stage)
		observed.append({"rect":cell_rect,"width":rect.size.x,"text_width":caption_width(l),"font":l.get_theme_font_size("font_size"),"font_px":fpx,"caption":l.text,"value":b.value,"rows":l.get_line_count()})
	if candidate and hands and root.size==Vector2i(1920,1080) and is_equal_approx(scale,1.0) and observed.size()==3:
		ck(absf(observed[0].rect.position.y-observed[1].rect.position.y)<1. and absf(observed[0].rect.position.y-observed[2].rect.position.y)<1.,"Three real same-y FullHD cells, all fit individually")
	for c:Control in [g.effort_button,g.finish_attempt,g.motion_label,g.hint]:
		if c.is_visible_in_tree() and not c.get_global_rect().has_area():ck(false,"Visible workout control has no physical area "+stage)
		if c.is_visible_in_tree():ck(dock.grow(2).encloses(c.get_global_rect()),"Actual existing visible workout action remains in dock "+stage)
	reports.append({"stage":stage,"synthetic":synthetic,"client":[root.size.x,root.size.y],"pref":scale,"dock_rect":dock,"tools_rect":tools,"vertical_gap":dock.position.y-tools.end.y,"exercise":g.exercise,"grip":hands,"actual_muscle":actual_muscle,"actual_grip":g.grip_fatigue,"actual_explosive":100.-g.power_fatigue,"meter_cells":observed})
func capture(stage:String)->void:
	if not native:return
	# The unmodified real apparatus camera resolves its authored target and park collision.
	g.yard.camera_clearance=-1.0;g.yard._update_camera(1.0)
	await frames(4);root.grab_focus();await frames(2)
	RenderingServer.force_draw(true,DT);await frames(2);RenderingServer.force_draw(true,DT)
	var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
	var si:=DisplayServer.window_get_current_screen()
	var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si))
	ck(DisplayServer.window_is_focused() and client.size==root.size and client.size==Vector2i(1920,1080),"Actual focused FullHD OS client; exact root framebuffer required")
	var im:=root.get_texture().get_image()
	var source:="exact root framebuffer"
	if im==null or im.is_empty() or im.get_size()!=client.size:
		# A visible desktop fallback is valid only if the whole client is on-screen.
		if screen.encloses(client):im=DisplayServer.screen_get_image_rect(client);source="actual focused Windows client pixels"
	if im==null or im.is_empty() or im.get_size()!=client.size:ck(false,"Exact original raster unavailable");return
	var low:=1.;var high:=0.
	for x in range(3,im.get_width(),19):
		for y in range(3,im.get_height(),19):
			var lum:=im.get_pixel(x,y).get_luminance();low=minf(low,lum);high=maxf(high,lum)
	ck(high-low>.3,"Actual nonblank raster")
	var name:="%s-%s-%dx%d.png"%[variant,stage,client.size.x,client.size.y]
	var path:=output.path_join(name)
	ck(im.save_png(path)==OK,"Save unmodified original native raster")
	var cam:Camera3D=g.yard.camera
	captures.append({"file":name,"stage":stage,"width":im.get_width(),"height":im.get_height(),"sha256":FileAccess.get_sha256(path),"source":source,"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"camera":str(cam.global_transform),"fov":cam.fov,"time_mode":g.yard.weather.time_mode,"hour":g.yard.weather.hour})
func primary_size()->Vector2i:return native_size if native else Vector2i(1920,1080)
func layout_rows()->Array:
	return [[native_size,PREF_100]] if native else [[Vector2i(1920,1080),PREF_100],[Vector2i(1280,720),PREF_100],[Vector2i(800,600),2]]
func matrix(stage:String)->void:
	for row in layout_rows():
		await size_to(row[0],row[1]);verify(stage)
		if native and row[0]==native_size and stage in ["pull-preparation","pull-one-clean","rings-partial","bench-failed"]:await capture(stage)
	await size_to(primary_size(),PREF_100)
func boundary_guard()->String:
	return JSON.stringify([g.exercise,g.station_id,g.mounted,g.active,g.failed,g.height,g.velocity,g.sway,g.form,g.technique,g.reps,g.hold_time,g.best_hold,g.mass,g.fatigue,g.grip_fatigue,g.power_fatigue,g.work,g.pending_work,g.pending_endurance,g.pending_growth,g.earned_work,g.earned_endurance,g.earned_growth,g.pending_grip,g.pending_power,g.earned_grip,g.earned_power,g.strength,g.endurance,g.growth,g.mastery,g.records,g.record_history,g.total_training,g.nutrition.status(),g.economy.snapshot(),g.practice_circuit.weekly_snapshot()],"",true,true).sha256_text()
func boundaries()->void:
	var original:Array=[g.fatigue.duplicate(),g.grip_fatigue,g.power_fatigue]
	var before:=boundary_guard()
	# Presentation-only boundary dimensions, no controller steps or save.
	# Every tested sample is labelled synthetic, never an earned set.
	for row in layout_rows():
		await size_to(row[0],row[1])
		for sample in [[0.,100.,9.],[9.,0.,100.],[10.,99.,0.],[99.,10.,99.],[100.,9.,10.]]:
			var value:float=sample[0]
			g.fatigue=[0.,value*.1,value,value*.41,value*.12,value*.7]
			g.grip_fatigue=sample[1];g.power_fatigue=100.-float(sample[2])
			g.refresh_hud();await frames();g.refresh_hud();await frames()
			verify("synthetic-caption-"+str(value),true)
	await size_to(primary_size(),PREF_100)
	# Rotate the maximum through all six genuine muscle channels while the
	# independent grip and explosive fatigue deliberately remain larger.
	for channel in 6:
		g.fatigue=[1.,2.,3.,4.,5.,6.];g.fatigue[channel]=72.+float(channel)
		g.grip_fatigue=97.;g.power_fatigue=95.
		g.refresh_hud();await frames();verify("synthetic-muscle-channel-"+str(channel),true)
	g.fatigue=original[0];g.grip_fatigue=original[1];g.power_fatigue=original[2]
	g.refresh_hud()
	ck(boundary_guard()==before,"Synthetic layout boundaries restore the complete actual controller/progression/weekly/nutrition/wallet state")
	await size_to(primary_size(),PREF_100)
func boundaries_non_grip()->void:
	await size_to(primary_size(),PREF_100)
	ck(not g.uses_grip(),"Actual non-grip bench selected for separate caption scope")
	var original:Array=[g.fatigue.duplicate(),g.grip_fatigue,g.power_fatigue]
	var before:=boundary_guard()
	for sample in [[6.,99.,90.],[83.,0.,95.],[0.,100.,1.]]:
		var v:float=sample[0]
		g.fatigue=[0.,v*.2,v*.1,v,v*.6,v*.4];g.grip_fatigue=sample[1];g.power_fatigue=sample[2]
		g.refresh_hud();await frames();verify("synthetic-nongrip-"+str(v),true)
	g.fatigue=original[0];g.grip_fatigue=original[1];g.power_fatigue=original[2];g.refresh_hud()
	ck(boundary_guard()==before,"Non-grip caption checks restore all actual workout and ledger state")
func run()->void:
	if not isolated():printerr("Refusing nonprivate HUD root ",OS.get_user_data_dir());quit(2);return
	var args:=OS.get_cmdline_user_args()
	if args.has("--before") and args.has("--after"):quit(2);return
	# Generic project audit runs current candidate without any extra args.
	candidate=not args.has("--before");variant="after" if candidate else "before";native=args.has("--native")
	for arg in args:
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
	if output.is_empty():output=ProjectSettings.globalize_path("user://")
	if not output.is_absolute_path():quit(2);return
	if native and (OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	# Native primary must use exact FullHD; a smaller physical display is not
	# accepted as a smaller raster. The private window is measured after startup.
	root.size=Vector2i(1280,720) if native else primary_size()
	var prefs_ok:=is_equal_approx(float(S.PCSettings.HUD_TEXT[PREF_100]),1.0) and is_equal_approx(float(S.PCSettings.HUD_TEXT[2]),1.3)
	ck(prefs_ok,"Actual user text settings 100% and 130% identified")
	if not prefs_ok:quit(1);return
	seed(42872)
	app=Main.instantiate()
	var d:="user://three_meters_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(d,d.path_join("unused.json"))
	var fixture:Dictionary={"nickname":"Хват QA","version":11,"height_cm":178,"yard_population":1,"meet_career_key":"career:three-meter-qa","strength":[70.,70.,70.,70.,70.,70.],"endurance":[80.,80.,80.,80.,80.,80.],"growth":[0.,0.,0.,0.,0.,0.],"fatigue":[0.,0.,0.,0.,0.,0.],"grip_strength":140.,"grip_endurance":90.,"explosive_power":65.,"bench_weight":20.,"bench_plates":[]}
	ck(app.store.write_slot(0,fixture)==OK,"Private real occupied test fixture")
	root.add_child(app);await process_frame;await app.start_slot(0,"Хват QA");g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"Real Game ready");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	for a:Dictionary in g.npc_crowd.agents:a.timer=10000.0
	ck(g.height_cm==178 and is_equal_approx(g.body_mass(),50.) and g.strength==fixture.strength and g.grip_strength==140.,"Actual loaded synthetic athlete and distinct starting capacities")
	g.yard.weather.set_time_mode(2);g.yard.weather.set_weather(0);g.yard.sync_time_visuals()
	g.yard.set_process(false);g.yard.weather.set_process(false)
	if native:
		await configure_native_fullhd()
		if bad>0:quit(1);return
	await size_to(primary_size(),PREF_100)
	at_station(0);ck(g.exercise==9 and g.uses_grip(),"Actual bar default dead hang")
	await matrix("hang-preparation")
	await click(g.exercise_buttons[0]);ck(g.exercise==0 and not g.active,"Physical mouse chooses real pull-up")
	await matrix("pull-preparation")
	key(KEY_SPACE,true);step(10);key(KEY_SHIFT,true);step(1)
	ck(g.previous_control and g.control_cooldown>0.0,"Actual physical Shift reached the existing control/burst branch")
	key(KEY_SHIFT,false);step(1);ck(not g.previous_control,"Actual Shift release retained")
	ck(g.active and g.reps==0 and g.height>0. and not g.failed,"Actual partial effort/control, no manufactured rep")
	for i in 300:
		if g.reached_top or g.failed:break
		step(1)
	ck(g.reached_top and not g.failed,"Actual pull-up upper point reached")
	key(KEY_SPACE,false)
	for i in 300:
		if g.reps>=1 or g.failed:break
		step(1)
	g.refresh_hud()
	ck(g.reps==1 and not g.failed and g.total_training>0. and float(g.fatigue.max())>0. and g.grip_fatigue>0. and g.power_fatigue>0.,"Real clean pull-up and three actual independently changing measures")
	await matrix("pull-one-clean")
	dump_authority("pull-one-clean")
	await boundaries()
	await click(g.finish_attempt);ck(not g.active and not g.failed and g.records.get("0:0:0",0.)==1.,"Actual Finish mouse action preserves one earned result")
	dump_authority("pull-finished")
	exit_station()
	at_station(18);ck(g.exercise==28 and g.uses_grip(),"Actual rings mount and grip exercise")
	await matrix("rings-preparation")
	key(KEY_SPACE,true);step(15);key(KEY_SPACE,false);step(1);g.refresh_hud()
	ck(g.active and not g.failed and g.height>0. and g.reps==0,"Actual partial ring pull without invented score")
	await matrix("rings-partial")
	dump_authority("rings-partial")
	await click(g.finish_attempt);exit_station()
	at_station(2);ck(g.exercise==6 and not g.uses_grip(),"Actual bench exercise does not use independent grip load")
	g.bench_plate_select.select(Plates.VALUES.find(50.))
	g.edit_bench_plates(1);g.edit_bench_plates(1)
	ck(g.mass==220. and Plates.matches(g.bench_stack,220.),"Actual canonical heavy bench selected")
	await matrix("bench-preparation")
	await boundaries_non_grip()
	key(KEY_SPACE,true)
	for i in 180:
		step(1)
		if g.failed:break
	key(KEY_SPACE,false);g.refresh_hud()
	ck(g.failed and g.bench_failed and g.reps==0,"Actual strength failure, not fake score")
	await matrix("bench-failed")
	dump_authority("bench-failed")
	await click(g.finish_attempt);exit_station()
	dump_authority("bench-released")
	var result:=FileAccess.open(output.path_join(variant+"-report.json"),FileAccess.WRITE)
	ck(result!=null,"Actual QA report path")
	if result!=null:
		result.store_string(JSON.stringify({"checks":checks,"failures":bad,"reports":reports,"captures":captures,"authority":authority,"engine":Engine.get_version_info().string,"native":native,"native_size":[native_size.x,native_size.y]},"",true,true));result.close()
	var payload:=JSON.stringify(authority,"",true,true)
	var digest_out:=FileAccess.open(output.path_join(variant+"-authority.json"),FileAccess.WRITE)
	ck(digest_out!=null,"Actual authority digest artifact")
	if digest_out!=null:digest_out.store_string(payload);digest_out.close()
	print("THREE_METER_AUTHORITY checkpoints=",authority.size()," sha256=",payload.sha256_text())
	print("THREE_METER_ACTUAL variant=",variant," checks=",checks," failures=",bad," stages=",reports.size()," actual_marks=",g.records.get("0:0:0",0.)," native=",native," captures=",captures.size())
	app.queue_free();await process_frame;quit(1 if bad else 0)
