extends RefCounted
# Per-machine preferences, never part of a character or server save.
const PATH = "user://desktop_settings.cfg"
const RESOLUTIONS = [Vector2i(1280,720),Vector2i(1600,900),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]
const FRAME_LIMITS = [0,60,120,144,165,240,90]
const SENSITIVITY = [0.45,0.70,1.0,1.35,1.8,2.4]
const FOV = [48.0,52.0,60.0,68.0,76.0]
const DEFAULTS = {"mode":3,"resolution":2,"vsync":0,"fps":0,"sensitivity":2,"fov":2,"volume":100,"invert":0}
static func clean(raw: Dictionary) -> Dictionary:
	var result: Dictionary=DEFAULTS.duplicate()
	for key in result:
		var value: Variant=raw.get(key,result[key])
		if not (value is int or value is float) or not is_finite(float(value)):
			continue
		var upper: int=3
		match key:
			"resolution": upper=RESOLUTIONS.size()-1
			"fps": upper=FRAME_LIMITS.size()-1
			"sensitivity": upper=SENSITIVITY.size()-1
			"fov": upper=FOV.size()-1
			"volume": upper=100
			"vsync","invert": upper=1
		result[key]=clampi(int(value),0,upper)
	return result

static func load_settings(path: String=PATH) -> Dictionary:
	var cfg:=ConfigFile.new()
	var result: Dictionary={}
	if cfg.load(path)==OK:
		for key in DEFAULTS:
			result[key]=cfg.get_value("desktop",key,DEFAULTS[key])
	elif path==PATH and cfg.load("user://visual_settings.cfg")==OK and cfg.has_section("desktop"):
		result.mode=cfg.get_value("desktop","window",DEFAULTS.mode)
		result.vsync=cfg.get_value("desktop","vsync",DEFAULTS.vsync)
		result.fps=cfg.get_value("desktop","fps",DEFAULTS.fps)
	return clean(result)

static func save_settings(data: Dictionary,path: String=PATH) -> Error:
	var cfg:=ConfigFile.new()
	var safe: Dictionary=clean(data)
	for key in safe:
		cfg.set_value("desktop",key,safe[key])
	return cfg.save(path)

static func available() -> bool:
	return not OS.has_feature("web") and DisplayServer.get_name()!="headless"

static func apply(data: Dictionary,window: Window,display: bool=true) -> void:
	var safe: Dictionary=clean(data)
	if OS.has_feature("web"):
		return
	Engine.max_fps=FRAME_LIMITS[int(safe.fps)]
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(0.0001,float(safe.volume)/100.0)))
	if not available():
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if int(safe.vsync)==1 else DisplayServer.VSYNC_DISABLED)
	if display:
		var mode: int=int(safe.mode)
		if mode==0:
			window.mode=Window.MODE_WINDOWED
			var screen: Rect2i=DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			var wanted: Vector2i=RESOLUTIONS[int(safe.resolution)]
			wanted.x=mini(wanted.x,maxi(960,screen.size.x-32))
			wanted.y=mini(wanted.y,maxi(540,screen.size.y-64))
			window.size=wanted
			window.position=screen.position+(screen.size-wanted)/2
		elif mode==1:
			window.mode=Window.MODE_FULLSCREEN
		elif mode==2:
			window.mode=Window.MODE_EXCLUSIVE_FULLSCREEN
		else:
			window.mode=Window.MODE_MAXIMIZED

static func toggle_fullscreen(window: Window) -> void:
	if not available():
		return
	var safe: Dictionary=load_settings()
	safe.mode=3 if window.mode==Window.MODE_FULLSCREEN or window.mode==Window.MODE_EXCLUSIVE_FULLSCREEN else 1
	apply(safe,window)
	save_settings(safe)
