extends Node3D
# Small stylized blood droplets, dark floor marks and dust. All are local
# presentation state, bounded and destroyed with the private sparring session.
const MAX_DROPS = 56
const MAX_MARKS = 24
var droplets: Array[Dictionary] = []
var marks: Array[MeshInstance3D] = []
var rng := RandomNumberGenerator.new()
var drop_mesh: SphereMesh
var mark_mesh: CylinderMesh
var red: StandardMaterial3D
var dark: StandardMaterial3D
var dust: StandardMaterial3D
var enabled := true

func _ready() -> void:
	rng.randomize()
	drop_mesh = SphereMesh.new()
	drop_mesh.radius = 0.5
	drop_mesh.height = 1.0
	drop_mesh.radial_segments = 6
	drop_mesh.rings = 3
	mark_mesh = CylinderMesh.new()
	mark_mesh.top_radius = 0.5
	mark_mesh.bottom_radius = 0.5
	mark_mesh.height = 0.002
	mark_mesh.radial_segments = 9
	red = material(Color("#9f2429"))
	dark = material(Color("#62232a"))
	dust = material(Color("#a69c88"))

func material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.88
	return m

func add_drop(point: Vector3, velocity: Vector3, size: float, is_blood: bool) -> void:
	if droplets.size()>=MAX_DROPS:
		# Recycle the oldest visual particle so a new impact is never silent.
		var oldest: Dictionary=droplets.pop_front()
		oldest.node.hide()
		oldest.node.queue_free()
	var node := MeshInstance3D.new()
	node.mesh = drop_mesh
	node.material_override = red if is_blood else dust
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_position = point
	node.scale = Vector3(size,size,size)
	droplets.append({"node":node,"v":velocity,"life":rng.randf_range(0.48,0.88),"size":size,"blood":is_blood})

func set_blood(value: bool) -> void:
	enabled = value
	if enabled:
		return
	for i in range(droplets.size()-1,-1,-1):
		if droplets[i].blood:
			droplets[i].node.hide()
			droplets[i].node.queue_free()
			droplets.remove_at(i)
	for stain in marks:
		stain.hide()
		stain.queue_free()
	marks.clear()

func hit(point: Vector3, direction: Vector3, heavy: bool, knockout: bool) -> void:
	if not enabled:
		return
	var n := 20 if knockout else (12 if heavy else 4)
	for i in range(n):
		var velocity := direction*rng.randf_range(0.75,2.1)+Vector3(rng.randf_range(-0.65,0.65),rng.randf_range(0.15,1.10),rng.randf_range(-0.65,0.65))
		add_drop(point,velocity,rng.randf_range(0.013,0.028)*(1.2 if knockout else 1.0),true)

func finish_burst(point: Vector3,knockout: bool) -> void:
	if not enabled:
		return
	# Dense stylized bursts reuse the existing bounded effect budget.
	var count: int=24 if knockout else 16
	for i in range(count):
		var angle: float=rng.randf_range(0.0,TAU)
		var velocity:=Vector3(cos(angle)*rng.randf_range(0.5,1.8),rng.randf_range(0.35,1.5),sin(angle)*rng.randf_range(0.5,1.8))
		add_drop(point,velocity,rng.randf_range(0.018,0.035),true)

func landing(point: Vector3) -> void:
	for i in range(10):
		var a := rng.randf_range(0.0,TAU)
		add_drop(point+Vector3(0,0.055,0),Vector3(cos(a),0.22,sin(a))*rng.randf_range(0.35,1.1),rng.randf_range(0.025,0.055),false)

func mark(point: Vector3, size: float) -> void:
	if not enabled:
		return
	if marks.size()>=MAX_MARKS:
		var oldest: MeshInstance3D = marks.pop_front()
		oldest.hide()
		oldest.queue_free()
	var node := MeshInstance3D.new()
	node.mesh = mark_mesh
	node.material_override = dark
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.global_position = Vector3(point.x,0.044+float(marks.size()%4)*0.0007,point.z)
	node.rotation.y = rng.randf_range(0.0,TAU)
	node.scale = Vector3(size*1.25,1.0,size*rng.randf_range(0.75,1.15))
	marks.append(node)

func step(dt: float) -> void:
	for i in range(droplets.size()-1,-1,-1):
		var d: Dictionary = droplets[i]
		var node: MeshInstance3D = d.node
		d.life -= dt
		var v: Vector3 = d.v
		v.y -= dt*(7.2 if d.blood else 2.4)
		d.v = v
		node.global_position += v*dt
		if node.global_position.y<=0.05 or float(d.life)<=0.0:
			if d.blood and node.global_position.y<=0.05:
				mark(node.global_position,float(d.size)*rng.randf_range(1.7,3.0))
			node.hide()
			node.queue_free()
			droplets.remove_at(i)
		elif not d.blood:
			node.scale = Vector3.ONE*float(d.size)*clampf(float(d.life)/0.35,0.0,1.0)
