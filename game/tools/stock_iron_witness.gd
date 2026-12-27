extends SceneTree
# One fixed comparison fixture for both revisions: same actual yard, actor, grip pose, lens and light.
# In the baseline checkout copy THIS very file and pass --baseline. No game inputs or settings are changed.
const Yard=preload("res://yard.gd")
const Athlete=preload("res://athlete.gd")
const Layout=preload("res://station_layout.gd")
const Weights=preload("res://free_weights.gd")
const Bar=preload("res://plate_load.gd")
var out_dir:=""
var baseline:=false
var checks:=0
var bad:=0
var yard:Node3D
var actor:Node3D
var g:=[.35,.35,.30,.32,.30,.32]
func _initialize()->void:call_deferred("run")
func ck(condition:bool,what:String)->void:
	checks+=1
	if not condition:bad+=1;push_error(what)
func capture(name_key:String,focus:Vector3,offset:Vector3)->void:
	if out_dir.is_empty():return
	yard.camera.global_position=focus+offset
	yard.camera.look_at(focus);yard.camera.current=true
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	ck(img!=null and not img.is_empty() and img.save_png(out_dir.path_join(name_key+".png"))==OK,"Frame "+name_key)
func case_bell(kg:float,canvas:bool)->void:
	actor.position=Layout.center(17);actor.rotation=Vector3.ZERO
	actor.pose(24,.5,0.,0.,kg,g)
	var rig=actor.hand_equipment;var root_bell:Node3D=rig.db[0]
	var y:MeshInstance3D=rig.heads[0]
	if not baseline:
		ck(y.get_meta("casting_kg",-1.)==kg,"Correct actual mass in hand: "+str(kg))
		var mark:=y.get_node_or_null("CastMark1") as MeshInstance3D
		ck(mark!=null and mark.mesh is TextMesh and mark.mesh.text=="%d KG"%int(kg),"Depth-tested outer marking "+str(kg))
	if canvas:
		var mid:=actor.global_position+Vector3.UP*.70
		await capture("bell_%d_context"%int(kg),mid,Vector3(1.48,1.10,1.30))
		var focus:=root_bell.global_position # same centre on both weights and both revisions
		var outward:=y.global_basis.y.normalized()
		await capture("bell_%d_end"%int(kg),focus,outward*.61+Vector3.UP*.21+Vector3.BACK*.20)
func bench_case()->void:
	# The real rack, supported denomination, same lens and lighting for both versions.
	for kg:float in [1.25,25.,50.]:
		yard.set_rack_stack(0,[kg])
		var plates:Array=yard.rack_plates[0]
		var node:MeshInstance3D=plates[plates.size()/2]
		ck(node.visible and is_equal_approx(Bar.total([kg]),20.+kg*2.),"Real paired bench plate "+str(kg))
		if not baseline:
			var lab:MeshInstance3D=node.get_node_or_null("CastMark1")
			ck(lab!=null and lab.mesh is TextMesh,"Depth-tested bench plate stamp")
		var offset:=Vector3(.88,.16,.17) if kg>2. else Vector3(.33,.055,.05)
		await capture("rack_"+str(int(kg*100))+"_end",node.global_position,offset)
		if kg==50.:await capture("rack_50_context",yard.rack_bars[0].global_position+Vector3.UP*.15,Vector3(2.5,1.30,2.24))
func belt_case()->void:
	# Weighted ring pull keeps the outside of the nearer weight free of the dip handrails.
	actor.position=Layout.center(18);actor.rotation=Vector3.ZERO;actor.pose(29,.38,0.,0.,25.,g)
	var face:MeshInstance3D=actor.hang_plates[0]
	ck(actor.hanging.visible and face.visible,"Real 25 kg belt at ring station")
	if not baseline:
		var mark:=face.get_node_or_null("CastMark-1") as MeshInstance3D
		ck(mark!=null and mark.mesh.text=="25 KG","Belt carries actual stamped denomination")
		var arr:PackedVector3Array=face.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var inner:=INF
		for v in arr:inner=minf(inner,Vector2(v.x,v.z).length())
		ck(absf(inner-.025)<.0001,"Open 50 mm bore")
	var p:=face.global_position
	await capture("belt_25_context",actor.global_position+Vector3.UP*1.50,Vector3(-1.30,.42,-3.15))
	await capture("belt_25_end",p,Vector3(-.26,.105,-.70))
func run()->void:
	for a in OS.get_cmdline_user_args():
		if a=="--baseline":baseline=true
		elif a.begins_with("--out="):out_dir=a.trim_prefix("--out=")
	if not out_dir.is_empty():
		ck(RenderingServer.get_current_rendering_method()=="forward_plus","Real Forward+ required for PNG")
		DirAccess.make_dir_recursive_absolute(out_dir)
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.min_size=Vector2i.ZERO;root.size=Vector2i(1280,720)
	yard=Yard.new();root.add_child(yard);yard.set_process(false)
	yard.weather.set_time_mode(2);yard.weather.set_weather(0);yard.sync_time_visuals()
	actor=Athlete.new();root.add_child(actor)
	yard.camera.fov=52.
	ck(Weights.DB_LOADS.size()==18 and Weights.DB_LOADS.front()==2. and Weights.DB_LOADS.back()==40. and Bar.MAX_TOTAL==525. and Bar.VALUES.size()==11,"Preserve nominal catalog, use physical sleeve limit")
	for step in 113:
		var kg:=20.+2.5*step
		ck(Bar.matches(Bar.for_weight(kg),kg),"Original 2.5 kg step: "+str(kg))
	for kg:float in Weights.DB_LOADS:
		await case_bell(kg,kg in [2.,40.])
	await belt_case()
	await bench_case()
	print("STOCK_IRON_WITNESS baseline=",baseline," checks=",checks," failures=",bad)
	actor.queue_free();yard.queue_free();await process_frame
	quit(1 if bad else 0)
