extends Node3D
const Surface = preload("res://weather_surface.gdshader")
const PC=preload("res://pc_desktop.gd")
const SkyShader = preload("res://yard_sky.gdshader")
const WEATHER_NAMES = ["Ясно", "Дождь", "Снег"]
const BodyModel = preload("res://body_model.gd")
const QUALITY_NAMES = ["Низкая", "Средняя", "Высокая", "Ультра"]
const SCALE_VALUES = [0.75,0.85,1.0,1.15,0.67,0.50] # Preserve legacy selectable indices 0..3.
const SCALE_LABELS = ["75%","85%","100%","115%","67%","50%"]
const DESKTOP_PRESET_SCALES = [4,1,2,2]
const DESKTOP_SHADOW_ATLASES = [1024,2048,8192,8192]
const NATIVE_SCALE_INDEX=2
const FPS_VALUES = [0,60,120,144,165,240]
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
var rain_gpu: GPUParticles3D
var snow_gpu: GPUParticles3D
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
var rain: CPUParticles3D
var snow: CPUParticles3D

func setup(env: Environment, light: DirectionalLight3D, ground: MeshInstance3D, court: MeshInstance3D) -> void:
	environment = env
	sun = light
	sky_parameters.clear()
	sky_material = ShaderMaterial.new()
	sky_material.shader = SkyShader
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
	register_surface(ground, Color("#64765a"), 0.0)
	register_surface(court, Color("#ae6c50"), 1.0,1)
	rain = make_particles(false)
	snow = make_particles(true)
	if native_advanced:
		rain_gpu=make_gpu_precipitation(false,rain.mesh)
		snow_gpu=make_gpu_precipitation(true,snow.mesh)
	apply_visuals()

func register_surface(node: MeshInstance3D, color: Color, pavement: float, surface_kind: int=0) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Surface
	mat.set_shader_parameter("dry_color", color)
	mat.set_shader_parameter("pavement", pavement)
	mat.set_shader_parameter("surface_kind",surface_kind)
	node.material_override = mat
	surfaces.append(mat)

func make_particles(is_snow: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Snow" if is_snow else "Rain"
	p.emitting = false
	p.amount = 360 if is_snow else 520
	p.lifetime = 3.8 if is_snow else 0.68
	p.preprocess = p.lifetime
	p.fixed_fps = 30
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(8.5, 0.15, 6.5)
	p.direction = Vector3(0.16, -1.0, 0.10)
	p.spread = 12.0 if is_snow else 2.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 1.3 if is_snow else 8.0
	p.initial_velocity_max = 1.5 if is_snow else 8.6
	p.scale_amount_min = 0.65
	p.scale_amount_max = 1.2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.95, 0.98, 1.0, 0.9) if is_snow else Color(0.74, 0.86, 0.98, 0.6)
	if is_snow:
		var flake := SphereMesh.new()
		flake.radius = 0.026
		flake.height = 0.052
		flake.radial_segments = 6
		flake.rings = 3
		flake.material = mat
		p.mesh = flake
	else:
		var drop := BoxMesh.new()
		drop.size = Vector3(0.012, 0.26, 0.012)
		drop.material = mat
		p.mesh = drop
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = Vector3(0.0, 6.0, 0.5)
	p.hide()
	return p

