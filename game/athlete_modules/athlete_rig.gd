extends Node3D

const BodyModel = preload("res://body_model.gd")
const PushupSupport=preload("res://athlete_modules/pushup_support.gd")
const Genetics = preload("res://genetics.gd")
var height_cm: int = Genetics.REFERENCE_HEIGHT
var stature_scale: float = 1.0
const RunCapture = preload("res://run_capture.gd")
const WalkStyle = preload("res://walk_style.gd")
const MotionMatching = preload("res://motion_matching.gd")
var motion_matching := MotionMatching.new()
# Visual context only: never affects player movement or training scores.
var gait_fatigue_target := 0.0
var gait_fatigue := 0.0
# Presentation only. Older profiles without power use the mixed technique.
var visual_muscle_power := 60.0
var gait_intent_turn := 0.0
var gait_breath_phase := 0.0
var gait_breath_ready := false
const RunStyle = preload("res://run_style.gd")
var run_style_id := 0
var run_identity := -1
var run_style_profile: Array = []
var walk_style_id := 0
var walk_identity := -1
var walk_style_profile: Dictionary = {}
const TurnMotion = preload("res://turn_motion.gd")
const FallPhysics = preload("res://combat_ragdoll.gd")
const BodyDynamics=preload("res://body_dynamics.gd")
var gait_dynamics:=BodyDynamics.new()
var exercise_dynamics:=BodyDynamics.new()
var turn_motion := TurnMotion.new()
var physical_fall: FallPhysics
var physical_fall_progress: float = -1.0
var physical_recovery_source: Dictionary = {}
const Balance = preload("res://training_balance.gd")
const ExerciseMotion = preload("res://exercise_motion.gd")
var exercise_motion:=ExerciseMotion.new()
var anatomical_model: BodyModel
# A layered procedural character. All dimensions in metres.
var parts: Dictionary = {}
var skin := Color("#b98260")
var skin_light := Color("#c38b69")
var dark := Color("#263038")
var hair := Color("#352a25")
var bar: Node3D
var plates: Array[MeshInstance3D] = []
const SpecialMotion=preload("res://special_apparatus_motion.gd")
const HandEquipment=preload("res://athlete_hand_equipment.gd")
var hand_equipment:HandEquipment
var pending_scott_stack:Array=[]
var hanging: Node3D
var hang_plates: Array[MeshInstance3D] = []
var chain: MeshInstance3D
var dip_chain_extension: MeshInstance3D
var weight_label: Label3D
var walk_phase := 0.0
var gait_phase_error: float = 0.0
var idle_clock: float = 0.0
const WALK_SPEED: float = 2.6
const RUN_SPEED: float = 3.9
var gait_speed := 0.0
# Smoothed local travel direction; forward is (0,-1), backward is (0,1).
var gait_direction: Vector2=Vector2(0.0,-1.0)
var gait_direction_target: Vector2=Vector2(0.0,-1.0)
var planted: Array[bool] = [false,false]
# The sole reference is anchored in world space; the ankle moves around
# the heel/toe pivot. plant_points records the resulting ankle target.
var plant_points: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var sole_anchors: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var sole_yaws: Array[float] = [0.0,0.0]
var last_gait_world: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var gait_history: bool = false
var previous_gait_origin := Vector3.ZERO
var previous_gait_yaw: float = 0.0
var gait_turn: float = 0.0
var gait_accel: float = 0.0
var gait_turn_bank: float=0.0
var gait_head_lead: float=0.0
var gait_pelvis_height: float=-1.0
var previous_requested_speed: float = 0.0
var gait_settle: float = 1.0
var settle_source: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var settle_world: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var settle_keep: Array[bool] = [false,false]
var gait_restart: float = 1.0
var settle_pitches: Array = [0.0,0.0]
var settle_yaws: Array = [0.0,0.0]
var settle_first: int = 0
var swing_offsets: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
var gait_was_support: Array[bool] = [false,false]
var last_gait_ankles: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
const MOTION_FALL: int = -2
const MOTION_SLIP: int = -3
var motion_mode: int = -1
var pose_clock: float = 0.0
var switch_source: Dictionary = {}
var switch_time: float = 0.0
var switch_ex: int = -1
var last_visual_kind: int = -1
var switch_grip: int = 0
var slip_source: Dictionary = {}
var slip_ex: int = -1
var slip_grip: int = 0
var last_grip: int = 0
var last_mount: float = 0.0
var bench_entry_style: int = 0
var equipment_entry_style: int = 0
var last_pose: Dictionary = {}
var mount_source: Dictionary = {}
var return_source: Dictionary = {}
var return_arm_state: Dictionary = {}
var airborne_source: Dictionary = {}
var airborne_catch: Dictionary = {}
var airborne_progress: float = -1.0
var fall_source: Dictionary = {}
var return_time: float = 0.0
var return_mode: int = -1
var return_grip: int = 0
const PlateLoad = preload("res://plate_load.gd")
var bench_stack: Array = []
var bench_stack_explicit := false
var squat_stack: Array = []
var squat_stack_explicit:=false
var plate_signature := -1.0
var plate_exercise := -1
var hanging_signature := -1.0
var vest: Node3D
var vest_blocks: Array[MeshInstance3D] = []
var vest_signature: float = -1.0

