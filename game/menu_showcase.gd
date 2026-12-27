extends PanelContainer
const ClubUI=preload("res://club_ui.gd")
const Editorial=preload("res://ui/editorial/editorial_ui.gd")
# One isolated, low-resolution preview of the actual exercise pose solver.
# No game session, saves, NPCs, networking or training progression are created.
const Athlete=preload("res://athlete.gd")
const CLIPS=[
	{"ex":0,"title":"Подтягивания","desc":"Турник · чистая амплитуда","period":3.4,"hold":false,"mass":0.0,"target":Vector3(0,1.39,0),"camera":Vector3(3.2,2.28,-5.2),"zoom":3.56},
	{"ex":1,"title":"Отжимания","desc":"Пол · контроль корпуса","period":3.0,"hold":false,"mass":0.0,"target":Vector3(0,0.46,0.7),"camera":Vector3(3.6,2.0,-2.8),"zoom":2.25},
	{"ex":5,"title":"Брусья","desc":"Собственный вес · полный повтор","period":3.2,"hold":false,"mass":0.0,"target":Vector3(0,1.04,0),"camera":Vector3(3.5,1.75,-4.5),"zoom":2.48},
	{"ex":6,"title":"Жим лёжа","desc":"Штанга · 60 кг","period":3.5,"hold":false,"mass":60.0,"target":Vector3(0,0.74,0.1),"camera":Vector3(3.7,2.1,-3.0),"zoom":2.55},
	{"ex":4,"title":"Передний вис","desc":"Статика · удержание положения","period":5.5,"hold":true,"mass":0.0,"target":Vector3(0,1.42,-0.25),"camera":Vector3(4.0,2.22,-3.0),"zoom":3.61},
	{"ex":2,"title":"Выход силой","desc":"Турник · тяга и переход","period":4.4,"hold":false,"mass":0.0,"target":Vector3(0,1.79,0),"camera":Vector3(3.3,2.5,-5.0),"zoom":4.16},
]
const MIN_CLIP_SECONDS=9.0
const FRAME_STEP=1.0/24.0
const PREVIEW_SIZE=Vector2i(640,456)
# Static vector scenery, drawn once on layout. The athlete, equipment and
# exercise poses remain the live, isolated 3D showcase rendered over it.
class CourtyardSky extends Control:
	func _draw()->void:
		var w:=size.x;var h:=size.y;var horizon:=h*.78
		# A quiet, editorial training studio. The real 3D athlete/equipment
		# remain in front; no fabricated gameplay imagery or cartoon backdrop.
		draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(w,0),size,Vector2(0,h)]),PackedColorArray([Color("#2f3035"),Color("#1e1f23"),Color("#101113"),Color("#1f2025")]))
		for i in range(7):
			var x:=w*(.18+float(i)*.12);draw_line(Vector2(x,0),Vector2(x-w*.09,horizon),Color(.62,.62,.60,.085),1.2,true)
		draw_rect(Rect2(0,horizon,w,h-horizon),Color("#141518"))
		for i in range(-5,6):draw_line(Vector2(w*.5+float(i)*w*.065,horizon),Vector2(w*.5+float(i)*w*.14,h),Color("#38393d"),1.0,true)
		for t in [.14,.44,.88]:
			var y:=lerpf(horizon,h,float(t));draw_line(Vector2(0,y),Vector2(w,y),Color("#38393d"),1.0,true)
		draw_line(Vector2(w-76,22),Vector2(w-22,22),Color("#dcf44e"),2.,true)
		draw_line(Vector2(w-22,22),Vector2(w-22,42),Color("#dcf44e"),2.,true)
		draw_line(Vector2(22,h-22),Vector2(65,h-22),Color("#999c94"),2.,true)

var clip_buttons: Array[Button]=[]
var growth: Array=[0.58,0.56,0.42,0.48,0.46,0.42]
var clip_index:=0
var clip_time:=0.0
var frame_time:=0.0
var paused:=false
var suspended:=true
var dialog_open:=false
var viewport: SubViewport
var stage: Node3D
var platform: Node3D
var athlete: Athlete
var camera: Camera3D
var equipment: Node3D
var screen: TextureRect
var fallback: Label
var title_label: Label
var detail_label: Label
var count_label: Label
var progress: ProgressBar
var pause_button: Button
var style_unit:=1.0
var style_density:=1.0
var style_content:VBoxContainer
var style_frame:PanelContainer
var style_controls:HFlowContainer

