extends "res://tools/npc_shared_bench_card_test.gd"
## Real menus plus actual G/E/Space invitation route, isolated diagnostic only.
## --logic-only creates a receipt of logic checks, never native pixels.
const PC=preload("res://pc_desktop.gd")
const SIZES=[Vector2i(1280,720),Vector2i(800,600)]
var logic_only:=false
var output:=""
var originals:Array=[]
var observed:Array=[]
var resident_receipt:Dictionary={}
var extent:=Vector2i.ZERO
var requested_extent:=Vector2i.ZERO
var viewport_mode:=""

func safe_profile()->bool:
	var name:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var raw:=OS.get_environment(name)
	if raw.is_empty():return false
	var data:=raw.replace("\\","/").simplify_path().trim_suffix("/")
	var user_path:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	var qa:=data.get_base_dir()
	output=OS.get_environment("DVOR_NATIVE_UI_OUT").replace("\\","/").simplify_path().trim_suffix("/")
	if OS.get_name()=="Windows":
		if OS.get_environment("LOCALAPPDATA").replace("\\","/").simplify_path().trim_suffix("/")!=qa.path_join("cache"):return false
	else:
		if OS.get_environment("XDG_CONFIG_HOME").simplify_path().trim_suffix("/")!=qa.path_join("config") or OS.get_environment("XDG_CACHE_HOME").simplify_path().trim_suffix("/")!=qa.path_join("cache"):return false
	return data.is_absolute_path() and data.get_file()=="data" and qa.get_file().begins_with("dvor-native-ui-qa.") and user_path.begins_with(data+"/") and output.is_absolute_path() and output.begins_with(qa+"/")

func settle(n:=6)->void:
	for i in n:await process_frame

func resize_to(wanted:Vector2i)->bool:
	requested_extent=wanted;viewport_mode="normal" if wanted.x==1280 else "compact"
	extent=wanted;root.size=wanted
	if not logic_only:
		root.mode=Window.MODE_WINDOWED;root.borderless=true;root.unresizable=false;root.min_size=Vector2i.ZERO;root.max_size=Vector2i.ZERO
		var si:=DisplayServer.window_get_current_screen();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si))
		root.position=screen.position;root.grab_focus();await settle(3)
		# Hosted Windows desktops sometimes expose only 1024x768. Native
		# normal fallback keeps the 16:9 shape; never enlarge/crop a raster.
		var target:=wanted
		if wanted.x==1280 and (screen.size.x<wanted.x or screen.size.y<wanted.y):
			var fit:=minf(float(screen.size.x)/wanted.x,float(screen.size.y)/wanted.y)
			target=Vector2i(floori(wanted.x*fit),floori(wanted.y*fit))
		var requested:=target
		for i in 4:
			root.size=requested;await settle(5);RenderingServer.force_draw(true,DT)
			var diff:=target-DisplayServer.window_get_size()
			if diff==Vector2i.ZERO:break
			if absi(diff.x)>4 or absi(diff.y)>4:break
			requested+=diff
		# Root layout and captured pixels must correspond to this actual client.
		var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size());extent=client.size
		var mode_ok:=extent.x==target.x and absi(extent.y-target.y)<=4
		if wanted.x==1280:mode_ok=mode_ok and extent.x>=960 and extent.y>=540 and extent.x<=wanted.x and extent.y<=wanted.y and absf(float(extent.y)-extent.x*9./16.)<=4.
		else:mode_ok=mode_ok and extent.x==800 and extent.y>=596 and extent.y<=600
		var safe:=mode_ok and root.size==extent and screen.encloses(client) and DisplayServer.window_is_focused()
		print("NATIVE UI geometry requested=",wanted," target=",target," actual=",extent," root=",root.size," screen=",screen," focus=",DisplayServer.window_is_focused())
		ck(safe,"Actual native client matches supported mode "+str(wanted));if not safe:return false
	else:
		await settle(5)
		ck(root.size==wanted,"Logic viewport exact "+str(wanted));if root.size!=wanted:return false
	return true

