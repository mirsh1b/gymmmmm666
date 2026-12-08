extends Node3D

var camera: Camera3D
var yaw := 0.62
var target := Vector3(0, 1.65, 0)
var focus := Vector3(0, 1.65, 0)
const BenchLoad = preload("res://bench_load.gd")
var rack_bar: Node3D
var rack_plates: Array[MeshInstance3D] = []
var zoom := 4.2
var scale_position := Vector3(4.5, 0, 3.0)
var locker_position := Vector3(-5.4,0,4.45)
var locker_view: bool = false
# Auto follows exercise context; orbit and side are user-selectable.
var camera_mode := 0
var pitch := 0.30
var rendered_yaw := 0.62
var rendered_pitch := 0.30
var rendered_zoom := 4.2
var camera_exercise := -1
var camera_mounted := false
var manual_until := 0.0
var camera_time := 0.0
var previous_locker := false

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
	e.background_color = Color("#acc9df")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#d6e4ef")
	e.ambient_light_energy = 0.72
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -38, 0)
	sun.light_color = Color("#ffe4c5")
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
		tube(bench + Vector3(x, 0, -0.42), bench + Vector3(x, 1.32, -0.42), 0.055, posts)
		box_at(bench + Vector3(x, 1.23, -0.36), Vector3(0.15, 0.08, 0.20), steel)
	rack_bar = Node3D.new()
	add_child(rack_bar)
	rack_bar.position = bench + Vector3(0, 1.29, -0.36)
	var rod := MeshInstance3D.new()
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.014
	rod_mesh.bottom_radius = 0.014
	rod_mesh.height = 2.42
	rod.mesh = rod_mesh
	rod.rotation_degrees.z = 90
	rod.material_override = material(Color("#cbd2d5"))
	rack_bar.add_child(rod)
	for side in range(2):
		for n in range(BenchLoad.SLOTS):
			var plate := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.20
			cylinder.bottom_radius = 0.20
			cylinder.height = 0.065
			plate.mesh = cylinder
			plate.rotation_degrees.z = 90
			plate.material_override = material(Color("#30383d"))
			rack_bar.add_child(plate)
			rack_plates.append(plate)
	set_bench_plates(BenchLoad.empty())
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
	decorate_yard()
	build_locker()
	camera = Camera3D.new()
	camera.fov = 52
	add_child(camera)
	camera.current = true
	_update_camera(1.0)

func _process(delta: float) -> void:
	camera_time += delta
	_update_camera(1.0 - exp(-delta * 7.0))

func set_camera_context(mounted: bool, ex: int) -> void:
	if camera_mounted != mounted or camera_exercise != ex:
		camera_mounted = mounted
		camera_exercise = ex
		manual_until = camera_time

func cycle_camera() -> String:
	camera_mode = (camera_mode + 1) % 3
	manual_until = camera_time
	return ["Авто", "Свободная", "Сбоку"][camera_mode]

func reset_camera() -> void:
	yaw = 0.62
	pitch = 0.30
	zoom = 4.2
	manual_until = camera_time

