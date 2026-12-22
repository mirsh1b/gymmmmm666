extends Node
# The desktop options use the same local ConfigFile as graphics. The
# main menu and the in-game panel share this implementation.
const SETTINGS="user://visual_settings.cfg"
const FPS=[0,60,120,144,165,240]
const FIXED_RESOLUTION=Vector2i(1920,1080)
# Keep index 0 as Full HD so existing desktop preferences remain compatible.
const RESOLUTIONS=[FIXED_RESOLUTION,Vector2i(1280,960)]
const UI_SCALE=0.85
const SENSITIVITY=[0.45,0.70,1.0,1.35,1.8,2.4]
const ORBIT_DISTANCES=[2.5,3.3,4.2,5.3,6.3,7.0]
const FOV=[48.0,52.0,60.0,68.0,76.0]
const HUD_TEXT=[1.15,1.0,1.30]
const DEFAULTS={"window":1,"vsync":0,"fps":0,"resolution":0,"sensitivity":2,"orbit_distance":2,"camera_shake":0,"fov":1,"invert":0,"volume":100,"hud_text":0}
static func native_display() -> bool:
	return not OS.has_feature("web") and DisplayServer.get_name()!="headless"

# Identify the shortcut independently of display backend, for headless tests.
static func shortcut(event: InputEvent) -> int:
	if not event is InputEventKey or not event.pressed or event.echo:
		return 0
	var key: int=event.physical_keycode if event.physical_keycode!=0 else event.keycode
	if key==KEY_F11 or (event.alt_pressed and key in [KEY_ENTER,KEY_KP_ENTER]):
		return KEY_F11
	if key==KEY_F10:
		return KEY_F10
	return 0

static func clean(raw: Dictionary) -> Dictionary:
	var result: Dictionary=DEFAULTS.duplicate()
	for key in result:
		var value: Variant=raw.get(key,result[key])
		if not (value is int or value is float) or not is_finite(float(value)):
			continue
		var upper: int=1
		match key:
			"window": upper=3
			"fps": upper=FPS.size()-1
			"resolution": upper=RESOLUTIONS.size()-1
			"sensitivity": upper=SENSITIVITY.size()-1
			"orbit_distance": upper=ORBIT_DISTANCES.size()-1
			"fov": upper=FOV.size()-1
			"volume": upper=100
			"hud_text": upper=HUD_TEXT.size()-1
		result[key]=clampi(int(value),0,upper)
	return result

static func load_values(path: String=SETTINGS) -> Dictionary:
	var cfg:=ConfigFile.new()
	cfg.load(path)
	var raw: Dictionary={}
	for key in DEFAULTS:
		raw[key]=cfg.get_value("desktop",key,DEFAULTS[key])
	return clean(raw)

static func save_values(data: Dictionary,path: String=SETTINGS) -> Error:
	var cfg:=ConfigFile.new()
	cfg.load(path)
	var safe: Dictionary=clean(data)
	for key in safe:
		cfg.set_value("desktop",key,safe[key])
	return cfg.save(path)

static func resolution_labels() -> Array:
	var labels: Array=[]
	for size in RESOLUTIONS:
		labels.append("%d × %d" % [size.x,size.y])
	return labels

static func window_size_for(index: int,usable: Vector2i) -> Vector2i:
	var wanted: Vector2i=RESOLUTIONS[clampi(index,0,RESOLUTIONS.size()-1)]
	if usable.x<=0 or usable.y<=0:
		return wanted
	# Leave room for the title bar and frame; preserve the selected aspect
	# ratio on smaller monitors instead of stretching or hiding the close button.
	var available:=Vector2i(maxi(1,usable.x-32),maxi(1,usable.y-80))
	var factor:=minf(1.0,minf(float(available.x)/float(wanted.x),float(available.y)/float(wanted.y)))
	return Vector2i(maxi(1,floori(float(wanted.x)*factor)),maxi(1,floori(float(wanted.y)*factor)))

static func apply_values(data: Dictionary,resize: bool=true) -> void:
	if not native_display():
		return
	var safe: Dictionary=clean(data)
	var modes: Array=[DisplayServer.WINDOW_MODE_WINDOWED,DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,DisplayServer.WINDOW_MODE_MAXIMIZED]
	if resize:
		DisplayServer.window_set_mode(int(modes[int(safe.window)]) as DisplayServer.WindowMode)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED,true)
		if int(safe.window)==0:
			var screen: Rect2i=DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			var wanted: Vector2i=window_size_for(int(safe.resolution),screen.size)
			DisplayServer.window_set_size(wanted)
			DisplayServer.window_set_position(screen.position+(screen.size-wanted)/2)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if int(safe.vsync)==1 else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=int(FPS[int(safe.fps)])
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(0.0001,float(safe.volume)/100.0)))
	AudioServer.set_bus_mute(0,int(safe.volume)==0)

func _ready() -> void:
	if not native_display():
		set_process_input(false)
		return
	apply_values(load_values())

func _input(event: InputEvent) -> void:
	if not native_display():
		return
	var action:=shortcut(event)
	if action==0:
		return
	get_viewport().set_input_as_handled()
	var values: Dictionary=load_values()
	if action==KEY_F11:
		var mode:=DisplayServer.window_get_mode()
		values.window=0 if mode in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN] else 1
	elif action==KEY_F10:
		values.vsync=1 if DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_DISABLED else 0
	else:
		return
	apply_values(values,action==KEY_F11)
	save_values(values)
	get_tree().call_group("desktop_settings_panels","refresh")
	var world: Node=get_parent().get("game")
	if is_instance_valid(world):
		world.apply_desktop_settings(values)
	get_viewport().set_input_as_handled()
