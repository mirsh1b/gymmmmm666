extends SceneTree
const Prefs=preload("res://desktop_prefs.gd")
const Invite=preload("res://desktop_invite.gd")
const Panel=preload("res://desktop_settings_panel.gd")
var failures: int=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var path: String="user://desktop_test_%d.cfg"%OS.get_process_id()
	var cleaned: Dictionary=Prefs.clean({"mode":99,"fps":-20,"sensitivity":99,"volume":-3,"fov":"bad"})
	check(cleaned.mode==2 and cleaned.fps==0 and cleaned.volume==0 and cleaned.sensitivity==5 and cleaned.fov==2,"Desktop settings clamp invalid data")
	check(Prefs.save_settings(cleaned,path)==OK and Prefs.load_settings(path)==cleaned,"Desktop settings round trip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var token: String="a".repeat(32)
	check(Invite.parse("https://example.trycloudflare.com/#key="+token).get("url")=="wss://example.trycloudflare.com/ws","External private invitation")
	check(Invite.parse("http://127.0.0.1:8765/#key="+token).get("url")=="ws://127.0.0.1:8765/ws","Host invitation")
	for link in ["http://example.com/#key="+token,"https://a.com/path/#key="+token,"https://a.com/#key=short","https://a.com@bad.com/#key="+token]:
		check(Invite.parse(link).is_empty(),"Reject unsafe or malformed invitation")
	check(Invite.valid_build("a".repeat(40)) and not Invite.valid_build("main"),"Exact native commit")
	var panel:=Panel.new()
	root.add_child(panel)
	check(panel.fields.size()==7,"All native controls exist")
	panel.queue_free()
	await process_frame
	print("PC settings and invitations failures=",failures)
	quit(0 if failures==0 else 1)
