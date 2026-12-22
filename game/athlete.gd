extends Node3D

const BodyModel = preload("res://body_model.gd")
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

# A uniform root transform preserves the skinned mesh and bone proportions.
# Apparatus targets compensate for fixed world dimensions.
func set_height_cm(value: Variant) -> void:
	var next: int = Genetics.clean(value)
	if next==height_cm and is_equal_approx(scale.x,Genetics.body_scale(next)):
		return
	height_cm=next
	stature_scale=Genetics.body_scale(next)
	scale=Vector3.ONE*stature_scale
	if is_instance_valid(anatomical_model):
		anatomical_model.set_frame_breadth(Genetics.frame_breadth(next))
		anatomical_model.set_stature(stature_scale)
	gait_history=false
	reset_gait_contacts()
	if is_instance_valid(bar):
		bar.scale=Vector3.ONE/stature_scale
	if is_instance_valid(hanging):
		hanging.scale=Vector3.ONE/stature_scale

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
	var rod := cylinder(bar, 0.014, PlateLoad.BAR_LENGTH, Color("#bfc8cc"))
	rod.rotation_degrees.z = 90
	for sign_value in [-1, 1]:
		for i in range(PlateLoad.MAX_PAIRS):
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

# A distance-driven gait: alternating support and swing, heel strike, toe
# off, opposed arm swing, weight transfer and small counter-rotation.
# Human locomotion: separate pelvis/chest counter-rotation, loading and
# toe-off, delayed knee recovery, and a two-link arm swing. Contact feet
# are world anchored; swing starts at the last actual support location.
# Authored non-sinusoidal phase curves with bounded cubic interpolation.
func gait_profile(samples: Array, phase: float) -> float:
	var x: float = clampf(phase,0.0,1.0)*float(samples.size()-1)
	var i: int = mini(int(floor(x)),samples.size()-2)
	var u: float = x-float(i)
	var p0: float = float(samples[maxi(i-1,0)])
	var p1: float = float(samples[i])
	var p2: float = float(samples[i+1])
	var p3: float = float(samples[mini(i+2,samples.size()-1)])
	var m1: float = (p2-p0)*0.5
	var m2: float = (p3-p1)*0.5
	if i==0:
		m1 = 0.0
	if i==samples.size()-2:
		m2 = 0.0
	var u2: float = u*u
	var u3: float = u2*u
	return clampf((2.0*u3-3.0*u2+1.0)*p1+(u3-2.0*u2+u)*m1+(-2.0*u3+3.0*u2)*p2+(u3-u2)*m2,minf(p1,p2),maxf(p1,p2))

# Approximate the shoe contact patch, not just the ankle joint.
# Lower envelope of the actual shoe mesh in ankle-relative (z,y) metres.
# Mirrored feet share the same sole; these seven hull points cover the full
# walking/running pitch range. Unlike a guessed pivot, this cannot sink toes.
const SOLE_PROFILE = [Vector2(-0.19559,-0.06993),Vector2(-0.18983,-0.07152),Vector2(-0.17665,-0.07267),Vector2(-0.10204,-0.07365),Vector2(0.03189,-0.07211),Vector2(0.04103,-0.06972),Vector2(0.04478,-0.06855)]

func shoe_roll_offset(pitch: float, yaw: float, ankle_height: float) -> Vector3:
	var pivot_z: float = lerpf(-0.178,0.038,smoothstep(-0.045,0.045,pitch))
	var pivot := Vector3(0,-ankle_height,pivot_z)
	var delta: Vector3 = pivot-Quaternion(Vector3.RIGHT,pitch)*pivot
	var lowest: float = INF
	for sole in SOLE_PROFILE:
		lowest = minf(lowest,sole.y*cos(pitch)-sole.x*sin(pitch))
	delta.y = maxf(0.0,-lowest-ankle_height)
	return delta.rotated(Vector3.UP,yaw)

# Shared ground-motion envelope, used by gameplay and the rendered review.
# Ease out of rest, build momentum, then taper into the requested speed.
static func locomotion_speed(current: float, desired: float, dt: float) -> float:
	var gap: float = absf(desired-current)
	var rate: float
	if desired>current:
		rate = (2.1+2.7*smoothstep(0.0,1.4,current))*(0.48+0.52*smoothstep(0.0,0.8,gap))
		# Sprint has a measured acceleration phase (~2 seconds from rest).
		# Keep normal walking acceleration responsive.
		if desired>WALK_SPEED+0.01:
			rate /= 2.0
	else:
		
		# Ease out of momentum: progressively reduce deceleration near the
		# target instead of slamming the last step into a stationary pose.
		rate = (1.65+2.35*smoothstep(0.0,2.4,gap))*(0.60+0.40*smoothstep(0.0,0.65,gap))
	return move_toward(current,desired,maxf(0.0,dt)*rate)

# Remote snapshots update a phase error, not the pose itself.
func synchronize_gait_phase(phase: float, immediate: bool = false) -> void:
	if not is_finite(phase):
		return
	if immediate:
		walk_phase = fposmod(phase,1.0)
		gait_phase_error = 0.0
		motion_matching.reset()
	else:
		gait_phase_error = wrapf(phase-walk_phase,-0.5,0.5)

# Cross-sections measured from torso-weighted vertices of all anatomy morphs.
# X radius, front depth, back depth; rows from pelvis to shoulders.
const BodyClearance=preload("res://body_clearance.gd")
const ARM_TORSO_SLIM=BodyClearance.ARM_TORSO_SLIM
const ARM_TORSO_MID=BodyClearance.ARM_TORSO_MID
const ARM_TORSO_FULL=BodyClearance.ARM_TORSO_FULL

func run_arm_clearance(point: Vector3, shoulder: Vector3, up: Vector3, right: Vector3, back: Vector3, side: float, growth: float, radius: float) -> float:
	return BodyClearance.lateral_push(point,shoulder,up,right,back,side,growth,radius,Genetics.frame_breadth(height_cm),pow(stature_scale,-1.5))

func set_walk_style(value: int,identity: int=-1) -> void:
	var clean := WalkStyle.clean(value)
	if clean==walk_style_id and identity==walk_identity and not walk_style_profile.is_empty():
		return
	walk_style_id=clean
	walk_identity=identity
	walk_style_profile=WalkStyle.profile(clean,identity)
	motion_matching.reset(true)

func set_run_style(value: int,identity: int=-1) -> void:
	var clean:=RunStyle.clean(value)
	if clean==run_style_id and identity==run_identity and not run_style_profile.is_empty():
		return
	run_style_id=clean
	run_identity=identity
	run_style_profile=RunStyle.profile(clean,identity)

# Invalidate every world-space foot contact together. Keeping even one old
# anchor after a teleport, height change or exercise transition can pull a
# leg toward the previous location on the next stance frame.
func reset_gait_contacts() -> void:
	planted=[false,false]
	gait_was_support=[false,false]
	swing_offsets=[Vector3.ZERO,Vector3.ZERO]
	sole_anchors=[Vector3.ZERO,Vector3.ZERO]
	sole_yaws=[0.0,0.0]
	plant_points=[Vector3.ZERO,Vector3.ZERO]
	last_gait_world=[Vector3.ZERO,Vector3.ZERO]
	last_gait_ankles=[Vector3.ZERO,Vector3.ZERO]
	settle_keep=[false,false]
	gait_restart=1.0
	gait_settle=1.0
	turn_motion.reset()

# Keep both coordinates: the last actual contact for pinning and its
# initial local offset for deciding whether a recovery step is necessary.
func _remember_step() -> void:
	settle_pitches = last_pose.get("pitch",[0.0,0.0]).duplicate()
	var prior_gait: Dictionary = last_pose.get("gait",{})
	settle_yaws = prior_gait.get("foot_yaws",[0.0,0.0]).duplicate()
	for n in range(2):
		settle_world[n]=last_gait_world[n]
		settle_source[n]=to_local(settle_world[n]) if is_inside_tree() else last_gait_ankles[n]
		settle_keep[n]=false

func set_muscle_power(value: Variant) -> void:
	var power: float=float(value) if value is float or value is int else 60.0
	visual_muscle_power=power if is_finite(power) else 60.0

func set_gait_fatigue(normalized: float) -> void:
	gait_fatigue_target=clampf(normalized,0.0,1.0) if is_finite(normalized) else 0.0

func set_gait_intent(turn: float) -> void:
	gait_intent_turn=clampf(turn,-PI,PI) if is_finite(turn) else 0.0

func set_gait_direction(direction: Vector2) -> void:
	if not direction.is_finite() or direction.length_squared()<0.0001:
		gait_direction_target=Vector2(0.0,-1.0)
	else:
		gait_direction_target=direction.normalized()

func matched_walk_channel(kind: String,phase: float,index: int) -> float:
	var base: float=WalkStyle.channel(walk_style_profile[kind],phase,index)
	return motion_matching.channel(kind,phase,index,base)

# Deterministic look-and-hold rather than constant metronomic head sway.
# Twelve five-second slots form a seamless 60 s replicated idle clock.
static func idle_gaze(clock: float,identity: int) -> float:
	var offset: float=float(maxi(identity,0))*0.73
	var elapsed: float=fposmod(clock+offset,60.0)
	var slot: int=floori(elapsed/5.0)
	var from: float=sin(float(slot)*2.399+offset)*0.13
	var to: float=sin(float(posmod(slot+1,12))*2.399+offset)*0.13
	var weight: float=smoothstep(0.55,1.75,fposmod(elapsed,5.0))
	return lerpf(from,to,weight)

