extends Node3D
const Catalog = preload("res://cosmetic_catalog.gd")
var cap: Node3D
var headphones: Node3D
var cap_mat := StandardMaterial3D.new()
var phone_mat := StandardMaterial3D.new()
var pad_mat := StandardMaterial3D.new()
var brim: MeshInstance3D

func ellipsoid(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 0.5
	shape.height = 1.0
	shape.radial_segments = 24
	shape.rings = 12
	node.mesh = shape
	node.scale = size
	node.position = pos
	node.material_override = mat
	parent.add_child(node)
	return node

func tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var node := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = a.distance_to(b)
	shape.radial_segments = 10
	node.mesh = shape
	node.position = (a+b)*0.5
	node.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	node.material_override = mat
	parent.add_child(node)

func _ready() -> void:
	cap_mat.roughness = 0.88
	phone_mat.roughness = 0.48
	pad_mat.albedo_color = Color("#17181a")
	pad_mat.roughness = 0.96
	cap = Node3D.new()
	add_child(cap)
	ellipsoid(cap,Vector3(0.171,0.125,0.192),Vector3(0,1.755,-0.047),cap_mat)
	brim = ellipsoid(cap,Vector3(0.163,0.018,0.145),Vector3(0,1.72,-0.145),cap_mat)
	headphones = Node3D.new()
	add_child(headphones)
	for side in [-1,1]:
		var x := float(side)
		ellipsoid(headphones,Vector3(0.036,0.085,0.070),Vector3(x*0.087,1.667,-0.028),pad_mat)
		ellipsoid(headphones,Vector3(0.034,0.076,0.064),Vector3(x*0.106,1.667,-0.028),phone_mat)
	for i in range(16):
		var a := PI*float(i)/16.0
		var b := PI*float(i+1)/16.0
		tube(headphones,Vector3(cos(a)*0.108,1.679+sin(a)*0.162,-0.028),Vector3(cos(b)*0.108,1.679+sin(b)*0.162,-0.028),0.009,phone_mat)
	set_items(0,0)

func set_items(cap_id: int, phone_id: int) -> void:
	cap.visible = cap_id > 0
	headphones.visible = phone_id > 0
	cap_mat.albedo_color = Catalog.COLORS[2][cap_id]
	phone_mat.albedo_color = Catalog.COLORS[3][phone_id]
	brim.position.z = 0.057 if cap_id == 3 else -0.145
