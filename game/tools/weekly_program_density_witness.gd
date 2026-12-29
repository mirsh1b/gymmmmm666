extends "res://tools/weekly_program_ui_witness.gd"
const WeeklyProgramView=preload("res://ui/weekly_program_view.gd")
const DesktopSettings=preload("res://pc_desktop.gd")
## Same authentic input/render helpers as the full weekly authority UI witness.
## Run this exact file on the original manual UI and density candidate:
## WEEKLY_UI_NATIVE=1 WEEKLY_DENSITY_VARIANT=baseline|candidate
## WEEKLY_UI_OUT=<isolated path> and user data containing dvor-weekly-ui-qa.
## No fabricated progress or direct UI/authority writes: build six rows through
## the actual dropdowns/buttons, perform a real set and capture original root.
var variant:=OS.get_environment("WEEKLY_DENSITY_VARIANT")
var expected_day:Array=[]
var old_shell:=Vector2.ZERO
var comparison_camera:=Transform3D.IDENTITY
var comparison_fov:=0.0

# Only this isolated A/B witness freezes the actual in-game starting camera
# and fixes real clear midday settings. No product camera/weather or image
# modifications. The original root capture helper remains unchanged.
func capture(tag:String)->void:
	var requested:float=1.3 if tag.contains("compact") else (1.15 if tag.contains("medium") else 1.0)
	ck(is_equal_approx(book.text_preference,requested),"actual requested capture text preference "+tag)
	var camera:Camera3D=g.yard.camera
	camera.global_transform=comparison_camera;camera.fov=comparison_fov
	var weather:Node=g.yard.weather
	var sun:DirectionalLight3D=weather.sun
	var state:Array=[camera.global_transform,camera.fov,weather.hour,weather.mode,weather.quality,sun.rotation_degrees,sun.light_energy,sun.light_color,g.walk_pos,book.text_preference,view().phase,view().done_sets,expected_day]
	print("WEEKLY_DENSITY_MATCH ",tag," pref=",book.text_preference," SHA256=",JSON.stringify(state).sha256_text()," camera=",camera.global_transform," fov=",camera.fov," hour=",weather.hour," weather=",weather.mode," quality=",weather.quality)
	await super.capture(tag)

func fail_density(reason:String)->void:
	ck(false,reason)
	print("WEEKLY_DENSITY_RESULT ",variant," ",checks," checks ",bad," failures")
	quit(1)
	while true:await process_frame

# The Auto link never starts or mutates a program. It remains reachable
# from all manual states even when the visible rows are compact.
func auto_roundtrip(stage:String)->void:
	var old_draft:Array=book.weekly_draft.duplicate(true)
	var old_plan:Dictionary=view().duplicate(true)
	var old_core:=stable()
	await press("ProgramAutoOpen")
	ck(book.page==Book.PROGRAM and book.weekly_auto_menu and item("AutoBack")!=null,"real separate Auto menu from "+stage)
	var auto:Dictionary=g.practice_circuit.auto_view()
	ck(not bool(auto.get("active",false)),"opening Auto never starts executor "+stage)
	if int(old_plan.done_sets)>0:
		var progress:Label=item("AutoCanonicalProgress") as Label
		ck(is_instance_valid(progress) and progress.text.contains("%d / %d"%[int(old_plan.done_sets),int(old_plan.total_sets)]),"actual retained canonical progress on separate Auto screen")
	await press("AutoBack")
	ck(book.page==Book.PROGRAM and not book.weekly_auto_menu and item("ProgramAutoOpen")!=null,"real Auto back restores manual "+stage)
	ck(book.weekly_draft==old_draft and view()==old_plan and stable()==old_core,"Auto view/back preserves actual draft and career "+stage)

func top_at(name:String)->void:
	var focus_control:Control=item(name)
	if not is_instance_valid(focus_control) or focus_control.focus_mode!=Control.FOCUS_ALL:
		await fail_density("top focus target missing "+name);return
	focus_control.grab_focus();await spin()
	book.scroll.scroll_vertical=0;await spin()
	ck(book.scroll.scroll_vertical==0,"actual top of scroll")

