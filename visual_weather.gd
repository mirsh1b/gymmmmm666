extends Node3D
const Surface = preload("res://weather_surface.gdshader")
const WEATHER_NAMES = ["Ясно", "Дождь", "Снег"]
const QUALITY_NAMES = ["Низкая", "Средняя", "Высокая"]
const SETTINGS_PATH = "user://visual_settings.cfg"
var mode := 0
var quality := 1
var environment: Environment
var sun: DirectionalLight3D
var sky_material: ProceduralSkyMaterial
var surfaces: Array[ShaderMaterial] = []
var rain: CPUParticles3D
var snow: CPUParticles3D

func setup(env: Environment, light: DirectionalLight3D, ground: MeshInstance3D, court: MeshInstance3D) -> void:
	environment = env
	sun = light
	sky_material = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	register_surface(ground, Color("#64765a"), 0.0)
	register_surface(court, Color("#42484a"), 1.0)
	rain = make_particles(false)
	snow = make_particles(true)
	apply_visuals()

func register_surface(node: MeshInstance3D, color: Color, pavement: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = Surface
	mat.set_shader_parameter("dry_color", color)
	mat.set_shader_parameter("pavement", pavement)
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

func load_preferences() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var w: Variant = cfg.get_value("visual", "weather", 0)
		var q: Variant = cfg.get_value("visual", "quality", 1)
		mode = clampi(int(w), 0, 2) if w is int else 0
		quality = clampi(int(q), 0, 2) if q is int else 1
	apply_visuals()

func save_preferences() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("visual", "weather", mode)
	cfg.set_value("visual", "quality", quality)
	return cfg.save(SETTINGS_PATH)

func set_weather(value: int) -> void:
	mode = clampi(value, 0, 2)
	apply_visuals()

func set_quality(value: int) -> void:
	quality = clampi(value, 0, 2)
	apply_visuals()

func apply_visuals() -> void:
	if not is_instance_valid(sun):
		return
	var sky_top := Color("#6995bf")
	var horizon := Color("#d3e2ed")
	var ambient := Color("#d6e4ef")
	var light_color := Color("#ffe4c5")
	var energy := 1.32
	var fill := 0.70
	if mode == 1:
		sky_top = Color("#515d6b")
		horizon = Color("#a0a9b0")
		ambient = Color("#b7c8db")
		light_color = Color("#d4e0ed")
		energy = 0.48
		fill = 0.88
	elif mode == 2:
		sky_top = Color("#879bac")
		horizon = Color("#e0e6ea")
		ambient = Color("#d9e8f4")
		light_color = Color("#e4ecff")
		energy = 0.70
		fill = 0.90
	sky_material.sky_top_color = sky_top
	sky_material.sky_horizon_color = horizon
	sky_material.ground_bottom_color = horizon.darkened(0.35)
	sky_material.ground_horizon_color = horizon
	environment.fog_enabled = true
	environment.fog_light_color = horizon
	environment.fog_density = 0.009 if mode == 0 else (0.023 if mode == 1 else 0.017)
	environment.ambient_light_color = ambient
	environment.ambient_light_energy = fill
	sun.light_color = light_color
	sun.light_energy = energy
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_max_distance = 42.0 if quality == 2 else 23.0
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if quality == 0 else (Viewport.MSAA_2X if quality == 1 else Viewport.MSAA_4X)
	for mat in surfaces:
		mat.set_shader_parameter("weather", float(mode))
		mat.set_shader_parameter("detail", 0.0 if quality == 0 else 1.0)
	configure_particles(rain, mode == 1, [220, 520, 900][quality])
	configure_particles(snow, mode == 2, [160, 360, 600][quality])

func configure_particles(p: CPUParticles3D, enabled: bool, count: int) -> void:
	var restart_needed := p.amount != count or not p.emitting
	if p.amount != count:
		p.amount = count
	p.visible = enabled
	p.emitting = enabled
	if enabled and restart_needed:
		p.restart()

func follow(point: Vector3) -> void:
	var center := Vector3(point.x, 6.0, point.z)
	rain.position = center
	snow.position = center
