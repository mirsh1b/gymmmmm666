extends Node3D
## Particle setup, budget changes and actor-relative placement (CPU/GPU).
var rain_gpu: GPUParticles3D
var snow_gpu: GPUParticles3D
var rain: CPUParticles3D
var snow: CPUParticles3D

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

func configure_particles(p: CPUParticles3D, enabled: bool, count: int) -> void:
	var restart_needed := p.amount != count or not p.emitting
	if p.amount != count:
		p.amount = count
	p.visible = enabled
	p.emitting = enabled
	if enabled and restart_needed:
		p.restart()

# No particle allocation or restart: update the existing process fields.
func apply_wind(vector:Vector2, strength:float) -> void:
	var direction:=Vector3(vector.x*strength*0.52,-1.0,vector.y*strength*0.52).normalized()
	for emitter in [rain,snow]:
		if is_instance_valid(emitter): emitter.direction=direction
	for emitter in [rain_gpu,snow_gpu]:
		if is_instance_valid(emitter): emitter.process_material.direction=direction

func follow_precipitation(point: Vector3) -> void:
	# Local precipitation is centered on the actor. Hide it beneath a solid
	# campus roof; outdoor wetness, ambient light, and the shared clock persist.
	var exposed:=not preload("res://district_map.gd").sheltered_at(point)
	for emitter in [rain,snow,rain_gpu,snow_gpu]:
		if is_instance_valid(emitter):
			var shown:bool=exposed and emitter.emitting
			if emitter.visible!=shown: emitter.visible=shown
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