func make_part(n: String, color: Color, sphere := true) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	if sphere:
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 24
		mesh.rings = 16
		mesh_instance.mesh = mesh
	else:
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh_instance.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.78
	mesh_instance.material_override = mat
	add_child(mesh_instance)
	parts[n] = mesh_instance
	return mesh_instance

func cylinder(parent: Node3D, radius: float, length: float, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = length
	m.radial_segments = 32
	node.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	node.material_override = mat
	parent.add_child(node)
	return node

# Continuous tapered torso mesh with smooth normals; individual muscle
# overlays follow its orientation and deform independently.
func torso_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[-0.50, 0.04], [-0.46, 0.50], [-0.30, 0.72], [-0.08, 0.92], [0.14, 1.0], [0.34, 0.88], [0.46, 0.62], [0.50, 0.04]]
	var segments := 32
	for i in range(rings.size() - 1):
		for j in range(segments):
			var a := TAU * float(j) / segments
			var b := TAU * float(j + 1) / segments
			var low := float(rings[i][1]) * 0.5
			var high := float(rings[i+1][1]) * 0.5
			var y0 := float(rings[i][0])
			var y1 := float(rings[i+1][0])
			var p0 := Vector3(cos(a)*low, y0, sin(a)*low)
			var p1 := Vector3(cos(b)*low, y0, sin(b)*low)
			var p2 := Vector3(cos(a)*high, y1, sin(a)*high)
			var p3 := Vector3(cos(b)*high, y1, sin(b)*high)
			for p in [p0,p1,p2,p1,p3,p2]:
				st.add_vertex(p)
	st.generate_normals()
	st.index()
	return st.commit()

func _ready() -> void:
	# One shared read-only database, initialized on the scene thread before
	# any NPC body-model worker jobs. No first-stride initialization spike.
	MotionMatching.prepare_database()
	anatomical_model = BodyModel.new()
	anatomical_model.name = "AthleteBody"
	add_child(anatomical_model)
	anatomical_model.set_frame_breadth(Genetics.frame_breadth(height_cm))
	anatomical_model.set_stature(stature_scale)
	make_part("belt",Color("#191e22"))
	if not anatomical_model.loaded:
		build_fallback_body()
	bar = Node3D.new()
	add_child(bar)
	var rod:=MeshInstance3D.new();bar.add_child(rod)
	rod.rotation_degrees.z = 90
	preload("res://world/bar_hardware.gd").dress(rod,.014)
	for sign_value in [-1, 1]:
		for i in range(PlateLoad.INITIAL_PAIRS):
			var plate := cylinder(bar, 0.20, 0.065, Color("#30383d"))
			plate.rotation_degrees.z = 90
			plate.position.x = sign_value * (0.75 + i * 0.066)
			plates.append(plate)
	hanging = Node3D.new()
	add_child(hanging)
	chain = cylinder(hanging, 0.012, 0.23, Color("#a5aaad"))
	chain.position.y = 0.13
	for i in range(6):
		var plate := cylinder(hanging, 0.115, 0.04, Color("#333b42") if i % 2 == 0 else Color("#59666a"))
		plate.rotation_degrees.x = 90
		plate.position.z = i * 0.041
		hang_plates.append(plate)
	vest = Node3D.new()
	add_child(vest)
	var fabric := MeshInstance3D.new()
	var fabric_mesh := BoxMesh.new()
	fabric_mesh.size = Vector3(0.32, 0.32, 0.18)
	fabric.mesh = fabric_mesh
	var fabric_material := StandardMaterial3D.new()
	fabric_material.albedo_color = Color("#171c21")
	fabric.material_override = fabric_material
	vest.add_child(fabric)
	for side in [-1, 1]:
		for i in range(10):
			var block := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.13, 0.055, 0.050)
			block.mesh = b
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#252b32") if i % 2 == 0 else Color("#424b52")
			block.material_override = mat
			vest.add_child(block)
			block.position = Vector3(float(side)*0.073, 0.12 - float(floori(float(i) / 2.0))*0.065, -0.115 if i % 2 == 0 else 0.115)
			vest_blocks.append(block)
	vest.visible = false
	weight_label = Label3D.new()
	weight_label.font_size = 30
	weight_label.pixel_size = 0.004
	weight_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	weight_label.outline_size = 6
	add_child(weight_label)
	bar.visible = false
	hanging.visible = false
	parts["belt"].visible = false
	bar.scale=Vector3.ONE/stature_scale
	hanging.scale=Vector3.ONE/stature_scale

