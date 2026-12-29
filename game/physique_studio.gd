extends Control
const ClubUI=preload("res://club_ui.gd")
const UI=preload("res://ui_motion.gd")
const PhysiqueData=preload("res://anatomical_physique.gd")
const TrainingBalance=preload("res://training_balance.gd")
var mirror_margin:MarginContainer
var mirror_sidebar:ScrollContainer
var mirror_tabs:TabContainer
var mirror_groups:VBoxContainer
var mirror_flex:=1.0
var development_bars: Array[ProgressBar]=[]
var development_labels: Array[Label]=[]
# A private inspection scene. Never modifies the actual athlete, workout
# inputs, world state or saved growth. The photo archive is local to this PC.
const Athlete=preload("res://athlete.gd")
const VolumeView=preload("res://physique_volume_view.gd")
var volume_view: VolumeView
var anatomy_toggle: CheckButton
const POSES=["Расслабленная","Двойной бицепс спереди","Двойной бицепс сзади","Грудь сбоку","Широчайшие","Пресс и бедро","Икры сзади"]
const SaveSlots=preload("res://save_slots.gd")
const ARCHIVE="user://physique_photos/"
var viewport: SubViewport
var scene: Node3D
var camera: Camera3D
var athlete: Athlete
var pose_select: OptionButton
var rotation_slider: HSlider
var zoom_slider: HSlider
var flex_slider: HSlider
var archive_select: OptionButton
var archive_image: TextureRect
var old_archive: CheckButton
var old_folder: String=""
var gallery_folder: String=""
var info: Label
var photo_button: Button
var current_growth: Array=[]
var current_mass:=0.0
var folder: String=""
var photos: Array[String]=[]
var pose_index:=0
var transition:=1.0
var source: Dictionary={}
var target: Dictionary={}
var pending_photo:=false

static func profile_folder(slot: int,role: String) -> String:
	var safe_role:=role if role in ["host","guest"] else "local"
	return ARCHIVE+safe_role+"/slot_%d/"%clampi(slot,0,SaveSlots.SLOT_COUNT-1)

