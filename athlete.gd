extends Node3D

const BodyModel = preload("res://body_model.gd")
var anatomical_model: BodyModel
# A layered procedural character. All dimensions in metres.
var parts: Dictionary = {}
var skin := Color("#b98260")
var skin_light := Color("#c38b69")
var dark := Color("#263038")
var hair := Color("#352a25")
var bar: Node3D
var plates: Array[MeshInstance3D] = []
var hanging: Node3D
var hang_plates: Array[MeshInstance3D] = []
var chain: MeshInstance3D
var weight_label: Label3D
var walk_phase := 0.0
var plate_signature := -1.0
var vest: Node3D
var vest_blocks: Array[MeshInstance3D] = []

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
	for n in ["ribcage", "waist", "neck", "head", "nose"]:
		make_part(n, skin)
	parts["ribcage"].mesh = torso_mesh()
	make_part("hair", hair)
	make_part("pelvis", dark)
	make_part("belt", Color("#191e22"))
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
	bar = Node3D.new()
	add_child(bar)
	var rod := cylinder(bar, 0.014, 2.42, Color("#bfc8cc"))
	rod.rotation_degrees.z = 90
	for sign_value in [-1, 1]:
		for i in range(10):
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
	fabric_mesh.size = Vector3(0.30, 0.27, 0.18)
	fabric.mesh = fabric_mesh
	var fabric_material := StandardMaterial3D.new()
	fabric_material.albedo_color = Color("#171c21")
	fabric.material_override = fabric_material
	vest.add_child(fabric)
	for side in [-1, 1]:
		for i in range(6):
			var block := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.13, 0.075, 0.045)
			block.mesh = b
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#252b32") if i % 2 == 0 else Color("#424b52")
			block.material_override = mat
			vest.add_child(block)
			block.position = Vector3(float(side)*0.073, 0.12 - float(i % 3)*0.082, -0.10 if i < 3 else 0.10)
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
	anatomical_model = BodyModel.new()
	anatomical_model.name = "AthleteBody"
	add_child(anatomical_model)
	if anatomical_model.loaded:
		for key in parts:
			if key != "belt":
				parts[key].visible = false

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

func walk(dt: float, speed: float, muscles: Array) -> void:
	walk_phase += dt * speed * 5.0
	var swing := sin(walk_phase) * minf(speed / 2.6, 1.0)
	var bounce := absf(sin(walk_phase)) * 0.025 * minf(speed, 1.0)
	var hip := Vector3(0, 0.94 + bounce, 0)
	var shoulder := hip + Vector3(0, 0.52, 0)
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	for side in [-1, 1]:
		var stride: float = float(side) * swing
		knees.append(hip + Vector3(side * 0.105, -0.43, -stride * 0.15))
		ankles.append(Vector3(side * 0.105, 0.085 + maxf(0.0, -stride) * 0.10, -stride * 0.30))
		var hand_space: float = 0.24 + (float(muscles[0])+float(muscles[2]))*0.025
		hands.append(shoulder + Vector3(side * hand_space, -0.55, stride * 0.19))
	draw_body(hip, shoulder, shoulder + Vector3(0, 0.22, 0), knees, ankles, hands, muscles, -1, 0)
	show_weights(-1, 0, hip, Vector3.ZERO, false)

