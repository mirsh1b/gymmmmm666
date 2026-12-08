extends Node3D
const BodyModel=preload("res://body_model.gd")
# Bounded stylized blood droplets, directional splashes and persistent floor
# marks. Effects are presentation-only and die with the private fight session.
const MAX_DROPS = 180
const MAX_MARKS = 48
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
	drop_mesh.radial_segments = 8
	drop_mesh.rings = 4
	mark_mesh = CylinderMesh.new()
	mark_mesh.top_radius = 0.5
	mark_mesh.bottom_radius = 0.5
	mark_mesh.height = 0.002
	mark_mesh.radial_segments = 12
	red = material(Color("#b52a35"))
	red.roughness = 0.48
	dark = material(Color("#701820"))
	dark.roughness = 0.72
	dust = material(Color("#a69c88"))
	enabled=BodyModel.preferred_blood_visible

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
	node.scale = Vector3(size*0.78,size*0.78,size*(1.35 if is_blood else 1.0))
	if is_blood and velocity.length_squared()>0.001:
		var axis: Vector3=velocity.normalized()
		var up: Vector3=Vector3.FORWARD if absf(axis.dot(Vector3.UP))>0.92 else Vector3.UP
		node.look_at(point+axis,up)
	var life: float=rng.randf_range(0.58,1.08) if is_blood else rng.randf_range(0.28,0.44)
	droplets.append({"node":node,"v":velocity,"life":life,"size":size,"blood":is_blood})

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
	var axis: Vector3=direction.normalized()
	if axis.length_squared()<0.001:
		axis=Vector3.UP
	var count: int=30 if knockout else (18 if heavy else 7)
	for i in range(count):
		var velocity:=axis*rng.randf_range(0.90,2.55)+Vector3(rng.randf_range(-0.82,0.82),rng.randf_range(0.18,1.35),rng.randf_range(-0.82,0.82))
		add_drop(point,velocity,rng.randf_range(0.017,0.036)*(1.12 if knockout else 1.0),true)
	if knockout:
		splatter(point,0.18)
	elif heavy:
		splatter(point,0.12)

func finish_burst(point: Vector3,knockout: bool,direction: Vector3=Vector3.UP,hit_index: int=0) -> void:
	if not enabled:
		return
	# A finisher hit gets a fuller outward cone and a visible ground splatter.
	var axis: Vector3=direction.normalized()
	if axis.length_squared()<0.001:
		axis=Vector3.UP
	axis=(axis+Vector3.UP*0.52).normalized()
	var count: int=54 if knockout else 34
	for i in range(count):
		var spread:=Vector3(rng.randf_range(-0.95,0.95),rng.randf_range(-0.32,1.05),rng.randf_range(-0.95,0.95))
		var velocity: Vector3=(axis*0.82+spread*0.62).normalized()*rng.randf_range(1.0,3.2)
		add_drop(point,velocity,rng.randf_range(0.018,0.042)*(1.12 if knockout else 1.0),true)
	var stain_size: float=0.19 if knockout else (0.15 if hit_index==0 or hit_index==4 else 0.105)
	splatter(point,stain_size)

func splatter(point: Vector3,size: float) -> void:
	if not enabled:
		return
	mark(point,size)
	for i in range(3):
		var offset:=Vector3(rng.randf_range(-size*0.82,size*0.82),0.0,rng.randf_range(-size*0.82,size*0.82))
		mark(point+offset,size*rng.randf_range(0.20,0.38))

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
	var bounded: float=clampf(size,0.018,0.24)
	node.scale = Vector3(bounded*1.35,1.0,bounded*rng.randf_range(0.78,1.22))
	marks.append(node)

func step(dt: float) -> void:
	if enabled!=BodyModel.preferred_blood_visible:
		set_blood(BodyModel.preferred_blood_visible)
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
				mark(node.global_position,float(d.size)*rng.randf_range(2.2,4.2))
			node.hide()
			node.queue_free()
			droplets.remove_at(i)
		elif d.blood:
			var fade: float=clampf(float(d.life)/0.18,0.0,1.0)
			var stretch: float=clampf(v.length()/2.0,1.0,2.2)
			node.scale=Vector3(float(d.size)*0.78,float(d.size)*0.78,float(d.size)*stretch)*lerpf(0.62,1.0,fade)
		else:
			node.scale = Vector3.ONE*float(d.size)*clampf(float(d.life)/0.35,0.0,1.0)
