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

func joint(n: String, p: Vector3, size: Vector3, orientation := Quaternion.IDENTITY) -> void:
	var mesh: MeshInstance3D = parts[n]
	mesh.position = p
	mesh.quaternion = orientation
	mesh.scale = size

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

# Render-only placement history. A shallow interrupted mount already has
# moving feet; don't reverse their added velocity on the E frame. This
# never changes the controller mount clock, score, or movement position.
var pushup_arc_raw:float=-1.
var pushup_arc_value:float=0.
var pushup_arc_velocity:float=0.
var pushup_arc_direction:int=0
var pushup_arc_cancel_raw:float=-1.
var pushup_arc_cancel_value:float=0.
var pushup_arc_cancel_slope:float=0.
func reset_pushup_arc()->void:
	pushup_arc_raw=-1.;pushup_arc_value=0.;pushup_arc_velocity=0.;pushup_arc_direction=0;pushup_arc_cancel_raw=-1.
func visual_pushup_placement(contact:float,dt:float)->float:
	var raw:float=.5-sin(asin(clampf(1.-2.*contact,-1.,1.))/3.)
	var desired:float=smoothstep(0.,.65,raw)
	if pushup_arc_raw<0.:
		pushup_arc_raw=raw;pushup_arc_value=desired;return desired
	if absf(raw-pushup_arc_raw)<.000001:return pushup_arc_value
	var value:=desired;var safe_dt:=maxf(dt,.001)
	if raw>pushup_arc_raw:
		pushup_arc_direction=1;pushup_arc_cancel_raw=-1.
	else:
		if pushup_arc_direction>=0:
			# Only the first reversal of a shallow, unfinished mount. A
			# normal E after a completed set keeps the stateless proven arc.
			if pushup_arc_raw<.55 and pushup_arc_raw>.001:
				pushup_arc_cancel_raw=pushup_arc_raw
				pushup_arc_cancel_value=pushup_arc_value
				# Match the *discrete* first return increment to the actual
				# incoming placement velocity. Continuous tangent alone was
				# too weak for a 30 Hz cancellation frame.
				var first_u:float=clampf(1.-raw/pushup_arc_raw,.000001,1.)
				var first_h00:float=1.-3.*first_u*first_u+2.*first_u*first_u*first_u
				var first_h10:float=first_u-2.*first_u*first_u+first_u*first_u*first_u
				var next_value:float=minf(1.,pushup_arc_value+maxf(0.,pushup_arc_velocity)*safe_dt)
				var slope:float=(next_value-first_h00*pushup_arc_cancel_value)/maxf(first_h10,.000001)
				# Bound the whole Hermite curve, not an arbitrary slope cap.
				var bound:float=INF
				for k in range(1,32):
					var z:float=float(k)/32.;var h00:float=1.-3.*z*z+2.*z*z*z;var h10:float=z-2.*z*z+z*z*z
					bound=minf(bound,(1.-h00*pushup_arc_cancel_value)/maxf(h10,.000001))
				pushup_arc_cancel_slope=clampf(slope,0.,bound)
			pushup_arc_direction=-1
		if pushup_arc_cancel_raw>.001:
			var u:float=clampf(1.-raw/pushup_arc_cancel_raw,0.,1.)
			# Cubic Hermite: exact starting value and incoming velocity,
			# zero displacement and velocity at the original return endpoint.
			var carry:float=(1.-3.*u*u+2.*u*u*u)*pushup_arc_cancel_value+(u-2.*u*u+u*u*u)*pushup_arc_cancel_slope
			value=maxf(desired,clampf(carry,0.,1.))
	pushup_arc_velocity=(value-pushup_arc_value)/safe_dt
	pushup_arc_value=value;pushup_arc_raw=raw
	return value

func draw_targets(target: Dictionary, muscles: Array, ex: int, grip: int, contact: float) -> void:
	var presentation:Dictionary=target.get("gait",{})
	if ex==1 and is_instance_valid(anatomical_model) and anatomical_model.loaded:
		# Also applies during the existing .32-second return-to-walk blend.
		var frame:=global_transform if is_inside_tree() else transform
		var authored_y:=Vector2(Vector3(target.ankles[0]).y,Vector3(target.ankles[1]).y)
		PushupSupport.plant_transition(target,frame,stature_scale)
		var active_floor_pose:bool=motion_mode==1 and last_visual_kind==1 and switch_source.is_empty() and absf(contact-last_mount)<.001
		var placement:float=visual_pushup_placement(contact,anatomical_model.contraction_dt) if active_floor_pose else 0.
		if not active_floor_pose:reset_pushup_arc()
		if active_floor_pose and contact>.000001 and contact<.999999:
			# Pure value context for the visual pose job: actual ground and
			# pre-plant ankle height. No mount, scoring or physics state change.
			presentation=presentation.duplicate()
			presentation.pushup_floor_frame=frame
			presentation.pushup_stature=stature_scale
			presentation.pushup_authored_ankle_y=authored_y
			presentation.pushup_earlier_placement=placement
	else:reset_pushup_arc()
	if bool(presentation.get("floor_hand_contact",false)):
		# The shared floor selection keeps both actual feet/leg support
		# surfaces available to the limb solver, even while the old alias
		# is still the push-up during the first half of the visual blend.
		var floor_frame:=global_transform if is_inside_tree() else transform
		var mat=preload("res://athlete_modules/visual_mat_support.gd")
		var surface:=Vector2.ZERO
		for i in 2:
			var floor_y:=maxf(mat.top_at(floor_frame*Vector3(target.ankles[i])),mat.top_at(floor_frame*Vector3(target.knees[i])))
			surface[i]=maxf(0.,floor_y-floor_frame.origin.y)/maxf(stature_scale,.001)
		presentation=presentation.duplicate();presentation.floor_surface_y=surface
	draw_body(target["hip"],target["shoulder"],target["head"],target["knees"],target["ankles"],target["hands"],muscles,ex,grip,contact,target["pitch"],target["twist"],presentation)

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
	# A missing controller is an initialization failure, not another avatar.
	return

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