func caption(parent: Control,value: String,size: int=16) -> Label:
	var l:=Label.new()
	l.text=value
	l.add_theme_font_size_override("font_size",size)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func action(parent: Control,value: String,callback: Callable) -> Button:
	var b:=Button.new()
	b.text=value
	b.custom_minimum_size.y=34
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func slider(parent: Control,title_value: String,lo: float,hi: float,value: float,callback: Callable) -> HSlider:
	caption(parent,title_value,14)
	var control:=HSlider.new()
	control.min_value=lo
	control.max_value=hi
	control.step=0.01
	control.value=value
	control.value_changed.connect(callback)
	parent.add_child(control)
	return control

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var background:=ColorRect.new()
	background.color=ClubUI.INK
	background.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin:=MarginContainer.new();mirror_margin=margin
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,16)
	var layout:=HBoxContainer.new()
	layout.add_theme_constant_override("separation",18)
	margin.add_child(layout)
	var view_column:=VBoxContainer.new()
	view_column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	layout.add_child(view_column)
	ClubUI.folio(view_column,"04","ЗЕРКАЛО СПОРТСМЕНА")
	var header:=HBoxContainer.new()
	view_column.add_child(header)
	var title_label:=caption(header,"Форма тела",24)
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	action(header,"Закрыть  ×",close_studio)
	var screen:=SubViewportContainer.new()
	screen.stretch=true
	screen.size_flags_vertical=Control.SIZE_EXPAND_FILL
	screen.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	screen.custom_minimum_size=Vector2(360,320)
	view_column.add_child(screen)
	viewport=SubViewport.new()
	viewport.size=Vector2i(850,850)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	viewport.msaa_3d=Viewport.MSAA_4X
	screen.add_child(viewport)
	scene=Node3D.new()
	viewport.add_child(scene)
	var env:=WorldEnvironment.new()
	var environment:=Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("#242a31")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("#d4e0ef")
	environment.ambient_light_energy=0.43
	environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.environment=environment
	scene.add_child(env)
	for i in range(3):
		var light:=DirectionalLight3D.new()
		light.rotation_degrees=[Vector3(-32,-32,0),Vector3(-24,135,0),Vector3(-18,50,0)][i]
		light.light_energy=[1.6,0.9,0.40][i]
		light.light_color=[Color("#fff0df"),Color("#c1d9ff"),Color("#f9e3cb")][i]
		scene.add_child(light)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.15
	scene.add_child(camera)
	camera.current=true
	var scroll:=ScrollContainer.new();mirror_sidebar=scroll
	scroll.follow_focus=true
	scroll.custom_minimum_size.x=370
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var sidebar:=VBoxContainer.new()
	sidebar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sidebar.add_theme_constant_override("separation",7)
	scroll.add_child(sidebar)
	ClubUI.folio(sidebar,"ID","КАРТА ФОРМЫ")
	info=caption(sidebar,"",17)
	var tabs:=TabContainer.new();mirror_tabs=tabs
	tabs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sidebar.add_child(tabs)
	var muscles:=VBoxContainer.new();mirror_groups=muscles
	muscles.name="Мышцы"
	muscles.add_theme_constant_override("separation",10)
	tabs.add_child(muscles)
	var controls:=VBoxContainer.new()
	controls.name="Позы"
	controls.add_theme_constant_override("separation",8)
	tabs.add_child(controls)
	var gallery:=VBoxContainer.new()
	gallery.name="Фото"
	gallery.add_theme_constant_override("separation",8)
	tabs.add_child(gallery)
	caption(muscles,"Развитие групп мышц",16)
	for group_name in PhysiqueData.REGION_NAMES:
		var heading:=HBoxContainer.new()
		muscles.add_child(heading)
		var name_label:=caption(heading,str(group_name),17)
		name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var value_label:=caption(heading,"0.0%",17)
		value_label.autowrap_mode=TextServer.AUTOWRAP_OFF
		development_labels.append(value_label)
		var bar:=ProgressBar.new()
		bar.max_value=TrainingBalance.MAX_GROWTH
		bar.step=0.0
		bar.show_percentage=false
		bar.custom_minimum_size.y=10
		var track:=StyleBoxFlat.new()
		track.bg_color=Color("#263440")
		track.set_corner_radius_all(3)
		var fill:=StyleBoxFlat.new()
		fill.bg_color=Color("#70b7aa")
		fill.set_corner_radius_all(3)
		bar.add_theme_stylebox_override("background",track)
		bar.add_theme_stylebox_override("fill",fill)
		muscles.add_child(bar)
		development_bars.append(bar)
	pose_select=OptionButton.new()
	for name_value in POSES:
		pose_select.add_item(name_value)
	pose_select.item_selected.connect(select_pose)
	controls.add_child(pose_select)
	rotation_slider=slider(controls,"Поворот",0.0,TAU,0.0,func(_v): update_camera())
	zoom_slider=slider(controls,"Приближение",1.20,2.50,2.15,func(_v): update_camera())
	flex_slider=slider(controls,"Напряжение мышц",0.0,1.0,0.9,func(_v): pass)
	anatomy_toggle=CheckButton.new()
	anatomy_toggle.text="Анатомия"
	anatomy_toggle.toggled.connect(show_anatomy)
	controls.add_child(anatomy_toggle)
	photo_button=action(controls,"Сделать фото",take_photo)
	caption(gallery,"Снимки хранятся на этом ПК отдельно для каждого профиля.",13)
	old_archive=CheckButton.new()
	old_archive.text="Старый общий архив"
	old_archive.tooltip_text="До разделения серверов снимки этой роли и слота хранились вместе. Здесь их можно только смотреть."
	old_archive.toggled.connect(func(_value: bool): refresh_gallery())
	old_archive.hide()
	gallery.add_child(old_archive)
	archive_select=OptionButton.new()
	archive_select.fit_to_longest_item=false
	archive_select.item_selected.connect(show_photo)
	gallery.add_child(archive_select)
	archive_image=TextureRect.new()
	archive_image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	archive_image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	archive_image.custom_minimum_size=Vector2(260,220)
	gallery.add_child(archive_image)
	visibility_changed.connect(func(): set_process(is_visible_in_tree()))
	hide()
	set_process(false)
	var tab_bar:=tabs.get_tab_bar()
	tab_bar.focus_mode=Control.FOCUS_ALL
	UI.attach(self,tab_bar)
	resized.connect(fit_mirror,CONNECT_DEFERRED)
	get_viewport().size_changed.connect(fit_mirror,CONNECT_DEFERRED)

