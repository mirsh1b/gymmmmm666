extends Node3D
# Real indexed body topology, adapted from the CC0 MakeHuman assets.
# Four skin weights per vertex; the existing workout controller drives
# the anatomical joints. Growth changes the mesh, never its skeleton height.
const DATA_DIR = "res://assets/body/"
const BONES = ["torso", "head", "upper_r", "fore_r", "hand_r", "thigh_r", "shin_r", "foot_r", "upper_l", "fore_l", "hand_l", "thigh_l", "shin_l", "foot_l"]
var loaded: bool = false
var rig: Skeleton3D
var body: MeshInstance3D
var rows: Array = []
var faces: Array[PackedInt32Array] = []
var rest_a: PackedVector3Array = PackedVector3Array()
var rest_b: PackedVector3Array = PackedVector3Array()
var base_vertices: PackedVector3Array = PackedVector3Array()
var mid_vertices: PackedVector3Array = PackedVector3Array()
var full_vertices: PackedVector3Array = PackedVector3Array()
var shape_anchors: Array = []
var shape_eyes: Array = []
var finger_data: Dictionary = {}
var bone_names: Array = []
var binds: Skin
var last_target_errors: PackedFloat32Array = PackedFloat32Array([0.0,0.0])
var last_shoulder_corrections: PackedFloat32Array = PackedFloat32Array([0.0,0.0])
var bone_indices: PackedInt32Array = PackedInt32Array()
var bone_weights: PackedFloat32Array = PackedFloat32Array()
var masks: Array[PackedFloat32Array] = []
var tints: PackedColorArray = PackedColorArray()
var material_slots: Array[Material] = []
var last_growth: Array = []
var eye_nodes: Array[Node3D] = []
var eye_centers: PackedVector3Array = PackedVector3Array()

func read_data(path: String) -> Variant:
	if not FileAccess.file_exists(DATA_DIR + path):
		return null
	var file: FileAccess = FileAccess.open(DATA_DIR + path, FileAccess.READ)
	if file == null:
		return null
	return JSON.parse_string(file.get_as_text())

func vector_from(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))

