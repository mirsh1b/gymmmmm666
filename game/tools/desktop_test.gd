extends SceneTree
const PC=preload("res://pc_desktop.gd")
const Invite=preload("res://desktop_connection.gd")
const SettingsPanel=preload("res://desktop_settings_panel.gd")
var failures: int=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var fullscreen:=InputEventKey.new()
	fullscreen.physical_keycode=KEY_ENTER
	fullscreen.pressed=true
	check(PC.shortcut(fullscreen)==0,"Plain Enter is not a display shortcut")
	fullscreen.alt_pressed=true
	check(PC.shortcut(fullscreen)==KEY_F11,"Alt+Enter toggles fullscreen")
	fullscreen.physical_keycode=KEY_KP_ENTER
	check(PC.shortcut(fullscreen)==KEY_F11,"Numpad Alt+Enter toggles fullscreen")
	fullscreen.echo=true
	check(PC.shortcut(fullscreen)==0,"Holding the shortcut does not toggle repeatedly")
	fullscreen.echo=false
	fullscreen.alt_pressed=false
	fullscreen.physical_keycode=KEY_F11
	check(PC.shortcut(fullscreen)==KEY_F11,"F11 remains supported")
	fullscreen.physical_keycode=KEY_F10
	check(PC.shortcut(fullscreen)==KEY_F10,"F10 remains supported")
	var path: String="user://desktop_test_%d.cfg"%OS.get_process_id()
	var cleaned: Dictionary=PC.clean({"window":99,"fps":-20,"sensitivity":99,"volume":-3,"fov":"bad"})
	check(cleaned.window==3 and cleaned.fps==0 and cleaned.volume==0 and cleaned.sensitivity==5 and cleaned.fov==1,"Desktop settings clamp invalid data")
	var cfg:=ConfigFile.new()
	cfg.set_value("graphics","skin",3)
	cfg.set_value("desktop","physics",1)
	check(cfg.save(path)==OK,"Fixture save")
	check(PC.save_values(cleaned,path)==OK and PC.load_values(path)==cleaned,"Desktop settings round trip")
	cfg.load(path)
	check(cfg.get_value("graphics","skin",0)==3 and cfg.get_value("desktop","physics",0)==1,"PC settings preserve graphics and physics")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var token: String="a".repeat(32)
	check(Invite.parse_link("https://example.trycloudflare.com/#key="+token).get("url")=="wss://example.trycloudflare.com/ws","External private invitation")
	check(Invite.parse_link("http://127.0.0.1:8765/#key="+token).get("url")=="ws://127.0.0.1:8765/ws","Host invitation")
	for address in ["26.12.1.2","192.168.1.5","10.0.0.2","100.64.1.2","172.31.0.9"]:
		check(not Invite.parse_link("http://"+address+":8765/#key="+token).is_empty(),"Trusted LAN/VPN invitation")
	check(Invite.parse_link("http://8.8.8.8/#key="+token).is_empty(),"Public plaintext rejected")
	for link in ["http://example.com/#key="+token,"https://a.com/#key=short","https://a.com@bad.com/#key="+token]:
		check(Invite.parse_link(link).is_empty(),"Reject unsafe or malformed invitation")
	# Old persisted indices are interpreted against the old list, not the new ordering.
	var expected_legacy:=[0,60,144,144,144,240]
	for legacy in range(PC.LEGACY_FPS.size()):
		var old_config:=ConfigFile.new()
		old_config.set_value("desktop","fps",legacy);old_config.set_value("graphics","skin",3)
		check(old_config.save(path)==OK,"Legacy FPS fixture")
		var migrated:Dictionary=PC.load_values(path)
		check(PC.FPS[migrated.fps]==expected_legacy[legacy],"Legacy FPS keeps nearest supported cap: "+str(legacy))
		check(PC.save_values(migrated,path)==OK,"Persist migrated FPS")
		old_config.load(path)
		check(old_config.get_value("desktop","fps_cap",-1)==expected_legacy[legacy] and old_config.get_value("graphics","skin",0)==3,"Actual cap and graphics survive migration")
	var panel:=SettingsPanel.new()
	panel.settings_path=path
	root.add_child(panel)
	var old_engine_fps:=Engine.max_fps
	var fps_control:OptionButton=panel.fields.fps
	var labels:Array=[]
	for i in range(fps_control.item_count):labels.append(fps_control.get_item_text(i))
	check(labels==["Без ограничения","60","144","240","300"] and PC.FPS==[0,60,144,240,300],"Exactly the five requested options")
	for i in [1,2,3,4,0]:
		fps_control.select(i);fps_control.item_selected.emit(i)
		check(Engine.max_fps==PC.FPS[i],"Live settings selection writes actual Engine.max_fps "+str(PC.FPS[i]))
		var reloaded:Dictionary=PC.load_values(path)
		panel.refresh()
		check(reloaded.fps==i and fps_control.selected==i,"FPS choice survives reload "+str(PC.FPS[i]))
		var persisted:=ConfigFile.new();persisted.load(path)
		check(persisted.get_value("desktop","fps_cap",-1)==PC.FPS[i],"Persistent real cap "+str(PC.FPS[i]))
	Engine.max_fps=old_engine_fps
	check(panel.fields.size()==8 and panel.fields.has("hud_text") and panel.fields.has("resolution"),"Window resolution and HUD text scale are selectable")
	var choice: OptionButton=panel.fields.resolution
	check(choice.item_count==2 and PC.RESOLUTIONS.size()==2,"All window presets exposed")
	panel.values.window=1
	panel.sync_resolution_control()
	check(choice.disabled,"Resolution disabled in fullscreen")
	panel.values.window=0
	panel.sync_resolution_control()
	check(not choice.disabled,"Resolution enabled in windowed mode")
	check(PC.clean({"hud_text":99,"resolution":1}).hud_text==PC.HUD_TEXT.size()-1 and PC.clean({"resolution":1}).resolution==1,"Window resolution is preserved")
	check(PC.clean({"resolution":99}).resolution==PC.RESOLUTIONS.size()-1 and PC.clean({"resolution":-1}).resolution==0,"Resolution index clamped")
	check(PC.FIXED_RESOLUTION==Vector2i(1920,1080) and PC.RESOLUTIONS[0]==PC.FIXED_RESOLUTION and is_equal_approx(PC.UI_SCALE,0.85),"Legacy default and fixed canvas preserved")
	check(PC.window_size_for(1,Vector2i(1920,1080))==Vector2i(1280,960),"1280x960 fits exactly on Full HD screen")
	check(PC.window_size_for(0,Vector2i(2560,1440))==Vector2i(1920,1080),"Full HD fits on larger screens")
	var compact:=PC.window_size_for(1,Vector2i(1366,768))
	check(compact.y<=688 and absf(float(compact.x)/float(compact.y)-4.0/3.0)<0.01,"Compact window preserves 4:3 on smaller screens")
	var fitted:=PC.window_size_for(0,Vector2i(1920,1040))
	check(fitted.x<=1888 and fitted.y<=960 and absf(float(fitted.x)/float(fitted.y)-16.0/9.0)<0.01,"Oversize window fits work area without stretching")
	check(PC.save_values({"window":0,"resolution":1},path)==OK and PC.load_values(path).resolution==1,"Window resolution survives restart")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(int(ProjectSettings.get_setting("display/window/size/viewport_width"))==1920 and int(ProjectSettings.get_setting("display/window/size/viewport_height"))==1080,"Full HD project canvas")
	check(is_equal_approx(float(ProjectSettings.get_setting("display/window/stretch/scale")),0.85),"Global UI scale")
	panel.queue_free()
	await process_frame
	print("PC settings and invitations failures=",failures)
	quit(0 if failures==0 else 1)