func fit_mirror()->void:
	if not visible or not is_instance_valid(mirror_tabs):return
	var px:=maxf(.25,get_viewport().get_stretch_transform().get_scale().y)
	var f:=clampf(.9/px,1.0,3.8)
	var pad:=roundi(clampf(size.y*px*.022,7.0,16.0)/px)
	for edge in ["left","right","top","bottom"]:mirror_margin.add_theme_constant_override("margin_"+edge,pad)
	mirror_sidebar.custom_minimum_size.x=clampf(size.x*.34,265/px,400/px)
	# Scale only UI nodes, not the athlete's independent 3D viewport.
	UI.scale_text(mirror_margin,f*mirror_flex)
	var bar:=mirror_tabs.get_tab_bar()
	bar.add_theme_font_size_override("font_size",roundi(17*f*mirror_flex))
	mirror_groups.add_theme_constant_override("separation",roundi(5*f))
	for meter in development_bars:meter.custom_minimum_size.y=6*f
	for b in mirror_margin.find_children("*","Button",true,false):b.custom_minimum_size.y=37*f

func open_studio(game) -> void:
	if visible:
		return
	if is_instance_valid(athlete):
		athlete.queue_free()
	athlete=Athlete.new()
	scene.add_child(athlete)
	current_growth=game.growth.duplicate()
	current_mass=float(game.body_mass())
	athlete.set_height_cm(game.height_cm)
	athlete.anatomical_model.set_physique(game.physique,current_growth)
	athlete.anatomical_model.set_outfit(game.outfit)
	athlete.anatomical_model.set_hairstyle(game.hairstyle)
	athlete.anatomical_model.set_player_look(game.player_face,game.player_beard)
	athlete.anatomical_model.set_physiology(game.local_pump,game.skin_sweat)
	athlete.anatomical_model.apply_skin_quality(3,true)
	athlete.anatomical_model.set_high_geometry(true)
	athlete.walk(0.0,0.0,current_growth)
	var online:=is_instance_valid(game.online_connection)
	folder=profile_folder(game.slot_index,str(game.online_connection.role) if online else "local")
	old_archive.set_pressed_no_signal(false)
	old_folder=""
	if online:
		# Use the existing, opaque co-op save directory, never the invitation
		# or network address. Leave unscoped photos untouched and opt-in.
		old_folder=folder
		var scope:=str(game.save_store.directory).get_base_dir().get_file()
		folder=old_folder+scope+"/"
	old_archive.visible=not old_folder.is_empty() and not _photo_files(old_folder).is_empty()
	volume_view=null
	anatomy_toggle.set_pressed_no_signal(false)
	pose_index=0
	pose_select.select(0)
	source=athlete.last_pose.duplicate(true)
	target=make_pose(0)
	transition=1.0
	rotation_slider.set_value_no_signal(0.0)
	zoom_slider.set_value_no_signal(2.15)
	flex_slider.set_value_no_signal(0.9)
	update_camera()
	info.text="%.1f кг · %d см"%[current_mass,game.height_cm]
	var groups: Array=PhysiqueData.region_values(PhysiqueData.clean(game.physique,current_growth))
	for i in range(development_bars.size()):
		var value:=float(groups[i])
		development_bars[i].value=value
		development_labels[i].text="%.1f%%"%(100.0*value/TrainingBalance.MAX_GROWTH)
	refresh_gallery()
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	if "hud_text_index" in game:mirror_flex=float(preload("res://pc_desktop.gd").HUD_TEXT[game.hud_text_index])
	show();fit_mirror()

func close_studio() -> void:
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	hide()
	if is_instance_valid(athlete):
		athlete.queue_free()
		athlete=null
	volume_view=null

func show_anatomy(value: bool) -> void:
	if not is_instance_valid(athlete):
		return
	var body_model=athlete.anatomical_model
	if value and not is_instance_valid(volume_view):
		volume_view=VolumeView.new()
		body_model.add_child(volume_view)
		volume_view.setup(body_model)
	body_model.set_d7_visible(not value)
	if is_instance_valid(volume_view):
		volume_view.visible=value

