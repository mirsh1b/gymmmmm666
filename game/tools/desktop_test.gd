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
	var panel:=SettingsPanel.new()
	root.add_child(panel)
	check(panel.fields.size()==6 and not panel.fields.has("hud_text") and not panel.fields.has("resolution"),"Fixed display controls are not selectable")
	check(PC.clean({"hud_text":99,"resolution":4}).hud_text==0 and PC.clean({"resolution":4}).resolution==0,"Old display preferences migrate to fixed settings")
	check(PC.FIXED_RESOLUTION==Vector2i(1920,1080) and is_equal_approx(PC.UI_SCALE,0.85),"Fixed desktop display contract")
	check(int(ProjectSettings.get_setting("display/window/size/viewport_width"))==1920 and int(ProjectSettings.get_setting("display/window/size/viewport_height"))==1080,"Full HD project canvas")
	check(is_equal_approx(float(ProjectSettings.get_setting("display/window/stretch/scale")),0.85),"Global UI scale")
	panel.queue_free()
	await process_frame
	print("PC settings and invitations failures=",failures)
	quit(0 if failures==0 else 1)
