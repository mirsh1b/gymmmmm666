extends Node3D

var camera: Camera3D
var yaw := 0.62
var target := Vector3(0, 1.65, 0)
var focus := Vector3(0, 1.65, 0)
var rack_bar: Node3D
var zoom := 4.2

func material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.88
	return m

func box_at(p: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material(color)
	add_child(node)
	node.position = p
	return node

func tube(a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 12
	node.mesh = mesh
	node.material_override = material(color)
	add_child(node)
	node.position = (a + b) * 0.5
	var direction := (b - a).normalized()
	node.quaternion = Quaternion(Vector3.UP, direction)

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#99b9c9")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#d6e4ef")
	e.ambient_light_energy = 0.72
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)
	box_at(Vector3(0, -0.12, 0), Vector3(30, 0.22, 30), Color("#697d66"))
	box_at(Vector3(0, 0.005, 0.8), Vector3(11, 0.04, 6.7), Color("#414a49"))
	for i in range(-3, 4):
		box_at(Vector3(i, 0.031, 0.8), Vector3(0.012, 0.006, 5.7), Color("#535e5a"))
	for i in range(-2, 4):
		box_at(Vector3(0, 0.031, i), Vector3(6, 0.006, 0.012), Color("#535e5a"))
	var steel := Color("#d6b468")
	var posts := Color("#37556a")
	for x in [-1.22, 1.22]:
		tube(Vector3(x, 0, 0), Vector3(x, 2.75, 0), 0.075, posts)
		box_at(Vector3(x, 0.04, 0), Vector3(0.32, 0.08, 0.32), Color("#717b7f"))
	tube(Vector3(-1.22, 2.65, 0), Vector3(1.22, 2.65, 0), 0.034, steel)
	for x in [2.4, 3.1]:
		for z in [-0.8, 0.9]:
			tube(Vector3(x, 0, z), Vector3(x, 1.2, z), 0.055, posts)
		tube(Vector3(x, 1.2, -0.8), Vector3(x, 1.2, 0.9), 0.035, steel)
	# Bench station, centred at (-3.7, 0, 0.6).
	var bench := Vector3(-3.7, 0, 0.6)
	box_at(bench + Vector3(0, 0.46, 0.15), Vector3(0.36, 0.12, 1.58), Color("#27353f"))
	for z in [-0.48, 0.75]:
		box_at(bench + Vector3(0, 0.22, z), Vector3(0.10, 0.44, 0.12), posts)
		box_at(bench + Vector3(0, 0.045, z), Vector3(0.62, 0.09, 0.13), posts)
	for x in [-0.76, 0.76]:
		tube(bench + Vector3(x, 0, -0.42), bench + Vector3(x, 1.57, -0.42), 0.055, posts)
		box_at(bench + Vector3(x, 1.48, -0.36), Vector3(0.15, 0.08, 0.20), steel)
	rack_bar = Node3D.new()
	add_child(rack_bar)
	rack_bar.position = bench + Vector3(0, 1.54, -0.36)
	var rod := MeshInstance3D.new()
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.016
	rod_mesh.bottom_radius = 0.016
	rod_mesh.height = 2.15
	rod.mesh = rod_mesh
	rod.rotation_degrees.z = 90
	rod.material_override = material(Color("#cbd2d5"))
	rack_bar.add_child(rod)
	for sign_value in [-1, 1]:
		var plate := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.20
		cylinder.bottom_radius = 0.20
		cylinder.height = 0.09
		plate.mesh = cylinder
		plate.rotation_degrees.z = 90
		plate.position.x = sign_value * 0.94
		plate.material_override = material(Color("#30383d"))
		rack_bar.add_child(plate)
	station_label("ТУРНИК", Vector3(0, 3.02, 0))
	station_label("БРУСЬЯ", Vector3(2.75, 1.85, 0))
	station_label("ЖИМ ЛЁЖА", bench + Vector3(0, 1.95, -0.4))
	# Courtyard fence and distant apartment buildings.
	for i in range(-8, 9):
		tube(Vector3(i, 0, -3.8), Vector3(i, 1.35, -3.8), 0.025, Color("#6a807c"))
	for y in [0.2, 1.28]:
		tube(Vector3(-8, y, -3.8), Vector3(8, y, -3.8), 0.025, Color("#6a807c"))
	for i in range(-2, 3):
		var x := float(i) * 5.4
		box_at(Vector3(x, 2.8, -8.0), Vector3(4.8, 5.6, 2.3), Color("#a49b8b") if i % 2 == 0 else Color("#8f9692"))
		for floor_index in range(4):
			for window_index in range(3):
				box_at(Vector3(x - 1.4 + window_index * 1.4, 0.85 + floor_index * 1.3, -6.83), Vector3(0.72, 0.85, 0.035), Color("#465f70"))
	for x in [-4.3, 4.5]:
		tube(Vector3(x, 0, -2.0), Vector3(x, 2.2, -2.0), 0.13, Color("#66554a"))
		var crown := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.15
		sphere.height = 2.3
		crown.mesh = sphere
		crown.material_override = material(Color("#4b7255"))
		add_child(crown)
		crown.position = Vector3(x, 2.7, -2.0)
	camera = Camera3D.new()
	camera.fov = 52
	add_child(camera)
	camera.current = true
	_update_camera(1.0)

func _process(delta: float) -> void:
	_update_camera(minf(delta * 5.0, 1.0))

func _update_camera(blend: float) -> void:
	focus = focus.lerp(target, blend)
	var offset := Vector3(sin(yaw) * zoom, 1.45, cos(yaw) * zoom)
	camera.position = focus + offset
	camera.look_at(focus, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw = wrapf(yaw - event.relative.x * 0.007, -PI, PI)

func station_label(value: String, p: Vector3) -> void:
	var l := Label3D.new()
	l.text = value
	l.font_size = 40
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color("#fff1c9")
	l.outline_size = 8
	add_child(l)
	l.position = p

func set_bench_active(value: bool) -> void:
	rack_bar.visible = not value

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(2.5, zoom - 0.4)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(6.5, zoom + 0.4)