func _ready() -> void:
	var meta: Variant = read_data("meta.json")
	if not meta is Dictionary:
		push_warning("Missing character metadata. Using legacy athlete.")
		return
	for i in range(6):
		var data: Variant = read_data("vertices_%d.json" % i)
		if not data is Array:
			push_warning("Missing character vertex chunk.")
			return
		rows.append_array(data)
	if rows.size() != int(meta["count"]):
		push_warning("Character vertex count mismatch.")
		return
	for i in range(3):
		var data: Variant = read_data("faces_%d.json" % i)
		if not data is Array or data.size() % 3 != 0:
			push_warning("Invalid character triangles.")
			return
		var ix: PackedInt32Array = PackedInt32Array()
		for value in data:
			var index: int = int(value)
			if index < 0 or index >= rows.size():
				return
			ix.append(index)
		faces.append(ix)
	var shape_meta: Variant = read_data("shape_meta.json")
	if not shape_meta is Dictionary:
		push_warning("Missing v0.5 shape anchors.")
		return
	shape_anchors = shape_meta["anchors"]
	shape_eyes = shape_meta["eyes"]
	var shape_rows: Array = []
	for i in range(3):
		var data: Variant = read_data("shape_%d.json" % i)
		if not data is Array:
			return
		shape_rows.append_array(data)
	if shape_rows.size() != rows.size():
		return
	var finger_asset: Variant = read_data("fingers.json")
	if not finger_asset is Dictionary:
		push_warning("Missing finger rig.")
		return
	finger_data = finger_asset
	bone_names = BONES.duplicate()
	bone_names.append_array(finger_data["names"])
	var skin_rows: Array = []
	for i in range(3):
		var data: Variant = read_data("skin_%d.json" % i)
		if not data is Array:
			return
		skin_rows.append_array(data)
	if skin_rows.size() != rows.size():
		return
	for anchor in shape_anchors[0]:
		rest_a.append(vector_from(anchor[0]))
		rest_b.append(vector_from(anchor[1]))
	if rest_a.size() != BONES.size():
		return
	for anchor in finger_data["anchors"]:
		rest_a.append(vector_from(anchor[0]))
		rest_b.append(vector_from(anchor[1]))
	if rest_a.size() != bone_names.size():
		return
	for i in range(rows.size()):
		var row: Array = rows[i]
		var shape: Array = shape_rows[i]
		var p: Vector3 = Vector3(float(shape[0]),float(shape[1]),float(shape[2])) / 100000.0
		base_vertices.append(p)
		mid_vertices.append(Vector3(float(shape[3]),float(shape[4]),float(shape[5])) / 100000.0)
		full_vertices.append(Vector3(float(shape[6]),float(shape[7]),float(shape[8])) / 100000.0)
		var skin_row: Array = skin_rows[i]
		var total: float = 0.0
		for j in range(4):
			bone_indices.append(int(skin_row[j]))
			total += float(skin_row[4 + j])
		for j in range(4):
			bone_weights.append(float(skin_row[4 + j]) / maxf(total, 1.0))
		masks.append(region_mask(row, p))
		tints.append(skin_tint(p))
	rig = Skeleton3D.new()
	rig.name = "AnatomicalRig"
	add_child(rig)
	binds = Skin.new()
	for i in range(bone_names.size()):
		rig.add_bone(str(bone_names[i]))
		var rest: Transform3D = Transform3D(basis_along(rest_a[i],rest_b[i],Vector3.BACK),rest_a[i])
		rig.set_bone_rest(i, rest)
		rig.set_bone_pose_position(i,rest.origin)
		rig.set_bone_pose_rotation(i,rest.basis.get_rotation_quaternion())
		binds.add_bind(i, rest.affine_inverse())
	body = MeshInstance3D.new()
	body.name = "ContinuousBody"
	add_child(body)
	body.skin = binds
	body.skeleton = body.get_path_to(rig)
	body.custom_aabb = AABB(Vector3(-2,-1,-2), Vector3(4,5,4))
	var skin_mat: ShaderMaterial = ShaderMaterial.new()
	skin_mat.shader = preload("res://assets/body/athlete_skin.gdshader")
	material_slots.append(skin_mat)
	var cloth: StandardMaterial3D = StandardMaterial3D.new()
	cloth.albedo_color = Color("#19232d")
	cloth.roughness = 0.94
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_slots.append(cloth)
	var shoe: StandardMaterial3D = StandardMaterial3D.new()
	shoe.albedo_color = Color("#323a43")
	shoe.roughness = 0.86
	shoe.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_slots.append(shoe)
	for e in shape_eyes[0]:
		var c: Vector3 = vector_from(e)
		eye_centers.append(c)
		var root: Node3D = Node3D.new()
		add_child(root)
		eye_nodes.append(root)
		make_eye(root)
	loaded = true
	update_growth([0.0,0.0,0.0,0.0,0.0,0.0])

func make_eye(root: Node3D) -> void:
	var whites: MeshInstance3D = MeshInstance3D.new()
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = 0.0125
	ball.height = 0.025
	whites.mesh = ball
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color("#d4c9b9")
	mat.roughness = 0.28
	whites.material_override = mat
	root.add_child(whites)
	var iris: MeshInstance3D = MeshInstance3D.new()
	var disc: SphereMesh = SphereMesh.new()
	disc.radius = 0.0045
	disc.height = 0.009
	iris.mesh = disc
	var iris_mat: StandardMaterial3D = StandardMaterial3D.new()
	iris_mat.albedo_color = Color("#362b23")
	iris_mat.roughness = 0.32
	iris.material_override = iris_mat
	root.add_child(iris)
	iris.position.z = -0.0105
	iris.scale.z = 0.35

