extends SceneTree
# Integration contract across body composition, morph targets, facial animation,
# regional exertion and the existing 19/25-value co-op wire formats.
const Remote = preload("res://remote_athlete.gd")
const Game = preload("res://game.gd")
const Movement = preload("res://core/movement.gd")
const P = preload("res://anatomical_physique.gd")
const Composition = preload("res://body_composition.gd")
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := Game.new() # No world or save; exercise the real inspection state.
	game.growth = [0.5,0.5,0.5,0.5,0.5,0.5]
	game.physique = P.clean({"fat":14.0,"tone":6}, game.growth)
	var career := game.physique.duplicate(true)
	var remote := Remote.new()
	root.add_child(remote)
	remote.set_process(false) # Drive the samples at fixed times below.
	var m = remote.actor.anatomical_model
	m.set_face_identity(7)
	var skin: ShaderMaterial = m.material_slots[0]
	var face = m.head_accessories
	var bones: int = m.rig.get_bone_count()
	var rendered: Array = []
	for stage in [3,4]:
		game.preview_stage = stage
		Movement.update_inspection(game,1.0)
		var shape: Dictionary = game.inspect_draw_profile
		var growth: Array = game.inspect_draw_growth
		var body := Composition.describe(178,growth,shape)
		var pump := P.zero6()
		P.charge(pump,[0.,0.,0.,1.,0.,0.],3.0)
		var packet := P.packet(shape,pump,0.55)
		var snapshot := [0.,0.,0.,0.,0,-1,0.,0.,0.,0.,0,0,0.,growth,0,-1.,0.,0,0.]
		remote.set_snapshot(snapshot,"guest",1000*stage,0,1000*stage)
		remote.set_motion({"physique":packet,"gait_fatigue":0.84,"height_cm":178})
		remote.actor.walk(0.0,0.0,growth)
		check(is_equal_approx(body.total_kg,75.0) and m.physique_packet()==packet,"F2 75 kg phenotype survives actual remote sample")
		check(m.face_identity==7 and skin==m.material_slots[0] and bones==m.rig.get_bone_count(),"Identity, material instance and rig survive shape change")
		check(is_equal_approx(float(skin.get_shader_parameter("body_fat")),float(shape.fat)),"Fat shape reaches shared skin shader")
		var dose: Vector4=skin.get_shader_parameter("workout_lower")
		check(dose.x>0.4 and dose.y==0.0 and dose.z==0.0 and absf(dose.w-0.84)<0.004,"Selective load coexists with remote fatigue")
		face.react_to_result(true)
		face._process(0.4)
		var expression: Vector4=skin.get_shader_parameter("facial_expression")
		check(expression.z>0.3 and expression.y>0.25,"Same skin receives both actual result and fatigue")
		var identity_mesh: Mesh=m.body.mesh
		P.decay(pump,65.)
		m.set_physiology(pump,0.2)
		check(m.body.mesh==identity_mesh and skin.get_shader_parameter("facial_expression")==expression,"Physiology update neither replaces mesh nor erases face")
		rendered.append([body.muscle_kg,body.fat_kg,float(skin.get_shader_parameter("body_fat")),m.physique.groups.duplicate()])
	check(rendered[0][0]>rendered[1][0] and rendered[0][1]<rendered[1][1] and rendered[0][2]<rendered[1][2] and rendered[0][3]!=rendered[1][3],"Same-weight phenotypes have different composition and rendered region inputs")
	check(game.physique==career and game.growth==[0.5,0.5,0.5,0.5,0.5,0.5],"F2 and packet rendering never mutate career")
	var legacy := m.physique_packet().slice(0,18)
	remote.set_motion({"physique":legacy,"gait_fatigue":0.0})
	check(m.sweat==0.0 and m.local_pump==P.zero6() and (skin.get_shader_parameter("workout_lower") as Vector4)==Vector4.ZERO,"Legacy snapshot clears temporary effects on the same actor")
	remote.free()
	game.free()
	print("Integrated physique, face, fatigue and co-op appearance: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
