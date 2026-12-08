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
	for style in range(11):
		model.set_hairstyle(style)
		if model.head_accessories.hair.visible != (style > 0):
			push_error("Hairstyle visibility mismatch: "+str(style))
			quit(6)
			return
		if style > 0 and model.head_accessories.hair.mesh == null:
			push_error("Missing hairstyle mesh: "+str(style))
			quit(7)
			return
	model.set_hairstyle(2)
	if model.rig.get_bone_count() != 44:
		push_error("Finger rig not loaded.")
		quit(2)
		return
	var lean: Array = [0.0,0.0,0.0,0.0,0.0,0.0]
	var huge: Array = [1.0,1.0,1.0,1.0,1.0,1.0]
	a.walk(0.0,0.0,lean)
	var before: PackedVector3Array = model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	a.walk(0.0,0.0,huge)
	var after: PackedVector3Array = model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if before.size()!=13380 or after.size()!=13380 or model.body.mesh.get_surface_count()!=3:
		push_error("Unexpected character topology.")
		quit(3)
		return
	var biggest: float = 0.0
	for i in range(before.size()):
		biggest = maxf(biggest,before[i].distance_to(after[i]))
	if biggest<0.03:
		push_error("Physique growth did not deform the mesh.")
		quit(4)
		return
	var max_error: float = 0.0
	var max_correction: float = 0.0
	for stage in [0.0,0.5,1.0]:
		var g: Array = [stage,stage,stage,stage,stage,stage]
		for exercise in range(7):
			for grip in range(3 if exercise == 0 else 1):
				for step in range(41):
					a.pose(exercise,float(step)/40.0,0.0,1.0,0.0,g,grip)
					for hand in range(2):
						max_error = maxf(max_error,model.last_target_errors[hand])
						max_correction = maxf(max_correction,model.last_shoulder_corrections[hand])
					await process_frame
	a.airborne_pose(0.5,huge)
	await process_frame
	print("Character smoke test; vertices: ",before.size(),"; max morph displacement: ",biggest,"; grip reference error: ",max_error,"; shoulder correction: ",max_correction)
	if max_error > 0.005 or max_correction > 0.02:
		push_error("Unacceptable analytic grip or shoulder correction.")
		quit(5)
		return
	quit(0)