func actual_click(c:Control)->bool:
	if not is_instance_valid(c) or not c.is_visible_in_tree():ck(false,"Requested real visible control");return false
	await settle()
	var pos:=c.get_global_rect().get_center();var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await settle(1)
	var hovered:=root.gui_get_hovered_control();var correct:=hovered==c or (hovered!=null and c.is_ancestor_of(hovered));ck(correct,"Actual pointer "+str(c.name))
	if not correct:return false
	for on in [true,false]:
		var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=on;e.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0;root.push_input(e,true)
	await settle();return true

func menu_key(k:Key)->void:
	for on in [true,false]:
		var event:=InputEventKey.new();event.keycode=k;event.physical_keycode=k;event.pressed=on
		Input.parse_input_event(event);Input.flush_buffered_events();await settle(1)

func named(parent:Node,caption:String)->Button:
	for b:Button in parent.find_children("*","Button",true,false):
		if b.text==caption and b.is_visible_in_tree() and b.get_window()==root:return b
	return null

func capture(stage:String,scale:String,meta:Dictionary={})->void:
	var entry:Dictionary={"stage":stage,"requested_size":[requested_extent.x,requested_extent.y],"size":[extent.x,extent.y],"viewport_mode":viewport_mode,"scale":scale,"meta":meta.duplicate(true)};observed.append(entry.duplicate(true))
	if logic_only:return
	await settle(8);RenderingServer.force_draw(true,DT)
	var size:=DisplayServer.window_get_size();var im:=root.get_texture().get_image();var source:="root framebuffer"
	if im==null or im.is_empty() or im.get_size()!=size:
		var client:=Rect2i(DisplayServer.window_get_position(),size);var si:=DisplayServer.window_get_current_screen();var screen:=Rect2i(DisplayServer.screen_get_position(si),DisplayServer.screen_get_size(si))
		if not screen.encloses(client) or not DisplayServer.window_is_focused():ck(false,"No actual focused native framebuffer");return
		im=DisplayServer.screen_get_image_rect(client);source="actual Windows client pixels"
	if im==null or im.is_empty() or im.get_size()!=extent or size!=extent:ck(false,"Missing exact actual native raster "+stage);return
	var low:=1.;var high:=0.
	for x in range(3,size.x,23):
		for y in range(3,size.y,23):
			var lum:=im.get_pixel(x,y).get_luminance();low=minf(low,lum);high=maxf(high,lum)
	if high-low<.12:ck(false,"Blank native raster "+stage);return
	var filename:="%s-%s-%dx%d.png"%[stage,viewport_mode,size.x,size.y];var path:=output.path_join(filename)
	var ok:=im.save_png(path)==OK;ck(ok,"Original native PNG "+filename);if not ok:return
	entry.merge({"file":filename,"sha256":FileAccess.get_sha256(path),"width":size.x,"height":size.y,"source":source},true);originals.append(entry)

func menu_layout(menu,occupied:bool)->void:
	var bounds:Rect2=menu.get_global_rect();var px:=root.get_stretch_transform().get_scale().y
	ck(menu.visible and menu.cards.get_child_count()==4 and menu.landing_action.is_visible_in_tree(),"Real four-slot career menu")
	ck(menu.landing_action.text==("ПРОДОЛЖИТЬ" if occupied else "НОВАЯ КАРЬЕРА"),"Primary action reflects real occupied state")
	ck(bounds.grow(2.).encloses(menu.landing_action.get_global_rect()) and bounds.grow(2.).encloses(menu.slot_scroll.get_global_rect()),"Primary and slot list fit actual viewport")
	ck(menu.landing_action.get_theme_font_size("font_size")*px>=13.3 and menu.landing_action.size.y*px>=33.,"Primary font and action height remain usable")
	for card:Control in menu.cards.get_children():ck(card.size.x<=menu.slot_scroll.size.x+1.,"Career card fits available scroll width")
	for label:String in ["Настройки ПК","Подключиться","Выйти из игры"]:
		var b:=named(menu,label);ck(is_instance_valid(b) and bounds.grow(2.).encloses(b.get_global_rect()),"Real top menu action "+label)