func pose(exercise: int, height: float, sway: float, form: float, mass: float, muscles: Array, grip: int = 0, failed: bool = false, mount: float = 1.0) -> void:
	var p := clampf(height, 0, 1)
	var hip := Vector3(0, 1.59 + smoothstep(0.0, 1.0, p) * 0.45 + (0.10 * (1.0 - p) if grip == 1 else 0.0), 0.14 + sin(p * PI) * 0.10 + sway * 0.065)
	var shoulder := hip + Vector3(0, 0.52, -0.04 - sin(p * PI) * 0.08)
	var knee := hip + Vector3(0, -0.43, 0.06)
	var ankle := knee + Vector3(0, -0.42, 0.02)
	var head := shoulder + Vector3(0, 0.22, 0)
	var hand := Vector3(0, 2.65, 0)
	var hand_width := float([0.31, 0.50, 0.23][grip])
	if exercise == 1:
		hip = Vector3(0, 0.20 + p * 0.19, 0.86)
		shoulder = Vector3(0, 0.23 + p * 0.34, 0.23)
		knee = hip.lerp(Vector3(0, 0.10, 1.71), 0.52)
		ankle = Vector3(0, 0.10, 1.71)
		head = shoulder + Vector3(0, 0.09, -0.22)
		hand = Vector3(0, 0.052, 0.16)
		hand_width = 0.27
	elif exercise == 2:
		var pull := smoothstep(0.0, 0.54, p)
		var turnover := smoothstep(0.43, 0.70, p)
		var press := smoothstep(0.64, 1.0, p)
		hip = Vector3(0, 1.59 + 0.73 * pull + 0.28 * press, 0.14 + 0.13 * sin(pull * PI) - 0.32 * turnover)
		shoulder = hip + Vector3(0, 0.52 - 0.11 * sin(turnover * PI), -0.08 - 0.16 * sin(turnover * PI))
		knee = hip + Vector3(0, -0.43, 0.06)
		ankle = knee + Vector3(0, -0.42, 0.02)
		head = shoulder + Vector3(0, 0.22, 0)
		hand_width = 0.32
	elif exercise == 3:
		hip = Vector3(0, 1.59, 0.14)
		shoulder = hip + Vector3(0, 0.52, -0.05)
		var angle := p * PI * 0.5 * form
		knee = hip + Vector3(0, -cos(angle) * 0.43, -sin(angle) * 0.43)
		ankle = knee + Vector3(0, -cos(angle) * 0.42, -sin(angle) * 0.42)
		head = shoulder + Vector3(0, 0.22, 0)
	elif exercise == 4:
		var angle := p * form * PI * 0.5
		shoulder = Vector3(0, 2.13, 0.14)
		var axis := Vector3(0, -cos(angle), -sin(angle))
		hip = shoulder + axis * 0.52
		knee = hip + axis * 0.43
		ankle = knee + axis * 0.42
		head = shoulder - axis * 0.22
	elif exercise == 5:
		hip = Vector3(0, 0.72 + p * 0.46, 0.10)
		shoulder = hip + Vector3(0, 0.52, -0.20 * (1.0 - p))
		knee = hip + Vector3(0, -0.35, 0.20)
		ankle = knee + Vector3(0, -0.30, 0.25)
		head = shoulder + Vector3(0, 0.22, 0)
		hand = Vector3(0, 1.23, 0)
		hand_width = 0.35
	elif exercise == 6:
		hip = Vector3(0, 0.62, 0.42)
		shoulder = Vector3(0, 0.68, -0.10)
		knee = Vector3(0, 0.47, 0.83)
		ankle = Vector3(0, 0.09, 0.87)
		head = Vector3(0, 0.68, -0.35)
		hand = Vector3(0, 0.83 + p * 0.405, -0.02 - p * 0.10)
		if failed:
			hand.y -= 0.09 * (1.0 - p)
		hand_width = 0.38
	# Interpolate into the equipment pose during mounting.
	var standing_hip := Vector3(0, 0.94, 0)
	var standing_shoulder := Vector3(0, 1.46, 0)
	hip = standing_hip.lerp(hip, mount)
	shoulder = standing_shoulder.lerp(shoulder, mount)
	head = Vector3(0, 1.68, 0).lerp(head, mount)
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	for side in [-1, 1]:
		var offset := Vector3(side * 0.105, 0, 0)
		if exercise == 6:
			offset.x *= 1.7
		knees.append((Vector3(0, 0.51, 0) + offset).lerp(knee + offset, mount))
		ankles.append((Vector3(0, 0.085, 0) + offset).lerp(ankle + offset, mount))
		hands.append(Vector3(side * 0.24, 0.91, 0).lerp(hand + Vector3(side * hand_width, 0, 0), mount))
	draw_body(hip, shoulder, head, knees, ankles, hands, muscles, exercise, grip)
	show_weights(exercise, mass, hip, hand, failed)
	if vest.visible:
		vest.position = hip.lerp(shoulder, 0.66)
		vest.scale = Vector3(1.0 + float(muscles[0]) * 0.33, 1.0, 1.0 + float(muscles[1]) * 0.35)
		vest.quaternion = Quaternion(Vector3.UP, (shoulder - hip).normalized())