func caption(parent:Node,value:String,points:int,color:String="#f4eddd")->Label:
	var item:=Label.new();item.text=value;item.set_meta("premium_font",float(points));item.add_theme_font_size_override("font_size",points);item.add_theme_color_override("font_color",Color(color));item.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;parent.add_child(item);return item

func action(parent:Node,value:String,callback:Callable)->Button:
	var b:=Button.new();b.text=value
	var symbol:="back" if value=="‹" else ("next" if value=="›" else ("pause" if value=="Пауза" else ""))
	if symbol in ["back","next"]:b.text="";b.accessibility_name="Предыдущий пример" if symbol=="back" else "Следующий пример"
	Editorial.mark_button(b,"card",symbol);Editorial.fit_button(b,style_unit,style_density);b.pressed.connect(callback);parent.add_child(b);return b

func _ready()->void:
	style_content=VBoxContainer.new();add_child(style_content)
	var top:=HBoxContainer.new();style_content.add_child(top)
	var heading:=caption(top,"02  /  АТЛАС ДВИЖЕНИЙ",12,"#dcf44e");heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	count_label=caption(top,"",14,"#c1beb5");count_label.autowrap_mode=TextServer.AUTOWRAP_OFF;count_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	style_frame=PanelContainer.new();style_frame.size_flags_vertical=Control.SIZE_EXPAND_FILL;style_content.add_child(style_frame);style_frame.clip_contents=true
	screen=TextureRect.new();screen.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;screen.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;screen.mouse_filter=Control.MOUSE_FILTER_IGNORE;style_frame.add_child(screen)
	fallback=Label.new();fallback.text="ДВОР\nПримеры движений";fallback.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;fallback.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;fallback.set_meta("premium_font",23.);fallback.add_theme_font_size_override("font_size",23);fallback.modulate=Color("#c1beb5");style_frame.add_child(fallback)
	title_label=caption(style_content,"",25,"#f4eddd");detail_label=caption(style_content,"",14,"#c1beb5")
	progress=ProgressBar.new();progress.max_value=duration_for(CLIPS[0]);progress.show_percentage=false;style_content.add_child(progress)
	style_controls=HFlowContainer.new();style_content.add_child(style_controls)
	action(style_controls,"‹",step_clip.bind(-1)).tooltip_text="Предыдущий пример"
	for i in range(CLIPS.size()):
		var jump:=action(style_controls,"%02d"%(i+1),select_clip.bind(i));jump.tooltip_text=str(CLIPS[i].title);jump.size_flags_horizontal=Control.SIZE_EXPAND_FILL;clip_buttons.append(jump)
	action(style_controls,"›",step_clip.bind(1)).tooltip_text="Следующий пример"
	pause_button=action(style_controls,"Пауза",toggle_pause)
	caption(style_content,"Движения из игры · автоматический показ",13,"#c1beb5")
	select_clip(0);fit_entrance(1.,1.);visibility_changed.connect(sync_activity);set_process(false)

func fit_entrance(unit:float,density:float)->void:
	if not is_instance_valid(style_content):return
	style_unit=unit;style_density=density
	custom_minimum_size.x=350.*unit;add_theme_stylebox_override("panel",Editorial.plate(Editorial.PANEL,Editorial.LINE,unit,12.));style_content.add_theme_constant_override("separation",roundi(8.*unit))
	style_frame.custom_minimum_size.y=180.*unit;style_frame.add_theme_stylebox_override("panel",Editorial.plate(Editorial.INK,Editorial.LINE,unit,0.));count_label.custom_minimum_size.x=maxf(76.,66.*unit)
	style_controls.add_theme_constant_override("h_separation",roundi(5.*unit));style_controls.add_theme_constant_override("v_separation",roundi(5.*unit));progress.custom_minimum_size.y=5.*unit
	for item:Control in find_children("*","Control",true,false):
		if item.has_meta("premium_font") and item is Label:Editorial.label(item,float(item.get_meta("premium_font")),unit,density)
		if item is Button and item.has_meta("editorial_role"):Editorial.fit_button(item,unit,density)