func assert_other_shell()->void:
	await nav(Book.OVERVIEW)
	var sc:Vector2=book.shell.get_global_rect().size
	if old_shell==Vector2.ZERO:old_shell=sc
	else:ck(sc.is_equal_approx(old_shell),"existing Overview shell unchanged after Program")
	for page in range(1,Book.PROGRAM):
		await nav(page)
		ck(book.shell.get_global_rect().size.is_equal_approx(old_shell),"existing page shell unchanged "+str(page))
		ck(book.shell.get_global_rect().grow(2.).encloses(book.scroll.get_global_rect()),"existing page content fit")
	print("WEEKLY_DENSITY_UNCHANGED_SHELL ",variant," ",old_shell*root.get_stretch_transform().get_scale().y)
	await nav(Book.PROGRAM)
	await nav(Book.OVERVIEW)
	ck(book.shell.get_global_rect().size.is_equal_approx(old_shell),"return from Program restores exact old shell")
	await nav(Book.PROGRAM)

func measure(stage:String,required:int)->int:
	var count:=0
	var px:float=root.get_stretch_transform().get_scale().y
	var sc:Rect2=book.scroll.get_global_rect()
	var rows:Array=[]
	for i in range(6):
		var row:Control=item("ProgramRow%d"%i)
		if not is_instance_valid(row):
			await fail_density("actual six rows missing "+stage+" row="+str(i));return -1
		var panel:Control=row.get_parent() as Control
		var title:Label=row.find_child("ProgramRowTitle",true,false) as Label
		var rx:Label=row.find_child("ProgramRowPrescription",true,false) as Label
		var spec:Dictionary=expected_day[i]
		var rr:Rect2=panel.get_global_rect()
		var shown:bool=sc.grow(.5).encloses(rr)
		if shown:count+=1
		var title_px:float=title.get_theme_font_size("font_size")*px
		var detail_px:float=rx.get_theme_font_size("font_size")*px
		ck(title.is_visible_in_tree() and rx.is_visible_in_tree() and title.text.contains(str(book.EXERCISES[int(spec.ex)])),"actual exercise text "+str(i))
		var desired_text:String=book.value_caption(int(spec.ex),float(spec.target))
		var count_text:String="%d подх."%int(spec.sets) if variant=="candidate" else "· %d × %s"%[int(spec.sets),desired_text]
		ck(rx.text.contains(desired_text) and rx.text.contains(count_text) and rx.text.contains(WeeklyProgramView.weight_caption(book,int(spec.ex),float(spec.kg),int(spec.grip))),"exact visible desired target/load/count "+str(i))
		ck(title_px>=16.5*book.text_preference and detail_px>=14.8*book.text_preference,"unchanged readable row type "+str(i))
		ck(title.size.y+1.>=title.get_minimum_size().y and rx.size.y+1.>=rx.get_minimum_size().y,"no clipped row labels "+str(i))
		if variant=="candidate":ck(rx.text.contains("цель") and rx.text.contains("за подход"),"explicit desired per-set target "+str(i))
		rows.append({"i":i,"visible":shown,"y":rr.position.y*px,"h":rr.size.y*px,"title_px":title_px,"detail_px":detail_px})
		if stage.begins_with("draft"):
			for action in ["Edit","Up","Down","Remove"]:
				var b:Button=item("Program%s%d"%[action,i]) as Button
				ck(is_instance_valid(b) and b.is_visible_in_tree() and b.size.y*px>=35.5 and not b.accessibility_name.is_empty(),"real readable draft action "+action+str(i))
	ck(count>=0 and count<=6,"six physically measured row rectangles")
	if variant=="candidate":ck(count>=required,"candidate useful full rows %d / %d %s"%[count,required,stage])
	print("WEEKLY_DENSITY ",variant," ",stage," client=",client," preference=",book.text_preference," scroll_px=",sc.size*px," shell_px=",book.shell.get_global_rect().size*px," full_rows=",count," rows=",JSON.stringify(rows))
	geometry()
	await capture(stage)
	return count