# Six local channels: lats/back, pecs, delts, biceps, triceps, core.
# Official weights identify limbs; spatial masks split the continuous torso
# and opposite sides of the upper arm. Head and hand proportions stay stable.
# Continuous convex region weights. Full growth always reproduces
# the approved 100 kg control mesh, without procedural bump functions.
func region_mask(row: Array,p: Vector3) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array([0.0,0.0,0.0,0.0,0.0,0.0])
	for j in range(4):
		var id: int = int(row[6+j])
		var w: float = float(row[10+j])/10000.0
		if w <= 0.0:
			continue
		if id == 0:
			var upper: float = smoothstep(1.02,1.30,p.y)
			var front: float = 1.0-smoothstep(-0.085,0.015,p.z)
			var delt: float = smoothstep(0.13,0.22,absf(p.x))*smoothstep(1.26,1.44,p.y)*0.45
			out[0] += w*upper*(1.0-front)*(1.0-delt)
			out[1] += w*upper*front*(1.0-delt)
			out[2] += w*delt
			out[5] += w*(1.0-upper)*(1.0-delt)
		elif id in [2,8]:
			var shoulder: float = smoothstep(1.24,1.46,p.y)*0.75
			var front: float = 1.0-smoothstep(-0.055,0.025,p.z)
			out[2] += w*shoulder
			out[3] += w*(1.0-shoulder)*front
			out[4] += w*(1.0-shoulder)*(1.0-front)
		elif id in [3,4,9,10]:
			out[3] += w*0.65
			out[4] += w*0.35
		elif id == 1:
			# Neck blends with traps, facial shape stays close to the source.
			out[0] += w*0.55
			out[2] += w*0.45
		else:
			# No leg-specific exercise stat in v0.4: lower body follows core
			# and whole-body conditioning rather than unrelated arm-only work.
			out[5] += w*0.70
			for k in range(5):
				out[k] += w*0.06
	var total: float = 0.0
	for k in range(6):
		total += out[k]
	for k in range(6):
		out[k] /= maxf(total,0.00001)
	return out

func shape_at(a: Vector3,b: Vector3,c: Vector3,t: float) -> Vector3:
	t = clampf(t,0.0,1.0)
	return a.lerp(b,t*2.0) if t <= 0.5 else b.lerp(c,(t-0.5)*2.0)

func channel_for_bone(index: int,g: Array) -> float:
	var mean: float = 0.0
	for value in g:
		mean += float(value)/6.0
	if index == 0:
		return float(g[0])*0.45+float(g[1])*0.35+float(g[5])*0.20
	if index == 1:
		return (float(g[0])+float(g[2]))*0.5
	var segment: int = (index-2)%6
	if segment <= 2:
		return float(g[0])*0.45+float(g[2])*0.55
	return float(g[5])*0.70+mean*0.30

func update_bind_anchors(g: Array) -> void:
	for i in range(BONES.size()):
		var t: float = channel_for_bone(i,g)
		rest_a[i] = shape_at(vector_from(shape_anchors[0][i][0]),vector_from(shape_anchors[1][i][0]),vector_from(shape_anchors[2][i][0]),t)
		rest_b[i] = shape_at(vector_from(shape_anchors[0][i][1]),vector_from(shape_anchors[1][i][1]),vector_from(shape_anchors[2][i][1]),t)
		var rest: Transform3D = Transform3D(basis_along(rest_a[i],rest_b[i],Vector3.BACK),rest_a[i])
		rig.set_bone_rest(i,rest)
		binds.set_bind_pose(i,rest.affine_inverse())
	for i in range(30):
		var side: int = 0 if i < 15 else 1
		var hand_index: int = 4+side*6
		var shift: Vector3 = rest_a[hand_index]-vector_from(shape_anchors[0][hand_index][0])
		var index: int = 14+i
		rest_a[index] = vector_from(finger_data["anchors"][i][0])+shift
		rest_b[index] = vector_from(finger_data["anchors"][i][1])+shift
		var rest: Transform3D = Transform3D(basis_along(rest_a[index],rest_b[index],Vector3.BACK),rest_a[index])
		rig.set_bone_rest(index,rest)
		binds.set_bind_pose(index,rest.affine_inverse())
	for i in range(eye_centers.size()):
		eye_centers[i] = shape_at(vector_from(shape_eyes[0][i]),vector_from(shape_eyes[1][i]),vector_from(shape_eyes[2][i]),channel_for_bone(1,g))

