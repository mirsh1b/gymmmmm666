extends Node3D
const VisualWeather = preload("res://visual_weather.gd")
const DesktopLandscape = preload("res://desktop_landscape.gd")
var desktop_landscape: DesktopLandscape
var weather: VisualWeather
const WorkoutPark = preload("res://workout_park.gd")
var park: WorkoutPark
const Stations = preload("res://station_layout.gd")
var rack_bars: Array[Node3D] = []
var squat_bars: Array[Node3D] = []
var equipment_labels: Array[Label3D]=[]
var label_clock: float=0.0
const PlateLoad = preload("res://plate_load.gd")
var rack_plates: Array = []
var rack_stacks: Array = []
var material_cache: Dictionary = {}
var metal_materials: Dictionary = {}
const WornMetal = preload("res://yard_metal.gdshader")
var last_park_weather := -1
var last_park_quality := -1
var local_lamp_material: StandardMaterial3D
var last_local_lamp_energy: float=-1.0
var local_lamp_points: Array[Vector3] = []

var camera: Camera3D
var yaw := 0.62
var target := Vector3(0, 1.65, 0)
var focus := Vector3(0, 1.65, 0)
var rack_bar: Node3D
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
# A private sparring director owns the same camera while the fight is active.
var combat_camera_active := false
var camera_input_blocked: bool=false
var camera_clearance: float=-1.0
var mouse_sensitivity: float=1.0
var camera_fov: float=52.0
var invert_vertical: bool=false

func material(color: Color,metal: float=0.0,rough: float=0.88) -> StandardMaterial3D:
	var key: String="%s:%.2f:%.2f" % [color.to_html(),metal,rough]
	if not material_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal
		material_cache[key]=m
	return material_cache[key]

func box_at(p: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material(color)
	add_child(node)
	node.position = p
	return node

# One draw per local row of *identical* fixed details, not one per tile.
# Keep the real mesh dimensions, material and shadows; never group movable
# bars, weather surfaces, lamp lenses or other independently updated nodes.
func _fixed_boxes(points: Array[Vector3], size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = points.size()
	for i in range(points.size()):
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i]))
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = material(color)
	add_child(node)

func worn_metal(color: Color,grip: bool) -> ShaderMaterial:
	var key: String=color.to_html()+str(grip)
	if not metal_materials.has(key):
		var mat:=ShaderMaterial.new()
		mat.shader=WornMetal
		mat.set_shader_parameter("paint",color)
		mat.set_shader_parameter("grip_surface",grip)
		metal_materials[key]=mat
	return metal_materials[key]

func tube(a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 40 if RenderingServer.get_current_rendering_method()=="forward_plus" else 20
	node.mesh = mesh
	node.material_override = worn_metal(color,radius>=0.03 and absf(a.y-b.y)<0.02)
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
	sun.rotation_degrees = Vector3(-39, -38, 0)
	sun.light_color = Color("#ffe4c5")
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)
	var ground := box_at(Vector3(0, -0.12, 0), Vector3(240, 0.22, 240), Color("#697d66"))
	var court := box_at(Vector3(0, 0.005, 0.8), Vector3(11, 0.04, 6.7), Color("#414a49"))
	var vertical: Array[Vector3] = []
	var horizontal: Array[Vector3] = []
	for i in range(-3, 4):
		vertical.append(Vector3(i, 0.031, 0.8))
	for i in range(-2, 4):
		horizontal.append(Vector3(0, 0.031, i))
	_fixed_boxes(vertical, Vector3(0.012, 0.006, 5.7), Color("#535e5a"))
	_fixed_boxes(horizontal, Vector3(6, 0.006, 0.012), Color("#535e5a"))
	build_equipment_row(Vector3.ZERO, 0)
	build_equipment_row(Stations.SECOND_ROW, 1)
	build_equipment_row(Stations.THIRD_ROW, 2)
	for id in range(9,12):
		build_squat_rack(Stations.center(id),id-8)
	var second_court := box_at(Vector3(0, 0.009, -11.3), Vector3(12.4, 0.04, 8.8), Color("#303337"))
	park = WorkoutPark.new()
	add_child(park)
	decorate_yard()
	build_locker()
	camera = Camera3D.new()
	camera.fov = 52
	camera.far = 140.0
	add_child(camera)
	camera.current = true
	_update_camera(1.0)
	weather = VisualWeather.new()
	add_child(weather)
	weather.setup(e, sun, ground, court)
	weather.register_surface(second_court, Color("#303337"), 1.0,1)
	for i in range(park.paths.size()):
		var asphalt: bool=i in [1,2,3]
		weather.register_surface(park.paths[i],Color("#474b4d") if asphalt else Color("#a6a397"),1.0,3 if asphalt else 2)
	for point in park.lamp_positions+local_lamp_points:
		weather.register_lamp(point)
	weather.apply_visuals()
	park.set_visuals(weather.quality,weather.mode)
	if weather.native_advanced:
		desktop_landscape=DesktopLandscape.new()
		add_child(desktop_landscape)
		desktop_landscape.build(park)
		desktop_landscape.update_detail(weather.quality,weather.mode,target)