func set_suspended(value: bool) -> void:
	if suspended==value:
		return
	suspended=value
	sync_activity()

func set_dialog_open(value: bool) -> void:
	dialog_open=value
	sync_activity()

func sync_activity() -> void:
	if not is_node_ready():
		return
	if suspended or not is_visible_in_tree():
		release_scene()
		return
	if dialog_open or DisplayServer.get_name()=="headless":
		set_process(false)
		return
	if not is_instance_valid(viewport):
		# Let the profile UI finish layout before creating its optional stage.
		build_scene.call_deferred()
	set_process(not paused and is_instance_valid(viewport))

func build_scene() -> void:
	if suspended or dialog_open or not is_visible_in_tree() or is_instance_valid(viewport) or DisplayServer.get_name()=="headless":
		return
	viewport=SubViewport.new()
	viewport.size=PREVIEW_SIZE
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(viewport)
	# Render the skyline behind the athlete in one opaque viewport. Forward+
	# disables skin scattering if a transparent 3D viewport is composited on top.
	var backdrop:=CanvasLayer.new()
	backdrop.layer=-1
	viewport.add_child(backdrop)
	var sky:=CourtyardSky.new()
	sky.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sky.size=Vector2(PREVIEW_SIZE)
	backdrop.add_child(sky)
	stage=Node3D.new()
	viewport.add_child(stage)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_CANVAS
	env.background_canvas_max_layer=-1
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#dce4ef")
	env.ambient_light_energy=0.64
	world.environment=env
	stage.add_child(world)
	var key:=DirectionalLight3D.new()
	key.rotation_degrees=Vector3(-42,-36,0)
	key.light_energy=1.30
	stage.add_child(key)
	var rim:=DirectionalLight3D.new()
	rim.rotation_degrees=Vector3(-22,145,0)
	rim.light_color=Color("#bce9e8")
	rim.light_energy=0.95
	stage.add_child(rim)
	# A raised circular mat replaces the old coplanar grid which shimmered
	# under the orthographic camera, particularly at 720p.
	platform=Node3D.new()
	stage.add_child(platform)
	var pad:=CylinderMesh.new()
	pad.radial_segments=64
	pad.top_radius=1.48
	pad.bottom_radius=1.5
	pad.height=0.07
	mesh_item(platform,pad,Color("#1a313b")).position=Vector3(0,-0.043,0)
	var rim_mesh:=TorusMesh.new()
	rim_mesh.inner_radius=1.45
	rim_mesh.outer_radius=1.48
	rim_mesh.rings=64
	rim_mesh.ring_segments=8
	mesh_item(platform,rim_mesh,Color("#74a990")).position=Vector3(0,-0.011,0)
	athlete=Athlete.new()
	stage.add_child(athlete)
	athlete.anatomical_model.set_high_geometry(false)
	athlete.anatomical_model.apply_skin_quality(1,false)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	camera.current=true
	screen.texture=viewport.get_texture()
	fallback.hide()
	configure_clip()
	set_process(not paused)

func release_scene() -> void:
	set_process(false)
	if is_instance_valid(screen):
		screen.texture=null
	if is_instance_valid(viewport):
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
		remove_child(viewport)
		viewport.queue_free()
	viewport=null
	stage=null
	platform=null
	athlete=null
	camera=null
	equipment=null
	if is_instance_valid(fallback):
		fallback.show()

func select_clip(index: int) -> void:
	clip_index=posmod(index,CLIPS.size())
	for i in range(clip_buttons.size()):
		Editorial.mark_button(clip_buttons[i],"primary" if i==clip_index else "card");Editorial.fit_button(clip_buttons[i],style_unit,style_density)
	clip_time=0.0
	frame_time=0.0
	var clip: Dictionary=CLIPS[clip_index]
	title_label.text=str(clip.title)
	detail_label.text=str(clip.desc)
	count_label.text="%02d / %02d"%[clip_index+1,CLIPS.size()]
	progress.max_value=duration_for(clip)
	progress.value=0.0
	if is_instance_valid(athlete):
		configure_clip()

func step_clip(direction: int) -> void:
	select_clip(clip_index+direction)