func walk(dt: float, speed: float, muscles: Array) -> void:
	if is_instance_valid(anatomical_model):
		anatomical_model.contraction_dt=dt if dt>0.0 else 1.0/60.0
		anatomical_model.external_load=clampf(speed/maxf(RUN_SPEED,0.01),0.0,1.0)
	if run_style_profile.is_empty():
		set_run_style(run_style_id,run_identity)
	var sprint: Array=run_style_profile
	if walk_style_profile.is_empty():
		set_walk_style(walk_style_id,walk_identity)
	var style: Dictionary=walk_style_profile
	if motion_mode != -1:
		reset_gait_contacts()
		physical_fall = null
		physical_fall_progress = -1.0
		physical_recovery_source.clear()
		return_source = last_pose.duplicate(true)
		return_arm_state = anatomical_model.capture_running_return_arms() if is_instance_valid(anatomical_model) and anatomical_model.loaded else {}
		return_time = 0.0
		return_mode = 0 if motion_mode==7 else (-1 if motion_mode<0 else motion_mode)
		return_grip = last_grip
		switch_source.clear()
		motion_mode = -1
		gait_history = false
		motion_matching.reset()
	if dt<=0.0 or not gait_history:
		reset_gait_contacts()
		gait_dynamics.reset()
		exercise_dynamics.reset()
		previous_gait_origin = global_position if is_inside_tree() else position
		previous_gait_yaw = global_rotation.y if is_inside_tree() else rotation.y
		previous_requested_speed = speed
		gait_turn = 0.0
		gait_accel = 0.0
		gait_history = true
		gait_turn_bank=0.0
		gait_head_lead=0.0
		gait_pelvis_height=-1.0
	var origin: Vector3 = global_position if is_inside_tree() else position
	var yaw: float = global_rotation.y if is_inside_tree() else rotation.y
	var begin_stop: bool=false
	if dt>0.0:
		var expected_motion: float=maxf(absf(speed),maxf(absf(previous_requested_speed),absf(gait_speed)))*dt
		var discontinuity_limit: float=maxf(0.18,expected_motion*1.25+0.08)
		var discontinuity: bool = origin.distance_to(previous_gait_origin)>discontinuity_limit
		if discontinuity:
			reset_gait_contacts()
			gait_dynamics.reset()
			motion_matching.reset()
			gait_turn = 0.0
			gait_accel = 0.0
			gait_turn_bank=0.0
			gait_head_lead=0.0
			gait_pelvis_height=-1.0
		else:
			var response: float = 1.0-exp(-dt*9.0)
			gait_turn = lerpf(gait_turn,clampf(wrapf(yaw-previous_gait_yaw,-PI,PI)/dt,-8.0,8.0),response)
			gait_accel = lerpf(gait_accel,clampf((speed-previous_requested_speed)/dt,-12.0,12.0),response)
			if speed<0.08 and previous_requested_speed>=0.08:
				begin_stop=true
				_remember_step()
				gait_settle=0.0
				gait_restart=1.0
				# Finish the swing before relocating the support foot.
				if gait_was_support[0]!=gait_was_support[1]:
					settle_first=1 if gait_was_support[0] else 0
				else:
					settle_first=0 if settle_source[0].y+absf(settle_source[0].z)*0.3 > settle_source[1].y+absf(settle_source[1].z)*0.3 else 1
			elif speed>=0.08 and previous_requested_speed<0.08:
				_remember_step()
				gait_restart=0.0
				gait_settle=1.0
			gait_restart=minf(1.0,gait_restart+dt/0.14)
			gait_settle=minf(1.0,gait_settle+dt/0.48)
	previous_gait_origin = origin
	previous_gait_yaw = yaw
	previous_requested_speed = speed
	if dt<=0.0:
		motion_matching.reset()
		gait_fatigue=gait_fatigue_target
		gait_speed = speed
		return_source.clear()
		planted = [false,false]
		gait_was_support = [false,false]
		swing_offsets = [Vector3.ZERO,Vector3.ZERO]
	else:
		gait_speed = move_toward(gait_speed,speed,dt*(11.5 if speed>gait_speed else 13.0))
	gait_fatigue=lerpf(gait_fatigue,gait_fatigue_target,1.0-exp(-maxf(dt,0.0)*1.7))
	if dt>0.0:
		var direction_goal: Vector2=gait_direction_target if speed>0.08 else Vector2(0.0,-1.0)
		var current_angle: float=atan2(gait_direction.x,-gait_direction.y)
		var target_angle: float=atan2(direction_goal.x,-direction_goal.y)
		var direction_response: float=1.0-exp(-dt*12.0)
		var direction_angle: float=lerp_angle(current_angle,target_angle,direction_response)
		gait_direction=Vector2(sin(direction_angle),-cos(direction_angle)).normalized()
	var backward_weight: float=clampf(gait_direction.y,0.0,1.0)
	var side_weight: float=clampf(absf(gait_direction.x),0.0,1.0)
	var directional_weight: float=clampf(maxf(backward_weight,side_weight*0.96),0.0,1.0)
	var amount: float=clampf(gait_speed/WALK_SPEED,0.0,1.0)
	var running: float=smoothstep(WALK_SPEED,RUN_SPEED,gait_speed)*(1.0-0.88*directional_weight)
	var moving: float = smoothstep(0.0,0.65,gait_speed)
	# Acceleration-specific body drive, independent of the run blend.
	var launch: float = smoothstep(0.1,1.2,gait_accel)*smoothstep(0.0,0.85,gait_speed)*(1.0-smoothstep(2.4,RUN_SPEED,gait_speed))
	idle_clock = fposmod(idle_clock+maxf(dt,0.0),60.0)
	var idle: float = 1.0-moving
	var person_phase: float=float(maxi(walk_identity,0))*0.71
	var tired: float=smoothstep(0.25,0.95,gait_fatigue)
	# Integrate the respiratory phase instead of changing its frequency
	# against an absolute time; fatigue must not snap the current breath.
	if not gait_breath_ready:
		gait_breath_phase=fposmod(idle_clock*TAU/4.0+person_phase,TAU)
		gait_breath_ready=true
	gait_breath_phase=fposmod(gait_breath_phase+maxf(dt,0.0)*TAU/(4.0-1.25*tired),TAU)
	var breath: float=sin(gait_breath_phase)*idle*(1.0+0.38*tired)
	# Periods divide the existing replicated 60-second idle clock. No
	# discontinuity when that clock wraps on either network peer.
	var weight_shift: float=(0.72*sin(idle_clock*TAU*9.0/60.0+person_phase)+0.28*sin(idle_clock*TAU/12.0+person_phase*0.73))*idle
	# Keep gameplay movement speeds, but use distinct walking/running cadence.
	var walk_stance: float=lerpf(0.67,float(style.stance),amount)
	# Prefer longer, less hurried steps at everyday NPC speeds. The reach
	# cap still prevents hyperextension at the fast playable walk speed.
	var capture_cadence: float=lerpf(motion_matching.cadence_scale(),1.0,directional_weight)
	# More developed torsos have slightly slower natural cadence and
	# quieter counter-rotation; world movement and reach limits are unchanged.
	var build: float=smoothstep(0.35,1.60,(float(muscles[0])+float(muscles[1])+float(muscles[2])+float(muscles[5]))*0.25)
	var walk_cycle: float=lerpf(1.17,0.73,smoothstep(0.55,2.4,gait_speed))*float(style.cadence)*capture_cadence*(1.0-0.085*tired)*(1.0+0.045*build)
	walk_cycle=minf(walk_cycle,0.84*stature_scale/maxf(gait_speed*walk_stance,0.01))
	var cycle: float=lerpf(lerpf(walk_cycle,RunCapture.CYCLE*float(sprint[0]),running)*(1.0-0.09*launch),0.72*float(style.cadence),directional_weight)
	var stance: float=lerpf(lerpf(walk_stance,RunCapture.STANCE,running),0.58,directional_weight)
	# A lateral step brings the trailing foot in, not through the lead
	# leg. Bound the travel in one support interval, not the player speed.
	var shuffle: float=smoothstep(0.08,0.68,side_weight)
	var side_cycle: float=lerpf(0.68,0.49,smoothstep(0.30,1.9,gait_speed))*float(style.cadence)
	side_cycle=minf(side_cycle,(0.79+0.11*smoothstep(1.9,3.0,gait_speed))*stature_scale/maxf(gait_speed,0.01))
	cycle=lerpf(cycle,side_cycle,shuffle)
	stance=lerpf(stance,lerpf(0.55,0.355,smoothstep(0.2,1.9,gait_speed)),shuffle)
	var half_stride: float = gait_speed*cycle*stance*0.5/stature_scale
	if dt>0.0 and gait_speed>0.01:
		# The support foot travels speed * cycle * stance in body space.
		# Applying a second speed fade to phase made slow walkers slide
		# past a pinned shoe, then hurry through an unnaturally short swing.
		var advance: float = dt/cycle*lerpf(0.30,1.0,smoothstep(0.04,0.50,gait_speed))
		var correction: float = clampf(gait_phase_error*(1.0-exp(-dt*5.0)),-advance*0.28,advance*0.28)
		walk_phase = fposmod(walk_phase+advance+correction,1.0)
		gait_phase_error -= correction
	elif gait_speed<=0.01:
		gait_phase_error = 0.0
		planted = [false,false]
		gait_was_support = [false,false]
		swing_offsets = [Vector3.ZERO,Vector3.ZERO]
	motion_matching.update(dt,walk_phase,gait_speed,gait_turn+gait_intent_turn*1.2,gait_accel,tired,walk_style_id,walk_identity,style,running,directional_weight)
	var phase_angle: float = walk_phase*TAU
	# Weight acceptance is not the same as the full-speed run blend. A
	# resident walking at 1.15 m/s already fully loads each leg. Previously
	# its pelvis, arm swing and toe clearance were all scaled by 1.15/2.6.
	var walking_weight:float=smoothstep(0.10,1.10,gait_speed)*(1.0-running)*(1.0-directional_weight*0.90)
	var load_wave:float=-sin(phase_angle-0.18)
	var load_event:float=sin(phase_angle*2.0-1.42)
	# The captured phase starts at right-foot contact; left is half a cycle later.
	var capture_phase: float = fposmod(walk_phase+0.5,1.0)
	var ankle_height: float = 0.074
	var leg_reach: float = 0.880
	var hip_width: float = 0.112
	var shoulder_width: float = 0.192
	var upper_arm: float = 0.259
	var forearm: float = 0.267
	var hand_length: float = 0.153
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		ankle_height = (anatomical_model.rest_a[7].y+anatomical_model.rest_a[13].y)*0.5
		leg_reach = minf(anatomical_model.bone_length(5)+anatomical_model.bone_length(6),anatomical_model.bone_length(11)+anatomical_model.bone_length(12))-0.0015
		hip_width = absf(anatomical_model.rest_a[5].x)
		shoulder_width = absf(anatomical_model.rest_a[2].x)
		upper_arm = anatomical_model.bone_length(2)
		forearm = anatomical_model.bone_length(3)
		hand_length = anatomical_model.bone_length(4)
	var standing_height: float = ankle_height+leg_reach-0.002
	# Move the centre of mass toward the supporting leg, not the swing leg.
	# Lateral acceleration drives body banking; the head anticipates
	# the bend without following every oscillation of the pelvis.
	var desired_bank: float=clampf(atan(gait_speed*gait_turn/9.81)*0.46-gait_direction.x*0.045*side_weight,-0.16,0.16)*moving
	var desired_head: float=clampf(gait_turn*0.052+gait_intent_turn*0.09,-0.24,0.24)*moving
	gait_turn_bank=lerpf(gait_turn_bank,desired_bank,1.0-exp(-maxf(dt,0.0)*9.0))
	gait_head_lead=lerpf(gait_head_lead,desired_head,1.0-exp(-maxf(dt,0.0)*13.0))
	var turn_lean: float = gait_turn_bank
	var braking: float = clampf(gait_accel/12.0,-1.0,1.0)*amount
	var brake_drive: float = smoothstep(0.15,3.8,-gait_accel)*smoothstep(0.0,1.1,gait_speed)
	var walk_lateral: float=matched_walk_channel("body",walk_phase,1)*0.86*(1.0-0.72*directional_weight)
	var lateral: float = lerpf(walk_lateral,RunCapture.channel(capture_phase,1)*float(sprint[6]),running)*amount+0.009*weight_shift-turn_lean*0.35
	# Walk rises over a planted leg. Run compresses on loading and rebounds
	# into flight, with less artificial bounce at mid-stance.
	var walking_bob: float = matched_walk_channel("body",walk_phase,0)*0.85*(1.0-0.14*tired)
	var running_bob: float = RunCapture.channel(capture_phase,0)*float(sprint[6])
	var loading: float = lerpf(walking_bob,running_bob,running)*amount
	# Peak lateral load occurs after acceptance, not at heel strike.
	# Let the COM travel above the loaded foot before unloading onto the
	# other. Keep individual styles and running/side-step capture intact.
	lateral=lerpf(lateral,0.0265*load_wave+0.29*walk_lateral-turn_lean*0.35,walking_weight)
	loading=lerpf(loading,0.016*load_event+0.36*walking_bob,walking_weight)
	var hip := Vector3(lateral+0.014*gait_direction.x*side_weight,standing_height-lerpf(0.026,0.039,running)*amount+loading-0.018*launch-0.012*brake_drive-0.012*tired*(1.0-running)*moving,(-0.027+0.012*sin(2.0*phase_angle-0.60))*running-0.013*braking-0.026*launch+0.022*brake_drive)
	# First yield at the knee, then pass taller over the planted shoe;
	# a continuously locked knee reads as a walking mannequin.
	hip.y-=0.017*walking_weight+0.033*shuffle*moving
	hip.z+=0.008*walking_weight*sin(phase_angle*2.0+0.25)
	var pelvis_yaw: float=lerpf(matched_walk_channel("body",walk_phase,2)*float(style.rotation),RunCapture.channel(capture_phase,2)*float(sprint[6]),running)*amount+0.025*gait_direction.x*side_weight
	var pelvis_roll: float=lerpf(matched_walk_channel("body",walk_phase,4)*float(style.rotation),RunCapture.channel(capture_phase,4)*float(sprint[6]),running)*amount-0.018*gait_direction.x*side_weight
	pelvis_yaw=lerpf(pelvis_yaw,-0.077*cos(phase_angle-0.07)*float(style.rotation)+0.29*pelvis_yaw,walking_weight)
	pelvis_roll=lerpf(pelvis_roll,0.054*load_wave+0.24*pelvis_roll,walking_weight)
	var pelvis_right: Vector3 = Vector3.RIGHT.rotated(Vector3.UP,pelvis_yaw).rotated(Vector3.BACK,pelvis_roll)
	var walk_twist: float=lerpf(-pelvis_yaw*0.85,matched_walk_channel("body",walk_phase,3)*float(style.rotation)*amount,0.38)
	var twist: float = lerpf(walk_twist,RunCapture.channel(capture_phase,3)*float(sprint[6]),running)*(1.0-0.10*build)+0.012*weight_shift
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	var pitches: Array = []
	var foot_yaws: Array = []
	# Keep left/right foot identity stable through a 180-degree change of travel.
	# Forward/back uses the body-right axis; a side shuffle gradually staggers
	# the feet along the body-forward axis instead of crossing the legs.
	var across_axis: Vector2=Vector2(1.0,0.13*shuffle*moving).normalized()
	var travel_yaw: float=atan2(-gait_direction.x,-gait_direction.y)
	var arm_poles: Array = []
	var hand_axes: Array = []
	var hand_palms: Array = []
	var hand_curls: Array = []
	var shoulder_offsets: Array = []
	var reach_ceiling: float=INF
	for n in range(2):
		var side: float = -1.0 if n==0 else 1.0
		var phase: float = fposmod(walk_phase+float(n)*0.5,1.0)
		var support_phase: bool = phase<stance
		var foot_track: Dictionary=style.feet[n]
		var z: float = 0.0
		var lift: float = 0.0
		var pitch: float = 0.0
		var swing: float = 0.0
		if support_phase:
			var support: float = phase/stance
			z = lerpf(-half_stride,half_stride,support)
			# Walk lands on heel; run lands closer to mid-foot.
			var recorded_pitch: float=motion_matching.foot_channel(n,"support",support,gait_profile(foot_track.support,support))
			var walk_pitch: float=lerpf(gait_profile([0.17,0.06,0.0,0.0,0.0,-0.04,-0.14,-0.26,-0.34],support),recorded_pitch,0.68)
			# Heel, full sole, then metatarsal rocker. The pivot offset below
			# keeps the relevant shoe patch fixed in the world.
			var rocker:float=gait_profile([0.235,0.045,0.0,0.0,0.0,-0.040,-0.145,-0.285,-0.435],support)
			walk_pitch=lerpf(walk_pitch,rocker,0.78*walking_weight)
			pitch = lerpf(walk_pitch,gait_profile(RunCapture.SUPPORT_PITCH,support),running)*moving
		else:
			swing = (phase-stance)/(1.0-stance)
			var tangent: float = gait_speed*cycle*(1.0-stance)/stature_scale
			var s2: float = swing*swing
			var s3: float = s2*swing
			z = (2.0*s3-3.0*s2+1.0)*half_stride+(s3-2.0*s2+swing)*tangent+(-2.0*s3+3.0*s2)*(-half_stride)+(s3-s2)*tangent
			# Interior swing uses captured, side-specific forward travel. Blend
			# back to the Hermite path at each edge to preserve contact velocity.
			var capture_z: float=motion_matching.foot_channel(n,"travel",swing,z/maxf(half_stride,0.001))*half_stride
			var swing_interior: float=smoothstep(0.07,0.25,swing)*smoothstep(0.07,0.25,1.0-swing)
			z=lerpf(z,capture_z,swing_interior*(1.0-running)*0.85*(1.0-shuffle))
			# First fold the heel behind the pelvis, then drive the knee,
			# then open the shin and retract just before contact. Match the
			# derivative of the planted path at both boundaries.
			var sprint_z: float = half_stride*gait_profile(RunCapture.SWING_Z,swing)
			# Retain a continuous world-space take-off/landing velocity.
			var edge: float = 1.0-smoothstep(0.0,0.16,minf(swing,1.0-swing))
			sprint_z = lerpf(sprint_z,z,edge)
			z = lerpf(z,sprint_z,running)
			var walk_lift: float = lerpf(gait_profile([0.0,0.30,0.72,1.0,0.91,0.60,0.25,0.06,0.0],swing)*0.095,motion_matching.foot_channel(n,"lift",swing,gait_profile(foot_track.lift,swing))*float(style.lift),0.72)*(1.0-0.15*tired)
			var run_lift: float = gait_profile(RunCapture.SWING_Y,swing)*float(sprint[1])
			lift = lerpf(walk_lift,run_lift,running)*amount
			var walk_pitch: float=lerpf(gait_profile([-0.34,-0.29,-0.17,-0.04,0.07,0.13,0.18,0.19,0.17],swing),motion_matching.foot_channel(n,"swing",swing,gait_profile(foot_track.swing,swing)),0.68)
			walk_pitch=lerpf(walk_pitch,gait_profile([-0.435,-0.377,-0.23,-0.09,0.015,0.093,0.165,0.226,0.235],swing),0.78*walking_weight)
			# Early heel recovery, then low passing clearance, extending the
			# shin in late swing instead of lifting a stiff straight leg.
			lift=lerpf(lift,gait_profile([0.0,0.059,0.108,0.113,0.086,0.051,0.024,0.008,0.0],swing)*clampf(float(style.lift),0.78,1.30),walking_weight*0.70)
			pitch = lerpf(walk_pitch,gait_profile(RunCapture.SWING_PITCH,swing),running)*moving
		pitch=lerpf(pitch,-pitch*0.28,backward_weight)
		pitch*=1.0-0.70*shuffle
		lift=lerpf(lift,0.065*pow(maxf(0.0,sin(PI*swing)),1.5)*moving,shuffle)
		z += 0.045*running
		var body_width: float=0.012*clampf(maxf(float(muscles[0]),float(muscles[1])),0.0,1.0)
		var style_width: float=clampf((motion_matching.foot_width(n,float(foot_track.width))-0.082)*0.45+float(style.width)+body_width,-0.024,0.055)
		var base_width: float=lerpf(hip_width+0.030,hip_width-0.008+style_width*(1.0-running),amount)+(-0.014+float(sprint[5]))*running
		# Reserve a half-stride on each side so the feet can meet without
		# swapping sides. Retain the captured stance for straight travel.
		var width: float=maxf(base_width,0.076*shuffle+side_weight*half_stride*1.14)
		var toe_adjust: float=clampf(travel_yaw,-PI*0.5,PI*0.5)*side_weight*0.10
		var foot_yaw: float=-side*lerpf(0.0,lerpf(float(style.toe),0.085,running),moving)+toe_adjust
		var stride_offset: Vector2=-gait_direction*z
		var foot_across: Vector2=across_axis*(side*(width+0.016*sin(swing*PI)*amount))
		var ankle_planar: Vector2=stride_offset+foot_across
		var ankle := Vector3(ankle_planar.x,ankle_height+lift,ankle_planar.y)
		var roll: Vector3 = shoe_roll_offset(pitch,foot_yaw,ankle_height)
		# Preserve the contact patch and shoe heading through stance.
		# Do not release a loaded foot midway through braking. Previously
		# both soles slid with the body below 28% of walking speed.
		var keep_contact: bool=amount>0.28 or planted[n] or gait_accel < -0.3
		if support_phase and speed>=0.08 and keep_contact and gait_restart>=1.0 and is_inside_tree():
			if not planted[n]:
				# Keep touchdown continuous with the last airborne sample.
				# Limit the correction to avoid pulling the leg out of reach.
				var landing: Vector3=ankle
				if moving>0.4 and last_gait_world[n]!=Vector3.ZERO and not gait_was_support[n]:
					var prior: Vector3=to_local(last_gait_world[n])-roll
					var adjust: Vector3=(prior-ankle).limit_length(0.045)
					landing.x+=adjust.x
					landing.z+=adjust.z
				sole_anchors[n] = to_global(landing)
				sole_yaws[n] = yaw+foot_yaw
				planted[n] = true
			var locked: Vector3 = to_local(sole_anchors[n])
			# A sudden reversal or network position correction may make the
			# old anchor unreachable. Ease toward the animated target rather
			# than forcing the pelvis down to reach a distant foot.
			var limit: float=lerpf(0.49,0.55,running)
			var locked_planar: Vector2=Vector2(locked.x,locked.z)
			var along_distance: float=absf(locked_planar.dot(-gait_direction))
			var across_distance: float=absf(locked_planar.dot(across_axis))
			var across_limit: float=lerpf(0.25,0.56,shuffle)
			var side_order_release: float=1.0-smoothstep(0.012+0.023*shuffle,0.055+0.025*shuffle,locked.x*side)
			var release: float=maxf(smoothstep(limit,limit+0.12,along_distance),maxf(smoothstep(across_limit,across_limit+0.12,across_distance),side_order_release))
			ankle.x = lerpf(locked.x,ankle.x,release)
			ankle.z = lerpf(locked.z,ankle.z,release)
			foot_yaw = lerp_angle(wrapf(sole_yaws[n]-yaw,-PI,PI),foot_yaw,release)
			roll = shoe_roll_offset(pitch,foot_yaw,ankle_height)
			if release>0.0:
				sole_anchors[n] = to_global(ankle)
				sole_yaws[n] = yaw+foot_yaw
		else:
			planted[n] = false
		ankle += roll
		if not support_phase and gait_was_support[n] and moving>0.4:
			var previous: Vector3 = to_local(last_gait_world[n]) if is_inside_tree() else last_gait_ankles[n]
			swing_offsets[n] = (previous-ankle).limit_length(0.16)
			swing_offsets[n].y = clampf(swing_offsets[n].y,-0.025,0.035)
		if not support_phase:
			ankle += swing_offsets[n]*(1.0-smoothstep(0.0,0.40,swing))*moving
			ankle.y=maxf(ankle.y,ankle_height+roll.y)
		if gait_settle<1.0 or settle_keep[n]:
			var end:=Vector3(side*(hip_width+0.030),ankle_height,0)
			var start: Vector3=to_local(settle_world[n]) if is_inside_tree() else settle_source[n]
			var travel: float=Vector2(settle_source[n].x-end.x,settle_source[n].z).length()
			# A foot already close to a relaxed stance can stay where it
			# landed. Only a genuinely displaced foot needs a closing step.
			if begin_stop:
				settle_keep[n]=travel<0.095 and settle_source[n].y-ankle_height<0.035
			var delay: float=0.0 if n==settle_first or settle_keep[n] else 0.50
			var q: float=smoothstep(delay,delay+0.50,gait_settle)
			var arc: float=0.0
			if settle_keep[n]:
				var drift: float=start.distance_to(settle_source[n])
				var lock: float=1.0-smoothstep(0.016,0.08,drift)
				end.x=lerpf(end.x,start.x,lock)
				end.z=lerpf(end.z,start.z,lock)
				if lock<=0.0:
					settle_keep[n]=false
			else:
				arc=0.036*smoothstep(0.055,0.22,travel)*(1.0-smoothstep(0.012,0.09,settle_source[n].y-ankle_height))
			ankle=start.lerp(end,q)
			pitch=lerpf(float(settle_pitches[n]),0.0,q)
			foot_yaw=lerp_angle(float(settle_yaws[n]),0.0,q)
			ankle.y=maxf(ankle_height+shoe_roll_offset(pitch,foot_yaw,ankle_height).y,ankle.y)+arc*sin(PI*q)
			planted[n]=false
		elif gait_restart<1.0:
			# A new intent can interrupt either closing step. Blend from
			# that actual placement, without restarting the network phase.
			var start: Vector3=to_local(settle_world[n]) if is_inside_tree() else settle_source[n]
			var q: float=smoothstep(0.0,1.0,gait_restart)
			ankle=start.lerp(ankle,q)
			pitch=lerpf(float(settle_pitches[n]),pitch,q)
			foot_yaw=lerp_angle(float(settle_yaws[n]),foot_yaw,q)
			ankle.y=maxf(ankle_height+shoe_roll_offset(pitch,foot_yaw,ankle_height).y,ankle.y)
		# Keep an airborne foot from snapping across the stance while
		# turning mid-step. Never smooth a loaded foot off its anchor.
		if shuffle>0.0:
			if not support_phase and gait_restart>=1.0 and gait_settle>=1.0 and dt>0.0:
				var previous: Vector3=last_gait_ankles[n]
				var travel:=Vector2(ankle.x-previous.x,ankle.z-previous.z).limit_length(4.6*dt)
				ankle.x=lerpf(ankle.x,previous.x+travel.x,shuffle)
				ankle.z=lerpf(ankle.z,previous.z+travel.y,shuffle)
			ankle.x=side*maxf(0.070*shuffle,ankle.x*side)
		gait_was_support[n] = support_phase
		last_gait_ankles[n] = ankle
		last_gait_world[n] = to_global(ankle) if is_inside_tree() else ankle
		if planted[n]:
			plant_points[n] = last_gait_world[n]
		ankles.append(ankle)
		pitches.append(pitch)
		foot_yaws.append(foot_yaw)
		# Use the actual tilted hip joint when finding the reachable height.
		var socket: Vector3 = pelvis_right*side*hip_width
		var horizontal: float = Vector2(ankle.x-hip.x-socket.x,ankle.z-hip.z-socket.z).length()
		var max_height: float = ankle.y+sqrt(maxf(0.0,leg_reach*leg_reach-horizontal*horizontal))-socket.y
		reach_ceiling=minf(reach_ceiling,max_height)
	# Solve both leg constraints together instead of lowering the pelvis twice.
	var gap: float=maxf(0.0,0.018-absf(hip.y-reach_ceiling))/0.018
	var preferred_height: float=minf(hip.y,reach_ceiling)-gap*gap*0.0045
	if gait_pelvis_height<0.0 or dt<=0.0:
		gait_pelvis_height=preferred_height
	else:
		var response: float=1.0-exp(-dt*(34.0 if preferred_height<gait_pelvis_height else 24.0))
		gait_pelvis_height=minf(lerpf(gait_pelvis_height,preferred_height,response),reach_ceiling)
	hip.y=gait_pelvis_height
	# At very low translational speed, a heading change uses actual
	# alternating pivot steps rather than rotating both planted shoes.
	var pivot: Dictionary = turn_motion.sample(self,dt,maxf(speed,gait_speed),ankles,pitches,foot_yaws,ankle_height,hip_width+0.030)
	if not pivot.is_empty():
		# Pivot owns contacts until it returns both feet to neutral.
		gait_settle=1.0
		gait_restart=1.0
		settle_keep[0]=false
		settle_keep[1]=false
		var support: int=int(pivot.support)
		var weight: float=float(pivot.weight)
		hip.x=lerpf(hip.x,Vector3(ankles[support]).x*0.28,weight)
		hip.y-=0.018*weight
		pelvis_yaw+=float(pivot.lag)*0.58
		pelvis_roll+=(-1.0 if support==0 else 1.0)*0.032*weight
		twist+=float(pivot.lag)*0.92
		pelvis_right=Vector3.RIGHT.rotated(Vector3.UP,pelvis_yaw).rotated(Vector3.BACK,pelvis_roll)
		for n in range(2):
			var side: float=-1.0 if n==0 else 1.0
			var socket: Vector3=pelvis_right*side*hip_width
			var ankle: Vector3=ankles[n]
			var horizontal: float=Vector2(ankle.x-hip.x-socket.x,ankle.z-hip.z-socket.z).length()
			hip.y=minf(hip.y,ankle.y+sqrt(maxf(0.0,leg_reach*leg_reach-horizontal*horizontal))-socket.y-0.003)
			last_gait_ankles[n]=ankle
			last_gait_world[n]=to_global(ankle)
	# Torso counterbalances the pelvis; the neck stabilizes gaze.
	var walk_lean: float=clampf(matched_walk_channel("body",walk_phase,5)+float(style.lean)+0.042*tired,-0.065,0.19)
	var lean: float=lerpf(walk_lean,RunCapture.channel(capture_phase,5)+float(sprint[4]),running)*amount+lerpf(0.065,0.11,running)*braking+0.19*launch-0.075*brake_drive-0.045*backward_weight
	var chest_roll: float=lerpf(-pelvis_roll*0.70,-0.035*RunCapture.channel(capture_phase,1)/0.025,running)-turn_lean+0.035*gait_direction.x*side_weight
	gait_dynamics.configure(muscles)
	var support_load: float=0.5*(float(planted[0])+float(planted[1]))
	var inertial: Vector3=gait_dynamics.gait_response(dt,gait_speed,gait_accel,gait_turn,tired,support_load)
	# Additional inertial sway only above the pelvis; foot targets stay fixed.
	lean+=inertial.x
	chest_roll+=inertial.z
	twist+=inertial.y
	var up: Vector3 = Vector3(sin(chest_roll),cos(lean),-sin(lean)).normalized()
	var shoulder: Vector3 = hip+up*0.475486+Vector3(-hip.x*0.48,0,-0.004*breath)
	up = (shoulder-hip).normalized()
	shoulder = hip+up*0.475486
	var head: Vector3 = shoulder+Vector3(-hip.x*0.36+turn_lean*0.15,0.284,-0.012+0.026*running+0.024*braking+0.003*breath)
	var chest_right: Vector3 = Vector3.RIGHT.rotated(up,twist)
	var chest_back: Vector3 = chest_right.cross(up).normalized()
	chest_right = up.cross(chest_back).normalized()
	for n in range(2):
		var side: float = -1.0 if n==0 else 1.0
		var ankle: Vector3 = ankles[n]
		var thigh: Vector3 = hip+pelvis_right*side*hip_width
		knees.append(thigh.lerp(ankle,0.48)+Vector3(side*lerpf(0.023,0.010,running),0,-0.14-0.12*running))
		var ph: float = phase_angle+float(n)*PI
		# Opposing arm leads each step. Explicit upper/forearm angles
		# produce relaxed walking elbows and bent running elbows.
		# Sprint arms drive from the shoulder: elbow behind the ribs at
		# push-off, opposite hand rises toward the lower chest on recovery.
		var recorded_phase: float = fposmod(ph/TAU,1.0)
		var sprint_arm: float = RunCapture.arm_channel(recorded_phase,n,0)*float(sprint[2])
		var walk_arm: float=matched_walk_channel("arms",walk_phase,n*4)*float(style.arm_amp)*(1.0-0.21*tired)
		var directional_arm_scale: float=1.0-0.34*backward_weight-0.24*side_weight
		var swing_angle: float=(lerpf(walk_arm,sprint_arm,running)*amount+0.16*launch*cos(ph-0.42))*(1.0-0.19*brake_drive)*directional_arm_scale
		var walk_elbow: float=lerpf(0.13,clampf(matched_walk_channel("arms",walk_phase,n*4+1)*(1.0-0.10*tired),0.08,0.74),moving)
		# The arm opposite the stepping leg is forward. Shoulder drives
		# the upper arm; the forearm follows later instead of swinging as
		# a rigid pole. Preserve genuine style differences in both tracks.
		swing_angle=lerpf(swing_angle,0.65*walk_arm+0.23*cos(ph-0.10),walking_weight)
		walk_elbow=lerpf(walk_elbow,0.38+0.115*cos(ph-0.62)+0.31*(walk_elbow-0.35),walking_weight)
		var elbow_flex: float=lerpf(walk_elbow,RunCapture.arm_channel(recorded_phase-0.024,n,1)+float(sprint[3]),running)+0.34*launch*(1.0-running)+0.10*backward_weight+0.05*side_weight
		var walk_flare: float=lerpf(0.18,clampf(matched_walk_channel("arms",walk_phase,n*4+2)+float(style.flare),0.12,0.40),moving)
		var flare: float=lerpf(walk_flare,RunCapture.arm_channel(recorded_phase,n,2)+float(sprint[7]),running)+lerpf(0.10,0.055,running)*float(muscles[2])+0.045*side_weight
		var upper: Vector3 = (-up*cos(swing_angle)+chest_back*sin(swing_angle)+chest_right*side*flare).normalized()
		var walk_lower: float=lerpf(-0.055,matched_walk_channel("arms",walk_phase,n*4+3),moving)
		var lower_lateral: float = lerpf(walk_lower,RunCapture.arm_channel(recorded_phase-0.024,n,3),running)
		var distal_angle:float=swing_angle-elbow_flex+0.069*sin(ph-0.17)*walking_weight
		var lower: Vector3 = (-up*cos(distal_angle)+chest_back*sin(distal_angle)+chest_right*side*lower_lateral).normalized()
		# A small scapular glide accompanies the upper-arm drive.
		var glide: Vector3 = (chest_back*sin(swing_angle)*0.018+up*0.004*cos(ph-0.4))*lerpf(moving*0.35,running,running)
		glide+=walking_weight*(chest_back*0.0075*cos(ph-0.12)+up*0.0035*sin(ph-0.28))
		shoulder_offsets.append(glide)
		var socket: Vector3 = shoulder+chest_right*side*shoulder_width+glide
		var elbow: Vector3 = socket+upper*upper_arm
		var wrist: Vector3 = elbow+lower*forearm
		# Adapt to wide lats/pecs instead of intersecting a muscular chest.
		var torso_growth: float = clampf(maxf(float(muscles[0]),maxf(float(muscles[1]),float(muscles[5]))),0.0,1.6)
		var muscle_clearance: float = smoothstep(0.45,1.60,torso_growth)
		if moving>0.001 or muscle_clearance>0.001:
			var radius: float = 0.030+0.012*maxf(float(muscles[3]),float(muscles[4]))+0.012*muscle_clearance
			# Keep the upper arm outside the enlarged lats even in idle.
			var upper_push: float = 0.0
			for k in range(2,5):
				upper_push=maxf(upper_push,run_arm_clearance(socket.lerp(elbow,float(k)/4.0),shoulder,up,chest_right,chest_back,side,torso_growth,radius))
			upper=(upper+chest_right*side*minf(0.42,upper_push/maxf(upper_arm,0.01))*muscle_clearance).normalized()
			elbow=socket+upper*upper_arm
			wrist=elbow+lower*forearm
			var push: float = 0.0
			for i in range(1,5):
				var t: float = float(i)/4.0
				push = maxf(push,run_arm_clearance(elbow.lerp(wrist,t),shoulder,up,chest_right,chest_back,side,torso_growth,radius))
			push = maxf(push,run_arm_clearance(wrist+lower*hand_length*0.55,shoulder,up,chest_right,chest_back,side,torso_growth,0.040))
			lower = (lower+chest_right*side*minf(0.32,push/maxf(forearm,0.01))*maxf(muscle_clearance,maxf(running,moving*0.85))).normalized()
			wrist = elbow+lower*forearm
		# The relaxed hand follows the forearm, then trails it slightly at
		# each reversal. Bounded flexion avoids the rigid right-angle wrist.
		var wrist_lag: float = -lerpf(0.035,0.075,running)*cos(ph-0.75)*moving
		var axis: Vector3 = (lower.lerp(-up,lerpf(0.20,0.035,running))+chest_back*0.045*sin(ph-0.62)*amount).normalized()
		axis = axis.rotated(chest_right,wrist_lag).normalized()
		var palm: Vector3 = -chest_right*side
		# Small pronation/supination, always with the palm mostly inward.
		palm = palm.rotated(axis,side*running*(0.14+0.12*sin(ph-0.52)))
		hand_palms.append(palm)
		hand_curls.append(lerpf(0.14,0.51+0.055*sin(ph-0.65)+0.045*launch,running))
		hands.append(wrist+axis*hand_length*0.52)
		arm_poles.append(elbow-socket)
		hand_axes.append(axis)
	var gait: Dictionary = {"stride_frame":true,"launch":launch,"brake_drive":brake_drive,"direction":gait_direction,"backward":backward_weight,"strafe":side_weight,"pelvis_yaw":pelvis_yaw,"pelvis_roll":pelvis_roll,"foot_yaws":foot_yaws,"arm_poles":arm_poles,"hand_axes":hand_axes,"hand_palms":hand_palms,"hand_curls":hand_curls,"shoulder_offsets":shoulder_offsets,"arm_roll":running,"curl":lerpf(0.14,0.31,running),"head_yaw":clampf(gait_head_lead-float(pivot.get("lag",0.0))*0.40+idle*idle_gaze(idle_clock,walk_identity),-0.26,0.26),"turn_bank":gait_turn_bank}
	var target: Dictionary = {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"pitch":pitches,"twist":twist,"gait":gait}
	var ex: int = -1
	var contact: float = 0.0
	if not return_source.is_empty():
		return_time += maxf(dt,0.0)
		var blend: float = smoothstep(0.0,1.0,return_time/0.32)
		var blended: Dictionary = blend_targets(return_source,target,blend,-PI if return_mode==6 else 0.0)
		if blend>=1.0:
			return_source.clear()
			return_arm_state.clear()
		else:
			if not return_arm_state.is_empty():
				# Preserve actual hand frames and elbow bend directions through
				# the transition, rather than snapping to gait on its last frame.
				var transition: Dictionary = gait.duplicate()
				transition["return_arm_state"] = return_arm_state
				transition["return_arm_blend"] = blend
				blended["gait"] = transition
			target = blended
			ex = return_mode
			contact = 1.0-blend
	draw_targets(target,muscles,ex,return_grip,contact)
	show_weights(-1,0,hip,Vector3.ZERO,false)

