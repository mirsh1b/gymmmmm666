extends "res://weather/precipitation.gd"
const LightingCycle = preload("res://world/lighting_cycle.gd")
const Surface = preload("res://weather_surface.gdshader")
const PC=preload("res://pc_desktop.gd")
const DayCapture=preload("res://world/daylight_sky.gd")
const SkyShader = preload("res://yard_sky.gdshader")
const Climate = preload("res://weather/climate.gd")
const WEATHER_NAMES = Climate.NAMES
var climate := Climate.new()
var wet_step := -1
var breeze_clock:=2.0
const BodyModel = preload("res://body_model.gd")
const QUALITY_NAMES = ["Низкая", "Средняя", "Высокая", "Ультра"]
const SCALE_VALUES = [0.75,0.85,1.0,1.15,0.67,0.50] # Preserve legacy selectable indices 0..3.
const SCALE_LABELS = ["75%","85%","100%","115%","67%","50%"]
const DESKTOP_PRESET_SCALES = [4,1,2,2]
const DESKTOP_SHADOW_ATLASES = [1024,2048,8192,8192]
const NATIVE_SCALE_INDEX=2
const FPS_VALUES = PC.FPS
const PHYSICS_VALUES = [60,120]
const SHADOW_DISTANCES = [0.0,23.0,42.0,56.0]
const PRESETS = [
	[0,0,0,0,false],
	[1,1,1,1,true],
	[2,2,2,2,true],
	[3,3,2,3,true]
]
const SETTINGS_PATH = "user://visual_settings.cfg"
const TIME_NAMES = ["Авто · 24 мин","Рассвет","День","Закат","Ночь"]
const TIME_HOURS = [12.0,6.25,12.0,17.80,23.0]
var time_mode: int = 0
var world_clock := false
var world_hour_anchor := 12.0
var world_clock_ms := 0
var hour: float = 12.0
var light_clock: float = 0.0
var daylight: float = 1.0
var night_lights: Array[OmniLight3D] = []
var lamp_focus: Vector3 = Vector3.ZERO
var lamp_clock: float = 0.0
var lamp_selection_key: Array=[]
var selected_lamps: Dictionary={}
var shadowed_lamps: Dictionary={}
var sky_parameters: Dictionary={}
const LIGHT_BUDGET: int = 8
# Emissive fixtures still show across the district. Limit the real lights/shadows nearby.
const NATIVE_LAMP_BUDGET := [8,8,12,16]
const NATIVE_SHADOW_LAMP_BUDGET := [0,0,2,6]
var mode := 0
var quality := 2
var skin_detail := 2
var shadow_quality := 2
var aa_quality := 2
# 0 portable, 1 AO, 2 HDR/AO, 3 additional indirect light and rain reflections.
var effects_quality := 2
var native_advanced := false
var last_directional_atlas_size := -1
# Visual skeleton frequency only; world simulation remains authoritative at 60 Hz.
var npc_pose_quality := 0
var scale_index := 2
var show_veins := true
var custom_quality := false
var window_mode := 0
var vsync_mode := 0
var fps_index := 0
var physics_index := 0
var environment: Environment
var sun: DirectionalLight3D
var sky_material: ShaderMaterial
var bounce: DirectionalLight3D
var surfaces: Array[ShaderMaterial] = []

func setup(env: Environment, light: DirectionalLight3D, ground: MeshInstance3D, court: MeshInstance3D) -> void:
	environment = env
	sun = light
	sky_parameters.clear()
	sky_material = ShaderMaterial.new()
	sky_material.shader = SkyShader
	DayCapture.calibrate(sky_material)
	bounce = DirectionalLight3D.new()
	bounce.name = "CoolSkyFill"
	bounce.rotation_degrees = Vector3(-28,142,0)
	bounce.shadow_enabled = false
	add_child(bounce)
	var sky := Sky.new()
	native_advanced=RenderingServer.get_current_rendering_method()=="forward_plus" and DisplayServer.get_name()!="headless"
	if PC.native_display():
		apply_preset_values(default_quality_for(true))
	if native_advanced:
		sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL
		sky.radiance_size=Sky.RADIANCE_SIZE_256
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	register_surface(ground, Color("#53673b"), 0.0)
	register_surface(court, Color("#52575a"), 1.0,1)
	rain = make_particles(false)
	snow = make_particles(true)
	if native_advanced:
		rain_gpu=make_gpu_precipitation(false,rain.mesh)
		snow_gpu=make_gpu_precipitation(true,snow.mesh)
	apply_visuals()

