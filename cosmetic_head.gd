extends Node3D
const Catalog = preload("res://cosmetic_catalog.gd")
var cap: Node3D
var headphones: Node3D
var cap_mat := StandardMaterial3D.new()
var phone_mat := StandardMaterial3D.new()
var pad_mat := StandardMaterial3D.new()
var brim: MeshInstance3D
var beanie: Node3D
var band: Node3D
var visor: Node3D
var bucket: Node3D
var buds: Node3D
var accent_mat := StandardMaterial3D.new()
var cap_badge: MeshInstance3D
var phone_badges: Array[MeshInstance3D] = []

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

func ring(parent: Node3D, y: float, rx: float, rz: float, thickness: float, mat: Material) -> void:
	for i in range(24):
		var a := TAU*float(i)/24.0
		var b := TAU*float(i+1)/24.0
		tube(parent,Vector3(cos(a)*rx,y,-0.032+sin(a)*rz),Vector3(cos(b)*rx,y,-0.032+sin(b)*rz),thickness,mat)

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
	accent_mat.albedo_color = Color("#c5a15e")
	accent_mat.roughness = 0.46
	cap_badge = ellipsoid(cap,Vector3(0.041,0.027,0.007),Vector3(0,1.756,-0.140),accent_mat)
	beanie = Node3D.new()
	add_child(beanie)
	ellipsoid(beanie,Vector3(0.184,0.146,0.202),Vector3(0,1.752,-0.032),cap_mat)
	ring(beanie,1.710,0.088,0.096,0.010,cap_mat)
	band = Node3D.new()
	add_child(band)
	for y in [1.708,1.718,1.728]:
		ring(band,float(y),0.088,0.095,0.006,cap_mat)
	visor = Node3D.new()
	add_child(visor)
	for y in [1.708,1.720]:
		ring(visor,float(y),0.090,0.097,0.007,cap_mat)
	ellipsoid(visor,Vector3(0.172,0.017,0.147),Vector3(0,1.716,-0.147),cap_mat)
	bucket = Node3D.new()
	add_child(bucket)
	ellipsoid(bucket,Vector3(0.182,0.125,0.199),Vector3(0,1.753,-0.032),cap_mat)
	ellipsoid(bucket,Vector3(0.257,0.026,0.276),Vector3(0,1.713,-0.032),cap_mat)
	buds = Node3D.new()
	add_child(buds)
	for side in [-1,1]:
		var x := float(side)
		ellipsoid(buds,Vector3(0.022,0.028,0.025),Vector3(x*0.085,1.666,-0.041),phone_mat)
		ellipsoid(buds,Vector3(0.013,0.037,0.012),Vector3(x*0.092,1.649,-0.043),phone_mat)
		phone_badges.append(ellipsoid(headphones,Vector3(0.006,0.038,0.033),Vector3(x*0.125,1.667,-0.028),accent_mat))
	set_items(0,0)

func set_items(cap_id: int, phone_id: int) -> void:
	cap.visible = cap_id in [1,2,3,8,9]
	beanie.visible = cap_id==4
	band.visible = cap_id==5
	visor.visible = cap_id==6
	bucket.visible = cap_id==7
	headphones.visible = phone_id in [1,2,3,7,8,9]
	buds.visible = phone_id in [4,5,6]
	cap_mat.albedo_color = Catalog.COLORS[2][cap_id]
	phone_mat.albedo_color = Catalog.COLORS[3][phone_id]
	brim.position.z = 0.057 if cap_id == 3 else -0.145
	cap_badge.visible = cap_id==9
	for badge in phone_badges:
		badge.visible = phone_id==9