func blend_targets(from: Dictionary, to: Dictionary, weight: float, turn: float = 0.0) -> Dictionary:
	if from.is_empty():
		return to
	var out: Dictionary = {}
	for key in ["hip","shoulder","head"]:
		out[key] = Vector3(from[key]).lerp(Vector3(to[key]),weight)
	for key in ["knees","ankles","hands"]:
		var left: Vector3 = Vector3(from[key][0]).lerp(Vector3(to[key][0]),weight)
		var right: Vector3 = Vector3(from[key][1]).lerp(Vector3(to[key][1]),weight)
		if absf(turn)>0.001:
			var axis: Vector3 = (Vector3(out["shoulder"])-Vector3(out["hip"])).normalized()
			if axis.length_squared()>0.001:
				var center: Vector3 = (left+right)*0.5
				var start_offset: Vector3 = (Vector3(from[key][1])-Vector3(from[key][0]))*0.5
				var end_offset: Vector3 = (Vector3(to[key][1])-Vector3(to[key][0]))*0.5
				var offset: Vector3 = start_offset.rotated(axis,turn*weight).lerp(end_offset.rotated(axis,-turn*(1.0-weight)),weight)
				left = center-offset
				right = center+offset
		out[key] = [left,right]
	out["pitch"] = [lerpf(float(from["pitch"][0]),float(to["pitch"][0]),weight),lerpf(float(from["pitch"][1]),float(to["pitch"][1]),weight)]
	out["twist"] = lerpf(float(from["twist"]),float(to["twist"]),weight)
	return out

