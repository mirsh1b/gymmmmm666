extends SceneTree
# Uses the real local + remote presentation entry points, no save or connection.
const Athlete = preload("res://athlete.gd")
const Physique = preload("res://anatomical_physique.gd")
const Surface = preload("res://athlete_modules/workout_surface.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor := Athlete.new()
	root.add_child(actor)
	var m = actor.anatomical_model
	var skin: ShaderMaterial = m.material_slots[0]
	var uniforms: Array = []
	for info in skin.shader.get_shader_uniform_list():
		uniforms.append(str(info.name))
	check(uniforms.has("workout_upper") and uniforms.has("workout_lower") and uniforms.has("workout_regional"), "Native shader parser resolves the workout include and uniforms")
	var mesh: Mesh = m.body.mesh
	var bone_count: int = m.rig.get_bone_count()
	var g := [0.2,0.2,0.2,0.2,0.2,0.2]
	m.set_physique(Physique.clean({}, g), g)
	mesh = m.body.mesh
	var local := Physique.zero6()
	m.set_physiology(local, 0.0)
	check(bool(skin.get_shader_parameter("workout_regional")), "A dry real sample must never fall back to global redness")
	Physique.charge(local, [0.0,0.0,0.0,1.0,0.0,0.0], 4.0)
	m.set_physiology(local, 0.78)
	actor.set_gait_fatigue(0.82)
	var lower: Vector4 = skin.get_shader_parameter("workout_lower")
	var upper: Vector4 = skin.get_shader_parameter("workout_upper")
	check(lower.x > 0.6 and lower.y == 0.0 and lower.z == 0.0 and upper.x == 0.0 and upper.y == 0.0 and upper.z == 0.0, "Flexor work drives only the trained region")
	check(absf(lower.w-0.82) < 0.004 and is_equal_approx(m.sweat,0.78), "Real fatigue and perspiration stay independent")
	Physique.decay(local, 65.0)
	m.set_physiology(local, 0.47)
	var recovered: Vector4 = skin.get_shader_parameter("workout_lower")
	check(recovered.x < lower.x and recovered.x > 0.0, "Regional pump fades rather than vanishing on dismount")
	var packet: Array = m.physique_packet()
	m.set_physiology(Physique.zero6(), 0.0)
	m.set_physique_packet(packet, g)
	check((skin.get_shader_parameter("workout_lower") as Vector4).x == recovered.x and is_equal_approx(m.sweat,0.47), "Remote complete packet restores regional visual inputs")
	m.set_physique_packet(packet.slice(0,18), g)
	check((skin.get_shader_parameter("workout_lower") as Vector4).x == 0.0 and not bool(skin.get_shader_parameter("workout_regional")) and m.sweat == 0.0, "Legacy packet clears stale local heat and wetness")
	actor.set_gait_fatigue(NAN)
	check((skin.get_shader_parameter("workout_lower") as Vector4).w == 0.0 and Surface.channel(INF)==0.0, "Invalid fatigue cannot reach animated shader")
	check(m.body.mesh == mesh and m.rig.get_bone_count() == bone_count, "Transient effects never rebuild the mesh or change skeleton")
	actor.free()
	print("Workout surface: ", failures, " failures")
	quit(1 if failures else 0)