func build_equipment_row(offset: Vector3, row: int) -> void:
	var steel := Color("#c2c7ca") if row>0 else Color("#d1ac61")
	var posts := Color("#303438") if row>0 else Color("#304b5a")
	for x in [-1.22, 1.22]:
		tube(offset + Vector3(x, 0, 0), offset + Vector3(x, 2.75, 0), 0.075, posts)
		box_at(offset + Vector3(x, 0.04, 0), Vector3(0.32, 0.08, 0.32), Color("#717b7f"))
		# Small end caps and anchor fasteners, outside the usable bar surface.
		tube(offset+Vector3(x,2.75,0),offset+Vector3(x,2.79,0),0.078,Color("#26383f"))
		for dx in [-0.105,0.105]:
			for dz in [-0.105,0.105]:
				tube(offset+Vector3(x+dx,0.081,dz),offset+Vector3(x+dx,0.103,dz),0.018,Color("#b5bcc0"))
	tube(offset + Vector3(-1.22, 2.65, 0), offset + Vector3(1.22, 2.65, 0), 0.034, steel)
	for x in [2.4, 3.1]:
		for z in [-0.8, 0.9]:
			tube(offset + Vector3(x, 0, z), offset + Vector3(x, 1.2, z), 0.055, posts)
		tube(offset + Vector3(x, 1.2, -0.8), offset + Vector3(x, 1.2, 0.9), 0.035, steel)
	# Bench station, centred at (-3.7, 0, 0.6).
	var bench := offset + Vector3(-3.7, 0, 0.6)
	box_at(bench + Vector3(0, 0.46, 0.15), Vector3(0.36, 0.12, 1.58), Color("#27353f"))
	for z in [-0.48, 0.75]:
		box_at(bench + Vector3(0, 0.22, z), Vector3(0.10, 0.44, 0.12), posts)
		box_at(bench + Vector3(0, 0.045, z), Vector3(0.62, 0.09, 0.13), posts)
	for x in [-0.76, 0.76]:
		tube(bench + Vector3(x, 0, -0.42), bench + Vector3(x, 1.32, -0.42), 0.055, posts)
		box_at(bench + Vector3(x, 1.23, -0.36), Vector3(0.15, 0.08, 0.20), steel)
	var bar_rack := Node3D.new()
	rack_bars.append(bar_rack)
	if row == 0:
		rack_bar = bar_rack
	add_child(bar_rack)
	bar_rack.position = bench + Vector3(0, 1.29, -0.36)
	var rod := MeshInstance3D.new()
	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.016
	rod_mesh.bottom_radius = 0.016
	rod_mesh.height = PlateLoad.BAR_LENGTH
	rod.mesh = rod_mesh
	rod.rotation_degrees.z = 90
	rod.material_override = material(Color("#cbd2d5"),0.72,0.30)
	bar_rack.add_child(rod)
	var stack_nodes: Array = []
	for side in range(2):
		for n in range(PlateLoad.MAX_PAIRS):
			var plate := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.radial_segments=32
			plate.mesh=cylinder
			plate.rotation_degrees.z=90
			# PlateLoad.layout changes each plate color independently.
			plate.material_override=material(Color("#30383d")).duplicate()
			bar_rack.add_child(plate)
			stack_nodes.append(plate)
	rack_plates.append(stack_nodes)
	rack_stacks.append([])
	set_rack_stack(row,PlateLoad.for_weight(50.0))
	station_label("ТУРНИК %d" % (row+1), offset + Vector3(0, 3.02, 0))
	station_label("БРУСЬЯ %d" % (row+1), offset + Vector3(2.75, 1.85, 0))
	station_label("ЖИМ ЛЁЖА %d" % (row+1), bench + Vector3(0, 1.95, -0.4))

