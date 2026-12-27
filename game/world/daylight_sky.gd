extends RefCounted
## High/Ultra clear daytime only. Night, weather profiles and the authoritative
## sun direction still belong to VisualWeather/LightingCycle.
const FIELD_PATH="res://assets/sky/daylight_radiance.webp"
const SUN_ALTITUDE=47.8902071945
const SUN_U=.5951530721
static func weight(mode:int,quality:int,native:bool,altitude:float,daylight:float)->float:
	if not native or mode!=0 or quality<2:return 0.
	return smoothstep(17.,36.,altitude)*smoothstep(.75,1.,daylight)
static func manage_texture(mat:ShaderMaterial,amount:float,allow:bool)->void:
	# Dynamic path is intentional: Low/Medium, compatibility, headless and
	# never-daylight sessions do not allocate the upper-hemisphere texture.
	if not allow:
		if mat.get_shader_parameter("daylight_field")!=null:mat.set_shader_parameter("daylight_field",null)
	elif amount>0. and mat.get_shader_parameter("daylight_field")==null:
		mat.set_shader_parameter("daylight_field",load(FIELD_PATH))
static func calibrate(mat:ShaderMaterial)->void:
	mat.set_shader_parameter("capture_sun_uv",Vector2(SUN_U,deg_to_rad(SUN_ALTITUDE)))