func bench_mount_targets(from: Dictionary,to: Dictionary,progress: float,style: int,turn: float=0.0) -> Dictionary:
	# Four deliberately different, reversible bench entries. The path is also
	# played backwards on exit, so hands and feet return to their exact targets.
	var p:=clampf(progress,0.0,1.0)
	if p<=0.00001:
		return from
	if p>=0.99999:
		return to
	var id: int=posmod(style,4)
	var mid_fraction: float=0.42
	var split: float=0.52
	match id:
		1:
			mid_fraction=0.46
			split=0.58
		2:
			mid_fraction=0.38
			split=0.43
		3:
			mid_fraction=0.52
			split=0.55
	var mid: Dictionary=blend_targets(from,to,mid_fraction)
	var knees: Array=mid["knees"].duplicate()
	var ankles: Array=mid["ankles"].duplicate()
	var hands: Array=mid["hands"].duplicate()
	match id:
		0:
			# Sit at the edge, reach for the bar, then lower the back and legs.
			mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.36)+Vector3(0,0.035,0.025)
			mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.46)+Vector3(0,0.018,0.012)
			mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.50)+Vector3(0,0.025,0.012)
			for side in range(2):
				knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.34)+Vector3(0,-0.045,0.045)
				ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.22)+Vector3(0,0,0.030)
				hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.84)
		1:
			# Turn side-on, set one hand, then pivot the shoulders onto the pad.
			mid["hip"]=Vector3(mid["hip"])+Vector3(-0.075,0.020,0.035)
			mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.56)+Vector3(-0.035,0.045,0.025)
			mid["head"]=Vector3(mid["head"])+Vector3(-0.035,0.052,0.025)
			mid["twist"]=float(mid["twist"])+0.12
			knees[0]=Vector3(knees[0])+Vector3(-0.045,-0.060,0.050)
			knees[1]=Vector3(knees[1])+Vector3(0.025,-0.012,-0.030)
			ankles[0]=Vector3(ankles[0])+Vector3(-0.035,0,0.055)
			ankles[1]=Vector3(ankles[1])+Vector3(0.018,0,-0.025)
			hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.94)
			hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.62)
		2:
			# Reach and slide under the bar; the shoulders arrive before the hips.
			mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.30)
			mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.72)
			mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.77)
			for side in range(2):
				knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.20)
				ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.12)
				hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.97)
			mid["pitch"]=[0.055,0.055]
		3:
			# Sit first, draw the feet back, then roll the torso onto the bench.
			mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.64)
			mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.26)
			mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.23)
			for side in range(2):
				knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.72)
				ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.38)
				hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.56)
			mid["pitch"]=[0.025,0.025]
	# The anatomical bench pose swaps left/right in world space. Author
	# the midpoint in the same rotating frame as both transition segments,
	# rather than letting opposite offsets cancel in the linear waypoint.
	if absf(turn)>0.001:
		var axis: Vector3=(Vector3(mid["shoulder"])-Vector3(mid["hip"])).normalized()
		if axis.length_squared()>0.001:
			var knee_mix: float=[0.34,mid_fraction,0.20,0.72][id]
			var ankle_mix: float=[0.22,mid_fraction,0.12,0.38][id]
			var hand_mix: Vector2=[Vector2(0.84,0.84),Vector2(0.94,0.62),Vector2(0.97,0.97),Vector2(0.56,0.56)][id]
			var angle: float=turn*mid_fraction
			knees=bench_turn_pair(from["knees"],to["knees"],knees,Vector2(knee_mix,knee_mix),axis,angle,turn)
			ankles=bench_turn_pair(from["ankles"],to["ankles"],ankles,Vector2(ankle_mix,ankle_mix),axis,angle,turn)
			hands=bench_turn_pair(from["hands"],to["hands"],hands,hand_mix,axis,angle,turn)
	mid["knees"]=knees
	mid["ankles"]=ankles
	mid["hands"]=hands
	if p<=split:
		return blend_targets(from,mid,smoothstep(0.0,split,p),turn*mid_fraction)
	return blend_targets(mid,to,smoothstep(split,1.0,p),turn*(1.0-mid_fraction))

func bench_turn_pair(from: Array,to: Array,authored: Array,weights: Vector2,axis: Vector3,angle: float,turn: float) -> Array:
	# Correct only the paired offset. Keep the authored centre, asymmetric
	# reach and stance adjustments, and all endpoint contacts unchanged.
	var start: Vector3=(Vector3(from[1])-Vector3(from[0]))*0.5
	var finish: Vector3=(Vector3(to[1])-Vector3(to[0]))*0.5
	var start_delta: Vector3=start.rotated(axis,angle)-start
	var finish_delta: Vector3=finish.rotated(axis,angle-turn)-finish
	var correction: Vector3=(start_delta.lerp(finish_delta,weights.x)+start_delta.lerp(finish_delta,weights.y))*0.5
	return [Vector3(authored[0])-correction,Vector3(authored[1])+correction]

func bar_mount_targets(from: Dictionary,to: Dictionary,progress: float,style: int,exercise: int) -> Dictionary:
	# Quick three-beat mount: reach, transfer body weight, settle into support.
	# Reversing progress produces a controlled release instead of a pose snap.
	var p:=clampf(progress,0.0,1.0)
	if p<=0.00001:
		return from
	if p>=0.99999:
		return to
	var id: int=posmod(style,4)
	var split_values: Array[float]=[0.48,0.54,0.43,0.57]
	var fraction_values: Array[float]=[0.42,0.40,0.58,0.46]
	var split: float=split_values[id]
	var mid_fraction: float=fraction_values[id]
	var mid: Dictionary=blend_targets(from,to,mid_fraction)
	var knees: Array=mid["knees"].duplicate()
	var ankles: Array=mid["ankles"].duplicate()
	var hands: Array=mid["hands"].duplicate()
	if exercise==5:
		match id:
			0:
				# Set both hands on the rails before pushing the torso upward.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.34)+Vector3(0,0.025,0.025)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.57)+Vector3(0,0.025,-0.015)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.62)
				for side in range(2):
					hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.94)
					knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.30)+Vector3(0,-0.055,0.04)
					ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.22)+Vector3(0,0,0.025)
			1:
				# One hand takes the rail first; the hips turn in after it.
				mid["hip"]=Vector3(mid["hip"])+Vector3(-0.060,0.025,0.045)
				mid["shoulder"]=Vector3(mid["shoulder"])+Vector3(-0.030,0.055,0.025)
				mid["head"]=Vector3(mid["head"])+Vector3(-0.030,0.055,0.020)
				mid["twist"]=float(mid["twist"])+0.11
				hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.96)
				hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.62)
				knees[0]=Vector3(knees[0])+Vector3(-0.035,-0.055,0.05)
				knees[1]=Vector3(knees[1])+Vector3(0.02,-0.015,-0.025)
				ankles[0]=Vector3(ankles[0])+Vector3(-0.025,0,0.045)
				ankles[1]=Vector3(ankles[1])+Vector3(0.015,0,-0.02)
			2:
				# A compact hop: both rails are caught, knees tuck, then lock out.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.60)+Vector3(0,0.065,0.015)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.80)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.82)
				for side in range(2):
					hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.99)
					knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.50)+Vector3(0,0.075,0.045)
					ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.42)+Vector3(0,0.11,0.04)
				mid["pitch"]=[0.07,0.07]
			3:
				# Step in, lean over the rails, then bring the trailing leg through.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.46)+Vector3(0,0.02,0.065)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.69)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.74)
				mid["twist"]=float(mid["twist"])-0.10
				hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.72)
				hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.96)
				knees[0]=Vector3(from["knees"][0]).lerp(Vector3(to["knees"][0]),0.36)
				knees[1]=Vector3(from["knees"][1]).lerp(Vector3(to["knees"][1]),0.22)
				ankles[0]=Vector3(from["ankles"][0]).lerp(Vector3(to["ankles"][0]),0.28)
				ankles[1]=Vector3(from["ankles"][1]).lerp(Vector3(to["ankles"][1]),0.14)
	else:
		match id:
			0:
				# Reach overhead first while the feet remain under the hips.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.30)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.54)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.63)
				for side in range(2):
					hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.94)
					knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.18)
					ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.10)
			1:
				# Turn slightly and take the bar with one hand before the other.
				mid["hip"]=Vector3(mid["hip"])+Vector3(-0.060,0.015,0.035)
				mid["shoulder"]=Vector3(mid["shoulder"])+Vector3(-0.025,0.040,0.020)
				mid["head"]=Vector3(mid["head"])+Vector3(-0.025,0.045,0.015)
				mid["twist"]=float(mid["twist"])+0.12
				hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.96)
				hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.60)
				knees[0]=Vector3(knees[0])+Vector3(-0.025,-0.035,0.035)
				knees[1]=Vector3(knees[1])+Vector3(0.015,-0.01,-0.02)
				ankles[0]=Vector3(ankles[0])+Vector3(-0.02,0,0.035)
			2:
				# Small spring from the floor with the knees tucked under the bar.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.60)+Vector3(0,0.085,0.02)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.82)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.84)
				for side in range(2):
					hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.99)
					knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.48)+Vector3(0,0.10,0.045)
					ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.40)+Vector3(0,0.15,0.04)
				mid["pitch"]=[0.08,0.08]
			3:
				# Step under the bar, reach across, then swing the legs into line.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.35)+Vector3(0,0.02,0.075)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.64)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.72)
				mid["twist"]=float(mid["twist"])-0.12
				hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.68)
				hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.96)
				knees[0]=Vector3(from["knees"][0]).lerp(Vector3(to["knees"][0]),0.34)
				knees[1]=Vector3(from["knees"][1]).lerp(Vector3(to["knees"][1]),0.18)
				ankles[0]=Vector3(from["ankles"][0]).lerp(Vector3(to["ankles"][0]),0.25)
				ankles[1]=Vector3(from["ankles"][1]).lerp(Vector3(to["ankles"][1]),0.12)
	mid["knees"]=knees
	mid["ankles"]=ankles
	mid["hands"]=hands
	if p<=split:
		return blend_targets(from,mid,smoothstep(0.0,split,p))
	return blend_targets(mid,to,smoothstep(split,1.0,p))