func update_camera() -> void:
	if not is_instance_valid(camera) or not is_instance_valid(rotation_slider) or not is_instance_valid(zoom_slider):
		return
	var angle: float=rotation_slider.value
	var h:=0.93*athlete.stature_scale if is_instance_valid(athlete) else 0.93
	camera.position=Vector3(sin(angle)*4.0,h,-cos(angle)*4.0)
	camera.look_at(Vector3(0,h,0))
	camera.size=zoom_slider.value

func select_pose(index: int) -> void:
	if not is_instance_valid(athlete):
		return
	pose_index=clampi(index,0,POSES.size()-1)
	source=athlete.last_pose.duplicate(true)
	target=make_pose(pose_index)
	transition=0.0
	rotation_slider.value=PI*0.86 if pose_index==6 else (PI if pose_index==2 else (PI*0.36 if pose_index==3 else 0.0))

func make_pose(index: int) -> Dictionary:
	var p:=athlete.standing_targets()
	var g: Dictionary={"pelvis_yaw":0.0,"pelvis_roll":0.0,"foot_yaws":[-0.09,0.09],"arm_poles":[Vector3(-1,0,0.2),Vector3(1,0,0.2)],"hand_axes":[Vector3.DOWN,Vector3.DOWN],"hand_palms":[Vector3.RIGHT,Vector3.LEFT],"curl":0.15,"head_yaw":0.0}
	match index:
		1,2:
			p.hands=[Vector3(-0.43,1.59,-0.035),Vector3(0.43,1.59,-0.035)]
			g.arm_poles=[Vector3(-1.0,-0.10,0.18),Vector3(1.0,-0.10,0.18)]
			g.hand_axes=[Vector3(0.13,0.98,-0.12).normalized(),Vector3(-0.13,0.98,-0.12).normalized()]
			g.hand_palms=[Vector3.BACK,Vector3.BACK]
			g.curl=0.98
		3:
			p.hands=[Vector3(-0.06,1.11,-0.26),Vector3(0.08,1.10,-0.26)]
			g.arm_poles=[Vector3(-1.0,-0.7,0.3),Vector3(1.0,-0.7,0.3)]
			g.hand_axes=[Vector3.RIGHT,Vector3.LEFT]
			g.hand_palms=[Vector3.UP,Vector3.DOWN]
			g.curl=0.96
			p.twist=0.24
		4:
			p.hands=[Vector3(-0.19,1.05,-0.08),Vector3(0.19,1.05,-0.08)]
			g.arm_poles=[Vector3(-1.0,0.10,-0.30),Vector3(1.0,0.10,-0.30)]
			g.hand_axes=[Vector3(0.50,-0.84,0.18).normalized(),Vector3(-0.50,-0.84,0.18).normalized()]
			g.hand_palms=[Vector3.RIGHT,Vector3.LEFT]
			g.curl=0.84
		5:
			p.hands=[Vector3(-0.075,1.72,0.025),Vector3(0.075,1.72,0.025)]
			g.arm_poles=[Vector3(-1.0,-0.10,0.20),Vector3(1.0,-0.10,0.20)]
			g.hand_axes=[Vector3.RIGHT,Vector3.LEFT]
			g.hand_palms=[Vector3.BACK,Vector3.BACK]
			p.shoulder=Vector3(0,1.40,-0.035)
			p.knees[0]=Vector3(-0.14,0.51,-0.14)
			p.ankles[0]=Vector3(-0.14,0.085,-0.07)
			g.curl=0.50
		6:
			# Rear three-quarter calf inspection. The planted shoe and the
			# tilted rear forefoot meet y=0 on the actual D7 trainer hull.
			p.hip.x=-.055;p.shoulder.x=-.040;p.head.x=-.033
			p.hands=[Vector3(-.255,.87,-.015),Vector3(.238,.87,-.015)]
			p.ankles[0].y=.07385
			p.knees[1]=Vector3(.158,.51,.025)
			p.ankles[1]=Vector3(.156,.1315,.12)
			p.pitch[1]=-.34
			g.rear_calf_studio=true
	p.gait=g
	return p

