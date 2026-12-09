extends SceneTree
# Real Godot review: the production rack, skeleton, bar and procedural motion.
const Yard=preload("res://yard.gd")
const Athlete=preload("res://athlete.gd")
const Balance=preload("res://training_balance.gd")
const Layout=preload("res://station_layout.gd")
const Physique=preload("res://anatomical_physique.gd")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(960,640)
	DirAccess.make_dir_recursive_absolute("squat-review")
	var yard:=Yard.new()
	root.add_child(yard)
	yard.set_process(false)
	var actor:=Athlete.new()
	root.add_child(actor)
	var g: Array=[1.0,1.0,1.0,1.0,1.0,1.0]
	actor.position=Layout.center(10)
	actor.anatomical_model.set_physique(Physique.clean({"fat":12.0},g),g)
	actor.anatomical_model.apply_skin_quality(3,true)
	actor.anatomical_model.set_high_geometry(true)
	yard.update_bench_racks([10])
	var camera: Camera3D=yard.camera
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.7
	camera.position=actor.position+Vector3(2.5,1.80,-6.0)
	camera.look_at(actor.position+Vector3(0,1.08,0))
	for frame in range(32):
		var phase: float=0.5+0.5*cos(TAU*float(frame)/32.0)
		actor.pose(Balance.SQUAT,phase,0.0,1.0,60.0,g,0,false,1.0,1.0/15.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var img: Image=root.get_texture().get_image()
		if img.is_empty() or img.save_png("squat-review/frame_%03d.png"%frame)!=OK:
			push_error("Cannot capture squat review")
			quit(1)
			return
	# Close rear and side views: the rack must not hide the hands in review.
	for angle in [0,-90,180]:
		var direction:=Vector3(0,0,-1).rotated(Vector3.UP,deg_to_rad(float(angle)))
		camera.position=actor.position+direction*4.0+Vector3(0,1.55,0)
		camera.look_at(actor.position+Vector3(0,1.08,0))
		for p in [0.0,1.0]:
			actor.pose(Balance.SQUAT,p,0.0,1.0,60.0,g,0,false,1.0,1.0/15.0)
			await process_frame
			await RenderingServer.frame_post_draw
			var img: Image=root.get_texture().get_image()
			if img.save_png("squat-review/angle_%03d_%d.png"%[angle,int(p)])!=OK:
				quit(1)
				return
	print("Squat visual review: 32 native frames and six diagnostic views")
	quit(0)