func draw_targets(target: Dictionary, muscles: Array, ex: int, grip: int, contact: float) -> void:
	draw_body(target["hip"],target["shoulder"],target["head"],target["knees"],target["ankles"],target["hands"],muscles,ex,grip,contact,target["pitch"],target["twist"],target.get("gait",{}))

func standing_targets() -> Dictionary:
	return {"hip":Vector3(0,0.938,0),"shoulder":Vector3(0,1.413,0),"head":Vector3(0,1.697,-0.012),"knees":[Vector3(-0.112,0.51,-0.09),Vector3(0.112,0.51,-0.09)],"ankles":[Vector3(-0.115,0.085,0),Vector3(0.115,0.085,0)],"hands":[Vector3(-0.25,0.873,0),Vector3(0.25,0.873,0)],"pitch":[0.0,0.0],"twist":0.0}

# Derive locked-arm hold height from real arm reach and wrist reference.
func hold_shoulder_y(hand_width: float, shoulder_z: float, muscles: Array) -> float:
	var width: float = 0.192
	var reach: float = 0.526
	var palm_length: float = 0.153
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		width = absf(anatomical_model.rest_a[2].x)
		reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)
		palm_length = anatomical_model.bone_length(4)
	var direction: Vector3 = Vector3(0,0.86,-0.51).normalized()
	var normal: Vector3 = Vector3(0,direction.z,-direction.y)
	var wrist: Vector3 = Vector3(hand_width,2.65,0)-direction*palm_length*0.52-normal*0.034
	return wrist.y-sqrt(maxf(0.0,pow(reach-0.002,2.0)-pow(wrist.x-width,2.0)-pow(wrist.z-shoulder_z,2.0)))

# Solve a symmetric shoulder height at a desired wrist-to-shoulder distance.
# Use the same hand direction and palm reference as BodyModel.
func exercise_shoulder_y(ex: int, grip: int, hand: Vector3, width: float, z: float, extension: float, above: bool, muscles: Array) -> float:
	var shoulder_width: float = 0.192
	var reach: float = 0.526
	var palm_length: float = 0.153
	var direction: Vector3 = Vector3(0,0.86,0.51 if grip==2 else -0.51).normalized()
	var normal: Vector3 = Vector3(0,direction.z,-direction.y)
	if grip==2:
		normal = -normal
	var radius: float = 0.034
	if ex==5:
		direction = Vector3(0,-0.60,-0.80).normalized()
		normal = (Vector3.DOWN-direction*Vector3.DOWN.dot(direction)).normalized()
		radius = 0.035
	elif ex==6:
		direction = Vector3(0,0.90,-0.43).normalized()
		normal = Vector3(0,0.45,0.89)
		normal = (normal-direction*normal.dot(direction)).normalized()
		radius = 0.014
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		shoulder_width = absf(anatomical_model.rest_a[2].x)
		reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)
		palm_length = anatomical_model.bone_length(4)
	var wrist: Vector3 = hand+Vector3(width,0,0)-direction*palm_length*0.52-normal*radius
	var vertical: float = sqrt(maxf(0.0,pow(reach*extension,2.0)-pow(width-shoulder_width,2.0)-pow(wrist.z-z,2.0)))
	return wrist.y+vertical*(1.0 if above else -1.0)

func hold_leg_lengths(muscles: Array) -> Vector2:
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		return Vector2(anatomical_model.bone_length(5),anatomical_model.bone_length(6))
	return Vector2(0.437,0.445)

# Use the same wrist frame as the skinned hand solver at the two
# muscle-up endpoints, so hang and support are both straight-arm poses.
func muscle_up_endpoint_y(width: float, z: float, above: bool, one_arm: bool, muscles: Array) -> float:
	var shoulder_width: float = 0.192
	var reach: float = 0.526
	var palm: float = 0.153
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		shoulder_width = absf(anatomical_model.rest_a[2].x)
		reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)
		palm = anatomical_model.bone_length(4)
	var angle: float = PI-0.30 if above else 0.36
	var direction := Vector3(0,cos(angle),-sin(angle))
	var normal := Vector3(0,direction.z,-direction.y)
	var wrist: Vector3 = Vector3(width,2.65,0)-direction*palm*0.52-normal*0.034
	var dx: float = 0.0 if one_arm else width-shoulder_width
	var vertical: float = sqrt(maxf(0.0,pow(reach-0.002,2.0)-dx*dx-pow(wrist.z-z,2.0)))
	return wrist.y+vertical*(1.0 if above else -1.0)

# Clamped cubic spline through hang, high pull, turnover and lockout.
# The shared slopes match both speed and acceleration at the two joins;
# only the endpoints stop. Progress still comes from the rep controller.
static func _muscle_up_rise(p: float, pull_end: float, turn_end: float, bottom: float, top: float) -> float:
	const HIGH_PULL := 2.55
	const TURNOVER := 2.85
	# Phase widths a/b/c. Solve the two interior tangent equations
	# together, then use the corresponding cubic Bezier handles.
	var a:=pull_end
	var b:=turn_end-pull_end
	var c:=1.0-turn_end
	var rise: float=(TURNOVER-HIGH_PULL)/b
	var u: float=3.0*(b*(HIGH_PULL-bottom)/a+a*rise)
	var v: float=3.0*(c*rise+b*(top-TURNOVER)/c)
	var divisor: float=4.0*(a+b)*(b+c)-a*c
	var first: float=(2.0*(b+c)*u-a*v)/divisor
	var second: float=(2.0*(a+b)*v-c*u)/divisor
	if p<pull_end:
		return bezier_interpolate(bottom,bottom,HIGH_PULL-first*a/3.0,HIGH_PULL,p/a)
	if p<turn_end:
		return bezier_interpolate(HIGH_PULL,HIGH_PULL+first*b/3.0,TURNOVER-second*b/3.0,TURNOVER,(p-pull_end)/b)
	return bezier_interpolate(TURNOVER,TURNOVER+second*c/3.0,top,top,(p-turn_end)/c)

