extends SceneTree
const Athlete = preload("res://athlete.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var a: Athlete = Athlete.new()
	root.add_child(a)
	if not a.anatomical_model.loaded:
		push_error("Character mesh did not load.")
		quit(1)
		return
	var model = a.anatomical_model
	var lean: Array = [0.0,0.0,0.0,0.0,0.0,0.0]
	var huge: Array = [1.0,1.0,1.0,1.0,1.0,1.0]
	a.walk(0.0,0.0,lean)
	var before: PackedVector3Array = model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	a.walk(0.0,0.0,huge)
	var after: PackedVector3Array = model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if before.size()!=13380 or after.size()!=13380 or model.body.mesh.get_surface_count()!=3:
		push_error("Unexpected character topology.")
		quit(2)
		return
	var biggest: float = 0.0
	for i in range(before.size()):
		biggest = maxf(biggest,before[i].distance_to(after[i]))
	if biggest<0.03:
		push_error("Physique growth did not deform the mesh.")
		quit(3)
		return
	for exercise in range(7):
		for step in range(5):
			a.pose(exercise,float(step)/4.0,0.0,1.0,0.0,huge)
			await process_frame
	a.airborne_pose(0.5,huge)
	await process_frame
	print("Character smoke test OK; vertices: ",before.size(),"; maximum morph displacement: ",biggest)
	quit(0)