func toggle_pause() -> void:
	paused=not paused
	pause_button.text="Продолжить" if paused else "Пауза"
	Editorial.mark_button(pause_button,"card","play" if paused else "pause");Editorial.fit_button(pause_button,style_unit,style_density)
	set_process(not paused and not suspended and not dialog_open and is_visible_in_tree() and is_instance_valid(viewport))

# Smooth periodic motion with endpoint holds. The static example rises,
# stays horizontal, and returns to a hang without jumping between frames.
static func duration_for(clip: Dictionary) -> float:
	var period: float=float(clip.period)
	return period*ceilf(MIN_CLIP_SECONDS/period)

static func phase_for(clip: Dictionary,elapsed: float) -> float:
	var t: float=fposmod(elapsed,float(clip.period))/float(clip.period)
	if bool(clip.hold):
		return smoothstep(0.0,0.25,t)*(1.0-smoothstep(0.72,1.0,t))
	return smoothstep(0.06,0.44,t)*(1.0-smoothstep(0.55,0.96,t))

func configure_clip() -> void:
	var clip: Dictionary=CLIPS[clip_index]
	if is_instance_valid(equipment):
		stage.remove_child(equipment)
		equipment.queue_free()
	equipment=Node3D.new()
	stage.add_child(equipment)
	var steel:=Color("#c1daca")
	var posts:=Color("#506d7a")
	var ex: int=int(clip.ex)
	if ex in [0,2,4]:
		for side in [-1.0,1.0]:
			tube(equipment,Vector3(side*0.98,0,0),Vector3(side*0.98,2.68,0),0.045,posts)
			tube(equipment,Vector3(side*0.98,2.55,0),Vector3(side*0.98,2.68,0),0.049,Color("#acf062"))
		tube(equipment,Vector3(-1.0,2.65,0),Vector3(1.0,2.65,0),0.016,steel)
	elif ex==5:
		for side in [-1.0,1.0]:
			tube(equipment,Vector3(side*0.35,1.2,-0.70),Vector3(side*0.35,1.2,0.82),0.024,steel)
			for z in [-0.62,0.74]:
				tube(equipment,Vector3(side*0.35,0,z),Vector3(side*0.35,1.2,z),0.038,posts)
	elif ex==6:
		box(equipment,Vector3(0,0.46,0.15),Vector3(0.36,0.12,1.58),Color("#373737"))
		for z in [-0.4,0.65]:
			box(equipment,Vector3(0,0.22,z),Vector3(0.10,0.44,0.12),posts)
	athlete.walk(0.0,0.0,growth)
	platform.position.z=clip.target.z if ex in [1,6] else 0.0
	camera.position=clip.camera
	camera.look_at(clip.target,Vector3.UP)
	camera.size=float(clip.zoom)
	render_pose(0.0)

func render_pose(dt: float) -> void:
	var clip: Dictionary=CLIPS[clip_index]
	var ex: int=int(clip.ex)
	athlete.pose(ex,phase_for(clip,clip_time),0.0,1.0,float(clip.mass),growth,0,false,1.0,dt,ex)
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func _process(dt: float) -> void:
	if not is_instance_valid(athlete) or suspended or dialog_open or paused or not is_visible_in_tree():
		return
	clip_time+=minf(dt,0.10)
	if clip_time>=duration_for(CLIPS[clip_index]):
		step_clip(1)
		return
	frame_time+=minf(dt,0.10)
	if frame_time<FRAME_STEP:
		return
	var step: float=minf(frame_time,0.10)
	frame_time=fposmod(frame_time,FRAME_STEP)
	progress.value=clip_time
	render_pose(step)

func box(parent: Node3D,at: Vector3,dimensions: Vector3,color: Color) -> void:
	var mesh:=BoxMesh.new()
	mesh.size=dimensions
	var item:=mesh_item(parent,mesh,color)
	item.position=at

func tube(parent: Node3D,a: Vector3,b: Vector3,radius: float,color: Color) -> void:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=radius
	mesh.bottom_radius=radius
	mesh.height=a.distance_to(b)
	mesh.radial_segments=12
	var item:=mesh_item(parent,mesh,color)
	item.position=(a+b)*0.5
	item.quaternion=Quaternion(Vector3.UP,(b-a).normalized())

func mesh_item(parent: Node3D,mesh: Mesh,color: Color) -> MeshInstance3D:
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=0.8
	item.material_override=mat
	parent.add_child(item)
	return item
