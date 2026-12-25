extends SceneTree
# Native A/B on identical unmodified test harness; actual menu, actual career
# creation, profile and local file read. No preset or fabricated character.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
var before:=false
var frames:=""
var failures:=0
var checks:=0
var rows:Array=[]
var captures:=0

func _initialize()->void:call_deferred("go")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL "+what)

func settle(n:=4)->void:
	for i in n:await process_frame

func visible_label(parent:Node,needle:String)->bool:
	for n:Label in parent.find_children("*","Label",true,false):
		if n.is_visible_in_tree() and n.text.contains(needle):return true
	return false

func button_named(parent:Node,label:String)->Button:
	for n:Button in parent.find_children("*","Button",true,false):
		if n.text==label and n.is_visible_in_tree() and not n.disabled:return n
	return null

func capture(stage:String,seed_i:int)->void:
	# A no-output headless dry-run validates the same live controls; the
	# workflow always requires a native Forward+ viewport and actual PNGs.
	if frames.is_empty():return
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	var target:=frames.path_join("%d-%s.png"%[seed_i,stage])
	var ok:=im!=null and not im.is_empty() and im.get_size()==root.size and im.save_png(target)==OK
	ck(ok,"native viewport "+target)
	if ok:captures+=1

func go()->void:
	for a in OS.get_cmdline_user_args():
		if a=="--before":before=true
		if a.begins_with("--png="):frames=a.trim_prefix("--png=")
	if not frames.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
			printerr("Native Forward+ required for PNG evidence")
			quit(2);return
		DirAccess.make_dir_recursive_absolute(frames)
	root.size=Vector2i(1280,720)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=.85
	print("RENDERING ",DisplayServer.get_name()," ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	var heights:Array=[]
	for seed_i in [3,246,702]:
		var folder:="user://fresh167-review-%d-%d"%[seed_i,Time.get_ticks_usec()]
		var app:=Start.new()
		app.store=Slots.new(folder,folder.path_join("unused.json"))
		root.add_child(app);await settle()
		ck(not is_instance_valid(app.online) and not app.menu.desktop_online,"isolated offline mode")
		ck(not app.store.occupied(0),"new empty slot")
		var description:="Рост от 167 до 195 см" if before else "Рост 167 см"
		ck(visible_label(app.menu.cards,description),"actual free slot description")
		await capture("empty-slot",seed_i)
		var create:=button_named(app.menu.cards,"Создать")
		ck(create!=null,"real Create button")
		if create==null:quit(1);return
		create.pressed.emit();await settle()
		var dlg:=app.menu.nickname_dialog
		ck(dlg.visible and app.menu.pending_create_slot==0,"actual nickname dialog")
		dlg.input.text="ТестРост"
		dlg.input.text_changed.emit("ТестРост")
		await capture("nickname",seed_i)
		seed(seed_i)
		dlg.get_ok_button().pressed.emit()
		var notices:Dictionary={}
		var roll_capture:=false
		var final_capture:=false
		for i in 600:
			if is_instance_valid(app.game):break
			var notice:=str(app.menu.notice.text)
			notices[notice]=true
			if before and notice.contains("КУБИК") and not notice.contains("ВЫПАЛО") and not roll_capture:
				roll_capture=true;await capture("rolling",seed_i)
			if before and notice.contains("ВЫПАЛО") and not final_capture:
				final_capture=true;await capture("rolled-result",seed_i)
			await process_frame
		ck(is_instance_valid(app.game) and app.game.session_ready,"actual playable career")
		if not is_instance_valid(app.game):quit(1);return
		var g=app.game
		g.set_process(false);g.set_physics_process(false)
		var st:=app.store.read_slot(0)
		var new_reader:=Slots.new(folder,folder.path_join("unused.json"))
		var disk:=new_reader.read_slot(0)
		var direct:=new_reader.read_document(new_reader.path_for(0))
		var h:int=g.height_cm
		var actual_actor_cm:int=g.athlete.height_cm
		var actual_actor_scale:float=g.athlete.scale.y
		heights.append(h)
		ck(h>=167 and h<=195 and g.athlete.height_cm==h,"same live game and athlete height")
		ck(int(st.get("height_cm",0))==h and int(disk.get("height_cm",0))==h and int(direct.get("height_cm",0))==h,"actual primary disk JSON plus independent reader")
		ck(absf(g.athlete.scale.y-float(h)/178.)<1e-5,"actual character geometry scale")
		var residents:Dictionary={}
		for p in g.npc_crowd.profiles:residents[int(p.height_cm)]=true
		ck(residents.size()>20,"residents retain height diversity")
		var had_roll:=false
		for n in notices:had_roll=had_roll or n.contains("КУБИК") or n.contains("ВЫПАЛО")
		if before:ck(had_roll and roll_capture and final_capture,"old roll and final result observed")
		else:ck(h==167 and not had_roll,"new 167 without roll")
		g.open_character_menu();await settle()
		var profile:String=g.character_stats[0].text
		ck(g.character_panel.is_visible_in_tree() and g.character_stats[0].is_visible_in_tree() and profile=="%d см"%h,"real athlete profile visible height")
		await capture("live-profile",seed_i)
		g.close_character_menu()
		await g.leave_to_menu()
		await settle()
		ck(not is_instance_valid(app.game) and app.menu.is_visible_in_tree(),"actual save and return")
		ck(visible_label(app.menu.cards,"%d см  ·"%h),"saved card visibly shows persisted height")
		ck(int(new_reader.read_document(new_reader.path_for(0)).get("height_cm",0))==h,"height remains in actual file after return")
		await capture("saved-slot",seed_i)
		var row:Dictionary={"seed":seed_i,"live_cm":h,"actor_cm":actual_actor_cm,"actor_scale":actual_actor_scale,"profile":profile,"primary_file_height_cm":int(direct.get("height_cm",0)),"resident_distinct_heights":residents.size(),"notices":notices.keys()}
		rows.append(row);print(JSON.stringify(row))
		root.remove_child(app);app.queue_free();await settle()
	if before:
		var distinct:Dictionary={}
		for h in heights:distinct[h]=true
		ck(distinct.size()>1 and heights.any(func(h):return h!=167),"actual old baseline random results")
	else:ck(heights==[167,167,167],"all three new careers fixed")
	var result:Dictionary={"mode":"before" if before else "candidate","display":DisplayServer.get_name(),"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name(),"rows":rows,"checks":checks,"failures":failures,"native_captures":captures}
	if not frames.is_empty():
		var f:=FileAccess.open(frames.path_join("witness.json"),FileAccess.WRITE)
		if f==null:failures+=1
		else:f.store_string(JSON.stringify(result,"  "));f.close()
	print("FRESH SOLO HEIGHT ",JSON.stringify(result))
	quit(1 if failures else 0)
