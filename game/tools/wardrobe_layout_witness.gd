extends SceneTree
## Same actual game, physical input and D7 render geometry on both revisions.
## Set WARDROBE_SIDE=before/after. Native captures are exact unaltered pixels.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var g:Game
var checks:=0
var bad:=0
var side:=OS.get_environment("WARDROBE_SIDE")
var output:=OS.get_environment("WARDROBE_OUT")
var native:=OS.get_environment("WARDROBE_NATIVE")=="1"
var client:=Vector2i.ZERO
var states:Array=[]
var images:Array=[]
func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func spin(n:=8)->void:
	for i in n:await process_frame
func key(k:Key,on:bool)->void:
	var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()
func tap(k:Key)->void:
	key(k,true);await spin(1);key(k,false);await spin(2)
func joystick(button:JoyButton)->void:
	for pressed in [true,false]:
		var e:=InputEventJoypadButton.new();e.device=0;e.button_index=button;e.pressed=pressed
		Input.parse_input_event(e);Input.flush_buffered_events();await spin(1)
func resize_to(sz:Vector2i)->void:
	if native:
		root.mode=Window.MODE_WINDOWED;root.borderless=true;root.unresizable=false;root.min_size=Vector2i.ZERO;root.max_size=Vector2i.ZERO
		root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await spin(4)
	root.size=sz;await spin()
	if native:
		for i in 4:
			var diff:=sz-DisplayServer.window_get_size()
			if diff==Vector2i.ZERO:break
			root.size+=diff;await spin(5);RenderingServer.force_draw(true,1./60.)
		ck(DisplayServer.window_get_size()==sz,"native exact client "+str(sz))
	client=sz
func reveal(c:Control)->void:
	var p:=c.get_parent()
	while p!=null:
		if p is ScrollContainer:p.ensure_control_visible(c)
		p=p.get_parent()
	await spin()
func click(c:Control)->void:
	await reveal(c)
	var pos:=c.get_global_rect().get_center()
	var m:=InputEventMouseMotion.new();m.position=pos;m.global_position=pos;root.push_input(m,true);await spin(2)
	var hovered:=root.gui_get_hovered_control()
	ck(hovered==c or (hovered!=null and c.is_ancestor_of(hovered)),"actual pointer hits "+c.name)
	for on in [true,false]:
		var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=on;e.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0
		root.push_input(e,true)
	await spin()
func scroll_wheel(scroll:ScrollContainer)->void:
	var pos:=scroll.get_global_rect().end-Vector2(12.,16.)
	for i in 5:
		var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_WHEEL_DOWN;e.pressed=true
		root.push_input(e,true)
	await spin()
func camera_wheel(button:MouseButton)->void:
	var area:=root.get_visible_rect();var pos:=Vector2(area.end.x-area.size.x*.15,area.get_center().y)
	var e:=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=button;e.pressed=true
	root.push_input(e,true);await spin(2)
func popup_key(c:OptionButton,k:Key)->void:
	# The embedded window manager routes keyboard events from the root
	# viewport to the active real popup on both headless and native clients.
	# Sending directly to PopupMenu's Viewport does not activate the menu.
	var popup:=c.get_popup()
	for on in [true,false]:
		if not popup.visible:return
		var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=on
		root.push_input(e,true);await spin(1)
func show_popup(c:OptionButton)->void:
	await click(c)
	if not c.get_popup().visible and c.has_focus():await tap(KEY_SPACE)
	ck(c.get_popup().visible,"actual dropdown opened: "+str(c.name))
func select_item(c:OptionButton,target:int)->void:
	await show_popup(c)
	var menu:=c.get_popup()
	for i in c.item_count+2:
		if menu.get_focused_item()==target:break
		await popup_key(c,KEY_DOWN)
	ck(menu.get_focused_item()==target,"keyboard reached actual popup item "+str(target))
	await popup_key(c,KEY_ENTER)
	ck(not menu.visible and c.selected==target,"keyboard selected and closed actual popup")