func wait_game(app)->bool:
	for n in 180:
		if is_instance_valid(app.game) and app.game.session_ready:return true
		await process_frame
	return false

func menu_route()->void:
	seed(42872)
	var app:=Startup.new();var d:="user://native_ui_menu_%d"%OS.get_process_id();app.store=Slots.new(d,d.path_join("unused.json"));root.add_child(app);await settle(8)
	var menu=app.menu
	if not is_instance_valid(menu):ck(false,"Actual Startup menu missing");app.queue_free();return
	ck(menu.landing_action.has_focus() and not app.store.occupied(0),"Fresh real menu focused safe create")
	for dim:Vector2i in SIZES:
		if not await resize_to(dim):app.queue_free();return
		menu_layout(menu,false);await capture("menu_empty","responsive_menu",{"occupied":false,"slots":4})
		if not await actual_click(menu.showcase_toggle):app.queue_free();return
		ck(menu.showcase.is_visible_in_tree() and menu.showcase_drawer.visible and menu.get_global_rect().grow(2.).encloses(menu.showcase_drawer.get_global_rect()),"Actual Atlas opens within viewport")
		var clip:int=1;menu.showcase_scroll.ensure_control_visible(menu.showcase.clip_buttons[clip]);await settle()
		if not await actual_click(menu.showcase.clip_buttons[clip]):app.queue_free();return
		ck(menu.showcase.clip_index==clip,"Actual Atlas clip selection")
		menu.showcase_scroll.scroll_vertical=0;await settle()
		await capture("atlas","responsive_menu",{"clip":clip,"title":menu.showcase.CLIPS[clip].get("title","")})
		if not await actual_click(menu.showcase_close):app.queue_free();return
		ck(not menu.showcase.is_visible_in_tree() and menu.showcase_toggle.has_focus(),"Atlas closes and restores focus")
	if not await resize_to(SIZES[0]):app.queue_free();return
	if not await actual_click(menu.landing_action):app.queue_free();return
	ck(menu.nickname_dialog.visible and menu.nickname_input.has_focus(),"Actual career registration opened")
	# Real in-tree input field, not a crafted slot dictionary or injected save.
	menu.nickname_input.text="Саша";menu.nickname_input.text_changed.emit(menu.nickname_input.text)
	if not await actual_click(menu.nickname_dialog.ok):app.queue_free();return
	if not await wait_game(app):ck(false,"Actual new career failed to enter game");app.queue_free();return
	ck(app.store.occupied(0) and app.game.height_cm==167,"New player created through real menu")
	await app.game.leave_to_menu();await settle(10);menu=app.menu
	if not is_instance_valid(menu) or is_instance_valid(app.game):ck(false,"Actual return to occupied profile menu failed");app.queue_free();return
	var saved:Dictionary=app.store.read_slot(0)
	ck(saved.get("nickname","")=="Саша" and app.store.occupied(0) and not app.store.occupied(1),"Actual saved career, no fabricated slots")
	for dim:Vector2i in SIZES:
		if not await resize_to(dim):app.queue_free();return
		menu_layout(menu,true);await capture("menu_occupied","responsive_menu",{"occupied":true,"slots":4,"nickname":"Саша"})
	if not await resize_to(SIZES[0]):app.queue_free();return
	if not await actual_click(menu.landing_action):app.queue_free();return
	if not await wait_game(app):ck(false,"Real continue failed");app.queue_free();return
	ck(app.game.session_ready and app.game.height_cm==167,"Continue uses actual saved profile")
	await app.game.leave_to_menu();await settle();app.queue_free();await settle(4)

