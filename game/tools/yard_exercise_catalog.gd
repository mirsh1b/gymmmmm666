extends SceneTree
# Camera at standing eye height, full production yard including walls/foliage,
# 34 real moves on occupied fixtures. Three points in ONE continuous motion.
const Athlete=preload("res://athlete.gd")
const Yard=preload("res://yard.gd")
const Layout=preload("res://station_layout.gd")
const Body=preload("res://anatomical_physique.gd")
const Records=preload("res://record_book.gd")
const PANEL_SIZE:=Vector2i(640,384)
var a:Athlete
var yard:Yard
var out:=OS.get_environment("DVOR_CAPTURE_DIR")
var failed:=false
func _initialize()->void:call_deferred("_run")
func step(ex:int,p:float,t:float,mass:float,g:Array,origin:Vector3)->void:
	if ex in [7,8]:
		a.position=origin+Vector3(0,sin(t*PI)*0.46,sin(t*PI)*0.32)
		a.rotation.y=smoothstep(0,1,t)*(TAU if ex==8 else PI)
		a.airborne_pose(t,g,ex==8)
	else:a.pose(0 if ex==9 else ex,0 if ex==9 else p,0.02*sin(TAU*t),0.98,mass,g,0,false,1,1.0/60,ex,1.35)
func aim(ex:int,place:Vector3)->void:
	var focus:=Vector3(0,1.72,0);var side:=Vector2(1.70,-2.83);var fov:=50.0
	if ex in [2,17,18,19]:focus.y=2.39;side*=1.17
	elif ex in [0,7,8,9,28,29]:focus.y=1.89
	elif ex==5:focus.y=1.14;side=Vector2(1.64,-2.25)
	elif ex==6:focus=Vector3(0,0.85,0.13);side=Vector2(2.56,-2.09)
	elif ex==22:focus.y=1.07;side=Vector2(1.18,-3.65)
	elif ex in [1,14,15]:focus=Vector3(0,0.57,0.68);side=Vector2(2.14,-1.62)
	elif ex==16:focus=Vector3(0,0.87,0.2);side=Vector2(2.05,-2.09)
	elif ex in [3,4,10,11,12,13,20,21]:
		focus=Vector3(-1.0 if ex==20 else 0.0,2.1,0.4)
		side=Vector2(2.96,-1.89)
	elif ex==23:focus=Vector3(0,0.98,0.0);side=Vector2(1.88,-1.97)
	elif ex==24:focus=Vector3(0,0.86,0.18);side=Vector2(2.44,-1.91)
	elif ex in [25,26,27]:focus=Vector3(1.25,1.03,0);side=Vector2(2.43,-2.15)
	elif ex==30 or ex==31:focus.y=2.18;side*=1.12
	elif ex==32 or ex==33:focus.y=2.53;side*=1.05
	yard.camera.position=place+Vector3(side.x+focus.x,1.66,side.y+focus.z)
	yard.camera.fov=fov;yard.camera.look_at(place+focus);yard.weather.follow(place+focus)
func _run()->void:
	if RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_rendering_device()==null or out.is_empty():quit(2);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.min_size=Vector2i.ZERO;root.size=PANEL_SIZE
	DirAccess.make_dir_recursive_absolute(out)
	yard=Yard.new();root.add_child(yard);yard.set_process(false);yard.weather.set_quality(2);yard.weather.set_weather(0);yard.weather.set_time_mode(2);yard.sync_time_visuals()
	a=Athlete.new();root.add_child(a)
	var g:Array=[.70,.70,.70,.70,.70,.70]
	a.set_height_cm(178);a.anatomical_model.set_physique(Body.clean({"tone":3,"fat":14.0},g),g);a.anatomical_model.apply_skin_quality(2,true)
	var manifest:=FileAccess.open(out.path_join("catalog.tsv"),FileAccess.WRITE)
	manifest.store_line("exercise\tname\tstation\tkg\tframes")
	for ex in range(34):
		var family:=Layout.family(ex);var station:=Layout.TYPES.find(family);var place:=Layout.center(station) if station>=0 else Layout.FLOOR_POINTS[0]
		a.position=place;a.rotation=Vector3.ZERO;a.walk(0,0,g)
		var mass:=25.0 if ex in [0,5] else (40.0 if ex==29 else 0.0)
		if ex==6:mass=400.0;a.set_bench_stack([50.0,50.0,50.0,40.0],mass)
		if ex==22:mass=150.0
		if ex==23:mass=23.0;a.set_scott_stack([5.0,2.5])
		if ex in [24,25,26,27]:mass=100.0
		yard.update_bench_racks([station]);yard.update_free_weight_racks([station],[5.0,2.5])
		aim(ex,place)
		var pe:=0 if ex in [7,8,9] else ex
		for i in 24:a.pose(pe,0,0,1,mass,g,0,false,1,1.0/60,ex,1.35)
		var sheet:=Image.create(PANEL_SIZE.x*3,PANEL_SIZE.y,false,Image.FORMAT_RGBA8);var slot:=0
		for frame in 61:
			var t:=float(frame)/60.0;var p:=0.5-0.5*cos(t*TAU) if ex not in Body.Balance.STATICS else smoothstep(0,0.65,t)
			step(ex,p,t,mass,g,place)
			var capture_frames:=[0,24,40] if ex in [7,8] else [0,17,39]
			if frame not in capture_frames:continue
			await process_frame;await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			if im==null or im.get_size()!=PANEL_SIZE:failed=true;continue
			im.convert(Image.FORMAT_RGBA8);sheet.blit_rect(im,Rect2i(Vector2i.ZERO,PANEL_SIZE),Vector2i(slot*PANEL_SIZE.x,0));slot+=1
		if slot!=3 or sheet.save_png(out.path_join("exercise_%02d.png"%ex))!=OK:failed=true
		manifest.store_line("%s\t%s\t%s\t%s\t3"%[ex,Records.EXERCISES[ex],station,mass])
	manifest.close()
	print("Full-yard catalog: 34 IDs, 102 native frames; errors=",failed)
	quit(1 if failed else 0)