func build_fallback_body() -> void:
	for n in ["ribcage", "waist", "neck", "head", "nose"]:
		make_part(n, skin)
	parts["ribcage"].mesh = torso_mesh()
	make_part("hair", hair)
	make_part("pelvis", dark)
	for suffix in ["_l", "_r"]:
		for n in ["pec", "lat", "delt", "upper", "bicep", "tricep", "fore", "hand", "ear", "oblique", "thumb", "fingers", "calf", "kneecap"]:
			make_part(n + suffix, skin_light if n in ["pec", "delt", "bicep"] else skin)
		for n in ["thigh", "short"]:
			make_part(n + suffix, dark)
		make_part("shin" + suffix, skin)
		make_part("foot" + suffix, Color("#dbdedc"))
		make_part("eye" + suffix, Color("#38302b"))
		make_part("brow" + suffix, hair)
		for i in range(3):
			make_part("abs" + str(i) + suffix, skin_light)

func joint(n: String, p: Vector3, size: Vector3, orientation := Quaternion.IDENTITY) -> void:
	var mesh: MeshInstance3D = parts[n]
	mesh.position = p
	mesh.quaternion = orientation
	mesh.scale = size

func limb(n: String, a: Vector3, b: Vector3, width: float, depth: float = -1.0) -> void:
	var v := b - a
	var q := Quaternion(Vector3.UP, v.normalized()) if v.length() > 0.001 else Quaternion.IDENTITY
	joint(n, (a + b) * 0.5, Vector3(width, v.length() + width * 0.30, width if depth < 0 else depth), q)

func elbow_for(s: Vector3, h: Vector3, pole: Vector3) -> Vector3:
	var d := h - s
	var length := maxf(0.001, d.length())
	var axis := d / length
	var bend_dir := pole - axis * pole.dot(axis)
	if bend_dir.length() < 0.001:
		bend_dir = Vector3.RIGHT
	var bend := sqrt(maxf(0.0, 0.312 * 0.312 - length * length * 0.25))
	return (s + h) * 0.5 + bend_dir.normalized() * bend

const MountTargets = preload("res://athlete_modules/mount_targets.gd")

func blend_targets(from: Dictionary, to: Dictionary, weight: float, turn: float = 0.0) -> Dictionary:
	return MountTargets.blend_targets(from,to,weight,turn)

func bench_mount_targets(from: Dictionary,to: Dictionary,progress: float,style: int,turn: float=0.0) -> Dictionary:
	return MountTargets.bench_mount_targets(from,to,progress,style,turn)

func bench_turn_pair(from: Array,to: Array,authored: Array,weights: Vector2,axis: Vector3,angle: float,turn: float) -> Array:
	return MountTargets.bench_turn_pair(from,to,authored,weights,axis,angle,turn)

func bar_mount_targets(from: Dictionary,to: Dictionary,progress: float,style: int,exercise: int) -> Dictionary:
	return MountTargets.bar_mount_targets(from,to,progress,style,exercise)

func standing_targets() -> Dictionary:
	return MountTargets.standing_targets()