func _process(delta: float) -> void:
	camera_time += delta
	label_clock+=delta
	if label_clock>=0.10:
		label_clock=0.0
		update_equipment_labels()
	if not combat_camera_active:
		_update_camera(1.0 - exp(-delta * 7.0))
	if is_instance_valid(weather):
		weather.follow(target)
		weather.advance_time(delta)
		sync_time_visuals()
		if last_park_quality!=weather.quality or last_park_weather!=weather.mode:
			last_park_quality=weather.quality
			last_park_weather=weather.mode
			park.set_visuals(last_park_quality,last_park_weather)
			for mat in metal_materials.values():
				mat.set_shader_parameter("weather",float(last_park_weather))
				mat.set_shader_parameter("detail",0.0 if last_park_quality==0 else 1.0)

func sync_time_visuals() -> void:
	park.set_night(1.0-weather.daylight)
	if is_instance_valid(desktop_landscape):
		desktop_landscape.update_detail(weather.quality,weather.mode,weather.lamp_focus)
	if local_lamp_material!=null:
		var energy: float=(1.0-weather.daylight)*1.5
		if energy!=last_local_lamp_energy:
			local_lamp_material.emission_energy_multiplier=energy
			last_local_lamp_energy=energy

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
	var desired_fov := camera_fov
	if locker_view:
		desired_pitch = 0.08
		desired_fov = 46.0
	elif camera_mode == 2 or (camera_mode == 0 and camera_mounted and camera_time >= manual_until):
		# Side/three-quarter views expose full range of motion and the bar.
		desired_yaw = PI*0.5 if camera_mode==2 else (2.45 if camera_exercise==22 else (1.25 if camera_exercise in [1,3,4,6,10,11,12,13,14,15,16] else 0.93))
		desired_pitch = 0.13 if camera_exercise in [1,6,14,15,16,22] else 0.20
		desired_zoom = zoom
		desired_fov = clampf(camera_fov-3.0,46.0,72.0)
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
		eye.y = maxf(0.23, eye.y)
		if is_instance_valid(park):
			var allowed: float=park.camera_distance(focus,eye)
			# Contract immediately to prevent clipping; return smoothly so
			# crossing a doorway never causes an abrupt zoom-out.
			if camera_clearance<0.0 or snap:
				camera_clearance=allowed
			elif allowed<camera_clearance:
				camera_clearance=allowed
			else:
				camera_clearance=lerpf(camera_clearance,allowed,clampf(factor*0.70,0.0,1.0))
			var ray: Vector3=eye-focus
			var ray_length: float=ray.length()
			if ray_length>0.0001:
				eye=focus+ray.normalized()*minf(ray_length,camera_clearance)
	else:
		camera_clearance=-1.0
	camera.position = eye
	camera.look_at(focus, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if combat_camera_active or camera_input_blocked:
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		if camera_mode == 2 and not locker_view:
			return
		if not locker_view and camera_mode == 0 and camera_time >= manual_until:
			yaw = rendered_yaw
			pitch = rendered_pitch
		yaw = wrapf(yaw - event.screen_relative.x * 0.006 * mouse_sensitivity, -PI, PI)
		# Mouse up looks up: lowering the orbit eye raises the view direction.
		pitch = clampf(pitch + event.screen_relative.y * 0.005 * mouse_sensitivity * (-1.0 if invert_vertical else 1.0), -0.10, 0.85)
		manual_until = camera_time + 8.0
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = maxf(0.55 if locker_view else 2.5, zoom - (0.10 if locker_view else 0.35))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = minf(3.8 if locker_view else 7.0, zoom + (0.10 if locker_view else 0.35))

func build_squat_rack(p: Vector3,index: int) -> void:
	var steel:=Color("#343e46")
	var safety:=Color("#ca9f57")
	var holes: Array[Vector3] = []
	box_at(p+Vector3(0,0.012,0.12),Vector3(2.55,0.025,2.4),Color("#252a2d"))
	for x in [-0.86,0.86]:
		for z in [-0.54,0.82]:
			box_at(p+Vector3(x,1.08,z),Vector3(0.09,2.16,0.09),steel)
			box_at(p+Vector3(x,0.05,z),Vector3(0.25,0.10,0.36),steel)
			for i in range(12):
				holes.append(p+Vector3(x,0.64+i*0.115,z+0.047))
		box_at(p+Vector3(x,0.79,0.14),Vector3(0.10,0.085,1.45),safety)
		box_at(p+Vector3(x,2.12,0.14),Vector3(0.12,0.12,1.45),steel)
		box_at(p+Vector3(x,1.40,0.07),Vector3(0.13,0.11,0.20),safety)
	_fixed_boxes(holes, Vector3(0.033,0.034,0.006), Color("#161d22"))
	box_at(p+Vector3(0,2.12,-0.54),Vector3(1.82,0.12,0.12),steel)
	box_at(p+Vector3(0,2.12,0.82),Vector3(1.82,0.12,0.12),steel)
	var bar_node:=Node3D.new()
	add_child(bar_node)
	bar_node.position=p+Vector3(0,1.42,0.025)
	var rod:=MeshInstance3D.new()
	var mesh:=CylinderMesh.new()
	mesh.top_radius=0.014
	mesh.bottom_radius=0.014
	mesh.height=PlateLoad.BAR_LENGTH
	rod.mesh=mesh
	rod.rotation_degrees.z=90
	rod.material_override=material(Color("#cbd2d5"),0.72,0.30)
	bar_node.add_child(rod)
	squat_bars.append(bar_node)
	station_label("ПРИСЕДАНИЯ %d" % index,p+Vector3(0,2.42,0.0))

func station_label(value: String, p: Vector3) -> void:
	var l := Label3D.new()
	l.text = value
	l.font_size = 30
	l.pixel_size = 0.0030
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color("#fff1c9")
	l.outline_size = 4
	add_child(l)
	l.position = p
	equipment_labels.append(l)

func update_equipment_labels() -> void:
	if not is_instance_valid(camera):
		return
	for title in equipment_labels:
		if not is_instance_valid(title):
			continue
		var point: Vector3=title.global_position
		var wanted: bool=not combat_camera_active and not locker_view and camera.global_position.distance_squared_to(point)<24.0*24.0 and not camera.is_position_behind(point)
		if title.visible!=wanted:
			title.visible=wanted
		if not wanted:
			continue
		var pixels_per_meter: float=camera.unproject_position(point).distance_to(camera.unproject_position(point+camera.global_basis.y*0.1))*10.0
		var desired: float=minf(0.0030,25.0/maxf(1.0,pixels_per_meter*float(title.font_size)))
		if absf(title.pixel_size-desired)>0.00002:
			title.pixel_size=desired

func set_rack_stack(row: int,stack: Array) -> void:
	if row<0 or row>=rack_plates.size() or not PlateLoad.valid(stack):
		return
	if rack_stacks[row]==stack:
		return
	rack_stacks[row]=stack.duplicate()
	PlateLoad.layout(rack_plates[row],stack)

func set_bench_active(value: bool) -> void:
	rack_bar.visible = not value

func update_bench_racks(occupied: Array,squat_carried: Variant=null) -> void:
	var attached: Array=occupied if squat_carried==null else squat_carried
	for row in range(squat_bars.size()):
		var visible_now: bool=not attached.has(9+row)
		if squat_bars[row].visible!=visible_now:
			squat_bars[row].visible=visible_now
	for row in range(rack_bars.size()):
		var visible_now: bool=not occupied.has(2+row*3)
		if rack_bars[row].visible!=visible_now:
			rack_bars[row].visible=visible_now

func decorate_yard() -> void:
	var concrete := Color("#a2a19a")
	var steel := Color("#43515b")
	var wood := Color("#946b45")
	var rubber := Color("#333b3d")
	# Tiled perimeter paths, curbs and rubber workout lanes.
	for z in [-3.35, 4.65]:
		var tiles: Array[Vector3] = []
		var accents: Array[Vector3] = []
		for i in range(-9, 10):
			var row := tiles if i % 3 != 0 else accents
			row.append(Vector3(i * 0.75, 0.015, z))
		_fixed_boxes(tiles, Vector3(0.73, 0.04, 0.64), concrete)
		_fixed_boxes(accents, Vector3(0.73, 0.04, 0.64), Color("#8d918f"))
	for z in [4.1, -2.55]:
		var curb: Array[Vector3] = []
		for i in range(-5, 6):
			curb.append(Vector3(i, 0.041, z))
		_fixed_boxes(curb, Vector3(0.96, 0.06, 0.08), Color("#b7b6ac"))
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
		var seat: Array[Vector3] = []
		var back: Array[Vector3] = []
		for k in range(4):
			seat.append(origin + Vector3(0,0.45,-0.17+k*0.11))
		for k in range(3):
			back.append(origin + Vector3(0,0.67+k*0.12,-0.21))
		_fixed_boxes(seat, Vector3(1.65,0.07,0.09), wood)
		_fixed_boxes(back, Vector3(1.65,0.09,0.06), wood)
		box_at(origin + Vector3(1.08,0.33,0), Vector3(0.32,0.66,0.32), steel)
		box_at(origin + Vector3(1.08,0.69,0), Vector3(0.35,0.07,0.35), rubber)
	for x in [-6.0, 6.0]:
		tube(Vector3(x,0,-3.0),Vector3(x,3.8,-3.0),0.05,steel)
		box_at(Vector3(x,3.8,-2.78),Vector3(0.34,0.09,0.46),steel)
		var lens:=box_at(Vector3(x,3.74,-2.78),Vector3(0.26,0.025,0.35),Color("#fff0be"))
		if local_lamp_material==null:
			local_lamp_material=StandardMaterial3D.new()
			local_lamp_material.albedo_color=Color("#fff0be")
			local_lamp_material.emission_enabled=true
			local_lamp_material.emission=Color("#ffc78c")
			local_lamp_material.emission_energy_multiplier=0.0
		lens.material_override=local_lamp_material
		local_lamp_points.append(Vector3(x,3.63,-2.78))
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
		var index := 2+i
		var radius := float(PlateLoad.RADII[index])
		tube(Vector3(-5.5+i*0.14,radius+0.05,2.7),Vector3(-5.43+i*0.14,radius+0.05,2.7),radius,Color(PlateLoad.COLORS[index]))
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
		var vents: Array[Vector3] = []
		for j in range(5):
			vents.append(p+Vector3(x,1.71-float(j)*0.052,-0.304))
		_fixed_boxes(vents, Vector3(0.30,0.019,0.012), trim)
		var handle_x: float = x-float(side)*0.16
		box_at(p+Vector3(handle_x,1.01,-0.316),Vector3(0.035,0.16,0.038),Color("#c1c6c8"))
		box_at(p+Vector3(handle_x,0.88,-0.306),Vector3(0.038,0.038,0.016),trim)
		box_at(p+Vector3(x,1.37,-0.305),Vector3(0.14,0.055,0.012),Color("#929a9c"))
	# Small fitting mat and understated station signage.
	box_at(p+Vector3(0,0.031,-0.76),Vector3(1.08,0.026,0.74),Color("#303c40"))
	station_label("ШКАФЧИК · ПРИЧЁСКИ",p+Vector3(0,2.19,0))