func skin_tint(p: Vector3) -> Color:
	var warm: float = sin(p.y*11.0+p.x*13.0)*0.018
	var c: Color = Color(0.68+warm,0.42+warm*0.7,0.30+warm*0.5)
	var cheek: float = exp(-pow((absf(p.x)-0.055)/0.032,2.0)-pow((p.y-1.64)/0.045,2.0)) * (1.0-smoothstep(-0.12,-0.07,p.z))
	c = c.lerp(Color("#bd7864"),cheek*0.30)
	var lip: float = exp(-pow(p.x/0.038,4.0)-pow((p.y-1.60)/0.012,2.0)) * (1.0-smoothstep(-0.15,-0.09,p.z))
	c = c.lerp(Color("#97564e"),lip*0.70)
	return c

func growth_changed(g: Array) -> bool:
	if last_growth.size() != 6:
		return true
	for i in range(6):
		if absf(float(g[i])-float(last_growth[i])) > 0.002:
			return true
	return false

func update_growth(g: Array) -> void:
	if not loaded or not growth_changed(g):
		return
	last_growth = g.duplicate()
	update_bind_anchors(g)
	var vertices: PackedVector3Array = PackedVector3Array()
	vertices.resize(base_vertices.size())
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(base_vertices.size())
	var rest_uv: PackedVector2Array = PackedVector2Array()
	var detail_uv: PackedVector2Array = PackedVector2Array()
	rest_uv.resize(base_vertices.size())
	detail_uv.resize(base_vertices.size())
	for i in range(base_vertices.size()):
		var p: Vector3 = base_vertices[i]
		var mask: PackedFloat32Array = masks[i]
		var amount: float = 0.0
		for k in range(6):
			amount += mask[k]*clampf(float(g[k]),0.0,1.0)
		vertices[i] = shape_at(p,mid_vertices[i],full_vertices[i],amount)
		rest_uv[i] = Vector2(p.x,p.y)
		detail_uv[i] = Vector2(p.z,amount)
	for ix in faces:
		for i in range(0,ix.size(),3):
			var a: int = ix[i]
			var b: int = ix[i+1]
			var c: int = ix[i+2]
			# Source OBJ was reflected from +Z front to -Z front:
			# reflected triangle winding is Godot's clockwise convention.
			var n: Vector3 = (vertices[c]-vertices[a]).cross(vertices[b]-vertices[a])
			normals[a] += n
			normals[b] += n
			normals[c] += n
	for i in range(normals.size()):
		normals[i] = normals[i].normalized() if normals[i].length_squared()>0.0000000001 else Vector3.UP
	var mesh: ArrayMesh = ArrayMesh.new()
	for surface in range(faces.size()):
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_TEX_UV] = rest_uv
		arrays[Mesh.ARRAY_TEX_UV2] = detail_uv
		arrays[Mesh.ARRAY_BONES] = bone_indices
		arrays[Mesh.ARRAY_WEIGHTS] = bone_weights
		arrays[Mesh.ARRAY_INDEX] = faces[surface]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface,material_slots[surface])
	body.mesh = mesh

func basis_along(a: Vector3,b: Vector3,reference: Vector3) -> Basis:
	var y: Vector3 = (b-a).normalized()
	if y.length_squared()<0.0001:
		y = Vector3.UP
	var z: Vector3 = reference-y*reference.dot(y)
	if z.length_squared()<0.001:
		z = Vector3.RIGHT-y*Vector3.RIGHT.dot(y)
	z = z.normalized()
	var x: Vector3 = y.cross(z).normalized()
	return Basis(x,y,x.cross(y).normalized())

func drive_bone(index: int, a: Vector3, b: Vector3, back: Vector3, stretch: bool = true) -> Transform3D:
	var source: Basis = basis_along(rest_a[index],rest_b[index],Vector3.BACK)
	var target: Basis = basis_along(a,b,back)
	var length_ratio: float = clampf(a.distance_to(b)/maxf(rest_a[index].distance_to(rest_b[index]),0.001),0.70,1.22) if stretch else 1.0
	# Rest basis points along the anatomical bone; scale only along that axis.
	rig.set_bone_pose_position(index,a)
	rig.set_bone_pose_rotation(index,target.get_rotation_quaternion())
	rig.set_bone_pose_scale(index,Vector3(1.0,length_ratio,1.0))
	var deformation: Basis = target*Basis.from_scale(Vector3(1.0,length_ratio,1.0))*source.transposed()
	return Transform3D(deformation,a-deformation*rest_a[index])

