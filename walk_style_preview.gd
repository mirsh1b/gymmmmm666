extends SubViewportContainer
const Athlete=preload("res://athlete.gd")
var athlete: Athlete
var camera: Camera3D
var viewport: SubViewport
var growth: Array=[0.0,0.0,0.0,0.0,0.0,0.0]
var ground: MeshInstance3D
var bars: Array[MeshInstance3D]=[]
var distance: float=0.0
var pace: float=1.65
var running:=false

func _ready() -> void:
	custom_minimum_size=Vector2(0,186)
	stretch=true
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	viewport=SubViewport.new()
	viewport.size=Vector2i(440,186)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#20242b")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color.WHITE
	env.ambient_light_energy=0.83
	world.environment=env
	viewport.add_child(world)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-43,-32,0)
	sun.light_energy=1.25
	viewport.add_child(sun)
	athlete=Athlete.new()
	viewport.add_child(athlete)
	ground=box(Vector3(0,-0.027,0),Vector3(10,0.05,12),Color("#343940"))
	for i in range(9):
		bars.append(box(Vector3(0,-0.001,float(i)-4.0),Vector3(3.0,0.005,0.018),Color("#69727d")))
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.12
	viewport.add_child(camera)
	camera.current=true
	athlete.walk(0.0,0.0,growth)
	update_view()
	set_process(true)

func box(at: Vector3,dimensions: Vector3,color: Color) -> MeshInstance3D:
	var mesh:=BoxMesh.new()
	mesh.size=dimensions
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	var material:=StandardMaterial3D.new()
	material.albedo_color=color
	item.material_override=material
	viewport.add_child(item)
	item.position=at
	return item

func configure(style: int,body: Array,hair: int,outfit: Array) -> void:
	if not is_instance_valid(athlete):
		return
	growth=body.duplicate()
	athlete.set_walk_style(style)
	athlete.anatomical_model.set_hairstyle(hair)
	athlete.anatomical_model.set_outfit(outfit)

func update_view() -> void:
	var position: Vector3=athlete.position
	camera.position=position+Vector3(3.0,1.55,-4.0)
	camera.look_at(position+Vector3(0,0.92,0),Vector3.UP)
	ground.position.z=position.z
	for i in range(bars.size()):
		bars[i].position.z=floorf(position.z)+float(i)-4.0

func _process(dt: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(athlete):
		return
	dt=minf(dt,0.05)
	pace=Athlete.locomotion_speed(pace,Athlete.RUN_SPEED if running else 1.65,dt)
	distance=fposmod(distance+pace*dt,100.0)
	athlete.position.z=-distance
	athlete.walk(dt,pace,growth)
	update_view()