# World-space GPU precipitation: a larger volume with many independent
# trajectories, without turning every droplet into a CPU physics body.
func make_gpu_precipitation(is_snow: bool,mesh: Mesh) -> GPUParticles3D:
	var p:=GPUParticles3D.new()
	p.name="DesktopSnow" if is_snow else "DesktopRain"
	p.emitting=false
	p.amount=1
	p.lifetime=5.8 if is_snow else 1.15
	p.preprocess=p.lifetime
	p.fixed_fps=60
	p.local_coords=false
	p.visibility_aabb=AABB(Vector3(-18,-12,-18),Vector3(36,25,36))
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m:=ParticleProcessMaterial.new()
	m.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents=Vector3(12.0,0.2,12.0)
	m.direction=Vector3(0.18,-1.0,0.12)
	m.spread=18.0 if is_snow else 3.0
	m.gravity=Vector3(0,-0.10,0) if is_snow else Vector3(0,-3.0,0)
	m.initial_velocity_min=1.35 if is_snow else 8.0
	m.initial_velocity_max=1.65 if is_snow else 9.0
	m.scale_min=0.50 if is_snow else 0.60
	m.scale_max=1.35
	if is_snow:
		m.angular_velocity_min=-45.0
		m.angular_velocity_max=45.0
	p.process_material=m
	p.draw_pass_1=mesh
	add_child(p)
	p.position=Vector3(0,8.0,0)
	p.hide()
	return p

func configure_gpu(p: GPUParticles3D,enabled: bool,count: int) -> void:
	if not is_instance_valid(p):
		return
	var restart_needed:=p.amount!=count or not p.emitting
	if p.amount!=count:
		p.amount=count
	p.visible=enabled
	p.emitting=enabled
	if enabled and restart_needed:
		p.restart()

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
		mode = clampi(int(w),0,2) if w is int else 0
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
		fps_index=clampi(int(cfg.get_value("desktop","fps",0)),0,FPS_VALUES.size()-1)
		physics_index=clampi(int(cfg.get_value("desktop","physics",0)),0,1)
		apply_physics_rate()
	apply_visuals()