func register_surface(node: MeshInstance3D, color: Color, pavement: float, surface_kind: int=0) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Surface
	mat.set_shader_parameter("grass_color",preload("res://assets/park_real/lawn-color.webp"))
	mat.set_shader_parameter("grass_surface",preload("res://assets/park_real/lawn-surface.webp"))
	# Physical concrete block paving replaces the former irregular slab scan only on actual paths.
	mat.set_shader_parameter("walk_color",preload("res://assets/park_overhaul/pavers-color.webp") if surface_kind==2 else preload("res://assets/park_cc0/walk-color.jpg"))
	mat.set_shader_parameter("walk_surface",preload("res://assets/park_overhaul/pavers-surface.webp") if surface_kind==2 else preload("res://assets/park_cc0/walk-surface.jpg"))
	if surface_kind==1:
		mat.set_shader_parameter("track_pigment",preload("res://assets/park_real/rubber-color.webp"))
		mat.set_shader_parameter("track_surface",preload("res://assets/park_real/rubber-surface.webp"))
	mat.set_shader_parameter("dry_color", color)
	mat.set_shader_parameter("pavement", pavement)
	mat.set_shader_parameter("surface_kind",surface_kind)
	if is_instance_valid(node.mesh):
		var span:Vector3=node.mesh.get_aabb().size*node.scale.abs()
		mat.set_shader_parameter("pavement_size",Vector2(span.x,span.z))
	mat.set_shader_parameter("wetness",climate.wetness)
	node.material_override = mat
	surfaces.append(mat)

static func pose_interval_for(distance: float,full_quality: bool) -> float:
	if full_quality or distance<12.0:
		return 0.0
	return 1.0/20.0 if distance<30.0 else 1.0/8.0

static func default_quality_for(desktop: bool) -> int:
	return 1 if desktop else 2

static func preset_scale_for(preset: int, web: bool) -> int:
	var index := clampi(preset,0,3)
	return int(PRESETS[index][3]) if web else int(DESKTOP_PRESET_SCALES[index])