func card_layout(g,p,stage:String)->void:
	for dim:Vector2i in SIZES:
		if not await resize_to(dim):return
		var idx:=2 if dim.x==800 else 1;g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud();await settle(8)
		ck(p.visible and not p.waiting and g.hud_root.get_global_rect().grow(2.).encloses(p.dialogue_shell.get_global_rect()),"G challenge stays inside real viewport")
		for cell:Control in [p.mark,p.common_weight]:
			if not cell.visible:continue
			p.body_scroll.ensure_control_visible(cell);await settle(2)
			ck(p.body_scroll.get_global_rect().grow(2.).encloses(cell.get_global_rect()),"Challenge row reachable by real scroll "+str(dim))
		ck(p.send.is_visible_in_tree() and p.dialogue_shell.get_global_rect().grow(2.).encloses(p.send.get_global_rect()),"Separate invitation action is visible")
		var px:=root.get_stretch_transform().get_scale().y
		ck(p.mark.get_theme_font_size("font_size")*px>=10.5,"Record text physically readable")
		p.body_scroll.ensure_control_visible(p.mark);await settle(3)
		await capture(stage,str(roundi(100.*PC.HUD_TEXT[idx])),{"resident":p.target_id,"weight":p.bench_input.value,"mark":p.mark.text,"button":p.common_weight.text})

func invitation_route()->void:
	seed(92176)
	var app:=Startup.new();var d:="user://native_ui_invitation_%d"%OS.get_process_id();app.store=Slots.new(d,d.path_join("unused.json"));root.add_child(app);await process_frame;await app.start_slot(0,"Саша")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"Real resident world missing");app.queue_free();return
	g.set_process(false);g.set_physics_process(false);g.yard.weather.set_quality(2)
	var c=g.npc_crowd;var p=g.npc_dialogue;c._render_local_roster(true)
	for actor in c.actors:
		if is_instance_valid(actor):actor._process(DT)
	var id:=-1
	for i in [1,2,3,4,0]:
		if Train.can_train(c.profiles[i],6,20.) and talk(g,i):id=i;break
	if id<0 or not p.visible:ck(false,"Physical G opens genuine nearby resident invitation");app.queue_free();return
	ck(id>=0 and p.target_id==id,"Physical G selects actual resident")
	p.sports[2].grab_focus();tap(g,KEY_ENTER);await settle()
	ck(p.selected_ex==6 and p.mark.text.count("пока нет записи")==2 and p.common_weight.disabled,"Both empty real records, not fake values")
	await card_layout(g,p,"challenge_empty")
	if bad>0:app.queue_free();return
	# Earn both records through the existing actual partner route. No injected ledger.
	p.bench_input.value=20.;p.together.grab_focus();tap(g,KEY_ENTER);await process_frame
	if not c.duel_active() or not c.duel.shared or c.duel.ex!=6 or c.duel.kg!=20.:ck(false,"Actual shared bench confirmation");app.queue_free();return
	var station:int=c.duel.station;var entry:=Layout.center(station)+Vector3.BACK*1.25
	if g.watch_id>=0:tap(g,KEY_V)
	var at_bench:=false;var witness_reps:=0;c.collect_humans()
	for tick in 750:
		var actor:Dictionary=c.agents[id];at_bench=at_bench or (actor.phase=="train" and actor.station==station);witness_reps=maxi(witness_reps,int(actor.reps))
		if c.duel.phase in ["ready","cancelled","done"]:break
		for substep in 12:c.simulate(DT,g.remote_occupied_stations())
		c._render_local_roster(true)
		for a in c.actors:
			if is_instance_valid(a):a._process(.2)
	var theirs:int=int(c.profiles[id].records.get("6:40",0))
	if c.duel.phase!="ready" or not at_bench or theirs<=0 or theirs!=witness_reps or int(c.duel.npc_score)!=theirs:ck(false,"Actual NPC completed correct 20 kg set");app.queue_free();return
	if g.watch_id>=0:tap(g,KEY_V)
	to(g,entry);tap(g,KEY_E)
	if not g.mounted or g.station_id!=station or c.duel.phase!="player" or g.mass!=20.:ck(false,"Physical E mounts assigned exact 20kg bench");app.queue_free();return
	for t in 100:g._physics_process(DT)
	key(g,KEY_SPACE,true)
	for t in 450:
		if g.reached_top or g.failed:break
		g._physics_process(DT)
	key(g,KEY_SPACE,false)
	for t in 300:
		if g.reps>0 or g.failed:break
		g._physics_process(DT)
	var ours:int=int(g.records.get("6:40",0));tap(g,KEY_E)
	if ours<=0 or c.duel.phase!="done" or int(c.duel.player_score)!=ours:ck(false,"Player's physical clean rep earned actual record");app.queue_free();return
	world(g,2.);if c.duel.phase=="done":c.dismiss_duel()
	c._render_local_roster(true)
	for a in c.actors:
		if is_instance_valid(a):a._process(DT)
	if not talk(g,id):ck(false,"Physical G reopens same resident");app.queue_free();return
	p.sports[2].grab_focus();tap(g,KEY_ENTER);await settle()
	ck(p.selected_ex==6 and p.bench_input.value==50. and not p.common_weight.disabled and p.common_weight.text.contains("20 кг"),"Only actual same-load records offered")
	var own_log:Dictionary=g.records.duplicate(true);var peer_log:Dictionary=c.profiles[id].records.duplicate(true);var cash:Dictionary=g.economy.snapshot().duplicate(true);var occupations:Array=c.occupied().duplicate();var sent:=[]
	p.shared_requested.connect(func(_i,_e,_k):sent.append(true));p.duel_requested.connect(func(_i,_e,_k):sent.append(true))
	p.common_weight.grab_focus();tap(g,KEY_ENTER);await settle()
	ck(p.bench_input.value==20. and p.mark.text.contains("Вы: %d повт."%ours) and p.mark.text.contains("Соперник: %d повт."%theirs),"Actual Enter shows both earned counts")
	ck(p.common_weight.has_focus() and not c.duel_active() and sent.is_empty() and c.occupied()==occupations and cash==g.economy.snapshot() and own_log==g.records and peer_log==c.profiles[id].records,"Read-only common load prefill, no invitation or reward")
	resident_receipt={"resident":id,"station":station,"kg":20,"player_reps":ours,"resident_reps":theirs}
	await card_layout(g,p,"challenge_earned")
	to(g,Vector3(32,0,38));g.update_player_conversation(.2);ck(not p.visible and sent.is_empty(),"Leaving conversation closes real card")
	app.queue_free();await settle(4)