func draw_targets(target: Dictionary, muscles: Array, ex: int, grip: int, contact: float) -> void:
	if ex==1 and is_instance_valid(anatomical_model) and anatomical_model.loaded:
		# Also applies during the existing .32-second return-to-walk blend.
		var frame:=global_transform if is_inside_tree() else transform
		PushupSupport.plant_transition(target,frame,stature_scale)
	draw_body(target["hip"],target["shoulder"],target["head"],target["knees"],target["ankles"],target["hands"],muscles,ex,grip,contact,target["pitch"],target["twist"],target.get("gait",{}))

func draw_body(hip: Vector3, shoulder: Vector3, head: Vector3, knees: Array, ankles: Array, hands: Array, g: Array, ex: int, grip: int, contact: float = 1.0, foot_pitch: Array = [0.0,0.0], twist: float = 0.0, gait: Dictionary = {}) -> void:
	last_pose = {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"pitch":foot_pitch,"twist":twist,"gait":gait}
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		var visual_ankles:=ankles
		var presentation:=gait
		if ex in [14,15,16] or (ex==-1 and bool(gait.get("stride_frame",false))):
			var frame:=global_transform if is_inside_tree() else transform
			var surface:Vector2=preload("res://athlete_modules/visual_mat_support.gd").under_feet(frame,ankles,stature_scale)
			if surface.x>0. or surface.y>0.:
				visual_ankles=ankles.duplicate()
				presentation=gait.duplicate();presentation.floor_surface_y=surface
				for side in 2:
					# Touchdown is relative to the visible surface, not origin y=0.
					# Keep overhead feet, palms, pelvis and motion clock unchanged.
					var ankle:Vector3=ankles[side]
					var load:=1.-smoothstep(.20,.42,ankle.y) if ex in [14,15,16] else 1.
					visual_ankles[side]=ankle+Vector3.UP*surface[side]*load
		anatomical_model.apply_pose(hip,shoulder,head,knees,visual_ankles,hands,g,ex,grip,contact,foot_pitch,twist,presentation)
		return
	var up := (shoulder - hip).normalized()
	var front := Vector3.RIGHT.cross(up).normalized() * -1.0
	if ex == 6:
		front = -front
	var q := Basis(Vector3.LEFT if ex == 6 else Vector3.RIGHT, up, -front).get_rotation_quaternion()
	var back := float(g[0])
	var chest := float(g[1])
	var delts := float(g[2])
	var bi := float(g[3])
	var tri := float(g[4])
	var core := float(g[5])
	var half := 0.145 + back * 0.083 + delts * 0.033
	var depth := 0.123 + chest * 0.079 + back * 0.045
	joint("ribcage", hip.lerp(shoulder, 0.70), Vector3(half * 1.9, 0.42, depth), q)
	joint("waist", hip.lerp(shoulder, 0.23), Vector3(0.205 + core * 0.085, 0.33, 0.125 + core * 0.06), q)
	joint("pelvis", hip, Vector3(0.29, 0.22, 0.19), q)
	limb("neck", shoulder, head, 0.105 + delts * 0.025)
	var head_up := (head - shoulder).normalized()
	var head_front := Vector3.RIGHT.cross(head_up).normalized() * -1.0
	if ex == 6:
		head_front = -head_front
	var hq := Basis(Vector3.LEFT if ex == 6 else Vector3.RIGHT, head_up, -head_front).get_rotation_quaternion()
	joint("head", head, Vector3(0.155, 0.205, 0.18), hq)
	joint("hair", head + head_up * 0.056 - head_front * 0.012, Vector3(0.163, 0.115, 0.184), hq)
	joint("nose", head + head_front * 0.09 - head_up * 0.006, Vector3(0.034, 0.047, 0.041), hq)
	for i in range(2):
		var side := -1 if i == 0 else 1
		var suffix := "_l" if i == 0 else "_r"
		var x := Vector3.RIGHT * side
		joint("eye" + suffix, head + x * 0.035 + head_front * 0.079 + head_up * 0.021, Vector3(0.025, 0.013, 0.012), hq)
		joint("brow" + suffix, head + x * 0.035 + head_front * 0.078 + head_up * 0.039, Vector3(0.036, 0.009, 0.012), hq)
		joint("ear" + suffix, head + x * 0.079, Vector3(0.035, 0.065, 0.044), hq)
		var s := shoulder + x * half
		var h: Vector3 = hands[i]
		var pole := x * (0.8 if grip == 1 or ex == 6 else 0.30) - front * 0.85
		if ex == 0 and grip == 2:
			pole = -front * 0.95 - x * 0.13
		if ex == 6:
			pole = x - up * 0.15 - Vector3.UP
		if ex == 0 or ex == 2:
			pole = x * (1.0 if grip == 1 else 0.42) - front * 0.7 - Vector3.UP * 0.30
			if grip == 2 and ex == 0:
				pole = -front * 0.95 - x * 0.12
		var e := elbow_for(s, h, pole)
		parts["pec" + suffix].visible = chest > 0.045
		parts["lat" + suffix].visible = back > 0.05
		parts["bicep" + suffix].visible = bi > 0.08
		parts["tricep" + suffix].visible = tri > 0.08
		parts["oblique" + suffix].visible = core > 0.22
		joint("pec" + suffix, shoulder - up * 0.13 + x * half * 0.48 + front * depth * 0.39, Vector3(half * 1.06, 0.125 + chest * 0.12, 0.035 + chest * 0.135), q)
		joint("lat" + suffix, hip.lerp(shoulder, 0.53) + x * half * 0.70 - front * depth * 0.32, Vector3(0.07 + back * 0.19, 0.27, 0.045 + back * 0.105), q)
		joint("delt" + suffix, s, Vector3(0.085 + delts * 0.15, 0.12 + delts * 0.11, 0.085 + delts * 0.13), q)
		limb("upper" + suffix, s, e, 0.065 + (bi + tri) * 0.043)
		limb("bicep" + suffix, s.lerp(e, 0.20) + front * 0.018, s.lerp(e, 0.83) + front * 0.018, 0.045 + bi * 0.145)
		limb("tricep" + suffix, s.lerp(e, 0.13) - front * 0.023, s.lerp(e, 0.81) - front * 0.023, 0.043 + tri * 0.145)
		limb("fore" + suffix, e, h, 0.061 + bi * 0.075)
		var wrist_axis := (h - e).normalized()
		var wrist_q := Quaternion(Vector3.UP, wrist_axis) if wrist_axis.length() > 0.001 else Quaternion.IDENTITY
		if ex == 0 and grip == 2:
			wrist_q = wrist_q * Quaternion(Vector3.UP, PI)
		joint("hand" + suffix, h, Vector3(0.082, 0.10, 0.073), wrist_q)
		joint("fingers" + suffix, h + wrist_q * Vector3(0, 0.035, -0.024), Vector3(0.075, 0.038, 0.046), wrist_q)
		joint("thumb" + suffix, h + wrist_q * Vector3(-side * 0.032, 0.005, -0.026), Vector3(0.031, 0.059, 0.032), wrist_q)
		joint("oblique" + suffix, hip.lerp(shoulder, 0.30) + x * 0.10 + front * 0.052, Vector3(0.10 + core * 0.035, 0.20, 0.075 + core * 0.025), q)
		for j in range(3):
			parts["abs" + str(j) + suffix].visible = core > 0.26 + j * 0.07
			joint("abs" + str(j) + suffix, hip + up * (0.15 + j * 0.072) + x * 0.046 + front * (0.073 + core * 0.018), Vector3(0.065 + core * 0.055, 0.076, 0.035 + core * 0.055), q)
		var k: Vector3 = knees[i]
		var a: Vector3 = ankles[i]
		limb("thigh" + suffix, hip + x * 0.105, k, 0.125 + core * 0.065)
		limb("short" + suffix, hip + x * 0.105, hip.lerp(k, 0.68), 0.135 + core * 0.065)
		limb("shin" + suffix, k, a, 0.105)
		limb("calf" + suffix, k.lerp(a, 0.14) - front * 0.025, k.lerp(a, 0.70) - front * 0.025, 0.102 + core * 0.013)
		joint("kneecap" + suffix, k + front * 0.018, Vector3(0.105, 0.12, 0.095))
		joint("foot" + suffix, a + Vector3(0, -0.025, -0.055), Vector3(0.12, 0.11, 0.235))