func solve_elbow(s: Vector3,wrist: Vector3,pole: Vector3,l1: float,l2: float) -> Vector3:
	var d: Vector3 = wrist-s
	var raw: float = maxf(0.0001,d.length())
	var axis: Vector3 = d/raw
	var length: float = clampf(raw,absf(l1-l2)+0.001,l1+l2-0.001)
	var projection: float = (l1*l1-l2*l2+length*length)/(2.0*length)
	var bend: float = sqrt(maxf(0.0,l1*l1-projection*projection))
	var direction: Vector3 = pole-axis*pole.dot(axis)
	if direction.length_squared()<0.0001:
		direction = Vector3.RIGHT-axis*axis.x
	return s+axis*projection+direction.normalized()*bend

func hand_axis(exercise: int,grip: int,back: Vector3,s: Vector3,h: Vector3) -> Vector3:
	if exercise == 2:
		var turnover: float = smoothstep(h.y-0.09,h.y+0.24,s.y)
		var angle: float = lerpf(0.36,PI-0.30,turnover)
		return Vector3(0,cos(angle),-sin(angle))
	if exercise in [0,3,4]:
		return Vector3(0,0.86,0.51 if exercise==0 and grip==2 else -0.51).normalized()
	if exercise == 1:
		return Vector3(0,-0.26,-0.97).normalized()
	if exercise == 5:
		return Vector3(0,-0.60,-0.80).normalized()
	if exercise == 6:
		return Vector3(0,0.90,-0.43).normalized()
	return (h-s).normalized()

# The palm reference frame is anatomical, not an arbitrary world-Z axis.
func desired_palm(exercise: int,grip: int,side: float,direction: Vector3) -> Vector3:
	var normal: Vector3 = Vector3(-side,0,0)
	if exercise in [0,2,3,4]:
		normal = Vector3(0,direction.z,-direction.y)
		if exercise==0 and grip==2:
			normal = Vector3(0,-direction.z,direction.y)
	elif exercise in [1,5]:
		normal = Vector3.DOWN
	elif exercise==6:
		normal = Vector3(0,0.45,0.89)
	normal = normal-direction*normal.dot(direction)
	if normal.length_squared()<0.0001:
		normal = Vector3.BACK-direction*direction.z
	return normal.normalized()

func drive_hand(index: int,side: int,wrist: Vector3,direction: Vector3,palm: Vector3) -> Transform3D:
	var source_palm: Vector3 = vector_from(finger_data["palms"][side])
	var source_frame: Basis = basis_along(rest_a[index],rest_b[index],source_palm)
	var target_frame: Basis = basis_along(wrist,wrist+direction,palm)
	var deformation: Basis = target_frame*source_frame.transposed()
	var rest_frame: Basis = basis_along(rest_a[index],rest_b[index],Vector3.BACK)
	var t: Transform3D = Transform3D(deformation,wrist-deformation*rest_a[index])
	rig.set_bone_pose_position(index,wrist)
	rig.set_bone_pose_rotation(index,(deformation*rest_frame).get_rotation_quaternion())
	rig.set_bone_pose_scale(index,Vector3.ONE)
	return t

func curl_fingers(side: int,hand_t: Transform3D,exercise: int) -> void:
	var amount: float = 0.0
	if exercise in [0,2,3,4,5]:
		amount = 0.76
	elif exercise == 6:
		amount = 0.93
	elif exercise == -1:
		amount = 0.14
	elif exercise == 7:
		amount = 0.03
	var angles: Array = [48.0,65.0,34.0]
	for digit in range(5):
		var chain: Transform3D = hand_t
		for segment in range(3):
			var id: int = side*15+digit*3+segment
			var index: int = 14+id
			var axis: Vector3 = vector_from(finger_data["axes"][id]).normalized()
			var angle: float = deg_to_rad(float(angles[segment]))*amount
			if digit == 0:
				angle *= 0.47
			var rotation: Basis = Basis(axis,angle)
			var pivot: Vector3 = rest_a[index]
			chain = chain*Transform3D(rotation,pivot-rotation*pivot)
			var rest_frame: Basis = basis_along(rest_a[index],rest_b[index],Vector3.BACK)
			rig.set_bone_pose_position(index,chain*pivot)
			rig.set_bone_pose_rotation(index,(chain.basis*rest_frame).get_rotation_quaternion())
			rig.set_bone_pose_scale(index,Vector3.ONE)

