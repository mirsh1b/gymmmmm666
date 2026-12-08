extends Node3D

var parts: Dictionary = {}
var skin := Color("#bc8968")
var shirt := Color("#263b43")
var shorts := Color("#293039")
var shoes := Color("#e0e0d7")

func _ready() -> void:
	for name_part in ["torso", "pelvis", "head", "neck", "upper_l", "upper_r", "fore_l", "fore_r", "thigh_l", "thigh_r", "shin_l", "shin_r", "hand_l", "hand_r", "foot_l", "foot_r", "belt", "weight"]:
		var n := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 20
		mesh.rings = 12
		n.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_color = skin
		if name_part in ["torso"]:
			m.albedo_color = shirt
		elif name_part.begins_with("thigh") or name_part == "pelvis":
			m.albedo_color = shorts
		elif name_part.begins_with("foot"):
			m.albedo_color = shoes
		elif name_part in ["belt", "weight"]:
			m.albedo_color = Color("#171c22")
		n.material_override = m
		add_child(n)
		parts[name_part] = n

func joint(n: String, p: Vector3, size: Vector3) -> void:
	var mesh: MeshInstance3D = parts[n]
	mesh.position = p
	mesh.rotation = Vector3.ZERO
	mesh.scale = size

func limb(n: String, a: Vector3, b: Vector3, width: float, depth: float = -1.0) -> void:
	var mesh: MeshInstance3D = parts[n]
	mesh.position = (a + b) * 0.5
	var v := b - a
	mesh.quaternion = Quaternion(Vector3.UP, v.normalized()) if v.length() > 0.001 else Quaternion.IDENTITY
	mesh.scale = Vector3(width, v.length() + width * 0.35, width if depth < 0 else depth)

func pose(exercise: int, height: float, sway: float, form: float, mass: float, muscles: Array) -> void:
	var p := clampf(height, 0, 1)
	var hip := Vector3(0, 1.0 + p * 0.94, 0.10 + sway * 0.20)
	var shoulder := hip + Vector3(0, 0.53, 0)
	var knee := hip + Vector3(0, -0.43, 0.06)
	var ankle := knee + Vector3(0, -0.42, 0.02)
	var head := shoulder + Vector3(0, 0.23, 0)
	var hand := Vector3(0, 2.65, 0)
	if exercise == 1:
		hip = Vector3(0, 0.24 + p * 0.38, 0.86)
		shoulder = Vector3(0, 0.23 + p * 0.43, 0.24)
		knee = hip + Vector3(0, -0.08 - p * 0.12, 0.46)
		ankle = Vector3(0, 0.085, 1.76)
		head = shoulder + Vector3(0, 0.10, -0.24)
		hand = Vector3(0, 0.09, 0.12)
	elif exercise == 2:
		hip = Vector3(0, 0.99 + p * 1.52, 0.10 - maxf(0, p - 0.57) * 1.25)
		shoulder = hip + Vector3(0, 0.53, -maxf(0, p - 0.57) * 0.40)
		knee = hip + Vector3(0, -0.43, 0.06)
		ankle = knee + Vector3(0, -0.42, 0.02)
		head = shoulder + Vector3(0, 0.23, 0)
	elif exercise == 3:
		hip = Vector3(0, 1.48, 0.10)
		shoulder = hip + Vector3(0, 0.53, 0)
		var angle := p * PI * 0.5 * form
		knee = hip + Vector3(0, -cos(angle) * 0.43, sin(angle) * 0.43)
		ankle = knee + Vector3(0, -cos(angle) * 0.42, sin(angle) * 0.42)
		head = shoulder + Vector3(0, 0.23, 0)
	elif exercise == 4:
		var angle := p * form * PI * 0.5
		shoulder = Vector3(0, 2.08, 0.18)
		var axis := Vector3(0, -cos(angle), sin(angle))
		hip = shoulder + axis * 0.53
		knee = hip + axis * 0.43
		ankle = knee + axis * 0.42
		head = shoulder - axis * 0.23
	var back := 0.30 + float(muscles[0]) * 0.0014
	var chest := 0.22 + float(muscles[1]) * 0.0013
	var arm := 0.095 + (float(muscles[3]) + float(muscles[4])) * 0.0007
	limb("torso", hip, shoulder, back + 0.08, chest)
	joint("pelvis", hip, Vector3(0.30, 0.20, 0.22))
	limb("neck", shoulder, head, 0.12)
	joint("head", head, Vector3(0.20, 0.27, 0.22))
	for sign_value in [-1, 1]:
		var suffix := "_l" if sign_value < 0 else "_r"
		var s := shoulder + Vector3(sign_value * 0.22, 0, 0)
		var h := hand + Vector3(sign_value * 0.31, 0, 0)
		var mid := (s + h) * 0.5
		var dist := s.distance_to(h)
		var bend := sqrt(maxf(0, 0.32 * 0.32 - dist * dist * 0.25))
		var elbow := mid + Vector3(sign_value * bend * 0.3, -bend * 0.35, bend * 0.92)
		limb("upper" + suffix, s, elbow, arm + 0.02)
		limb("fore" + suffix, elbow, h, arm)
		joint("hand" + suffix, h, Vector3(0.09, 0.11, 0.10))
		var offset := Vector3(sign_value * 0.105, 0, 0)
		limb("thigh" + suffix, hip + offset, knee + offset, 0.17)
		limb("shin" + suffix, knee + offset, ankle + offset, 0.12)
		joint("foot" + suffix, ankle + offset + Vector3(0, -0.025, 0.06), Vector3(0.13, 0.12, 0.26))
	parts["belt"].visible = mass > 0
	parts["weight"].visible = mass > 0
	joint("belt", hip, Vector3(0.34, 0.09, 0.25))
	joint("weight", hip + Vector3(0, -0.24, -0.14), Vector3(0.25 + mass * 0.003, 0.24, 0.09))