func show_weights(ex: int, mass: float, hip: Vector3, hand: Vector3, failed: bool, clear_special:bool=true) -> void:
	if clear_special and is_instance_valid(hand_equipment) and hand_equipment.visible:hand_equipment.clear()
	bar.visible = ex in [6,Balance.SQUAT]
	hanging.visible = ex >= 0 and ex not in [6,1,Balance.SQUAT] and mass > 0.0
	vest.visible = ex == 1 and mass > 0.0
	if vest.visible and mass!=vest_signature:
		vest_signature = mass
		for i in range(vest_blocks.size()):
			var portion := clampf(mass - float(i % 10) * 5.0, 0.0, 5.0)
			vest_blocks[i].visible = portion > 0.0
			vest_blocks[i].scale.z = portion / 5.0 if portion > 0.0 else 1.0
			vest_blocks[i].position.z = (-1.0 if i % 2 == 0 else 1.0) * (0.09 + 0.025 * vest_blocks[i].scale.z)
	parts["belt"].visible = hanging.visible
	weight_label.visible = false
	if bar.visible:
		bar.position = hand
		# Both hand targets are on this same horizontal bar axis.
		bar.rotation_degrees.z = 0.0
		if absf(plate_signature - mass) > 0.01 or plate_exercise!=ex:
			plate_signature = mass
			plate_exercise=ex
			if ex==Balance.SQUAT:
				var stock:Array=squat_stack if squat_stack_explicit and PlateLoad.matches(squat_stack,mass) else PlateLoad.for_weight(mass)
				PlateLoad.layout(plates,stock)
				preload("res://world/bar_hardware.gd").locks(bar,PlateLoad.used_mm(stock))
			else:
				layout_plates(mass)
		weight_label.position = hand + Vector3(0, 0.26, 0)
		weight_label.text = "%.1f кг" % mass
	elif hanging.visible:
		joint("belt", hip, Vector3(0.33, 0.09, 0.24))
		hanging.position = hip + Vector3(0, -0.27, -0.20)
		if absf(hanging_signature - mass) > 0.01:
			hanging_signature = mass
			layout_hanging_plates(mass)
		weight_label.position = hanging.position + Vector3(0, -0.18, 0)
		weight_label.text = "+%.1f кг" % mass