func pose(exercise: int, height: float, sway: float, form: float, mass: float, muscles: Array, grip: int = 0, failed: bool = false, mount: float = 1.0, visual_dt: float = 0.0, visual_kind: int = -1, strength_ratio: float = 1.65) -> void:
	if exercise>=SpecialMotion.SCOTT and exercise<=SpecialMotion.LAST_RING:
		pose_special(exercise,height,sway,form,mass,muscles,mount,visual_dt,strength_ratio,failed)
		return
	if exercise==Balance.SQUAT:
		pose_squat(height,mass,muscles,mount,visual_dt,strength_ratio,failed)
		return
	exercise_motion.strength_ratio=ExerciseMotion.clean_ratio(strength_ratio)
	if is_instance_valid(anatomical_model):
		anatomical_model.contraction_dt=visual_dt if visual_dt>0.0 else 1.0/60.0
		anatomical_model.external_load=clampf(mass/100.0+0.35,0.0,1.0)
	var p := clampf(height, 0, 1)
	mount = clampf(mount,0.0,1.0)
	var kind: int=exercise if visual_kind<0 else visual_kind
	var changed: bool = motion_mode!=exercise or last_grip!=grip or last_visual_kind!=kind
	if changed:
		exercise_dynamics.reset()
		exercise_motion.reset(kind,p)
	exercise_motion.step(kind,p,visual_dt,form,sway,mass,mount,failed)
	last_visual_kind=kind
	if changed:
		pose_clock = 0.0
		if motion_mode!=exercise:
			mount_source = last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
		# Live changes between exercises/grips release the old hold, move
		# through an intermediate pose, then engage the new grip. Do not
		# delay the gameplay channels or interfere with a trick catch.
		if visual_dt>0.0 and mount>=0.999 and last_mount>=0.999 and motion_mode>=0 and motion_mode!=7 and not last_pose.is_empty():
			switch_source = last_pose.duplicate(true)
			switch_ex = motion_mode
			switch_grip = last_grip
			switch_time = 0.0
		else:
			switch_source.clear()
	elif mount < last_mount and last_mount >= 1.0:
		mount_source = standing_targets()
		switch_source.clear()
	pose_clock = fposmod(pose_clock+clampf(visual_dt,0.0,0.10),60.0)
	gait_history = false
	motion_mode = exercise
	last_grip = grip
	last_mount = mount
	return_source.clear()
	gait_speed = 0.0
	planted = [false,false]
	var hip := Vector3(0, 1.59 + smoothstep(0.0, 1.0, p) * 0.45 + (0.10 * (1.0 - p) if grip == 1 else 0.0), 0.14 + sin(p * PI) * 0.10 + sway * 0.065)
	var shoulder := hip + Vector3(0, 0.52, -0.04 - sin(p * PI) * 0.08)
	var knee := hip + Vector3(0, -0.43, 0.06)
	var ankle := knee + Vector3(0, -0.42, 0.02)
	var head := shoulder + Vector3(0, 0.22, 0)
	var hand := Vector3(0, 2.65, 0)
	var hand_width := float([0.31, 0.50, 0.23][grip])
	var pose_twist: float = 0.0
	var leg_axis := Vector3.DOWN
	var breath: float = sin(pose_clock*TAU/3.8) if visual_dt>0.0 and mount>=0.999 else 0.0
	var strain_wave: float = sin(pose_clock*TAU*3.1)*clampf((0.95-form)*2.6,0.0,1.0) if visual_dt>0.0 and mount>=0.999 else 0.0
	if exercise == 0:
		# Reach-based dead hang: wide grip raises the shoulder slightly;
		# at the top the torso leans back so the chin clears the bar.
		var q: float = smoothstep(0.0,1.0,p)
		var strain: float = clampf(absf(sway),0.0,1.0)
		var extra_pull:=clampf(height-1.0,0.0,0.28) if kind==0 else 0.0
		var shoulder_z: float = lerpf(0.10,0.22,q)+0.022*strain*sin(p*PI)-0.16*extra_pull
		var bottom_y: float = exercise_shoulder_y(0,grip,hand,hand_width,shoulder_z,0.994,false,muscles)
		var top_y: float = (2.53 if grip!=1 else 2.50)+0.52*extra_pull
		shoulder = Vector3(0,lerpf(bottom_y,top_y,q),shoulder_z)
		var lean: float = lerpf(0.025,0.18,q)+strain*0.055*sin(p*PI)+0.014*breath*(1.0-q)
		var torso_axis := Vector3(0,cos(lean),sin(lean))
		hip = shoulder-torso_axis*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		var thigh_angle: float = lerpf(0.015,0.12,q)+strain*0.12*sin(p*PI)
		var shin_angle: float = lerpf(0.10,0.24,q)+strain*0.16*sin(p*PI)
		knee = hip+Vector3(0,-cos(thigh_angle),-sin(thigh_angle))*links.x
		ankle = knee+Vector3(0,-cos(shin_angle),sin(shin_angle))*links.y
		head = shoulder+Vector3(0,0.275,-0.045-0.045*q)
	elif exercise == 1:
		# Fixed floor contact and nearly straight shoulder-to-ankle chain.
		ankle = Vector3(0,0.10,1.54)
		var shoulder_y: float = 0.23+p*0.34
		shoulder = Vector3(0,shoulder_y,ankle.z-sqrt(1.35*1.35-pow(shoulder_y-ankle.y,2.0)))
		hip = shoulder+(ankle-shoulder).normalized()*0.475486
		knee = hip.lerp(ankle,0.50)+Vector3(0,-0.01,0)
		head = shoulder + Vector3(0, 0.09, -0.22)
		hand = Vector3(0, 0.052, 0.16)
		hand_width = 0.27
	elif exercise in Balance.MUSCLE_UPS:
		# Distinct wind-up, high pull, turnover, and straight-arm support.
		# The palms remain on the crossbar throughout the transition.
		hand_width = 0.32
		var one_arm: bool = exercise==19
		var lead_style: bool = exercise==17
		var kip: bool = exercise==18
		var pull_end: float = 0.44 if lead_style else (0.50 if one_arm else 0.48)
		var turn_end: float = 0.72 if lead_style else (0.75 if one_arm else 0.70)
		var pull: float=smoothstep(0.0,pull_end-0.035,p)
		var turn: float=smoothstep(pull_end-0.08,turn_end+0.065,p)
		var press: float=smoothstep(turn_end-0.065,1.0,p)
		var bottom_z: float = 0.11
		var top_z: float = 0.115
		var bottom_y: float = muscle_up_endpoint_y(hand_width,bottom_z,false,one_arm,muscles)
		var top_y: float = muscle_up_endpoint_y(hand_width,top_z,true,one_arm,muscles)
		var shoulder_y: float=_muscle_up_rise(p,pull_end,turn_end,bottom_y,top_y)
		# Keep the torso behind the bar until the chest has cleared it.
		# Approaching too early wedges the wrist against the shoulder and
		# can flip the elbow, especially on the one-arm variation.
		var build: float=clampf(maxf(float(muscles[0]),float(muscles[1])),0.0,Balance.MAX_GROWTH)
		var depth: float=lerpf(ARM_TORSO_SLIM[5].y,ARM_TORSO_MID[5].y,build*2.0)
		if build>0.5:
			depth=lerpf(ARM_TORSO_MID[5].y,ARM_TORSO_FULL[5].y,build*2.0-1.0)
		var clearance: float=maxf(0.245,depth*pow(stature_scale,-1.5)+0.034/stature_scale+0.052)
		var pass_height: float=2.62+0.05*smoothstep(0.45,1.35,build)
		var approach: float=smoothstep(pass_height,pass_height+0.44,shoulder_y)
		var shoulder_z: float=lerpf(lerpf(bottom_z,clearance,pull),top_z,approach)
		var shoulder_width: float = 0.192
		if is_instance_valid(anatomical_model) and anatomical_model.loaded:
			shoulder_width = absf(anatomical_model.rest_a[2].x)
		var center_x: float = hand_width-shoulder_width if one_arm else 0.0
		var lead: float = smoothstep(0.18,0.51,p)*(1.0-smoothstep(0.60,0.94,p)) if lead_style else 0.0
		var one_roll: float = sin(p*PI)*0.10 if one_arm else 0.0
		shoulder = Vector3(center_x-0.028*lead,shoulder_y,shoulder_z)
		# Right shoulder leads over the bar, with the pelvis counterbalancing.
		# The bar passes the upper thigh in support; leave clearance
		# for leg growth and the fixed world radius on shorter frames.
		var lower_build: float=maxf(build,float(muscles[5]))
		if is_instance_valid(anatomical_model) and anatomical_model.last_leg_shape.size()==4:
			# Explicit physiques can develop the quads independently of core.
			lower_build=maxf(lower_build,float(anatomical_model.last_leg_shape[1]))
		var support_lean: float=clampf(0.12+0.115*lower_build+0.50*(1.0-stature_scale),0.10,0.35)
		var lean: float=lerpf(lerpf(0.04,0.31,turn)-0.10*pull*(1.0-turn),support_lean,press)
		var kick: float = 0.0
		var knee_flex: float = 0.12+0.13*sin(p*PI)
		if kip:
			# Wind-up at p=0 comes from the existing sway signal, followed
			# by a forward knee drive and a trailing heel snap.
			kick = 0.95*sin(PI*clampf(p/0.75,0.0,1.0))+clampf(sway,-1.0,1.0)*0.85*(1.0-p)
			knee_flex += 0.42*sin(PI*clampf(p/0.8,0.0,1.0))
		elif one_arm:
			kick = 0.12*sin(p*PI)
			knee_flex += 0.12*sin(p*PI)
		else:
			# Blend three techniques, not unlock tiers. Only the free chain
			# moves: no change to shoulder path, grip, rep timing or effort.
			# The manual kip and one-arm balance above retain their controls.
			var tuck: float=1.0-smoothstep(44.0,60.0,visual_muscle_power)
			var strict: float=smoothstep(60.0,84.0,visual_muscle_power)
			var mixed: float=1.0-tuck-strict
			var amplitude: float=1.00*tuck+0.56*mixed+0.17*strict
			var start: float=0.055*tuck+0.11*mixed+0.18*strict
			# The knee comes up first; the shins catch up as the hips
			# open, then heels trail through the turnover. On the way down
			# recover a quiet hang rather than replaying the launch in reverse.
			var lift: float=smoothstep(start,0.44,p)*(1.0-smoothstep(0.45,0.73,p))
			var fold: float=smoothstep(start+0.06,0.49,p)*(1.0-smoothstep(0.51,0.86,p))
			var trail: float=smoothstep(0.53,0.74,p)*(1.0-smoothstep(0.74,0.98,p))
			var drive: float=amplitude*(1.0-0.80*exercise_motion.capture_descent)
			kick=drive*(lift-0.23*trail)
			knee_flex=0.12+drive*(1.04*fold+0.12*trail)
			if mass>0.0:
				# A loaded dip belt hangs in front of the thighs. Fold
				# the heels back rather than driving through the plates.
				kick=-drive*(0.08*lift+0.15*trail)
				knee_flex=0.12+drive*(0.68*fold+0.21*trail)
				# Keep the belt and its chain behind the rail in support.
				lean=lerpf(lean,0.42,smoothstep(0.68,0.95,p))
			# Coil under the pull, then counterbalance behind the rail.
			var coil: float=smoothstep(start,0.34,p)*(1.0-smoothstep(0.34,0.52,p))
			lean+=drive*(0.075*trail-0.12*coil)
		var torso: Vector3 = Vector3(-0.15*lead-one_roll,cos(lean),-sin(lean)).normalized()
		hip = shoulder-torso*0.475486
		head = shoulder+Vector3(-0.025*lead,0.272,-0.065-0.04*turn*(1.0-press))
		pose_twist = -0.14*lead-0.10*one_roll
		var links: Vector2 = hold_leg_lengths(muscles)
		var thigh := Vector3(0,-cos(kick),-sin(kick))
		var shin := Vector3(0,-cos(kick-knee_flex),-sin(kick-knee_flex))
		knee = hip+thigh*links.x
		ankle = knee+shin*links.y
	elif exercise == 3 or exercise in Balance.FRONT_VARIANTS:
		var quality: float = clampf(form,0.0,1.0)
		var lift: float = smoothstep(0.0,1.0,p)
		# The tucked variations fold the legs first, then lift the torso.
		if exercise in [10,11,12]:
			lift = smoothstep(0.12,1.0,p)
		var angle: float = lift*PI*0.5*quality+lift*(0.010*breath+0.009*strain_wave)
		var axis := Vector3(0,-cos(angle),-sin(angle))
		leg_axis = axis
		var shoulder_z: float = 0.09+0.006*breath*lift+0.003*strain_wave*lift if exercise==3 else lerpf(0.10,0.17,lift)
		shoulder = Vector3(0,hold_shoulder_y(hand_width,shoulder_z,muscles),shoulder_z)
		var torso_axis: Vector3 = Vector3(0,-1.0,0.07).normalized() if exercise==3 else axis
		hip = shoulder+torso_axis*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		var knee_bend: float = 0.002+0.055*p*(1.0-quality)
		knee = hip+axis*links.x+Vector3(0,0.0,-0.012)
		ankle = hip+axis*(links.x+links.y-knee_bend)
		head = shoulder-torso_axis*0.275
		# Neutral neck at the horizontal position, without looking down
		# the entire length of the body.
		if exercise!=3:
			head += Vector3(0,0.030*lift,0)
	elif exercise==20:
		# Sideways lever on the existing left upright. The left arm pulls
		# above the shoulder and the right arm pushes below it; no crossed arms.
		var q: float = smoothstep(0.0,1.0,p)
		var angle: float = q*PI*0.5*clampf(form,0.0,1.0)+q*(0.009*breath+0.008*strain_wave)
		var axis := Vector3(0,-cos(angle),sin(angle))
		pose_twist = PI*0.5
		var up: Vector3 = -axis
		var right: Vector3 = Vector3.RIGHT.rotated(up,pose_twist)
		var reach: float = 0.524
		var width: float = 0.192
		var palm: float = 0.153
		if is_instance_valid(anatomical_model) and anatomical_model.loaded:
			anatomical_model.update_growth(muscles)
			reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)-0.002
			width = absf(anatomical_model.rest_a[2].x)
			palm = anatomical_model.bone_length(4)
		var center_y: float = 1.60
		var max_z: float = 1.0
		for side in [-1,1]:
			var sign_x: float = float(side)
			var direction := Vector3(0,-sign_x*0.65,-0.76).normalized()
			var normal: Vector3 = (Vector3.FORWARD-direction*Vector3.FORWARD.dot(direction)).normalized()
			var wrist: Vector3 = Vector3(-1.22,center_y-sign_x*0.35,0)-direction*palm*0.52-normal*0.075
			var socket: Vector3 = right*sign_x*width
			var dy: float = wrist.y-center_y-socket.y
			var dz: float = sqrt(maxf(0.0,reach*reach-dy*dy))
			max_z = minf(max_z,wrist.z-socket.z+dz)
		shoulder = Vector3(-1.22,center_y,lerpf(minf(0.30,max_z),max_z,q))
		hip = shoulder+axis*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		knee = hip+axis*links.x
		ankle = hip+axis*(links.x+links.y-0.003)
		head = shoulder-axis*0.275
	elif exercise==21:
		# Enter the horizontal position with form, then pull without
		# changing the hip/leg line or the fixed crossbar grip.
		var q: float = smoothstep(0.0,1.0,p)
		var angle: float = smoothstep(0.0,1.0,clampf(form,0.0,1.0))*PI*0.5+0.006*breath*clampf(form,0.0,1.0)
		var axis := Vector3(0,-cos(angle),-sin(angle))
		var z: float = lerpf(0.14,0.22,q)
		var low: float = hold_shoulder_y(hand_width,z,muscles)
		shoulder = Vector3(0,lerpf(low,2.50,q),z)
		hip = shoulder+axis*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		knee = hip+axis*links.x
		ankle = hip+axis*(links.x+links.y-0.003)
		head = shoulder-axis*0.275+Vector3(0,0.035*sin(angle),0)
	elif exercise in Balance.FLOOR_STATICS:
		# Start with planted palms; transition from a supported crouch/pike
		# into a real locked-arm balance. The shoulders stay within IK reach.
		hand = Vector3(0,0.052,0)
		hand_width = 0.25
		var reach: float = 0.526
		var width: float = 0.192
		var palm: float = 0.153
		if is_instance_valid(anatomical_model) and anatomical_model.loaded:
			anatomical_model.update_growth(muscles)
			reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)-0.002
			width = absf(anatomical_model.rest_a[2].x)
			palm = anatomical_model.bone_length(4)
		var q: float = smoothstep(0.0,1.0,p)
		var quality: float = clampf(form,0.0,1.0)
		var wrist: Vector3 = hand-Vector3(0,-0.26,-0.97).normalized()*palm*0.52
		var shoulder_z: float = lerpf(-0.07,-0.19,q)
		var angle: float = lerpf(-0.36,0.0,q)-(1.0-quality)*0.28*q
		if exercise==16:
			shoulder_z = lerpf(-0.07,wrist.z,q)
			angle = lerpf(0.20,PI*0.5,smoothstep(0.0,0.76,p))-(1.0-quality)*0.30*q
		# Tiny balance corrections pivot the body around fixed palms.
		angle += q*(0.008*breath+0.008*strain_wave)
		if exercise==16:
			angle += q*0.008*breath
		shoulder_z += q*(0.003*breath+0.002*strain_wave)
		if exercise==16:
			shoulder_z += q*0.007*breath
		var sy: float = wrist.y+sqrt(maxf(0.0,reach*reach-pow(hand_width-width,2.0)-pow(shoulder_z-wrist.z,2.0)))
		shoulder = Vector3(0,sy,shoulder_z)
		var axis := Vector3(0,sin(angle),cos(angle))
		leg_axis = axis
		hip = shoulder+axis*0.475486
		head = shoulder-axis*0.275
		if exercise==16:
			head = shoulder+(-axis*0.245+Vector3(0,0,-0.10*q)).normalized()*0.275
		else:
			head += Vector3(0,0.065*q,0)
		var links: Vector2 = hold_leg_lengths(muscles)
		knee = hip+axis*links.x
		ankle = hip+axis*(links.x+links.y-0.003)
	elif exercise == 5:
		# Hands stay on the actual 1.20m rails; shoulder leads the descent.
		var q: float = smoothstep(0.0,1.0,p)
		hand = Vector3(0,1.20,0)
		hand_width = 0.35/stature_scale
		var shoulder_z: float = lerpf(-0.19,-0.015,q)
		var top_y: float = exercise_shoulder_y(5,grip,hand,hand_width,shoulder_z,0.994,true,muscles)
		shoulder = Vector3(0,lerpf(1.40,top_y,q),shoulder_z)
		var tilt: float = lerpf(0.34,0.055,q)+clampf(absf(sway),0.0,1.0)*0.035
		hip = shoulder-Vector3(0,cos(tilt),-sin(tilt))*0.475486
		var links: Vector2 = hold_leg_lengths(muscles)
		var thigh_angle: float = lerpf(0.08,0.02,q)
		knee = hip+Vector3(0,-cos(thigh_angle),-sin(thigh_angle))*links.x
		ankle = knee+Vector3(0,-0.72,0.694)*links.y
		head = shoulder+Vector3(0,0.275,-0.045)
	elif exercise == 6:
		# Pad top is 0.52m. Keep pelvis and shoulder fixed, with feet on
		# the floor, and move only the bar along a chest-to-shoulder path.
		var q: float = smoothstep(0.0,1.0,p)
		var chest: float = clampf(float(muscles[1]),0.0,1.0)
		var back_growth: float = clampf(float(muscles[0]),0.0,1.0)
		shoulder = Vector3(0,0.635+0.026*back_growth,-0.10)
		hip = shoulder+Vector3(0,-0.020,0.475).normalized()*0.475486
		knee = Vector3(0,0.43,0.78)
		ankle = Vector3(0,0.074,0.88)
		head = shoulder+Vector3(0,-0.008,-0.275)
		hand_width = 0.38
		var bottom_y: float = 0.82+0.066*chest+0.022*back_growth
		var bar_z: float = lerpf(0.105,-0.12,q)+exercise_motion.bench_path(q)
		# Compute the exact highest reachable bar position for this physique.
		var top_reach: float = 0.526
		var shoulder_width: float = 0.192
		var palm_length: float = 0.153
		if is_instance_valid(anatomical_model) and anatomical_model.loaded:
			anatomical_model.update_growth(muscles)
			top_reach = anatomical_model.bone_length(2)+anatomical_model.bone_length(3)-0.002
			shoulder_width = absf(anatomical_model.rest_a[2].x)
			palm_length = anatomical_model.bone_length(4)
		var direction: Vector3 = Vector3(0,0.90,-0.43).normalized()
		var palm: Vector3 = (Vector3(0,0.45,0.89)-direction*Vector3(0,0.45,0.89).dot(direction)).normalized()
		var wrist_offset: Vector3 = -direction*palm_length*0.52-palm*0.014
		var top_y: float = shoulder.y-wrist_offset.y+sqrt(maxf(0.0,top_reach*top_reach-pow(hand_width-shoulder_width,2.0)-pow(-0.12+wrist_offset.z-shoulder.z,2.0)))
		var vibration: Vector2=exercise_motion.bench_shake(q)
		hand = Vector3(0,lerpf(bottom_y,top_y,q)+vibration.x,bar_z+vibration.y)
		if failed:
			hand.y -= 0.025*(1.0-q)
	if exercise in [0,2,3,4,5,10,11,12,13,17,18,19]:
		var fixed_hip: Vector3 = shoulder-(shoulder-hip).normalized()*0.475486
		var shift: Vector3 = fixed_hip-hip
		knee += shift
		ankle += shift
		hip = fixed_hip
	# Start from the last rendered gait targets rather than snapping to an
	# arbitrary standing pose. The gameplay-provided mount curve is kept.
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	for side in [-1,1]:
		var sign_x: float = float(side)
		if exercise==6 and is_instance_valid(anatomical_model) and anatomical_model.loaded:
			sign_x = -sign_x
		var offset := Vector3(sign_x*0.112,0,0)
		if exercise==6:
			offset.x *= 1.7
		if exercise in [17,19,20]:
			var torso_up: Vector3 = (shoulder-hip).normalized()
			var torso_right: Vector3 = Vector3.RIGHT.rotated(torso_up,pose_twist)
			torso_right = (torso_right-torso_up*torso_right.dot(torso_up)).normalized()
			offset = torso_right*sign_x*0.112
		if exercise in [10,11,12,13]:
			var links: Vector2 = hold_leg_lengths(muscles)
			var axis: Vector3 = leg_axis
			var front := Vector3(0,-axis.z,axis.y)
			var fold: float = smoothstep(0.0,0.58,p)
			var thigh: Vector3 = axis
			var shin: Vector3 = axis
			if exercise==10 or exercise==11 or (exercise==12 and side==1):
				var tuck_angle: float = 2.32 if exercise==10 or exercise==12 else 1.52
				var shin_angle: float = -0.58 if exercise!=11 else -0.43
				thigh = (axis*cos(tuck_angle*fold)+front*sin(tuck_angle*fold)).normalized()
				shin = (axis*cos(shin_angle*fold)+front*sin(shin_angle*fold)).normalized()
			elif exercise==13:
				var spread: float = 0.68*smoothstep(0.17,0.85,p)
				thigh = (axis*cos(spread)+Vector3.RIGHT*sign_x*sin(spread)).normalized()
				shin = thigh
			var k: Vector3 = hip+offset+thigh*links.x
			knees.append(k)
			ankles.append(k+shin*(links.y-0.002))
		elif exercise in Balance.FLOOR_STATICS:
			var links: Vector2 = hold_leg_lengths(muscles)
			var q: float = smoothstep(0.0,1.0,p)
			var k: Vector3 = knee+offset
			var foot: Vector3 = ankle+offset
			if exercise==14:
				# Compact tuck with heels under the pelvis, knees off floor.
				var thigh: Vector3 = leg_axis.rotated(Vector3.RIGHT,lerpf(1.05,2.15,q))
				var shin: Vector3 = leg_axis.rotated(Vector3.RIGHT,lerpf(0.75,-0.58,q))
				k = hip+offset+thigh*links.x
				foot = k+shin*(links.y-0.003)
			elif exercise==15:
				# Extend from a low tuck into the full straight-leg planche.
				var unfold: float = smoothstep(0.16,0.88,p)
				var thigh: Vector3 = leg_axis.rotated(Vector3.RIGHT,1.18*(1.0-unfold))
				var shin: Vector3 = leg_axis.rotated(Vector3.RIGHT,-0.40*(1.0-unfold))
				k = hip+offset+thigh*links.x
				foot = k+shin*(links.y-0.003)
			else:
				# One leg kicks first; the trailing leg follows before the rising
				# pelvis pulls its planted ankle outside the available IK reach.
				var rise: float = smoothstep(0.05,0.73,p) if side==1 else smoothstep(0.12,0.91,p)
				var direction_angle: float = lerpf(-1.0,atan2(leg_axis.y,leg_axis.z),rise)
				var thigh := Vector3(0,sin(direction_angle),cos(direction_angle))
				var shin := Vector3(0,sin(direction_angle-0.35*(1.0-rise)),cos(direction_angle-0.35*(1.0-rise)))
				k = hip+offset+thigh*links.x
				foot = k+shin*(links.y-0.003)
			var entry: Vector3 = Vector3(sign_x*0.16,0.074,0.56 if exercise!=16 else (0.68 if side==1 else 0.76))
			var planted_blend: float = smoothstep(0.02,0.38,p) if exercise!=16 else (smoothstep(0.05,0.46,p) if side==1 else smoothstep(0.08,0.49,p))
			foot = entry.lerp(foot,planted_blend)
			foot.y = maxf(0.074,foot.y)
			k.y = maxf(0.13,k.y)
			knees.append(k)
			ankles.append(foot)
		else:
			knees.append(knee+offset)
			ankles.append(ankle+offset)
		if exercise==20:
			hands.append(Vector3(-1.22,1.60-sign_x*0.35,0))
		elif exercise==19 and side==-1:
			# The unused arm balances the torso instead of gripping air.
			var sweep: float = sin(p*PI)
			hands.append(shoulder+Vector3(-0.40-0.09*sweep,-0.31+0.13*sweep,-0.06-0.16*sweep))
		else:
			hands.append(hand+Vector3(sign_x*hand_width,0,0))
	# Convert fixed apparatus anchors back into normalized skeleton space.
	# Apply before blending: previous poses are already in that space.
	var anchor_shift := Vector3.ZERO
	if exercise in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,21]:
		anchor_shift.y=2.65/stature_scale-2.65
	elif exercise==5:
		anchor_shift.y=1.20/stature_scale-1.20
	elif exercise==20:
		anchor_shift=Vector3(-1.22,1.60,0)*(1.0/stature_scale-1.0)
	elif exercise==6:
		anchor_shift.y=0.52/stature_scale-0.52
	hip+=anchor_shift
	shoulder+=anchor_shift
	head+=anchor_shift
	hand+=anchor_shift
	for i in range(2):
		knees[i]=Vector3(knees[i])+anchor_shift
		hands[i]=Vector3(hands[i])+anchor_shift
		if exercise!=6:
			ankles[i]=Vector3(ankles[i])+anchor_shift
	var target: Dictionary = {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"pitch":[0.0,0.0],"twist":pose_twist}
	if visual_dt>0.0 and mount>=0.999:
		target=exercise_motion.pose_overlay(target,p,form,sway)
		if kind in [0,5]:
			exercise_dynamics.configure(muscles)
			exercise_dynamics.hanging_overlay(target,visual_dt,p,exercise_motion.speed,exercise_motion.acceleration,mass,exercise_motion.brace,sway)
	else:
		exercise_dynamics.reset()
	if mount<1.0:
		var source: Dictionary=mount_source if not mount_source.is_empty() else standing_targets()
		if exercise==6:
			var turn: float=PI if is_instance_valid(anatomical_model) and anatomical_model.loaded else 0.0
			target=bench_mount_targets(source,target,mount,bench_entry_style,turn)
		elif exercise==5 or exercise in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,20,21]:
			target=bar_mount_targets(source,target,mount,equipment_entry_style,exercise)
		else:
			target=blend_targets(source,target,mount)
	var render_ex: int = exercise
	var render_grip: int = grip
	var render_contact: float = mount
	if not switch_source.is_empty():
		switch_time += clampf(visual_dt,0.0,0.10)
		var mix: float = smoothstep(0.0,1.0,switch_time/0.32)
		var destination: Dictionary=target
		target = blend_targets(switch_source,destination,mix)
		if mix<0.5:
			render_ex = switch_ex
			render_grip = switch_grip
			render_contact = 1.0-smoothstep(0.0,0.5,mix)
			target.gait=switch_source.get("gait",{})
		else:
			render_contact = smoothstep(0.5,1.0,mix)
			target.gait=destination.get("gait",{})
		if mix>=1.0:
			switch_source.clear()
			target=destination
	draw_targets(target,muscles,render_ex,render_grip,render_contact)
	hip = target["hip"]
	shoulder = target["shoulder"]
	# Hide loose weights until the pose has reached the equipment.
	# During mounting or grip blending, the final hand pair owns the bar
	# centre, rather than a separate unblended target.
	if exercise==6:
		hand=(Vector3(target.hands[0])+Vector3(target.hands[1]))*0.5
	show_weights(exercise if mount>=0.98 and (exercise!=6 or (mount>=0.999 and render_ex==6 and switch_source.is_empty())) else -1,mass,hip,hand,failed)
	if hanging.visible:
		var anchor: Vector3=hip+Vector3(0,-0.025,-0.20)
		var angle: float=exercise_motion.pendulum(anchor,visual_dt,mass)
		# A second section lets a dip belt pass below the rail at lockout.
		# Keep the standard upper attachment and the original angle limit.
		if exercise==2:
			if not is_instance_valid(dip_chain_extension):
				dip_chain_extension=cylinder(chain,0.012,0.20,Color("#a5aaad"))
				dip_chain_extension.position.y=-0.215
			var thickness: float=maxf(0.0,-chain.position.z-0.025)
			angle=clampf(0.06+thickness*2.15+0.30*angle,-0.36,0.36)
		if is_instance_valid(dip_chain_extension):
			dip_chain_extension.visible=exercise==2
			chain.position.y=0.33 if exercise==2 else 0.13
		hanging.rotation=Vector3(angle,0,exercise_motion.lateral_weight_angle)
		var top: Vector3=chain.position+Vector3.UP*0.115
		hanging.position=anchor-hanging.quaternion*(top/stature_scale)
		weight_label.position=hanging.position+Vector3(0,-0.18,0)
		parts["belt"].quaternion = Quaternion(Vector3.UP,(shoulder-hip).normalized())
	else:
		exercise_motion.weight_ready=false
	if vest.visible:
		vest.position = hip.lerp(shoulder, 0.66)
		vest.scale = Vector3(1.0 + float(muscles[0]) * 0.33, 1.0, 1.0 + float(muscles[1]) * 0.35)
		vest.quaternion = Quaternion(Vector3.UP, (shoulder - hip).normalized())