func run()->void:
	logic_only=OS.get_cmdline_user_args().has("--logic-only")
	if not safe_profile():printerr("Explicit private dvor-native-ui-qa data and output required");quit(2);return
	if logic_only:
		if DisplayServer.get_name()!="headless":printerr("Logic-only cannot capture pixels");quit(2);return
	else:
		if OS.get_environment("GITHUB_ACTIONS")!="true" or OS.get_name()!="Windows" or not OS.has_feature("editor") or DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12" or not RenderingServer.get_video_adapter_name().to_lower().contains("microsoft basic render driver"):
			printerr("Native CI Windows Forward+ D3D12 software renderer required");quit(2);return
	if DirAccess.make_dir_recursive_absolute(output)!=OK:quit(2);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	if await resize_to(SIZES[0]):await menu_route()
	if bad==0 and await resize_to(SIZES[0]):await invitation_route()
	ck(observed.size()==10,"All five actual UI states at two sizes")
	if not logic_only:
		var unique:Dictionary={}
		for frame in originals:unique[frame.sha256]=true
		ck(originals.size()==10 and unique.size()==10,"All 10 distinct native originals captured")
	var receipt:={"passed":bad==0,"checks":checks,"failures":bad,"native":not logic_only,"source_sha":OS.get_environment("GITHUB_SHA"),"engine":Engine.get_version_info().string,"os":OS.get_name(),"renderer":"not_rendered" if logic_only else RenderingServer.get_current_rendering_method(),"driver":"none" if logic_only else RenderingServer.get_current_rendering_driver_name(),"adapter":"" if logic_only else RenderingServer.get_video_adapter_name(),"resident":resident_receipt,"observed":observed,"frames":originals}
	var f:=FileAccess.open(output.path_join("receipt.json"),FileAccess.WRITE)
	if f==null:quit(1);return
	f.store_string(JSON.stringify(receipt,"\t"));f.close();print("NATIVE_UI_RESULT ",checks," checks, failures=",bad," stages=",observed.size()," native_frames=",originals.size()," logic_only=",logic_only);quit(1 if bad>0 else 0)