func open_actual()->void:
	g.walk_pos=g.yard.locker_position+Vector3(0,0,-.65);g.athlete.position=g.walk_pos;g.refresh_hud()
	g.last_e=false;key(KEY_E,true);g._physics_process(1./60.);key(KEY_E,false)
	await spin();g.yard._update_camera(1.)
	match_light()
	ck(g.wardrobe_open and g.wardrobe_panel.visible and g.yard.locker_view,"physical E enters actual locker")
	ck(g.hair_select.has_focus(),"actual first wardrobe focus")
func scroll_area()->ScrollContainer:
	var p:Node=g.hair_select.get_parent()
	while p!=null and not p is ScrollContainer:p=p.get_parent()
	return p as ScrollContainer
func cosmetics()->Array[OptionButton]:
	var all:Array[OptionButton]=[g.hair_select,g.face_select,g.beard_select,g.tone_select]
	all.append_array(g.outfit_selects)
	return all
func stable_values()->Array:
	return [g.growth.duplicate(),g.physique.duplicate(true),g.strength.duplicate(),g.endurance.duplicate(),g.economy.snapshot(),g.records.duplicate(true),g.outfit.duplicate(),g.hairstyle,g.player_face,g.player_beard]
func bounds(face:bool)->Vector4:
	# True posed source surface; do not infer framing from camera center or a
	# dummy cylinder. Include all body vertices or actual top head vertices.
	var model=g.athlete.anatomical_model
	var vertices:=D7.vertices(model,true)
	var cam:Camera3D=g.yard.camera
	var top:float=-INF
	for p in vertices:top=maxf(top,p.y)
	var lo:=Vector2(INF,INF);var hi:=Vector2(-INF,-INF);var n:=0
	for p in vertices:
		if face and p.y<top-.25:continue
		var world:Vector3=model.global_transform*p
		if cam.is_position_behind(world):continue
		var q:=cam.unproject_position(world);lo=lo.min(q);hi=hi.max(q);n+=1
	ck(n>100,"actual posed skinned vertex projection "+str(n))
	return Vector4(lo.x,lo.y,hi.x,hi.y)
func verify_layout(face:bool=false)->void:
	var panel:Control=g.wardrobe_panel
	var viewport:=root.get_visible_rect()
	var px:=root.get_stretch_transform().get_scale().y
	var scroll:=scroll_area()
	var panel_rect:=panel.get_global_rect()
	var b:=bounds(face)
	var left_margin:float=(b.x-panel_rect.end.x)*px
	var right_margin:float=(viewport.end.x-b.z)*px
	var top_margin:float=(b.y-viewport.position.y)*px
	var bottom_margin:float=(viewport.end.y-b.w)*px
	var font:float=g.hair_select.get_theme_font_size("font_size")*px
	var option_target:float=g.hair_select.size.y*px
	var popup_font:float=g.hair_select.get_popup().get_theme_font_size("font_size")*px
	var visible:=0
	for c in cosmetics():
		if scroll.get_global_rect().encloses(c.get_global_rect()):visible+=1
	var item:Dictionary={"height_cm":g.height_cm,"mass":g.body_mass(),"client":str(client),"pref":PC.HUD_TEXT[g.hud_text_index],"face":face,"panel_px":str(panel_rect.size*px),"choice_font_px":font,"popup_font_px":popup_font,"target_px":option_target,"visible_choices":visible,"margins_px":[left_margin,right_margin,top_margin,bottom_margin]}
	states.append(item);print("WARDROBE_LAYOUT ",side," ",item)
	if side=="after":
		ck(viewport.grow(1.).encloses(panel_rect),"wardrobe entirely inside actual viewport")
		ck(panel_rect.size.x/viewport.size.x<=.45,"preview retains at least 55% width")
		ck(font>=14.5*PC.HUD_TEXT[g.hud_text_index] and popup_font>=14.5*PC.HUD_TEXT[g.hud_text_index],"actual scaled option and popup text")
		ck(option_target>=33.5 and option_target<=52.,"actual compact readable click target "+str(option_target))
		ck(left_margin>=4. and right_margin>=4. and top_margin>=1. and bottom_margin>=1.,"actual D7 "+("head" if face else "body")+" clears dock and viewport")
		var camera:Button=panel.find_child("WardrobeCamera",true,false)
		var cancel:Button=panel.find_child("WardrobeCancel",true,false)
		for c:Control in [g.wardrobe_save,camera,cancel,g.wardrobe_wallet,g.outfit_note]:
			ck(panel_rect.encloses(c.get_global_rect()) and c.get_global_rect().intersection(scroll.get_global_rect()).get_area()<=1.,"sticky control fits and avoids scroll "+str(c.name))
		for c in cosmetics():ck(c.focus_mode==Control.FOCUS_ALL and not c.accessibility_name.is_empty(),"accessible actual choice "+str(c.name))
