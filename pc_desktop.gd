extends Node
# Shares the existing display settings, no second conflicting configuration.
const SETTINGS="user://visual_settings.cfg"
const FPS=[0,60,120,144,165,240]
static func native_display() -> bool:
	return not OS.has_feature("web") and DisplayServer.get_name()!="headless"

func _ready() -> void:
	if not native_display():
		set_process_input(false)
		return
	var cfg:=ConfigFile.new()
	cfg.load(SETTINGS)
	apply_menu(cfg)

func apply_menu(cfg: ConfigFile) -> void:
	var modes: Array=[DisplayServer.WINDOW_MODE_WINDOWED,DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	DisplayServer.window_set_mode(int(modes[clampi(int(cfg.get_value("desktop","window",0)),0,2)]) as DisplayServer.WindowMode)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if int(cfg.get_value("desktop","vsync",0))==1 else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=int(FPS[clampi(int(cfg.get_value("desktop","fps",0)),0,FPS.size()-1)])

func _input(event: InputEvent) -> void:
	if not native_display() or not event is InputEventKey or not event.pressed or event.echo:
		return
	var option: String=""
	var value: int=0
	if event.physical_keycode==KEY_F11:
		option="window"
		value=2 if DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_WINDOWED else 0
	elif event.physical_keycode==KEY_F10:
		option="vsync"
		value=1 if DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_DISABLED else 0
	else:
		return
	var world: Node=get_parent().get("game")
	if is_instance_valid(world) and is_instance_valid(world.yard) and is_instance_valid(world.yard.weather):
		world.change_graphics_option(value,option)
	else:
		var cfg:=ConfigFile.new()
		cfg.load(SETTINGS)
		cfg.set_value("desktop",option,value)
		apply_menu(cfg)
		cfg.save(SETTINGS)
	get_viewport().set_input_as_handled()