# Compact belt plates use denominations that sum to the added load.
func layout_hanging_plates(total: float) -> void:
	var remaining := maxf(total, 0.0)
	var denominations := [25.0, 20.0, 15.0, 10.0, 5.0, 2.5]
	var radii := [0.175, 0.16, 0.145, 0.13, 0.10, 0.075]
	var widths := [0.055, 0.048, 0.043, 0.034, 0.025, 0.018]
	var colors := [Color("#c34338"), Color("#365caa"), Color("#d3ae3a"), Color("#367c58"), Color("#e0e0d9"), Color("#414951")]
	var stack: Array[int] = []
	for k in range(denominations.size()):
		while remaining + 0.001 >= float(denominations[k]):
			stack.append(k)
			remaining -= float(denominations[k])
	var cursor := 0.025
	for i in range(hang_plates.size()):
		var plate := hang_plates[i]
		plate.visible = i < stack.size()
		if plate.visible:
			var k := stack[i]
			var width:=float(widths[k])
			preload("res://stock_iron_mesh.gd").plate(plate,float(radii[k]),width,float(denominations[k]),colors[k],true)
			plate.position.z = -(cursor + width * 0.5)
			cursor += width + 0.004
	chain.position.z = -cursor * 0.5

# Standard plate combinations per side; every 2.5 kg increment changes the stack.
func set_bench_stack(stack: Variant,weight: float) -> void:
	var explicit := PlateLoad.matches(stack,weight)
	var next: Array=stack.duplicate() if explicit else []
	if bench_stack_explicit!=explicit or bench_stack!=next:
		bench_stack_explicit=explicit
		bench_stack=next
		plate_signature=-1.0

func set_squat_stack(stack:Variant,weight:float)->void:
	var explicit:=PlateLoad.matches(stack,weight)
	var next:Array=stack.duplicate() if explicit else []
	if squat_stack_explicit!=explicit or squat_stack!=next:
		squat_stack_explicit=explicit;squat_stack=next;plate_signature=-1.0

func layout_plates(total: float) -> void:
	var stack := bench_stack if bench_stack_explicit and PlateLoad.matches(bench_stack,total) else PlateLoad.for_weight(total)
	PlateLoad.layout(plates,stack)
	preload("res://world/bar_hardware.gd").locks(bar,PlateLoad.used_mm(stack))