func match_light()->void:
	if not native:return
	# Identical clear, dry noon using the real weather controller for both
	# synthetic sessions. No user preferences are read or written here.
	var weather=g.yard.weather
	weather.restore_local_front({"selection":0,"wetness":0.,"age":0.})
	weather.set_time_mode(2)
	weather.set_sky_parameter("cloud_offset",Vector2.ZERO)
	g.yard.sync_time_visuals()
func light_stamp()->Dictionary:
	var weather=g.yard.weather
	var sun:DirectionalLight3D=weather.sun
	var bounce:DirectionalLight3D=weather.bounce
	var e:Environment=weather.environment
	return {"hour":weather.hour,"daylight":weather.daylight,"weather_mode":weather.mode,"wetness":weather.climate.wetness,"sun_rotation":[sun.rotation_degrees.x,sun.rotation_degrees.y,sun.rotation_degrees.z],"sun_color":sun.light_color.to_html(),"sun_energy":sun.light_energy,"sun_shadow":sun.shadow_enabled,"fill_energy":bounce.light_energy,"fill_color":bounce.light_color.to_html(),"ambient_energy":e.ambient_light_energy,"ambient_color":e.ambient_light_color.to_html(),"fog_density":e.fog_density,"quality":weather.quality,"skin":weather.skin_detail,"render_scale":root.scaling_3d_scale,"taa":root.use_taa,"msaa":root.msaa_3d}