func save_preferences(save_environment: bool=true,path: String=SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.load(path)
	if save_environment:
		cfg.set_value("visual", "weather", mode)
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
	cfg.set_value("desktop","fps",fps_index)
	cfg.set_value("desktop","physics",physics_index)
	return cfg.save(path)

func set_weather(value: int) -> void:
	mode = clampi(value, 0, 2)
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
func set_world_environment(value: int, shared_time: int, shared_hour: float) -> void:
	var weather_changed: bool=mode!=value
	var time_changed: bool=not world_clock or time_mode!=shared_time
	var difference: float=absf(wrapf(shared_hour-hour,-12.0,12.0))
	world_clock=true
	mode=clampi(value,0,2)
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

func advance_time(dt: float) -> void:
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
				if (native_advanced and quality==3) or distance<32.0*32.0:
					candidates.append({"lamp":lamp,"distance":distance})
			candidates.sort_custom(func(a,b): return float(a.distance)<float(b.distance))
			var budget: int=LIGHT_BUDGET if not native_advanced or quality<2 else (candidates.size() if quality==3 else 12)
			for i in range(mini(budget,candidates.size())):
				selected_lamps[candidates[i].lamp]=true
			if native_advanced and shadow_quality>=2 and effects_quality>=2:
				for i in range(mini(12 if quality==3 and shadow_quality==3 else (4 if shadow_quality==3 else 2),candidates.size())):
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
	var sky_top := Color("#5488ba")
	var horizon := Color("#d9e3e7")
	var ambient := Color("#c7dbef")
	var light_color := Color("#ffe1b8")
	var energy := 1.12
	var fill := 0.45
	var cloud_cover := 0.48
	var cloud_color := Color("#f4f3ef")
	if mode == 1:
		sky_top = Color("#515d6b")
		horizon = Color("#a0a9b0")
		ambient = Color("#b7c8db")
		light_color = Color("#d4e0ed")
		energy = 0.58
		fill = 0.66
		cloud_cover = 0.77
		cloud_color = Color("#aab5c2")
	elif mode == 2:
		sky_top = Color("#879bac")
		horizon = Color("#e0e6ea")
		ambient = Color("#d9e8f4")
		light_color = Color("#e4ecff")
		energy = 0.75
		fill = 0.68
		cloud_cover = 0.72
		cloud_color = Color("#e2e8ef")
	var elevation: float=sin((hour-6.0)*TAU/24.0)
	daylight=smoothstep(-0.15,0.32,elevation)
	var twilight: float=(1.0-smoothstep(0.10,0.42,absf(elevation)))*smoothstep(-0.25,-0.02,elevation)
	sky_top=Color("#101b39").lerp(sky_top,daylight).lerp(Color("#55658d"),twilight*0.52)
	horizon=Color("#28354c").lerp(horizon,daylight).lerp(Color("#e79c72"),twilight*(0.78 if mode==0 else 0.32))
	ambient=Color("#8baddb").lerp(ambient,daylight)
	light_color=Color("#a8bce9").lerp(light_color,daylight).lerp(Color("#ffb16d"),twilight*0.80)
	energy=lerpf(0.12,energy,daylight)+0.30*twilight
	fill=lerpf(0.25,fill,daylight)
	cloud_color=Color("#35435b").lerp(cloud_color,daylight).lerp(Color("#dc9c80"),twilight*0.50)
	sun.rotation_degrees=Vector3(-maxf(8.0,absf(elevation)*57.0),wrapf((hour-12.0)*15.0-38.0,-180.0,180.0),0)
	set_sky_parameter("night",1.0-daylight)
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
	environment.fog_density = 0.009 if mode == 0 else (0.023 if mode == 1 else 0.017)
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
	environment.ssao_intensity=1.35 if ultra else 1.05
	environment.ssao_detail=0.65
	environment.ssao_sharpness=0.88
	environment.ssil_enabled=ultra
	environment.ssil_radius=2.2
	environment.ssil_intensity=0.62
	environment.ssr_enabled=ultra and mode==1
	environment.ssr_max_steps=128 if ultra else 48
	environment.ssr_fade_in=0.12
	environment.ssr_fade_out=1.4
	environment.volumetric_fog_enabled=ultra
	environment.volumetric_fog_density=0.004 if mode==0 else (0.012 if mode==1 else 0.008)
	environment.volumetric_fog_albedo=Color("#b9c9d8")
	environment.volumetric_fog_length=64.0
	environment.volumetric_fog_anisotropy=0.40
	environment.glow_enabled=hdr
	environment.glow_intensity=0.42
	environment.glow_strength=0.72
	environment.glow_bloom=0.0
	environment.glow_hdr_threshold=1.1
	environment.tonemap_mode=Environment.TONE_MAPPER_ACES if hdr else Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure=1.12 if hdr else 1.0
	environment.adjustment_enabled=hdr
	environment.adjustment_brightness=1.02
	environment.adjustment_contrast=1.035
	environment.adjustment_saturation=1.04

func configure_particles(p: CPUParticles3D, enabled: bool, count: int) -> void:
	var restart_needed := p.amount != count or not p.emitting
	if p.amount != count:
		p.amount = count
	p.visible = enabled
	p.emitting = enabled
	if enabled and restart_needed:
		p.restart()

func follow(point: Vector3) -> void:
	if lamp_focus.distance_squared_to(point)>4.0:
		lamp_focus=point
		refresh_lamps()
	# Local precipitation is centered on the actor. Hide it beneath a solid
	# campus roof; outdoor wetness, ambient light, and the shared clock persist.
	var exposed:=not preload("res://district_map.gd").sheltered_at(point)
	for emitter in [rain,snow,rain_gpu,snow_gpu]:
		if is_instance_valid(emitter) and emitter.visible!=exposed:
			emitter.visible=exposed
	var center := Vector3(point.x, 6.0, point.z)
	if rain.position!=center:
		rain.position=center
	if snow.position!=center:
		snow.position=center
	if is_instance_valid(rain_gpu):
		var gpu_center:=Vector3(point.x,8.0,point.z)
		if rain_gpu.position!=gpu_center:
			rain_gpu.position=gpu_center
		if snow_gpu.position!=gpu_center:
			snow_gpu.position=gpu_center