func fill_editor(day:int,ex:int,target:float,sets:int,load_index:int,grip:int=0,edit_index:int=-1)->void:
	await press("ProgramAdd" if edit_index<0 else "ProgramEdit%d"%edit_index)
	if book.weekly_editor.is_empty():
		await fail_density("actual row editor lost");return
	await choose("ProgramExercise",ex)
	var loads:Array=g.practice_circuit.weekly_load_options(ex)
	var index:=clampi(load_index,0,loads.size()-1)
	await choose("ProgramLoad",index)
	if ex==0:await choose("ProgramGrip",grip)
	var limits:Dictionary=g.practice_circuit.weekly_target_limits(ex)
	var target_index:=roundi((target-float(limits.min))/float(limits.step))
	await choose("ProgramTarget",target_index)
	await choose("ProgramSets",sets-1)
	var option:OptionButton=item("ProgramTarget") as OptionButton
	var spec:Dictionary=book.weekly_editor.duplicate(true)
	ck(spec.ex==ex and float(spec.kg)==float(loads[index]) and spec.grip==grip and float(spec.target)==target and spec.sets==sets and g.practice_circuit.weekly_validate_row(spec),"actual editor exact legal desired load/target/sets "+str(ex))
	ck(option.get_item_text(option.selected)==book.value_caption(ex,target),"real desired target selection caption")
	await press("ProgramSaveRow")
	var rows:Array=book.weekly_draft[day]
	var actual:Dictionary=rows[-1 if edit_index<0 else edit_index]
	ck(actual==spec,"actual apply saved the exact local draft row")

func editor_snapshot(stage:String,desired:float)->void:
	var target:OptionButton=item("ProgramTarget") as OptionButton
	var sets:OptionButton=item("ProgramSets") as OptionButton
	var ex:OptionButton=item("ProgramExercise") as OptionButton
	var load:OptionButton=item("ProgramLoad") as OptionButton
	if not is_instance_valid(target) or not is_instance_valid(sets) or not is_instance_valid(ex) or not is_instance_valid(load):
		await fail_density("editor missing "+stage);return
	ck(target.get_item_text(target.selected)==book.value_caption(int(book.weekly_editor.ex),desired),"real user desired value visible")
	var sc:Rect2=book.scroll.get_global_rect()
	if variant=="candidate":
		ck(target.accessibility_name.contains("за подход"),"desired per approach control explicitly labelled")
		if client.x>=1280:ck(sc.grow(.5).encloses(target.get_global_rect()) and sc.grow(.5).encloses(sets.get_global_rect()) and sc.grow(.5).encloses(load.get_global_rect()),"primary desired count/load/sets simultaneously visible")
	geometry()
	await capture(stage)