func load_preferences(path: String=SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	var default_quality := default_quality_for(PC.native_display())
	quality=default_quality
	if cfg.load(path) == OK:
		var w: Variant = cfg.get_value("visual", "weather", 0)
		var q: Variant = cfg.get_value("visual", "quality", default_quality)
		climate.choose(int(w) if w is int and w>=0 and w<WEATHER_NAMES.size() else 0,
			float(cfg.get_value("visual","wetness",0.0)),float(cfg.get_value("visual","climate_age",0.0)))
		mode=climate.mode
		quality = clampi(int(q),0,3) if q is int else default_quality
		time_mode = clampi(int(cfg.get_value("visual","time_mode",0)),0,4)
		hour = fposmod(float(cfg.get_value("visual","hour",12.0)),24.0) if time_mode==0 else float(TIME_HOURS[time_mode])
	apply_preset_values(quality)
	if cfg.has_section("graphics"):
		custom_quality = bool(cfg.get_value("graphics","custom",false))
		if custom_quality:
			skin_detail = clampi(int(cfg.get_value("graphics","skin",skin_detail)),0,3)
			shadow_quality = clampi(int(cfg.get_value("graphics","shadows",shadow_quality)),0,3)
			aa_quality = clampi(int(cfg.get_value("graphics","aa",aa_quality)),0,4)
			effects_quality = clampi(int(cfg.get_value("graphics","effects",effects_quality)),0,3)
			scale_index = clampi(int(cfg.get_value("graphics","scale",scale_index)),0,3 if OS.has_feature("web") else SCALE_VALUES.size()-1)
			show_veins = bool(cfg.get_value("graphics","veins",show_veins))
			npc_pose_quality=clampi(int(cfg.get_value("graphics","npc_pose",npc_pose_quality)),0,1)
	if not OS.has_feature("web"):
		window_mode=clampi(int(cfg.get_value("desktop","window",0)),0,3)
		vsync_mode=clampi(int(cfg.get_value("desktop","vsync",0)),0,1)
		fps_index=PC.fps_index_from_config(cfg)
		physics_index=clampi(int(cfg.get_value("desktop","physics",0)),0,1)
		apply_physics_rate()
	apply_visuals()

func save_preferences(save_environment: bool=true,path: String=SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)
	if save_environment:
		cfg.set_value("visual", "weather", climate.selection)
		cfg.set_value("visual","wetness",climate.wetness)
		cfg.set_value("visual","climate_age",climate.age)
		cfg.set_value("visual","time_mode",time_mode)
		cfg.set_value("visual","hour",hour)
	cfg.set_value("visual", "quality", quality)
	cfg.set_value("graphics","custom",custom_quality)
	cfg.set_value("graphics","skin",skin_detail)
	cfg.set_value("graphics","shadows",shadow_quality)
	cfg.set_value("graphics","aa",aa_quality)
	cfg.set_value("graphics","effects",effects_quality)
	cfg.set_value("graphics","scale",scale_index)
	cfg.set_value("graphics","veins",show_veins)
	cfg.set_value("graphics","npc_pose",npc_pose_quality)
	cfg.set_value("desktop","window",window_mode)
	cfg.set_value("desktop","vsync",vsync_mode)
	PC.write_fps_config(cfg,fps_index)
	cfg.set_value("desktop","physics",physics_index)
	return cfg.save(path)

func restore_local_front(saved:Variant) -> void:
	if climate.restore(saved):
		mode=climate.mode
		apply_visuals()

func set_weather(value: int) -> void:
	climate.choose(value)
	mode=climate.mode
	apply_visuals()

func apply_preset_values(value: int) -> void:
	quality = clampi(value,0,3)
	var settings: Array = PRESETS[quality]
	skin_detail = int(settings[0])
	shadow_quality = int(settings[1])
	aa_quality = 3 if native_advanced and quality>=2 else int(settings[2])
	effects_quality=quality
	npc_pose_quality=1 if native_advanced and quality>=2 else 0
	scale_index = preset_scale_for(quality,OS.has_feature("web"))
	show_veins = bool(settings[4])
	custom_quality = false

func set_quality(value: int) -> void:
	apply_preset_values(value)
	apply_visuals()

func set_graphics_option(option: String, value: int) -> void:
	match option:
		"skin": skin_detail = clampi(value,0,3)
		"shadows": shadow_quality = clampi(value,0,3)
		"aa": aa_quality = clampi(value,0,4)
		"effects": effects_quality=clampi(value,0,3)
		"scale":
			var requested := clampi(value,0,3 if OS.has_feature("web") else SCALE_VALUES.size()-1)
			if requested==scale_index:
				return
			scale_index=requested
		"window":
			window_mode=clampi(value,0,3)
			apply_display()
			return
		"vsync":
			vsync_mode=clampi(value,0,1)
			apply_display()
			return
		"fps":
			fps_index=clampi(value,0,FPS_VALUES.size()-1)
			apply_display()
			return
		"physics":
			physics_index=clampi(value,0,1)
			apply_physics_rate()
			return
		"veins": show_veins = value!=0
		"npc_pose": npc_pose_quality=clampi(value,0,1)
		_: return
	custom_quality = true
	apply_visuals()

# Native control/physics tick. The world NPC clock remains its own 60 Hz
# integrator, so higher local responsiveness cannot award extra NPC work.
func apply_physics_rate() -> void:
	if OS.has_feature("web"):
		return
	Engine.physics_ticks_per_second=int(PHYSICS_VALUES[physics_index])
	Engine.max_physics_steps_per_frame=8 if physics_index==0 else 16

func apply_display() -> void:
	if not PC.native_display():
		return
	var values: Dictionary=PC.load_values()
	values.window=window_mode
	values.vsync=vsync_mode
	values.fps=fps_index
	PC.apply_values(values)
	PC.save_values(values)


# Apply the shared mode and clock together. Heartbeat corrections do not
# rebuild particle systems, shaders or quality presets.
func set_world_environment(value: int, shared_time: int, shared_hour: float, moisture:float=-1.0, age:float=-1.0) -> void:
	climate.choose(value,moisture,age)
	var weather_changed: bool=mode!=climate.mode
	var time_changed: bool=not world_clock or time_mode!=shared_time
	var difference: float=absf(wrapf(shared_hour-hour,-12.0,12.0))
	world_clock=true
	mode=climate.mode
	update_surface_water()
	time_mode=clampi(shared_time,0,4)
	world_hour_anchor=fposmod(shared_hour,24.0) if time_mode==0 else float(TIME_HOURS[time_mode])
	world_clock_ms=Time.get_ticks_msec()
	hour=world_hour_anchor
	if weather_changed:
		apply_visuals()
	elif time_changed or difference>0.02:
		apply_lighting()

func set_time_mode(value: int) -> void:
	world_clock=false
	time_mode=clampi(value,0,4)
	if time_mode>0:
		hour=float(TIME_HOURS[time_mode])
	apply_lighting()

func wind_strength() -> float: return climate.wind_strength()

func wind_vector() -> Vector2: return climate.wind_vector()

func update_surface_water() -> void:
	var next:=roundi(climate.wetness*128.0)
	if next==wet_step: return
	wet_step=next
	for mat in surfaces: mat.set_shader_parameter("wetness",float(next)/128.0)
	if is_instance_valid(environment) and native_advanced and effects_quality>=3:
		environment.ssr_enabled=mode==1 or next>=32

func advance_time(dt: float) -> void:
	climate.advance(dt)
	breeze_clock+=dt
	if breeze_clock>=2.0 and is_instance_valid(sky_material):
		breeze_clock=0.0
		apply_wind(wind_vector(),wind_strength())
		# A bounded, low-rate sky offset avoids rerendering sky radiance each frame.
		var phase:=climate.age*TAU/Climate.PERIOD
		set_sky_parameter("cloud_offset",Vector2(sin(phase),1.0-cos(phase))*float(Climate.WINDS[mode])*0.8)
	if mode!=climate.mode:
		mode=climate.mode
		apply_visuals()
	update_surface_water()
	if time_mode!=0:
		return
	if world_clock:
		hour=fposmod(world_hour_anchor+maxf(0.0,float(Time.get_ticks_msec()-world_clock_ms))/60000.0,24.0)
	else:
		hour=fposmod(hour+maxf(dt,0.0)/60.0,24.0)
	light_clock+=dt
	if light_clock>=0.25:
		light_clock=0.0
		apply_lighting()

func register_lamp(point: Vector3) -> void:
	var lamp:=OmniLight3D.new()
	lamp.position=point
	lamp.light_color=Color("#ffc78c")
	lamp.omni_range=7.5
	lamp.omni_attenuation=1.45
	lamp.shadow_enabled=false
	lamp.light_energy=0.0
	add_child(lamp)
	night_lights.append(lamp)
	lamp_selection_key.clear()

func refresh_lamps() -> void:
	# Keep only the nearest lights active; their visible fixtures remain
	# emissive across the whole district. The budget limits redundant light
	# processing; desktop lighting quality is controlled by the local preset.
	# Selection depends on focus, settings and the daylight threshold,
	# not on the continuously changing light energy. Retain the exact
	# original sort and tie ordering whenever selection inputs change.
	var dark: bool=daylight<0.92
	var key: Array=[dark,lamp_focus,native_advanced,quality,shadow_quality,effects_quality,night_lights.size()]
	if lamp_selection_key!=key:
		lamp_selection_key=key
		selected_lamps.clear()
		shadowed_lamps.clear()
		if dark:
			var candidates: Array[Dictionary]=[]
			for lamp in night_lights:
				var distance: float=lamp.position.distance_squared_to(lamp_focus)
				var radius:float=46.0 if native_advanced and quality==3 else 32.0
				if distance<radius*radius:
					candidates.append({"lamp":lamp,"distance":distance})
			candidates.sort_custom(func(a,b): return float(a.distance)<float(b.distance))
			var budget:int=int(NATIVE_LAMP_BUDGET[quality]) if native_advanced else LIGHT_BUDGET
			for i in range(mini(budget,candidates.size())):
				selected_lamps[candidates[i].lamp]=true
			if native_advanced and shadow_quality>=2 and effects_quality>=2:
				var casters:int=mini(int(NATIVE_SHADOW_LAMP_BUDGET[quality]),6 if shadow_quality==3 else 2)
				for i in range(mini(casters,candidates.size())):
					shadowed_lamps[candidates[i].lamp]=true
	var lamp_energy: float=(1.0-daylight)*(2.1 if native_advanced and effects_quality>=2 else 1.65)
	for lamp in night_lights:
		var enabled: bool=selected_lamps.has(lamp)
		var casts_shadow: bool=shadowed_lamps.has(lamp)
		if lamp.shadow_enabled!=casts_shadow:
			lamp.shadow_enabled=casts_shadow
		if lamp.visible!=enabled:
			lamp.visible=enabled
		if enabled and lamp.light_energy!=lamp_energy:
			lamp.light_energy=lamp_energy

# Avoid invalidating sky radiance on repeated identical uniform uploads.
# Store the requested values rather than comparing converted shader colors.
func set_sky_parameter(parameter: String,value: Variant) -> void:
	if sky_parameters.has(parameter) and sky_parameters[parameter]==value:
		return
	sky_material.set_shader_parameter(parameter,value)
	sky_parameters[parameter]=value

func apply_lighting() -> void:
	if not is_instance_valid(sun):
		return
	var profile:Array=Climate.SKY[mode]
	var sky_top:=Color(profile[0])
	var horizon:=Color(profile[1])
	var ambient:=Color(profile[2])
	var light_color:=Color(profile[3])
	var energy:=float(profile[4])
	var fill:=float(profile[5])
	var cloud_cover:=float(profile[6])
	var cloud_color:=Color(profile[7])
	var elevation: Dictionary=LightingCycle.sample(hour)
	daylight=elevation.daylight
	var twilight: float=elevation.low_sun
	sky_top=Color("#101b39").lerp(sky_top,daylight).lerp(Color("#55658d"),twilight*0.52)
	horizon=Color("#28354c").lerp(horizon,daylight).lerp(elevation.horizon_edge,twilight*(0.78 if mode==0 else 0.32))
	ambient=Color("#8baddb").lerp(ambient,daylight)
	light_color=Color("#a8bce9").lerp(light_color,daylight).lerp(elevation.edge_light,twilight*0.80)
	var morning_warmth:float=float(elevation.morning_warmth)*(.26 if mode==0 else .10)
	light_color=light_color.lerp(Color("#ffcd9c"),morning_warmth)
	energy=lerpf(0.12,energy,daylight)+0.30*twilight
	fill=lerpf(0.25,fill,daylight)
	cloud_color=Color("#35435b").lerp(cloud_color,daylight).lerp(Color("#dc9c80"),twilight*0.50)
	sun.rotation_degrees=Vector3(-float(elevation.altitude),float(elevation.heading),0.)
	set_sky_parameter("night",1.0-daylight)
	var field_amount:=DayCapture.weight(mode,quality,native_advanced,float(elevation.altitude),daylight)
	DayCapture.manage_texture(sky_material,field_amount,native_advanced and quality>=2)
	set_sky_parameter("field_mix",field_amount)
	refresh_lamps()
	set_sky_parameter("top_color",sky_top)
	set_sky_parameter("horizon_color",horizon)
	set_sky_parameter("cloud_color",cloud_color)
	set_sky_parameter("cloud_cover",cloud_cover)
	set_sky_parameter("detail",0.0 if quality==0 else 1.0)
	bounce.visible=quality>=2
	bounce.light_color=Color("#b9d8fa")
	bounce.light_energy=(0.23 if mode==0 else 0.12)*lerpf(0.35,1.0,daylight)
	environment.fog_enabled = true
	environment.fog_light_color = horizon
	var clear_day:=smoothstep(.20,.95,daylight) if mode==0 else .0
	environment.fog_sky_affect=lerpf(1.,lerpf(.20,.045,field_amount),clear_day)
	# Less shadowless fill on clear afternoons: the sky and a single sun own the light.
	bounce.light_energy*=lerpf(1.,.40,clear_day)
	fill*=lerpf(1.,.79,clear_day)
	# High/Ultra clear-day outdoor contrast: warmer direct light, restrained
	# cool fill and clearer distance. Keep night/rain/snow and Low/Medium exact.
	var park_day:=clear_day if quality>=2 else 0.
	light_color=light_color.lerp(Color("#ffd6a4"),.14*park_day)
	energy*=lerpf(1.,1.035,park_day)
	bounce.light_energy*=lerpf(1.,.90,park_day)
	fill*=lerpf(1.,.94,park_day)
	environment.fog_density = lerpf(.009,.0018,clear_day)-.0006*park_day if mode == 0 else (0.023 if mode == 1 else 0.017)
	# A slight clear-weather dawn haze; do not fight a weather override.
	if mode==0: environment.fog_density+=.0018*float(elevation.mist)
	if mode>=3: environment.fog_density=float(profile[8])
	environment.ambient_light_color = ambient
	if native_advanced and effects_quality>=1:
		# Retain a readable body silhouette at night. Sky radiance provides
		# material reflections, while direct sunlight defines muscle relief.
		environment.ambient_light_energy=fill*0.92
		environment.ambient_light_sky_contribution=0.25
	else:
		environment.ambient_light_energy=fill
		environment.ambient_light_sky_contribution=0.0
	sun.light_color = light_color
	sun.light_energy = energy

func apply_visuals() -> void:
	if not is_instance_valid(sun):
		return
	apply_lighting()
	sun.shadow_enabled = shadow_quality>0
	sun.light_angular_distance=.42 if native_advanced and shadow_quality>=3 else .0
	sun.directional_shadow_max_distance = 105.0 if native_advanced and quality==3 and shadow_quality==3 else maxf(10.0,float(SHADOW_DISTANCES[shadow_quality]))
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if shadow_quality>=2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.032 if native_advanced else 0.045
	sun.shadow_normal_bias = 0.36 if native_advanced else 0.45
	sun.light_angular_distance=0.65 if native_advanced and shadow_quality>=2 else 0.0
	sun.directional_shadow_split_1 = 0.12
	sun.directional_shadow_split_2 = 0.32
	sun.directional_shadow_split_3 = 0.62
	sun.directional_shadow_blend_splits = shadow_quality>=2
	var viewport: Viewport = get_viewport()
	# TAA for native high quality; MSAA remains available in either renderer.
	var advanced: bool=native_advanced
	var msaa: int=aa_quality if aa_quality<=2 else (3 if aa_quality==4 and advanced else (0 if aa_quality==3 and advanced else 2))
	viewport.msaa_3d=msaa as Viewport.MSAA
	viewport.use_taa=advanced and aa_quality==3
	var render_scale: float=float(SCALE_VALUES[scale_index])
	# Bilinear is the cheaper upscaler for the lowest preset; Forward+ may use FSR on the others.
	viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR if advanced and render_scale<1.0 and quality>0 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale=render_scale
	if PC.native_display():
		var atlas_size: int=int(DESKTOP_SHADOW_ATLASES[shadow_quality])
		if atlas_size!=last_directional_atlas_size:
			RenderingServer.directional_shadow_atlas_set_size(atlas_size,bool(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits",true)))
			last_directional_atlas_size=atlas_size
	viewport.positional_shadow_atlas_size=0 if PC.native_display() and shadow_quality<2 else (8192 if advanced and shadow_quality==3 else 2048)
	apply_desktop_effects(advanced)
	# apply_lighting already refreshed the lamp selection and energy.
	BodyModel.preferred_skin_detail = skin_detail
	BodyModel.preferred_veins = show_veins
	get_tree().call_group("body_visuals","apply_skin_quality",skin_detail,show_veins)
	for mat in surfaces:
		mat.set_shader_parameter("weather", float(mode))
		mat.set_shader_parameter("wetness",climate.wetness)
		mat.set_shader_parameter("detail", 0.0 if quality == 0 else (0.45 if quality==1 else 1.0))
	var gpu_weather:=native_advanced and quality>=2 and is_instance_valid(rain_gpu)
	configure_particles(rain, mode == 1 and not gpu_weather, [220, 520, 900, 2200 if advanced else 1200][quality])
	configure_particles(snow, mode == 2 and not gpu_weather, [160, 360, 600, 1500 if advanced else 800][quality])
	configure_gpu(rain_gpu,gpu_weather and mode==1,10000 if quality==3 else 5200)
	configure_gpu(snow_gpu,gpu_weather and mode==2,7000 if quality==3 else 3600)

# Called with the actual renderer, never the project setting: the engine
# can fall back to Compatibility on older GPUs. Explicitly reset every
# effect when switching presets to avoid stale expensive passes.
func apply_desktop_effects(advanced: bool) -> void:
	var ao:=advanced and effects_quality>=1
	var hdr:=advanced and effects_quality>=2
	var ultra:=advanced and effects_quality>=3
	environment.ssao_enabled=ao
	environment.ssao_radius=0.85 if ultra else 0.65
	environment.ssao_intensity=1.40 if ultra else 1.16
	environment.ssao_detail=0.65
	environment.ssao_sharpness=0.88
	environment.ssil_enabled=ultra
	environment.ssil_radius=2.2
	environment.ssil_intensity=0.62
	environment.ssr_enabled=ultra and (mode==1 or climate.wetness>=0.25)
	environment.ssr_max_steps=128 if ultra else 48
	environment.ssr_fade_in=0.12
	environment.ssr_fade_out=1.4
	environment.volumetric_fog_enabled=ultra
	environment.volumetric_fog_density=0.0014 if mode==0 else (0.012 if mode==1 else 0.008)
	environment.volumetric_fog_albedo=Color("#b9c9d8")
	environment.volumetric_fog_length=64.0
	environment.volumetric_fog_anisotropy=0.40
	environment.glow_enabled=hdr
	environment.glow_intensity=0.25
	environment.glow_strength=0.56
	environment.glow_bloom=0.0
	environment.glow_hdr_threshold=1.32
	environment.tonemap_mode=Environment.TONE_MAPPER_ACES if hdr else Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure=1.0
	environment.adjustment_enabled=hdr
	environment.adjustment_brightness=1.0
	environment.adjustment_contrast=1.035
	environment.adjustment_saturation=1.0

func follow(point: Vector3) -> void:
	if lamp_focus.distance_squared_to(point)>4.0:
		lamp_focus=point
		refresh_lamps()
	follow_precipitation(point)