# Anatomical back squat: fixed shoe contacts, a linked knee/hip trajectory
# and a bar carried by the shoulder line. Phase is shared with remote actors.
const SQUAT_BAR_CONTACT: float=0.88

func set_scott_stack(values:Array)->void:
	if pending_scott_stack==values:return
	pending_scott_stack=values.duplicate()
	if is_instance_valid(hand_equipment):hand_equipment.set_scott_stack(pending_scott_stack)

func pose_special(ex:int,phase:float,sway:float,form:float,mass:float,g:Array,mount:float,dt:float,ratio:float,failed:bool)->void:
	var contact:=clampf(mount,0.0,1.0)
	var p:=clampf(phase,0.0,1.0)
	var changed:=ex!=motion_mode
	if changed:
		mount_source=last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
		if last_mount>=0.999 and motion_mode>=0 and contact>=0.999 and dt>0.0:
			switch_source=mount_source.duplicate(true);switch_time=0.0
		else:switch_source.clear()
		exercise_motion.reset(ex,p);pose_clock=0.0
	elif contact<last_mount and last_mount>=0.999:
		mount_source=standing_targets();switch_source.clear()
	motion_mode=ex;last_visual_kind=ex;last_grip=0;last_mount=contact;return_source.clear()
	gait_history=false;gait_speed=0.0;planted=[false,false]
	exercise_motion.strength_ratio=ExerciseMotion.clean_ratio(ratio)
	exercise_motion.step(ex,p,dt,form,sway,mass,contact,failed)
	var upper:=0.26;var fore:=0.265;var palm:=0.153;var torso:=0.475486;var width:=0.192
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(g);anatomical_model.contraction_dt=clampf(dt,1.0/120.0,0.1);anatomical_model.external_load=clampf(mass/75.0+0.35,0,1)
		upper=anatomical_model.bone_length(2);fore=anatomical_model.bone_length(3);palm=anatomical_model.bone_length(4);torso=anatomical_model.bone_length(0);width=absf(anatomical_model.rest_a[2].x)
	var target:Dictionary=SpecialMotion.target(ex,clampf(phase,0.0,1.28) if ex in [28,29] else p,sway,form,stature_scale,Vector2(upper,fore),palm,torso,width,mass)
	target.gait["exercise_phase"]=p
	var alias:=SpecialMotion.ik_kind(ex)
	var live:=contact
	if contact<0.999:
		var gait:Dictionary=target.gait
		if ex==24:target=bench_mount_targets(mount_source,target,contact,bench_entry_style,PI)
		else:target=blend_targets(mount_source,target,smoothstep(0.0,1.0,contact))
		target.gait=gait
	elif not switch_source.is_empty():
		switch_time+=clampf(dt,0,0.1);var f:=smoothstep(0,1,switch_time/0.32)
		var gait:Dictionary=target.gait;target=blend_targets(switch_source,target,f);target.gait=gait
		live=f
		if f>=1.0:switch_source.clear()
	draw_targets(target,g,alias,0,live)
	# Pendant belongs only to weighted rings; free dumbbells or the preacher
	# bar must never acquire a second phantom belt, bar or prop.
	show_weights(0 if ex==29 and live>=0.98 else -1,mass,Vector3(target.hip),Vector3.ZERO,failed,false)
	if live<0.999 and is_instance_valid(hand_equipment):hand_equipment.clear()
	if ex==29 and hanging.visible:
		var anchor:=Vector3(target.hip)+Vector3(0,-0.025,-0.20)
		var swing:float=exercise_motion.pendulum(anchor,dt,mass)
		# The ring can swing; the top of the athlete's own belt chain may not detach.
		if is_instance_valid(dip_chain_extension):dip_chain_extension.hide()
		chain.position.y=0.13
		hanging.rotation=Vector3(swing,0.0,exercise_motion.lateral_weight_angle)
		var top:Vector3=chain.position+Vector3.UP*0.115
		hanging.position=anchor-hanging.quaternion*(top/stature_scale)
		weight_label.position=hanging.position+Vector3(0,-0.18,0)
	if live>=0.999:
		if not is_instance_valid(hand_equipment):
			hand_equipment=HandEquipment.new();hand_equipment.name="ActiveHandEquipment";add_child(hand_equipment);hand_equipment.set_scott_stack(pending_scott_stack)
		hand_equipment.draw(ex,target,p,sway,form,mass,stature_scale)