func go()->void:
	if variant not in ["baseline","candidate"] or not OS.get_user_data_dir().contains("dvor-weekly-ui-qa"):quit(2);return
	if not native or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or output.is_empty() or AudioServer.get_driver_name()!="Dummy":quit(3);return
	print("WEEKLY_DENSITY_AUDIO ",AudioServer.get_driver_name())
	DirAccess.make_dir_recursive_absolute(output)
	root.gui_embed_subwindows=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=.85
	await resize(Vector2i(1920,1080));seed(42872)
	app=Start.new();var d:="user://weekly-density-%d"%Time.get_ticks_usec()
	app.store=Slots.new(d,d+"/legacy.json");root.add_child(app);await spin()
	await app.start_slot(0,"Спортсмен");await spin();g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		await fail_density("actual native game not loaded");return
	disable_game();book=g.record_book
	# A/B uses the actual starting camera and actual clear midday light.
	# Keep render-world visual clocks fixed; canonical sets still run through
	# the inherited ordinary game physics methods.
	g.yard.weather.set_weather(0);g.yard.weather.set_time_mode(2);g.yard.sync_time_visuals()
	g.yard._update_camera(1.0);g.yard.set_process(false)
	comparison_camera=g.yard.camera.global_transform;comparison_fov=g.yard.camera.fov
	g.hud_text_index=1;g.apply_hud_text_scale();book.readable(float(DesktopSettings.HUD_TEXT[g.hud_text_index]));g.refresh_hud();await spin()
	var saved:Dictionary=app.store.read_slot(0);var before_draft:=stable()
	await open_book();await assert_other_shell()
	ck(book.text_preference==1. and client==Vector2i(1920,1080),"primary actual Full HD 100 percent")
	await choose("ProgramPreset",0);await choose("ProgramSession",0)
	await auto_roundtrip("preview")
	await capture("density-preview-primary")
	await press("ProgramCustomize")
	if book.weekly_draft.size()!=3:
		await fail_density("actual template customization failed");return
	# Build the same six physically legal rows by real UI editing. Other days
	# remain the actual preset; no synthetic completed records are inserted.
	while book.weekly_draft[0].size()>1:
		var n:int=book.weekly_draft[0].size()
		await press("ProgramRemove%d"%(n-1))
		if book.weekly_draft[0].size()>=n:
			await fail_density("actual template row removal failed");return
	await fill_editor(0,9,6.,2,0,0,0)
	await fill_editor(0,0,8.,2,0,1)
	await fill_editor(0,1,12.,3,0)
	await fill_editor(0,22,6.,3,4)
	await fill_editor(0,23,8.,2,3)
	await fill_editor(0,27,10.,2,4)
	ck(book.weekly_draft[0].size()==6 and (item("ProgramAdd") as Button).disabled,"actual six-row legal cap")
	# The full action rail remains real under the denser row layout.
	await press("ProgramUp5");ck(int(book.weekly_draft[0][4].ex)==27,"real move up")
	await press("ProgramDown4");ck(int(book.weekly_draft[0][5].ex)==27,"real move down")
	await press("ProgramRemove5");ck(book.weekly_draft[0].size()==5,"real remove")
	await fill_editor(0,27,10.,2,4)
	expected_day=book.weekly_draft[0].duplicate(true)
	print("WEEKLY_DENSITY_PLAN SHA256=",JSON.stringify(expected_day).sha256_text()," rows=",JSON.stringify(expected_day))
	await auto_roundtrip("six-row draft")
	ck(stable()==before_draft and app.store.read_slot(0)==saved and view().phase=="none","six actual editable rows do not save or train")
	await top_at("ProgramStart")
	var primary_draft:int=await measure("draft-primary",6)
	await press("ProgramEdit1")
	await choose("ProgramTarget",9)
	await top_at("ProgramExercise")
	await editor_snapshot("density-editor-primary",10.)
	await choose("ProgramTarget",7);await press("ProgramSaveRow")
	ck(book.weekly_draft[0]==expected_day,"actual desired target edit then restore")
	await resize(Vector2i(800,600));g.hud_text_index=2;g.apply_hud_text_scale();book.readable(float(DesktopSettings.HUD_TEXT[g.hud_text_index]));g.refresh_hud();await spin()
	ck(is_equal_approx(book.text_preference,1.3),"actual compact 130 percent")
	await top_at("ProgramStart")
	var compact_draft:int=await measure("draft-compact",2)
	# Exercise action beyond first screen must remain usable via genuine
	# focus scrolling, paired wheel and physically selected popup item.
	var bar:VScrollBar=book.scroll.get_v_scroll_bar()
	ck(bar.max_value>bar.page+1.,"six actual compact rows exceed viewport")
	var p:Vector2=book.scroll.get_global_rect().end-Vector2(12.,16.)
	var wheel_mask:int=1 << (int(MOUSE_BUTTON_WHEEL_DOWN)-1)
	for j in range(5):
		for held in [true,false]:
			var e:=InputEventMouseButton.new()
			e.position=p;e.global_position=p;e.button_index=MOUSE_BUTTON_WHEEL_DOWN
			e.factor=1.;e.pressed=held;e.button_mask=wheel_mask if held else 0
			root.push_input(e,true)
	await spin();ck(book.scroll.scroll_vertical>0,"actual paired compact wheel moves six-row draft")
	var b:Button=item("ProgramEdit5") as Button
	b.grab_focus();await spin()
	ck(book.scroll.get_global_rect().grow(2.).encloses(b.get_global_rect()),"actual focus scroll reaches last row")
	await ui_key(KEY_TAB);var owner:Control=root.gui_get_focus_owner()
	ck(is_instance_valid(owner) and owner!=b and book.is_ancestor_of(owner),"actual Tab traverses compact draft")
	await joy(JOY_BUTTON_DPAD_UP)
	owner=root.gui_get_focus_owner()
	ck(is_instance_valid(owner) and book.is_ancestor_of(owner),"actual controller focus compact draft")
	await press("ProgramEdit5");await choose("ProgramTarget",10)
	await top_at("ProgramExercise")
	await editor_snapshot("density-editor-compact",11.)
	await choose("ProgramTarget",9);await press("ProgramSaveRow")
	ck(book.weekly_draft[0]==expected_day,"actual compact target edit and restore")
	await resize(Vector2i(1280,720));g.hud_text_index=0;g.apply_hud_text_scale();book.readable(float(DesktopSettings.HUD_TEXT[g.hud_text_index]));g.refresh_hud();await spin()
	await top_at("ProgramStart");var medium_draft:int=await measure("draft-medium",3)
	await resize(Vector2i(1920,1080));g.hud_text_index=1;g.apply_hud_text_scale();book.readable(float(DesktopSettings.HUD_TEXT[g.hud_text_index]));g.refresh_hud();await spin()
	var before_begin:=stable();await press("ProgramStart")
	ck(view().phase=="active" and view().done_sets==0 and view().days[0].rows.size()==6 and stable()==before_begin,"actual six-row program begins only when requested")
	await close_book();ck(mount(9),"actual first planned hang station")
	hang(6.12);ck(not g.failed and g.credited_hold>=6. and view().done_sets==0,"real clean hold before settlement")
	finish();ck(view().done_sets==1 and view().current.done_sets==1,"one real clean set credited")
	await open_book();await press("ProgramOverview");await auto_roundtrip("one credited set");await top_at("ProgramSession")
	ck((item("ProgramCycleProgress") as Label).text.contains("1 / ") and (item("ProgramCurrent") as Label).text.contains("2 из 2"),"actual current set and earned progress visible")
	var primary_active:int=await measure("active-primary",6)
	await resize(Vector2i(800,600));g.hud_text_index=2;g.apply_hud_text_scale();book.readable(float(DesktopSettings.HUD_TEXT[g.hud_text_index]));g.refresh_hud();await spin()
	await top_at("ProgramSession");var compact_active:int=await measure("active-compact",2)
	if variant=="candidate":
		for name in ["ProgramCurrentPrescription","ProgramCurrentRecord","ProgramNextExercise","ProgramCreditRule","ProgramRecovery"]:
			var extra:Control=item(name)
			ck(is_instance_valid(extra) and extra.is_visible_in_tree(),"compact active preserves scrollable current/next/recovery/rule "+name)
	# The primary reference is measured, not inferred from desired dimensions.
	print("WEEKLY_DENSITY_SUMMARY ",variant," primary_draft=",primary_draft," compact_draft=",compact_draft," medium_draft=",medium_draft," primary_active=",primary_active," compact_active=",compact_active)
	await press("ProgramCancel");var before_cancel:=stable();await press("ProgramConfirmYes")
	ck(view().phase=="none" and stable()==before_cancel,"actual cancel preserves records/body/wallet")
	await close_book();app.queue_free();await spin()
	print("WEEKLY_DENSITY_RESULT ",variant," ",checks," checks ",bad," failures")
	quit(0 if bad==0 else 1)
