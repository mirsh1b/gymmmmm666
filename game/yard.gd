extends "res://third_person_camera.gd"
const VisualWeather = preload("res://visual_weather.gd")
const DesktopLandscape = preload("res://desktop_landscape.gd")
var desktop_landscape: DesktopLandscape
var weather: VisualWeather
const ShelterMap = preload("res://district_map.gd")
const Stations = preload("res://station_layout.gd")
var rack_bars: Array[Node3D] = []
var specialty:=preload("res://campus_apparatus.gd").new()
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

var rack_bar: Node3D
var scale_position := Vector3(4.5, 0, 3.0)
var locker_position := Vector3(-5.4,0,4.45)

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

# Eight identical base fasteners per pull-up frame. Keep the same cylinders,
# normals, material, orientation and shadows in one locally culled draw.
func fixed_bar_fasteners(centers:Array[Vector3]) -> void:
	var shape:=CylinderMesh.new()
	shape.top_radius=.018;shape.bottom_radius=.018;shape.height=.022
	shape.radial_segments=40 if RenderingServer.get_current_rendering_method()=="forward_plus" else 20
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=shape;batch.instance_count=centers.size()
	var origin:=centers[0]
	for i in centers.size():batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,centers[i]-origin))
	var group:=MultiMeshInstance3D.new();group.multimesh=batch;group.material_override=worn_metal(Color("#b5bcc0"),false,ShelterMap.sheltered_at(origin))
	add_child(group);group.position=origin

func worn_metal(color: Color,grip: bool,under_roof: bool=false) -> ShaderMaterial:
	var key: String=color.to_html()+str(grip)+str(under_roof)
	if not metal_materials.has(key):
		var mat:=ShaderMaterial.new()
		mat.shader=WornMetal
		mat.set_shader_parameter("paint",color)
		mat.set_shader_parameter("grip_surface",grip)
		mat.set_shader_parameter("under_roof",under_roof)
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
	node.material_override = worn_metal(color,radius>=0.03 and absf(a.y-b.y)<0.02,ShelterMap.sheltered_at((a+b)*.5))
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
	var outdoor:Rect2=preload("res://district_map.gd").COURT
	var court := box_at(Vector3(outdoor.get_center().x,0.005,outdoor.get_center().y),Vector3(outdoor.size.x,0.04,outdoor.size.y),Color("#ae6c50"))
	for id in range(Stations.CENTERS.size()):
		var point:=Stations.center(id)
		var number:=Stations.number(id)
		match Stations.station_type(id):
			0: build_bar(point,number)
			5: build_dips(point,number)
			6: build_bench(point,number-1)
			22: build_squat_rack(point,number)
			23,24,28: specialty.build(self,id,point,Stations.station_type(id))
	var second_court := box_at(Vector3(2, 0.009, -12.5), Vector3(22.0, 0.04, 15.0), Color("#303337"))
	park = WorkoutPark.new()
	add_child(park)
	for deck in [court,second_court]:
		park.footing.register_top(deck.position,(deck.mesh as BoxMesh).size,deck.rotation.y)
	build_scale()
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
	second_court.material_override=material(Color("#414a47"),0.0,0.89) # Roof keeps rubber dry.
	for i in range(park.paths.size()):
		weather.register_surface(park.paths[i],Color("#a3947c"),1.0,2)
	for point in park.lamp_positions+local_lamp_points:
		weather.register_lamp(point)
	weather.apply_visuals()
	park.set_visuals(weather.quality,weather.mode)
	if weather.native_advanced:
		desktop_landscape=DesktopLandscape.new()
		add_child(desktop_landscape)
		desktop_landscape.build(park)
		desktop_landscape.update_detail(weather.quality,weather.mode,target)

func build_bar(offset: Vector3, number: int) -> void:
	var steel := Color("#c2c7ca") if number>1 else Color("#d1ac61")
	var posts := Color("#303438") if number>1 else Color("#304b5a")
	var bolts:Array[Vector3]=[]
	for x in [-1.22, 1.22]:
		tube(offset + Vector3(x, 0, 0), offset + Vector3(x, 2.75, 0), 0.075, posts)
		box_at(offset + Vector3(x, 0.04, 0), Vector3(0.32, 0.08, 0.32), Color("#717b7f"))
		# Small end caps and anchor fasteners, outside the usable bar surface.
		tube(offset+Vector3(x,2.75,0),offset+Vector3(x,2.79,0),0.078,Color("#26383f"))
		for dx in [-0.105,0.105]:
			for dz in [-0.105,0.105]:
				bolts.append(offset+Vector3(x+dx,.092,dz))
	fixed_bar_fasteners(bolts)
	tube(offset + Vector3(-1.22, 2.65, 0), offset + Vector3(1.22, 2.65, 0), 0.034, steel)
	station_label("ТУРНИК %d" % number,offset+Vector3(0,3.02,0))

func build_dips(offset: Vector3, number: int) -> void:
	var steel := Color("#c2c7ca") if number>1 else Color("#d1ac61")
	var posts := Color("#303438") if number>1 else Color("#304b5a")
	for x in [-0.35, 0.35]:
		for z in [-0.8, 0.9]:
			tube(offset + Vector3(x, 0, z), offset + Vector3(x, 1.2, z), 0.055, posts)
		tube(offset + Vector3(x, 1.2, -0.8), offset + Vector3(x, 1.2, 0.9), 0.035, steel)
	station_label("БРУСЬЯ %d" % number,offset+Vector3(0,1.85,0))

func build_bench(bench: Vector3, row: int) -> void:
	var steel := Color("#c2c7ca")
	var posts := Color("#303438")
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

func update_free_weight_racks(occupied:Array,scott_pairs:Array=[]) -> void:
	specialty.occupancy(occupied,scott_pairs)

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

func build_scale() -> void:
	# Scale with glass display, feet and a marked standing zone.
	box_at(scale_position + Vector3(0, 0.035, 0), Vector3(0.57, 0.07, 0.57), Color("#171d22"))
	box_at(scale_position + Vector3(0, 0.078, -0.17), Vector3(0.25, 0.012, 0.10), Color("#79cbb2"))
	for x in [-0.15, 0.15]:
		box_at(scale_position + Vector3(x, 0.077, 0.055), Vector3(0.12, 0.013, 0.25), Color("#65727a"))
	station_label("ВЕСЫ", scale_position + Vector3(0, 1.1, 0))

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
