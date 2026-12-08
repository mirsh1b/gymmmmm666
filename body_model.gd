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
var deltas: PackedVector3Array = PackedVector3Array()
var bone_indices: PackedInt32Array = PackedInt32Array()
var bone_weights: PackedFloat32Array = PackedFloat32Array()
var masks: Array[PackedFloat32Array] = []
var tints: PackedColorArray = PackedColorArray()
var material_slots: Array[StandardMaterial3D] = []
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
	for anchor in meta["anchors"]:
		rest_a.append(vector_from(anchor[0]))
		rest_b.append(vector_from(anchor[1]))
	if rest_a.size() != BONES.size():
		return
	for row in rows:
		var p: Vector3 = Vector3(float(row[0]), float(row[1]), float(row[2])) / 100000.0
		var d: Vector3 = Vector3(float(row[3]), float(row[4]), float(row[5])) / 100000.0
		base_vertices.append(p)
		deltas.append(d)
		var total: float = 0.0
		for j in range(4):
			bone_indices.append(int(row[6 + j]))
			total += float(row[10 + j])
		for j in range(4):
			bone_weights.append(float(row[10 + j]) / maxf(total, 1.0))
		masks.append(region_mask(row, p))
		tints.append(skin_tint(p))
	rig = Skeleton3D.new()
	rig.name = "AnatomicalRig"
	add_child(rig)
	var binds: Skin = Skin.new()
	for i in range(BONES.size()):
		rig.add_bone(BONES[i])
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
	var skin_mat: StandardMaterial3D = StandardMaterial3D.new()
	skin_mat.albedo_color = Color.WHITE
	skin_mat.vertex_color_use_as_albedo = true
	skin_mat.roughness = 0.54
	skin_mat.metallic_specular = 0.35
	skin_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	for e in meta.get("eyes", []):
		var c: Vector3 = vector_from(e[0])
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
func region_mask(row: Array, p: Vector3) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array([0.0,0.0,0.0,0.0,0.0,0.0])
	for j in range(4):
		var id: int = int(row[6+j])
		var w: float = float(row[10+j]) / 10000.0
		if w <= 0.0 or id == 1:
			continue
		if id == 0:
			var upper: float = smoothstep(1.09,1.30,p.y)
			var front: float = 1.0 - smoothstep(-0.085,0.015,p.z)
			var shoulder: float = smoothstep(0.11,0.23,absf(p.x)) * smoothstep(1.25,1.44,p.y)
			out[0] += w * upper * (1.0-front) * (1.0-shoulder)
			out[1] += w * upper * front * (1.0-shoulder)
			out[2] += w * shoulder
			out[5] += w * (1.0-upper) * (1.0-shoulder)
		elif id in [2,8]:
			var shoulder: float = smoothstep(1.22,1.43,p.y)
			var front: float = 1.0-smoothstep(-0.045,0.035,p.z)
			out[2] += w * shoulder
			out[3] += w * (1.0-shoulder) * front
			out[4] += w * (1.0-shoulder) * (1.0-front)
		elif id in [3,9]:
			out[3] += w * 0.70
			out[4] += w * 0.30
		# Legs and head are not inflated by an unrelated upper-body workout.
	return out

# Additional athletic sculpt. These are continuous surface displacements,
# not separate visible muscle meshes.
func bell(x: float, center: float, width: float) -> float:
	var t: float = (x-center)/width
	return exp(-t*t)

func sculpt_delta(p: Vector3, mask: PackedFloat32Array, g: Array) -> Vector3:
	var d: Vector3 = Vector3.ZERO
	var x: float = absf(p.x)
	var side: float = signf(p.x)
	var front: float = 1.0-smoothstep(-0.09,-0.01,p.z)
	var back: float = smoothstep(-0.04,0.04,p.z)
	var pec: float = bell(x,0.083,0.076)*bell(p.y,1.30,0.087)*front*mask[1]*float(g[1])
	d.z -= pec*0.058
	d.x += side*pec*0.018
	var lats: float = bell(p.y,1.22,0.20)*bell(x,0.13,0.10)*mask[0]*float(g[0])
	d.x += side*lats*0.081
	d.z += back*lats*0.030
	var traps: float = bell(p.y,1.40,0.10)*bell(x,0.075,0.09)*back*mask[0]*float(g[0])
	d.z += traps*0.026
	var abs_shape: float = 0.0
	for center in [1.035,1.108,1.181]:
		abs_shape += bell(p.y,float(center),0.030)
	var core_shape: float = bell(x,0.045,0.026)*front*abs_shape*mask[5]*float(g[5])
	d.z -= core_shape*0.025
	# Upper arm and delt expand around the actual bone axis.
	var upper: int = 2 if p.x<0.0 else 8
	var a: Vector3 = rest_a[upper]
	var axis: Vector3 = rest_b[upper]-a
	var u: float = clampf((p-a).dot(axis)/maxf(axis.length_squared(),0.00001),0.0,1.0)
	var radial: Vector3 = p-(a+axis*u)
	if radial.length_squared()>0.0000001:
		var biceps: float = mask[3]*float(g[3])*bell(u,0.49,0.31)
		var triceps: float = mask[4]*float(g[4])*bell(u,0.40,0.38)
		var delt: float = mask[2]*float(g[2])*bell(u,0.11,0.38)
		d += radial.normalized()*(biceps*0.052+triceps*0.050+delt*0.047)
	return d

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
	var vertices: PackedVector3Array = PackedVector3Array()
	vertices.resize(base_vertices.size())
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(base_vertices.size())
	for i in range(base_vertices.size()):
		var p: Vector3 = base_vertices[i]
		var mask: PackedFloat32Array = masks[i]
		var amount: float = 0.0
		for k in range(6):
			amount += mask[k]*clampf(float(g[k]),0.0,1.0)
		var d: Vector3 = deltas[i]
		# Keep growth clearly readable at third-person distance. Use a stronger
		# transverse deformation, not longer bones or a bigger head.
		d.x *= 1.28
		d.z *= 1.28
		d.y *= 0.35
		vertices[i] = p+d*amount+sculpt_delta(p,mask,g)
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

func elbow(s: Vector3,h: Vector3,pole: Vector3) -> Vector3:
	var d: Vector3 = h-s
	var length: float = maxf(0.001,d.length())
	var axis: Vector3 = d/length
	var direction: Vector3 = pole-axis*pole.dot(axis)
	if direction.length_squared()<0.0001:
		direction = Vector3.RIGHT-axis*axis.x
	var bend: float = sqrt(maxf(0.0,0.280*0.280-length*length*0.25))
	return (s+h)*0.5+direction.normalized()*bend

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
		var upper_width: float = 0.187 + float(g[0])*0.028 + float(g[2])*0.016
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
		var e: Vector3 = elbow(s,h,pole)
		var direction: Vector3 = (h-e).normalized()
		var wrist: Vector3 = h-direction*0.045
		drive_bone(offset,s,e,back)
		drive_bone(offset+1,e,wrist,back)
		var hand_back: Vector3 = -back if exercise==0 and grip==2 else back
		drive_bone(offset+2,wrist,h+direction*0.06,hand_back)
		var thigh: Vector3 = hip+x*0.105
		var k: Vector3 = knees[i]
		var a: Vector3 = ankles[i]
		drive_bone(offset+3,thigh,k,back)
		drive_bone(offset+4,k,a,back)
		var toe: Vector3 = a+Vector3(0,-0.035,-0.085)
		if exercise in [0,2,3,4,7]:
			toe = a-up*0.06-back*0.055
		drive_bone(offset+5,a,toe,Vector3.UP,false)