func draw_body(hip: Vector3, shoulder: Vector3, head: Vector3, knees: Array, ankles: Array, hands: Array, g: Array, ex: int, grip: int) -> void:
	if is_instance_valid(anatomical_model) and anatomical_model.loaded:
		anatomical_model.apply_pose(hip,shoulder,head,knees,ankles,hands,g,ex,grip)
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

func show_weights(ex: int, mass: float, hip: Vector3, hand: Vector3, failed: bool) -> void:
	bar.visible = ex == 6
	hanging.visible = ex >= 0 and ex != 6 and ex != 1 and mass > 0.0
	vest.visible = ex == 1 and mass > 0.0
	if vest.visible:
		for i in range(vest_blocks.size()):
			vest_blocks[i].visible = (i % 6) < ceili(mass / 5.0)
	parts["belt"].visible = hanging.visible
	weight_label.visible = false
	if bar.visible:
		bar.position = hand
		bar.rotation_degrees.z = 7.0 if failed else 0.0
		if absf(plate_signature - mass) > 0.01:
			plate_signature = mass
			layout_plates(mass)
		weight_label.position = hand + Vector3(0, 0.26, 0)
		weight_label.text = "%.1f кг" % mass
	elif hanging.visible:
		joint("belt", hip, Vector3(0.33, 0.09, 0.24))
		hanging.position = hip + Vector3(0, -0.24, -0.12)
		for i in range(hang_plates.size()):
			hang_plates[i].visible = i < ceili(mass / 5.0)
			var portion := clampf(mass - i * 5.0, 0.0, 5.0)
			hang_plates[i].scale = Vector3(0.75 + 0.25 * portion / 5.0, 1.0, 0.75 + 0.25 * portion / 5.0)
		weight_label.position = hanging.position + Vector3(0, -0.18, 0)
		weight_label.text = "+%.1f кг" % mass

# Standard plate combinations per side; every 2.5 kg increment changes the stack.
func layout_plates(total: float) -> void:
	var remaining := maxf(0.0, (total - 20.0) * 0.5)
	var denominations := [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25]
	var colors := [Color("#c34338"), Color("#365caa"), Color("#d3ae3a"), Color("#367c58"), Color("#e0e0d9"), Color("#414951"), Color("#8d9496")]
	var radii := [0.225, 0.225, 0.20, 0.17, 0.13, 0.095, 0.075]
	var widths := [0.077, 0.067, 0.054, 0.043, 0.030, 0.022, 0.015]
	var stack: Array[int] = []
	for k in range(denominations.size()):
		while remaining + 0.001 >= float(denominations[k]):
			stack.append(k)
			remaining -= float(denominations[k])
	for side in range(2):
		var cursor := 0.70
		for i in range(10):
			var plate: MeshInstance3D = plates[side * 10 + i]
			plate.visible = i < stack.size()
			if plate.visible:
				var k: int = stack[i]
				var mesh: CylinderMesh = plate.mesh as CylinderMesh
				mesh.top_radius = float(radii[k])
				mesh.bottom_radius = float(radii[k])
				mesh.height = float(widths[k])
				var mat: StandardMaterial3D = plate.material_override as StandardMaterial3D
				mat.albedo_color = colors[k]
				plate.position.x = (-1.0 if side == 0 else 1.0) * (cursor + mesh.height * 0.5)
				cursor += mesh.height + 0.004

func airborne_pose(progress: float, muscles: Array) -> void:
	var hip := Vector3(0, 1.48, 0.0)
	var shoulder := hip + Vector3(0, 0.52, 0)
	var tuck := sin(clampf(progress, 0.0, 1.0) * PI)
	var knees: Array = []
	var ankles: Array = []
	var hands: Array = []
	for side in [-1, 1]:
		var x := float(side)
		knees.append(hip + Vector3(x * 0.105, -0.42 + tuck * 0.19, -tuck * 0.28))
		ankles.append(hip + Vector3(x * 0.105, -0.83 + tuck * 0.36, tuck * 0.07))
		hands.append(shoulder + Vector3(x * (0.29 + tuck * 0.18), 0.58 - tuck * 0.47, -0.08 - tuck * 0.12))
	draw_body(hip, shoulder, shoulder + Vector3(0, 0.22, 0), knees, ankles, hands, muscles, 7, 0)
	show_weights(-1, 0, hip, Vector3.ZERO, false)
