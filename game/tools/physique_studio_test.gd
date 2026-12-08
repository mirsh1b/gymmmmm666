extends SceneTree
const Studio=preload("res://physique_studio.gd")
const A=preload("res://athlete.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var studio:=Studio.new()
	root.add_child(studio)
	check(not studio.visible and studio.pose_select.item_count==6,"Six inspection poses")
	check(Studio.profile_folder(0,"host")!=Studio.profile_folder(0,"guest"),"Separate profile archives")
	check(Studio.profile_folder(0,"local")!=Studio.profile_folder(1,"local"),"Separate slot archives")
	var a:=A.new()
	studio.scene.add_child(a)
	studio.athlete=a
	var g: Array=[0.7,0.7,0.7,0.7,0.7,0.7]
	a.walk(0.0,0.0,g)
	for index in range(6):
		var p:=studio.make_pose(index)
		p.gait.physique_flex=1.0 if index>0 else 0.0
		for i in range(25):
			a.anatomical_model.contraction_dt=1.0/60.0
			a.draw_targets(p,g,-1,0,0.0)
		check(Vector3(p.hip).is_finite(),"Finite pose")
		for i in range(a.anatomical_model.rig.get_bone_count()):
			check(a.anatomical_model.rig.get_bone_pose_position(i).is_finite(),"Finite posed bones")
	studio.show_anatomy(true)
	check(studio.volume_view.volumes.instance_count==54,"Separate volumetric muscle geometry")
	for i in range(54):
		var transform: Transform3D=studio.volume_view.volumes.get_instance_transform(i)
		check(transform.origin.is_finite() and transform.basis.determinant()>0.0,"Finite volume geometry")
	check(not a.anatomical_model.body.visible,"Internal view")
	studio.show_anatomy(false)
	check(a.anatomical_model.body.visible,"Skin restored")
	var image:=Image.create(32,32,false,Image.FORMAT_RGBA8)
	image.fill(Color("#30343a"))
	var dir_path: String="user://physique_test_%d/"%Time.get_ticks_usec()
	check(Studio.write_photo(dir_path,image,{"mass":75.0,"date":"test"})==OK,"Archive writes real image and metadata")
	var directory:=DirAccess.open(dir_path)
	if directory!=null:
		check(directory.get_files().size()==2,"Photo and metadata pair")
		for file in directory.get_files():
			directory.remove(file)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path))
	studio.queue_free()
	await process_frame
	print("Physique studio failures: ",failures)
	quit(0 if failures==0 else 1)