func _process(dt: float) -> void:
	if not visible or not is_instance_valid(athlete) or target.is_empty():
		return
	transition=minf(1.0,transition+dt/0.32)
	var eased:=smoothstep(0.0,1.0,transition)
	var p:=athlete.blend_targets(source,target,eased)
	if not source.is_empty() and (pose_index==6 or bool(source.get("gait",{}).get("rear_calf_studio",false))):
		# Lift the travelling shoe clear while stepping in/out, not by
		# sliding a planted toe. Short/reversed transitions scale with travel.
		var travel:=minf(1.,absf(Vector3(target.ankles[1]).z-Vector3(source.ankles[1]).z)/.12)
		p.ankles[1].y+=.026*4.*eased*(1.-eased)*travel
	var g: Dictionary=target.gait.duplicate(true)
	var flex: float=flex_slider.value if pose_index>0 else 0.0
	g.physique_flex=flex*smoothstep(0.0,1.0,transition)
	p.gait=g
	athlete.anatomical_model.contraction_dt=dt
	athlete.draw_targets(p,current_growth,-1,0,0.0)
	if is_instance_valid(volume_view) and volume_view.visible:
		volume_view.refresh()

func take_photo() -> void:
	if pending_photo or not visible or DisplayServer.get_name()=="headless":
		return
	pending_photo=true
	photo_button.disabled=true
	var metadata: Dictionary={"date":Time.get_datetime_string_from_system(),"mass":current_mass,"pose":POSES[pose_index],"growth":current_growth.duplicate(),"anatomy":anatomy_toggle.button_pressed}
	var destination:=folder
	await RenderingServer.frame_post_draw
	if visible:
		var frame:=viewport.get_texture().get_image()
		if not frame.is_empty():
			var result:=write_photo(destination,frame,metadata)
			photo_button.text="Фото сохранено" if result==OK else "Ошибка записи фото"
			if result==OK:
				old_archive.set_pressed_no_signal(false)
			refresh_gallery()
	pending_photo=false
	photo_button.disabled=false

static func write_photo(destination: String,frame: Image,metadata: Dictionary) -> Error:
	var absolute:=ProjectSettings.globalize_path(destination)
	var status:=DirAccess.make_dir_recursive_absolute(absolute)
	if status!=OK:
		return status
	var name_value:=Time.get_datetime_string_from_system().replace(":","-")+"_"+str(Time.get_ticks_usec())
	var path:=destination+name_value
	status=frame.save_png(path+".png")
	if status!=OK:
		return status
	var file:=FileAccess.open(path+".json",FileAccess.WRITE)
	if file==null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path+".png"))
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(metadata))
	file.close()
	return OK

func _photo_files(path: String) -> Array[String]:
	var files: Array[String]=[]
	var directory:=DirAccess.open(path)
	if directory!=null:
		# Only this directory: co-op subfolders must never enter the old list.
		for name_value in directory.get_files():
			if name_value.ends_with(".png") and FileAccess.file_exists(path+name_value.get_basename()+".json"):
				files.append(name_value)
	return files

func refresh_gallery() -> void:
	archive_select.clear()
	archive_image.texture=null
	gallery_folder=old_folder if old_archive.visible and old_archive.button_pressed else folder
	photos=_photo_files(gallery_folder)
	photos.sort()
	photos.reverse()
	for i in range(mini(photos.size(),100)):
		var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(gallery_folder+photos[i].get_basename()+".json"))
		archive_select.add_item("%s · %.1f кг"%[str(data.get("date","")).replace("T"," ").substr(0,16),float(data.get("mass",0.0))] if data is Dictionary else photos[i])
	if photos.is_empty():
		archive_select.add_item("Снимков пока нет")
		archive_select.disabled=true
	else:
		archive_select.disabled=false
		archive_select.select(0)
		show_photo(0)

func show_photo(index: int) -> void:
	if index<0 or index>=photos.size():
		return
	var frame:=Image.load_from_file(gallery_folder+photos[index])
	if frame!=null and not frame.is_empty():
		archive_image.texture=ImageTexture.create_from_image(frame)
