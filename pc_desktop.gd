extends Node
# Desktop-only conveniences. No input or settings changes in the web build.
static func native_display() -> bool:
	return not OS.has_feature("web") and DisplayServer.get_name()!="headless"

static func websocket_url(value: String) -> String:
	var address:=value.strip_edges()
	if address.begins_with("https://"):
		address="wss://"+address.substr(8)
	elif address.begins_with("http://"):
		address="ws://"+address.substr(7)
	if not address.begins_with("ws://") and not address.begins_with("wss://"):
		return ""
	var prefix: int=address.find("://")+3
	var suffix:=address.substr(prefix)
	var host:=suffix.get_slice("/",0)
	if host.is_empty() or host.contains("@") or host.contains(" ") or host.contains("#") or host.contains("?"):
		return ""
	return address.left(prefix)+host+"/ws"

static func build_version() -> String:
	var location:=OS.get_executable_path().get_base_dir().path_join("version.txt")
	if not FileAccess.file_exists(location):
		return ""
	var version:=FileAccess.get_file_as_string(location).strip_edges()
	if version.length()!=40 or not version.is_valid_hex_number(false):
		return ""
	return version

func _ready() -> void:
	if not native_display():
		set_process_input(false)
		return
	var config:=ConfigFile.new()
	config.load("user://desktop.cfg")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(config.get_value("display","vsync",true)) else DisplayServer.VSYNC_DISABLED)
	if bool(config.get_value("display","fullscreen",false)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)

func save_display() -> void:
	var config:=ConfigFile.new()
	config.set_value("display","vsync",DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED)
	config.set_value("display","fullscreen",DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	config.save("user://desktop.cfg")

func _input(event: InputEvent) -> void:
	if not native_display() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode==KEY_F11:
		var fullscreen:=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fullscreen else DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	elif event.physical_keycode==KEY_F10:
		var sync:=DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if sync else DisplayServer.VSYNC_ENABLED)
	else:
		return
	save_display()
	get_viewport().set_input_as_handled()