func _update_camera(blend: float) -> void:
	var desired_yaw := yaw
	var desired_pitch := pitch
	var desired_zoom := zoom
	var desired_fov := 52.0
	if locker_view:
		desired_pitch = 0.08
		desired_fov = 46.0
	elif camera_mode == 2 or (camera_mode == 0 and camera_mounted and camera_time >= manual_until):
		# Side/three-quarter views expose full range of motion and the bar.
		desired_yaw = PI * 0.5 if camera_mode == 2 else (1.25 if camera_exercise in [1,3,4,6] else 0.93)
		desired_pitch = 0.13 if camera_exercise in [1,6] else 0.20
		desired_zoom = zoom
		desired_fov = 49.0
	var snap := locker_view != previous_locker
	previous_locker = locker_view
	var factor := 1.0 if snap else blend
	focus = focus.lerp(target, factor)
	rendered_yaw = lerp_angle(rendered_yaw, desired_yaw, factor)
	rendered_pitch = lerpf(rendered_pitch, desired_pitch, factor)
	rendered_zoom = lerpf(rendered_zoom, desired_zoom, factor)
	camera.fov = lerpf(camera.fov, desired_fov, factor)
	var offset := Vector3(sin(rendered_yaw) * cos(rendered_pitch), sin(rendered_pitch), cos(rendered_yaw) * cos(rendered_pitch)) * rendered_zoom
	var eye := focus + offset
	if not locker_view:
		# Keep the orbit clear of the ground and the residential facade.
		var fraction := 1.0
		if eye.z < -5.8 and offset.z < 0.0:
			fraction = minf(fraction, maxf(0.10, (-5.8 - focus.z) / offset.z))
		eye = focus + offset * fraction
		eye.y = maxf(0.23, eye.y)
	camera.position = eye
	camera.look_at(focus, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		if camera_mode == 2 and not locker_view:
			return
		if not locker_view and camera_mode == 0 and camera_time >= manual_until:
			yaw = rendered_yaw
			pitch = rendered_pitch
		yaw = wrapf(yaw - event.relative.x * 0.006, -PI, PI)
		# Mouse up looks up: lowering the orbit eye raises the view direction.
		pitch = clampf(pitch + event.relative.y * 0.005, -0.10, 0.85)
		manual_until = camera_time + 8.0
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(0.55 if locker_view else 2.5, zoom - (0.10 if locker_view else 0.35))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(1.45 if locker_view else 7.0, zoom + (0.10 if locker_view else 0.35))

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

func set_bench_plates(counts: Array) -> void:
	if BenchLoad.valid(counts) and rack_plates.size()==BenchLoad.SLOTS*2:
		BenchLoad.configure(rack_plates,counts)

func set_bench_active(value: bool) -> void:
	rack_bar.visible = not value

func decorate_yard() -> void:
	var concrete := Color("#a2a19a")
	var steel := Color("#43515b")
	var wood := Color("#946b45")
	var rubber := Color("#333b3d")
	# Tiled perimeter paths, curbs and rubber workout lanes.
	for i in range(-9, 10):
		for z in [-3.35, 4.65]:
			box_at(Vector3(i * 0.75, 0.015, z), Vector3(0.73, 0.04, 0.64), concrete if i % 3 != 0 else Color("#8d918f"))
	for i in range(-5, 6):
		box_at(Vector3(i, 0.041, 4.1), Vector3(0.96, 0.06, 0.08), Color("#b7b6ac"))
		box_at(Vector3(i, 0.041, -2.55), Vector3(0.96, 0.06, 0.08), Color("#b7b6ac"))
	for x in [-5.0, 5.0]:
		for z in [-1.4, 1.6]:
			box_at(Vector3(x, 0.035, z), Vector3(0.08, 0.04, 2.5), Color("#b7b6ac"))
	# Scale with glass display, feet and a marked standing zone.
	box_at(scale_position + Vector3(0, 0.035, 0), Vector3(0.57, 0.07, 0.57), Color("#171d22"))
	box_at(scale_position + Vector3(0, 0.078, -0.17), Vector3(0.25, 0.012, 0.10), Color("#79cbb2"))
	for x in [-0.15, 0.15]:
		box_at(scale_position + Vector3(x, 0.077, 0.055), Vector3(0.12, 0.013, 0.25), Color("#65727a"))
	station_label("ВЕСЫ", scale_position + Vector3(0, 1.1, 0))
	# Wooden benches, bins and lights around the courtyard.
	for x in [-3.0, 3.0]:
		var origin := Vector3(x,0,-2.95)
		for a in [-0.66, 0.66]:
			box_at(origin + Vector3(a,0.22,0), Vector3(0.09,0.44,0.36), steel)
		for k in range(4):
			box_at(origin + Vector3(0,0.45,-0.17+k*0.11),Vector3(1.65,0.07,0.09),wood)
		for k in range(3):
			box_at(origin + Vector3(0,0.67+k*0.12,-0.21),Vector3(1.65,0.09,0.06),wood)
		box_at(origin + Vector3(1.08,0.33,0), Vector3(0.32,0.66,0.32), steel)
		box_at(origin + Vector3(1.08,0.69,0), Vector3(0.35,0.07,0.35), rubber)
	for x in [-6.0, 6.0]:
		tube(Vector3(x,0,-3.0),Vector3(x,3.8,-3.0),0.05,steel)
		box_at(Vector3(x,3.8,-2.78),Vector3(0.34,0.09,0.46),steel)
		box_at(Vector3(x,3.74,-2.78),Vector3(0.26,0.025,0.35),Color("#fff0be"))
	# Ladder, low bars, plate storage and a water bottle.
	for x in [-5.9,-4.9]:
		tube(Vector3(x,0,-1.0),Vector3(x,2.2,-1.0),0.045,steel)
	for i in range(7):
		tube(Vector3(-5.9,0.35+i*0.27,-1.0),Vector3(-4.9,0.35+i*0.27,-1.0),0.026,Color("#d4ad65"))
	for x in [4.1,5.1]:
		for z in [-1.0,0.5]:
			tube(Vector3(x,0,z),Vector3(x,0.42,z),0.045,steel)
		tube(Vector3(x,0.42,-1.0),Vector3(x,0.42,0.5),0.03,Color("#d4ad65"))
	box_at(Vector3(-5.2,0.05,2.7),Vector3(0.9,0.1,0.5),steel)
	for i in range(5):
		tube(Vector3(-5.5+i*0.14,0.22,2.7),Vector3(-5.43+i*0.14,0.22,2.7),0.19,Color("#343940") if i%2==0 else Color("#405e83"))
	tube(Vector3(-4.6,0.04,2.9),Vector3(-4.6,0.25,2.9),0.035,Color("#669eab"))
	# Planters, clusters of shrubs and additional greenery outside paths.
	for x in [-6.7,6.7]:
		for z in [-1.8,1.3,4.0]:
			box_at(Vector3(x,0.20,z),Vector3(0.85,0.4,0.85),Color("#837e70"))
			for j in range(3):
				var bush := MeshInstance3D.new()
				var mesh := SphereMesh.new()
				mesh.radius = 0.32
				mesh.height = 0.64
				bush.mesh = mesh
				bush.material_override = material(Color("#4b7550") if j%2==0 else Color("#6a8a4c"))
				add_child(bush)
				bush.position = Vector3(x+(j-1)*0.20,0.59,z+sin(float(j)*2.0)*0.16)
	# Window frames and balconies add depth to the residential backdrop.
	for i in range(-2,3):
		var x := float(i)*5.4
		for floor_index in range(4):
			var y: float = 0.85 + float(floor_index)*1.3
			for j in range(3):
				var wx: float = x-1.4+float(j)*1.4
				box_at(Vector3(wx,y,-6.79),Vector3(0.035,0.85,0.045),Color("#b9c3c4"))
				box_at(Vector3(wx,y-0.42,-6.76),Vector3(0.83,0.06,0.13),Color("#cbc6b8"))
			if floor_index > 0:
				box_at(Vector3(x,y-0.48,-6.55),Vector3(1.2,0.13,0.65),concrete)
				box_at(Vector3(x,y-0.20,-6.23),Vector3(1.2,0.43,0.045),Color("#777e80"))

func build_locker() -> void:
	var p: Vector3 = locker_position
	var frame: Color = Color("#353b42")
	var door: Color = Color("#545d66")
	var trim: Color = Color("#23282d")
	box_at(p+Vector3(0,0.96,0),Vector3(1.08,1.92,0.52),frame)
	box_at(p+Vector3(0,0.035,0),Vector3(1.20,0.07,0.64),trim)
	box_at(p+Vector3(0,1.93,0),Vector3(1.12,0.055,0.56),trim)
	for side in [-1,1]:
		var x: float = float(side)*0.262
		box_at(p+Vector3(x,0.99,-0.278),Vector3(0.492,1.74,0.045),door)
		for j in range(5):
			box_at(p+Vector3(x,1.71-float(j)*0.052,-0.304),Vector3(0.30,0.019,0.012),trim)
		var handle_x: float = x-float(side)*0.16
		box_at(p+Vector3(handle_x,1.01,-0.316),Vector3(0.035,0.16,0.038),Color("#c1c6c8"))
		box_at(p+Vector3(handle_x,0.88,-0.306),Vector3(0.038,0.038,0.016),trim)
		box_at(p+Vector3(x,1.37,-0.305),Vector3(0.14,0.055,0.012),Color("#929a9c"))
	# Small fitting mat and understated station signage.
	box_at(p+Vector3(0,0.031,-0.76),Vector3(1.08,0.026,0.74),Color("#303c40"))
	station_label("ШКАФЧИК · ПРИЧЁСКИ",p+Vector3(0,2.19,0))