func pose_squat(height: float,mass: float,muscles: Array,mount: float,dt: float,ratio: float,failed: bool) -> void:
	var p: float=clampf(height,0.0,1.0)
	var contact: float=clampf(mount,0.0,1.0)
	if motion_mode!=Balance.SQUAT:
		mount_source=last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
		exercise_motion.reset(Balance.SQUAT,p)
		pose_clock=0.0
	elif contact<last_mount and last_mount>=0.999:
		mount_source=standing_targets()
	motion_mode=Balance.SQUAT
	last_grip=0
	last_mount=contact
	gait_history=false
	return_source.clear()
	switch_source.clear()
	exercise_motion.strength_ratio=ExerciseMotion.clean_ratio(ratio)
	exercise_motion.step(Balance.SQUAT,p,dt,1.0,0.0,mass,contact,failed)
	pose_clock+=maxf(0.0,dt)
	var thigh: float=0.435
	var shin: float=0.444
	var ankle_y: float=0.085
	var hip_width: float=0.112
	var shoulder_width: float=0.192
	var torso_length: float=0.475486
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.update_growth(muscles)
		anatomical_model.contraction_dt=dt if dt>0.0 else 1.0/60.0
		anatomical_model.external_load=clampf(mass/150.0+0.25,0.0,1.0)
		thigh=anatomical_model.bone_length(5)
		shin=anatomical_model.bone_length(6)
		ankle_y=anatomical_model.rest_a[7].y
		hip_width=absf(anatomical_model.rest_a[5].x)
		shoulder_width=absf(anatomical_model.rest_a[2].x)
		torso_length=anatomical_model.bone_length(0)
	var depth: float=1.0-smoothstep(0.0,1.0,p)
	# On the way down the knees lead; on the return the hip/shoulder
	# drive is briefly slower at the sticking point. Solve the linked leg
	# lengths and balance below from this phase, not independent offsets.
	# Feet, bar midline, full depth/lockout and the rep clock stay exact.
	var middle:=sin(PI*p);middle*=middle
	var eccentric:=exercise_motion.capture_descent
	var drive:=exercise_motion.drive_blend*exercise_motion.strain_blend
	var knee_angle: float=lerpf(0.18,0.64,depth)+middle*(0.050*eccentric-0.025*drive)
	var thigh_angle: float=lerpf(0.06,1.52,depth)+middle*(0.050*drive-0.022*eccentric)
	var stance: float=hip_width+0.055
	var knee_width: float=hip_width+lerpf(0.038,0.084,depth)
	var shin_plane: float=sqrt(maxf(0.001,shin*shin-pow(knee_width-stance,2.0)))
	var thigh_plane: float=sqrt(maxf(0.001,thigh*thigh-pow(knee_width-hip_width,2.0)))
	var knee_y: float=ankle_y+shin_plane*cos(knee_angle)
	var knee_z: float=-shin_plane*sin(knee_angle)
	var hip:=Vector3(0,knee_y+thigh_plane*cos(thigh_angle),knee_z+thigh_plane*sin(thigh_angle))
	# Solve the bar trajectory over the planted feet rather than drifting back.
	var bar_offset: float=clampf(0.145+maxf(0.0,shoulder_width-0.192)*0.45,0.145,0.185)
	var bar_link: float=maxf(0.10,torso_length-0.035)
	var lean: float=clampf(atan2(bar_offset,bar_link)+asin(clampf((hip.z-0.025)/Vector2(bar_link,bar_offset).length(),-0.85,0.85)),0.035,0.92)
	var up:=Vector3(0,cos(lean),-sin(lean))
	var shoulder: Vector3=hip+up*torso_length
	var head: Vector3=shoulder+Vector3(0,0.275,-0.020-depth*0.070)
	var back:=Vector3(0,sin(lean),cos(lean))
	var bar_center: Vector3=shoulder-up*0.035+back*bar_offset
	var grip_width: float=clampf(maxf(0.51,shoulder_width+0.28),0.51,0.63)
	var target: Dictionary={"hip":hip,"shoulder":shoulder,"head":head,"knees":[Vector3(-knee_width,knee_y,knee_z),Vector3(knee_width,knee_y,knee_z)],"ankles":[Vector3(-stance,ankle_y,0),Vector3(stance,ankle_y,0)],"hands":[bar_center+Vector3(-grip_width,0,0),bar_center+Vector3(grip_width,0,0)],"pitch":[0.0,0.0],"twist":0.0,"gait":{"exercise_phase":p,"exercise_speed":exercise_motion.speed,"exercise_strain":exercise_motion.strain_blend,"exercise_ascent":exercise_motion.drive_blend,"exercise_drive":exercise_motion.brace,"exercise_grip":exercise_motion.grip_tension,"foot_yaws":[-0.12,0.12]}}
	if contact<1.0:
		var grip_target: Array=target.hands.duplicate()
		target=blend_targets(mount_source,target,contact)
		# Reach the bar before carrying it. Do not spawn a loaded rod at
		# waist height during entry or drag it along the exit walkway.
		if not mount_source.is_empty():
			var grip_blend: float=smoothstep(0.12,SQUAT_BAR_CONTACT,contact)
			for i in range(2):
				target.hands[i]=Vector3(mount_source.hands[i]).lerp(Vector3(grip_target[i]),grip_blend)
	draw_targets(target,muscles,Balance.SQUAT,0,contact)
	var center: Vector3=(Vector3(target.hands[0])+Vector3(target.hands[1]))*0.5
	show_weights(Balance.SQUAT if contact>=SQUAT_BAR_CONTACT else -1,mass,Vector3(target.hip),center,failed)

func draw_body(hip: Vector3, shoulder: Vector3, head: Vector3, knees: Array, ankles: Array, hands: Array, g: Array, ex: int, grip: int, contact: float = 1.0, foot_pitch: Array = [0.0,0.0], twist: float = 0.0, gait: Dictionary = {}) -> void:
	last_pose = {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"pitch":foot_pitch,"twist":twist,"gait":gait}
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.apply_pose(hip,shoulder,head,knees,ankles,hands,g,ex,grip,contact,foot_pitch,twist,gait)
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
				PlateLoad.layout(plates,PlateLoad.for_weight(mass))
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
			var mesh := plate.mesh as CylinderMesh
			mesh.top_radius = float(radii[k])
			mesh.bottom_radius = float(radii[k])
			mesh.height = float(widths[k])
			var mat := plate.material_override as StandardMaterial3D
			mat.albedo_color = colors[k]
			plate.position.z = -(cursor + mesh.height * 0.5)
			cursor += mesh.height + 0.004
	chain.position.z = -cursor * 0.5

# Standard plate combinations per side; every 2.5 kg increment changes the stack.
func set_bench_stack(stack: Variant,weight: float) -> void:
	var explicit := PlateLoad.matches(stack,weight)
	var next: Array=stack.duplicate() if explicit else []
	if bench_stack_explicit!=explicit or bench_stack!=next:
		bench_stack_explicit=explicit
		bench_stack=next
		plate_signature=-1.0

func layout_plates(total: float) -> void:
	var stack := bench_stack if bench_stack_explicit and PlateLoad.matches(bench_stack,total) else PlateLoad.for_weight(total)
	PlateLoad.layout(plates,stack)

# Cache both launch and catch from the actual pose solver.
func airborne_pose(progress: float, muscles: Array, full_turn: bool = true) -> void:
	var p: float = clampf(progress,0.0,1.0)
	# A remote peer may miss the intermediate hang packet between attempts.
	# Rebuild the catch on a genuine progress wrap, not on normal updates.
	if motion_mode!=7 or airborne_catch.is_empty() or p+0.15<airborne_progress:
		airborne_source = last_pose.duplicate(true) if motion_mode in [0,7] else {}
		switch_source.clear()
		pose(0,0.0,0.0,1.0,0.0,muscles,last_grip)
		airborne_catch = last_pose.duplicate(true)
		if airborne_source.is_empty():
			airborne_source = airborne_catch.duplicate(true)
	motion_mode = 7
	airborne_progress=p
	var tuck: float = pow(maxf(0.0,sin(p*PI)),1.25)
	var turn_drive: float=sin(PI*p)*sin(PI*p)
	var lead: float=0.10*turn_drive if full_turn else 0.16*turn_drive
	var release: float = smoothstep(0.0,0.17,p)*(1.0-smoothstep(0.70,1.0,p))
	var hip: Vector3 = Vector3(airborne_catch["hip"])+Vector3(0,-0.10*tuck,-0.06*tuck)
	var shoulder: Vector3 = Vector3(airborne_catch["shoulder"])+Vector3(0,-0.10*tuck,-0.06*tuck)
	var head: Vector3 = Vector3(airborne_catch["head"])+Vector3(0,-0.10*tuck,-0.06*tuck)
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	for i in range(2):
		var side: float = -1.0 if i==0 else 1.0
		knees.append(Vector3(airborne_catch["knees"][i]).lerp(hip+Vector3(side*0.14,-0.19,-0.32),tuck))
		ankles.append(Vector3(airborne_catch["ankles"][i]).lerp(hip+Vector3(side*0.14,-0.51,-0.15),tuck))
		var open_hand := shoulder+Vector3(side*(0.24 if full_turn else 0.39),-0.07+side*lead*0.35,-0.25+side*lead)
		open_hand.z-=0.08*turn_drive if full_turn else 0.0
		hands.append(Vector3(airborne_catch["hands"][i]).lerp(open_hand,release))
	var target: Dictionary = {"hip":hip,"shoulder":shoulder,"head":head,"knees":knees,"ankles":ankles,"hands":hands,"pitch":[0.12*turn_drive,0.12*turn_drive],"twist":lead}
	target = blend_targets(airborne_source,target,smoothstep(0.0,0.23,p))
	draw_targets(target,muscles,0,last_grip,1.0-release)
	show_weights(-1,0,target["hip"],Vector3.ZERO,false)

# Failed tricks descend into a braced crouch and then a supine pose.
# Reuse the combat position-based solver for uncontrolled training falls.
# The same progress and fixed substeps are available to local/remote actors.
# Keep the keyed fallback for missing rigs and deterministic review tools.
func physical_fall_pose(progress: float,muscles: Array,dt: float,impulse: Vector3=Vector3(0.12,0,1),heavy: bool=false) -> void:
	var p: float=clampf(progress,0.0,1.0)
	if motion_mode!=MOTION_FALL or physical_fall==null or p+0.001<physical_fall_progress:
		physical_fall=FallPhysics.new()
		physical_fall.setup(self,muscles,impulse,heavy)
		physical_fall_progress=-1.0
		physical_recovery_source.clear()
	if physical_fall.points.size()!=15:
		fall_pose(p,muscles)
		return
	motion_mode=MOTION_FALL
	switch_source.clear()
	turn_motion.reset()
	var advance: float=maxf(0.0,p*0.72-physical_fall.elapsed)
	if p>=0.999 and physical_fall_progress>=0.999:
		# A paused window or long frame must not run seconds of ragdoll
		# simulation synchronously on the first frame back.
		advance=maxf(advance,clampf(dt,0.0,0.15))
	while advance>0.00001:
		var part: float=minf(0.10,advance)
		physical_fall.advance(part)
		advance-=part
	physical_fall_progress=p
	var target: Dictionary=physical_fall.pose()
	draw_targets(target,muscles,-1,0,0.0)
	show_weights(-1,0,target.hip,Vector3.ZERO,false)

# A short physical-fall recovery: settle into a crouch, then regain a stable
# standing pose from the actual ragdoll output rather than snapping upright.
func physical_getup_pose(progress: float,muscles: Array) -> void:
	var p: float=clampf(progress,0.0,1.0)
	if motion_mode!=MOTION_FALL or physical_recovery_source.is_empty():
		physical_recovery_source=last_pose.duplicate(true) if not last_pose.is_empty() else (physical_fall.pose() if physical_fall!=null else standing_targets())
	motion_mode=MOTION_FALL
	switch_source.clear()
	var crouch: Dictionary={
		"hip":Vector3(0,0.48,0.16),"shoulder":Vector3(0,0.90,0.02),"head":Vector3(0,1.15,-0.05),
		"knees":[Vector3(-0.15,0.42,-0.22),Vector3(0.15,0.42,-0.22)],
		"ankles":[Vector3(-0.16,0.074,0.02),Vector3(0.16,0.074,0.02)],
		"hands":[Vector3(-0.34,0.55,-0.25),Vector3(0.34,0.55,-0.25)],"pitch":[0.0,0.0],"twist":0.0}
	var stand: Dictionary=standing_targets()
	var target: Dictionary
	if p<0.58:
		target=blend_targets(physical_recovery_source,crouch,smoothstep(0.0,0.58,p))
	else:
		target=blend_targets(crouch,stand,smoothstep(0.58,1.0,p))
	draw_targets(target,muscles,-1,last_grip,0.0)
	show_weights(-1,0,target.hip,Vector3.ZERO,false)
	if p>=0.999:
		motion_mode=-1
		physical_fall=null
		physical_fall_progress=-1.0
		physical_recovery_source.clear()

func fall_pose(progress: float, muscles: Array) -> void:
	var p: float = clampf(progress,0.0,1.0)
	if motion_mode!=MOTION_FALL or fall_source.is_empty():
		fall_source = last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
	motion_mode = MOTION_FALL
	switch_source.clear()
	var crouch: Dictionary = {
		"hip":Vector3(0,0.48,0.20),"shoulder":Vector3(0,0.88,0.02),"head":Vector3(0,1.13,-0.06),
		"knees":[Vector3(-0.15,0.42,-0.24),Vector3(0.15,0.42,-0.24)],
		"ankles":[Vector3(-0.16,0.074,0.02),Vector3(0.16,0.074,0.02)],
		"hands":[Vector3(-0.34,0.54,-0.27),Vector3(0.34,0.54,-0.27)],"pitch":[0.0,0.0],"twist":0.0}
	var lying: Dictionary = {
		"hip":Vector3(0,0.20,0.08),"shoulder":Vector3(0,0.23,0.555),"head":Vector3(0,0.24,0.82),
		"knees":[Vector3(-0.16,0.30,-0.28),Vector3(0.16,0.30,-0.28)],
		"ankles":[Vector3(-0.17,0.074,-0.67),Vector3(0.17,0.074,-0.67)],
		"hands":[Vector3(-0.43,0.14,0.23),Vector3(0.43,0.14,0.23)],"pitch":[0.0,0.0],"twist":0.0}
	var target: Dictionary
	if p<0.52:
		target = blend_targets(fall_source,crouch,smoothstep(0.0,0.52,p))
	else:
		target = blend_targets(crouch,lying,smoothstep(0.52,1.0,p))
	draw_targets(target,muscles,-1,last_grip,0.0)
	show_weights(-1,0,target["hip"],Vector3.ZERO,false)

# Recover from a lost grip starting at the actual last pose, including
# one-arm support, flag, and inverted body positions. Never teleport
# to a pull-up pose before releasing the apparatus.
func slip_pose(progress: float, muscles: Array) -> void:
	var p: float = clampf(progress,0.0,1.0)
	if motion_mode!=MOTION_SLIP or slip_source.is_empty():
		slip_source = last_pose.duplicate(true) if not last_pose.is_empty() else standing_targets()
		slip_ex = motion_mode if motion_mode>=0 and motion_mode!=7 else 0
		slip_grip = last_grip
	motion_mode = MOTION_SLIP
	switch_source.clear()
	var stand: Dictionary = standing_targets()
	var crouch: Dictionary = {
		"hip":Vector3(0,0.63,0.11),"shoulder":Vector3(0,1.06,-0.05),"head":Vector3(0,1.33,-0.08),
		"knees":[Vector3(-0.15,0.39,-0.18),Vector3(0.15,0.39,-0.18)],
		"ankles":[Vector3(-0.15,0.074,0.04),Vector3(0.15,0.074,0.04)],
		"hands":[Vector3(-0.35,0.88,-0.26),Vector3(0.35,0.88,-0.26)],"pitch":[0.0,0.0],"twist":0.0}
	var target: Dictionary
	if p<0.64:
		target = blend_targets(slip_source,crouch,smoothstep(0.0,0.64,p))
	else:
		target = blend_targets(crouch,stand,smoothstep(0.64,1.0,p))
	var release: float = 1.0-smoothstep(0.0,0.24,p)
	draw_targets(target,muscles,slip_ex if release>0.0 else -1,slip_grip,release)
	show_weights(-1,0,target["hip"],Vector3.ZERO,false)