func frame(tag:String)->void:
	if not native:return
	await spin(12);root.grab_focus();await spin(4);RenderingServer.force_draw(true,1./60.);await spin(3);RenderingServer.force_draw(true,1./60.)
	var extent:=DisplayServer.window_get_size()
	ck(extent==client and root.size==client and DisplayServer.window_is_focused(),"actual focused client extent "+str(extent))
	# Original rendering-server Image; never a desktop capture or a resize.
	# Godot 4.7.2 Window ViewportTexture.get_size() applies the stretch
	# scale again (viewport.cpp:163-172); get_image() instead reads actual
	# texture pixels (185-190). Compare pixel extent to the measured content,
	# which is aspect-fitted at Window::_update_viewport_size (window.cpp:1318-1339).
	var canvas:=root.get_visible_rect()
	var stretch:=root.get_stretch_transform()
	var scaled:=canvas.size*stretch.get_scale()
	var content_size:=Vector2i(roundi(scaled.x),roundi(scaled.y))
	var letterbox:=extent-content_size
	var root_texture:=root.get_texture()
	var reported_texture_size:=Vector2i(root_texture.get_size()) if root_texture!=null else Vector2i.ZERO
	var expected_reported:=Vector2i((Vector2(content_size)*stretch.get_scale()).ceil())
	var im:Image=root_texture.get_image() if root_texture!=null else null
	var raster_size:=im.get_size() if im!=null else Vector2i.ZERO
	print("NATIVE WARDROBE PIXELS ",tag," client=",extent," reported_texture=",reported_texture_size," source_formula=",expected_reported," raster=",raster_size," logical_canvas=",canvas," stretch=",stretch," content_px=",content_size," letterbox_total_px=",letterbox)
	var compact:=extent==Vector2i(800,600)
	var expected_content:=Vector2i(800,450) if compact else extent
	var expected_letterbox:=Vector2i(0,150) if compact else Vector2i.ZERO
	var dimension_ok:=content_size==expected_content and letterbox==expected_letterbox and raster_size==content_size
	if im==null or im.is_empty() or not dimension_ok or extent!=client:ck(false,"exact actual root raster unavailable client="+str(extent)+" reported_texture="+str(reported_texture_size)+" content="+str(content_size)+" image="+str(raster_size));return
	var low:=1.;var high:=0.
	for x in range(3,im.get_width(),19):
		for y in range(3,im.get_height(),19):
			var lum:=im.get_pixel(x,y).get_luminance();low=minf(low,lum);high=maxf(high,lum)
	ck(high-low>.3,"nonblank actual root raster")
	var name:="%s-%s-client%dx%d-root%dx%d.png"%[side,tag,extent.x,extent.y,raster_size.x,raster_size.y];var path:=output.path_join(name)
	var ok:=im.save_png(path)==OK;ck(ok,"unaltered native preview "+name)
	if not ok:return
	images.append({"page":tag,"file":name,"sha256":FileAccess.get_sha256(path),"width":im.get_width(),"height":im.get_height(),"window":[extent.x,extent.y],"reported_texture_size":[reported_texture_size.x,reported_texture_size.y],"source_formula_size":[expected_reported.x,expected_reported.y],"source_formula_matches":reported_texture_size==expected_reported,"logical_canvas":[canvas.size.x,canvas.size.y],"stretch":[stretch.get_scale().x,stretch.get_scale().y],"stretch_origin":[stretch.origin.x,stretch.origin.y],"content_px":[content_size.x,content_size.y],"letterbox_total_px":[letterbox.x,letterbox.y],"source":"exact root framebuffer","renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"os":OS.get_name(),"yaw":g.yard.yaw,"zoom":g.yard.zoom,"fov":g.yard.camera.fov,"lighting":light_stamp(),"appearance":[g.height_cm,g.body_mass(),g.wardrobe_selection,g.preview_face,g.preview_beard,g.outfit_preview.duplicate(),int(g.physique_preview.tone)]})
	print("NATIVE WARDROBE ORIGINAL ",name," exact root framebuffer")
func exit_ok(offset:float,yaw:float,zoom:float)->void:
	await spin();g.yard._update_camera(1.)
	ck(not g.wardrobe_open and not g.wardrobe_panel.visible and not g.yard.locker_view,"actual exit releases locker")
	ck(is_equal_approx(g.yard.camera.h_offset,offset) and is_equal_approx(g.yard.yaw,yaw) and is_equal_approx(g.yard.zoom,zoom),"camera original offset/yaw/zoom restored")
func go()->void:
	if side not in ["before","after"] or not OS.get_user_data_dir().contains("dvor-wardrobe-qa"):quit(2);return
	if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12" or output.is_empty()):quit(3);return
	if not output.is_empty():DirAccess.make_dir_recursive_absolute(output)
	root.gui_embed_subwindows=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	await resize_to(Vector2i(800,600))
	seed(42872)
	g=Game.new();var d:="user://wardrobe-layout-%d"%Time.get_ticks_usec();g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=1;root.add_child(g);await spin(12)
	if not g.session_ready:ck(false,"actual game loaded");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);g.yard.set_process(false)
	var camera:Camera3D=g.yard.camera;camera.h_offset=.017
	var base_yaw:float=g.yard.yaw;var base_zoom:float=g.yard.zoom
	g.hud_text_index=2;g.apply_hud_text_scale();await open_actual()
	var before:=stable_values();var saved:Dictionary=g.save_store.read_slot(g.slot_index)
	var sizes:Array[Vector2i]=[Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]
	if native:print("NATIVE WARDROBE SCREEN ",DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())," renderer ",RenderingServer.get_current_rendering_method()," driver ",RenderingServer.get_current_rendering_driver_name()," adapter ",RenderingServer.get_video_adapter_name())
	for sz in sizes:
		await resize_to(sz)
		for pref in [0,1,2]:
			g.hud_text_index=pref;g.apply_hud_text_scale();await spin();g.yard._update_camera(1.)
			if side=="after":scroll_area().scroll_vertical=0;await spin(2)
			verify_layout()
			if pref==2:await frame("initial")
	await resize_to(Vector2i(800,600));g.hud_text_index=2;g.apply_hud_text_scale();await spin();g.yard._update_camera(1.)
	var cam_button:Button
	for b:Button in g.wardrobe_panel.find_children("*","Button",true,false):
		if b.text.contains("Камера:"):cam_button=b;break
	ck(is_instance_valid(cam_button),"actual face/full camera control")
	if cam_button==null:quit(1);return
	await click(cam_button);g.yard._update_camera(1.);verify_layout(true);await frame("face")
	await click(cam_button);g.yard._update_camera(1.);verify_layout()
	var zoom_before:float=g.yard.zoom
	await camera_wheel(MOUSE_BUTTON_WHEEL_UP);g.yard._update_camera(1.)
	ck(g.yard.zoom<zoom_before,"wheel outside dock zooms actual preview");verify_layout()
	await camera_wheel(MOUSE_BUTTON_WHEEL_DOWN);g.yard._update_camera(1.)
	ck(is_equal_approx(g.yard.zoom,zoom_before),"reverse wheel restores actual zoom")
	# Physical scroll on the real list, and actual traversal through all eight
	# options followed by fixed actions using current UI event processing.
	var scroll:=scroll_area();scroll.scroll_vertical=0;await spin(2);var initial_scroll:=scroll.scroll_vertical
	var scrollbar:=scroll.get_v_scroll_bar();var overflow:=scrollbar.max_value>scrollbar.page+1.
	var zoom_at_scroll:float=g.yard.zoom
	await scroll_wheel(scroll)
	# Baseline's tiny text can fit completely; lack of scrolling is correct
	# only when the actual scroll area has no overflow. Candidate remains strict.
	if side=="after" or overflow:ck(scroll.scroll_vertical>initial_scroll,"physical wheel scrolls actual overflowing list")
	else:ck(scroll.scroll_vertical==initial_scroll,"baseline has no overflowing list to scroll")
	if side=="after":ck(is_equal_approx(g.yard.zoom,zoom_at_scroll),"scrolling the dock never zooms the model")
	# Baseline may pass wheel events through an empty scroll region. Restore
	# matching visual zoom using the real outside-dock wheel, not preset data.
	for i in 12:
		if is_equal_approx(g.yard.zoom,zoom_at_scroll):break
		await camera_wheel(MOUSE_BUTTON_WHEEL_UP if g.yard.zoom>zoom_at_scroll else MOUSE_BUTTON_WHEEL_DOWN)
	ck(is_equal_approx(g.yard.zoom,zoom_at_scroll),"real input restores matched zoom after wheel probe")
	g.yard._update_camera(1.)
	g.hair_select.grab_focus();await spin()
	for c in cosmetics():
		ck(c.has_focus(),"physical Tab reaches live option "+str(c.name))
		if side=="after":ck(scroll.get_global_rect().grow(2.).encloses(c.get_global_rect()),"focus follows into visible scroll "+str(c.name)+" choice="+str(c.get_global_rect())+" scroll="+str(scroll.get_global_rect()))
		await tap(KEY_TAB)
	if side=="after":
		ck(cam_button.has_focus(),"Tab reaches sticky camera")
		await joystick(JOY_BUTTON_DPAD_DOWN);ck(g.wardrobe_save.has_focus(),"D-pad reaches real save")
		await joystick(JOY_BUTTON_DPAD_DOWN);ck(g.wardrobe_panel.find_child("WardrobeCancel",true,false).has_focus(),"D-pad reaches real cancel")
	g.hair_select.grab_focus();await show_popup(g.hair_select);await popup_key(g.hair_select,KEY_ESCAPE);ck(g.wardrobe_open and not g.hair_select.get_popup().visible,"Esc closes dropdown only")
	if not g.wardrobe_open:quit(1);return
	# The real dropdown selects affordable shorts, then a second shop-only
	# item makes the preview unaffordable. Neither operation grants ownership.
	await select_item(g.outfit_selects[0],1)
	ck(int(g.outfit_preview[0])==1 and g.wardrobe_save.disabled and g.economy.balance==200,"actual preview of 35-ruble shorts, no debit")
	await select_item(g.outfit_selects[1],4)
	ck(int(g.outfit_preview[1])==4 and g.wardrobe_save.disabled and g.economy.balance==200,"actual 180-ruble shoes preview, no debit")
	if side=="after":
		ck(g.wardrobe_wallet.text.contains("215 ₽") and g.wardrobe_wallet.text.contains("Не хватает 15 ₽") and g.wardrobe_save.tooltip_text.contains("спорттоварах"),"truthful total and insufficient funds in UI")
		ck(g.wardrobe_save.focus_mode==Control.FOCUS_NONE,"disabled paid save not in focus chain")
	g.yard._update_camera(1.);verify_layout()
	await frame("paid")
	await tap(KEY_ESCAPE);await exit_ok(.017,base_yaw,base_zoom)
	ck(stable_values()==before and g.save_store.read_slot(g.slot_index)==saved,"cancel preserves actual athlete, wallet and save exactly")
	await open_actual();var hair:int=g.hairstyle
	if not g.wardrobe_open:quit(1);return
	await select_item(g.hair_select,(hair+1)%g.hair_select.item_count)
	ck(g.wardrobe_selection!=hair and not g.wardrobe_save.disabled,"actual free hair choice can save")
	var new_hair:int=g.wardrobe_selection;var body_before:Array=stable_values().slice(0,7)
	await click(g.wardrobe_save);await exit_ok(.017,base_yaw,base_zoom)
	ck(g.hairstyle==new_hair and int(g.save_store.read_slot(g.slot_index).get("hairstyle",-1))==new_hair and stable_values().slice(0,7)==body_before,"actual save persists free choice, no economy/training mutation")
	# Re-enter and exercise second cancel route plus restore normal camera mode.
	await open_actual();await tap(KEY_E);await exit_ok(.017,base_yaw,base_zoom)
	g.yard.camera_mode=2;g.yard._update_camera(1.);ck(is_equal_approx(camera.h_offset,.017),"other camera mode outside locker has original offset")
	g.yard.camera_mode=0
	# Reload the actual saved career; focus/camera must not inherit previous
	# preview offset and the free cosmetic must remain persisted.
	var store:Slots=g.save_store
	g.queue_free();await spin(8)
	g=Game.new();g.save_store=store;g.slot_index=1;root.add_child(g);await spin(12)
	ck(g.session_ready and g.hairstyle==new_hair and is_zero_approx(g.yard.camera.h_offset) and not g.wardrobe_open,"actual new session reloads appearance but no preview camera offset")
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);g.yard.set_process(false)
	# Real generated 195-cm heavy fixture in another isolated save, at the
	# challenging small layout. No original save or player settings used.
	var fixture:Dictionary=store.read_slot(1).duplicate(true)
	fixture.height_cm=195;fixture.growth=[1.6,1.6,1.6,1.6,1.6,1.6]
	var muscles:Array=[];muscles.resize(16);muscles.fill(1.6)
	fixture.physique={"fat":26.,"tone":2,"groups":muscles};fixture.erase("composition_v1")
	ck(store.write_slot(2,fixture)==OK,"isolated heavy profile fixture")
	g.queue_free();await spin(8)
	g=Game.new();g.save_store=store;g.slot_index=2;root.add_child(g);await spin(12)
	ck(g.session_ready and g.height_cm==195 and g.body_mass()>100.,"actual tall/heavy career loaded")
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);g.yard.set_process(false)
	g.hud_text_index=2;g.apply_hud_text_scale();var heavy_yaw:float=g.yard.yaw;var heavy_zoom:float=g.yard.zoom;await open_actual()
	verify_layout();await frame("heavy-initial")
	for b:Button in g.wardrobe_panel.find_children("*","Button",true,false):
		if b.text.contains("Камера:"):cam_button=b;break
	await click(cam_button);g.yard._update_camera(1.);verify_layout(true);await frame("heavy-face")
	await tap(KEY_ESCAPE);await exit_ok(0.,heavy_yaw,heavy_zoom)
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		var f:=FileAccess.open(output.path_join(side+"-wardrobe.json"),FileAccess.WRITE)
		if f!=null:f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"states":states,"images":images,"engine":Engine.get_version_info().string},"\t"))
	g.queue_free();await spin();print("WARDROBE RESULT ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