func apply_pose(hip: Vector3, shoulder: Vector3, head: Vector3, knees: Array, ankles: Array, hands: Array, g: Array, exercise: int, grip: int) -> void:
	if not loaded:
		return
	update_growth(g)
	var up: Vector3 = (shoulder-hip).normalized()
	var back: Vector3 = Vector3.RIGHT.cross(up).normalized()
	# The bench pose faces up. The prone exercises face down.
	if exercise==6:
		back = -back
	drive_bone(0,hip,shoulder,back)
	var head_t: Transform3D = drive_bone(1,shoulder,head,back,false)
	for i in range(eye_nodes.size()):
		eye_nodes[i].transform = Transform3D(head_t.basis,head_t*eye_centers[i])
	for i in range(2):
		var side: float = -1.0 if i==0 else 1.0
		var x: Vector3 = Vector3.RIGHT*side
		var offset: int = 2+i*6
		var upper_width: float = absf(rest_a[offset].x)
		var s: Vector3 = shoulder+x*upper_width
		var h: Vector3 = hands[i]
		var pole: Vector3 = x*(0.9 if grip==1 or exercise==6 else 0.30)+back*0.7
		if exercise==-1:
			pole = back*0.4+x*0.18
		elif exercise==6:
			pole = x-Vector3.UP
		elif exercise==0 and grip==2:
			pole = back*0.8-x*0.1
		elif exercise==1 or exercise==5:
			pole = x*0.25+back
		var direction: Vector3 = hand_axis(exercise,grip,back,s,h)
		var palm: Vector3 = desired_palm(exercise,grip,side,direction)
		var palm_offset: float = rest_a[offset+2].distance_to(rest_b[offset+2])*0.52
		var grip_radius: float = 0.0
		if exercise in [0,2,3,4]:
			grip_radius = 0.030
		elif exercise == 6:
			grip_radius = 0.018
		# Rail and floor targets already include their surface height.
		var wrist: Vector3 = h-direction*palm_offset-palm*grip_radius
		var l1: float = rest_a[offset].distance_to(rest_b[offset])
		var l2: float = rest_a[offset+1].distance_to(rest_b[offset+1])
		# Existing animation controller sometimes puts the shoulder outside
		# reach. Move the shoulder toward the locked grip rather than stretch
		# the hand away from the bar. Remaining correction is exposed in tests.
		var reach: float = s.distance_to(wrist)
		last_shoulder_corrections[i] = maxf(0.0,reach-(l1+l2-0.003))
		if reach > l1+l2-0.003:
			s = s.move_toward(wrist,last_shoulder_corrections[i])
		var e: Vector3 = solve_elbow(s,wrist,pole,l1,l2)
		drive_bone(offset,s,e,back)
		drive_bone(offset+1,e,wrist,back)
		var hand_t: Transform3D = drive_hand(offset+2,i,wrist,direction,palm)
		curl_fingers(i,hand_t,exercise)
		var rest_palm: Vector3 = rest_a[offset+2].lerp(rest_b[offset+2],0.52)
		var source_palm: Vector3 = vector_from(finger_data["palms"][i])
		var source_direction: Vector3 = (rest_b[offset+2]-rest_a[offset+2]).normalized()
		source_palm = (source_palm-source_direction*source_palm.dot(source_direction)).normalized()
		last_target_errors[i] = (hand_t*(rest_palm+source_palm*grip_radius)).distance_to(h)
		var thigh: Vector3 = hip+x*absf(rest_a[offset+3].x)
		var k: Vector3 = knees[i]
		var a: Vector3 = ankles[i]
		drive_bone(offset+3,thigh,k,back)
		drive_bone(offset+4,k,a,back)
		var toe: Vector3 = a+Vector3(0,-0.035,-0.085)
		if exercise in [0,2,3,4,7]:
			toe = a-up*0.06-back*0.055
		drive_bone(offset+5,a,toe,Vector3.UP,false)
