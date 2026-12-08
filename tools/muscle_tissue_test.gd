extends SceneTree
const T=preload("res://muscle_tissue.gd")
const A=preload("res://athlete.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var model:=T.new()
	check(model.fiber.size()==54 and T.NAMES.size()==27,"54 independent bundles")
	for i in range(120):
		model.step_bundle(19,1.0/60.0,1.0,0.82,0.7)
	check(model.activation[19]>0.95 and model.fiber[19]<0.82,"Shortening and contraction")
	check(model.activation[46]==0.0 and model.radius[46]==1.0,"Contralateral tissue remains independent")
	check(model.tendon[19]>0.0 and model.force[19]>0.0,"Series tendon stretch and force")
	check(model.radius[19]>1.05 and model.fatigue[19]>0.0,"Volume expansion and fatigue")
	check(absf(pow(T.radius_for_length(0.8),2.0)*0.8-1.0)<0.0001,"Approximate constant fiber volume")
	for i in range(120):
		model.step_bundle(22,1.0/60.0,0.0,1.28,0.0)
	check(model.passive[22]>0.01 and model.force[22]>0.01 and model.radius[22]<1.0,"Passive stretch at zero activation")
	var f: float=model.fatigue[19]
	for i in range(600):
		model.step_bundle(19,1.0/60.0,0.0,1.0,0.0)
	check(model.fatigue[19]<f and model.activation[19]<0.001,"Recovery and relaxation")
	var a:=A.new()
	root.add_child(a)
	var g: Array=[0.6,0.6,0.6,0.6,0.6,0.6]
	a.walk(0.0,0.0,g)
	var body=a.anatomical_model
	var initial_bones: int=body.rig.get_bone_count()
	for i in range(30):
		a.pose(0,0.0,0.0,1.0,0.0,g)
	var start: float=body.tissue.path_length[19]
	for i in range(60):
		a.pose(0,1.0,0.0,1.0,20.0,g)
	check(body.tissue.path_length[19]<start,"Solved pullup changes biceps fiber path")
	check(body.tissue.force[19]>0.0,"Actual workout generates tension")
	body.refresh_muscle_uniforms(true)
	check(body.material_slots[0].get_shader_parameter("tissue_l4") is Vector4,"Tissue deformation drives shader")
	check(body.rig.get_bone_count()==initial_bones,"Original skeleton preserved")
	check(body.last_target_errors[0]<0.04 and body.last_target_errors[1]<0.04,"Grip IK preserved")
	# Equal joint geometry: active motor and unconscious limp are different.
	var active:=T.new()
	var limp:=T.new()
	var drive:=PackedFloat32Array()
	drive.resize(16); drive.fill(0.8)
	var pose_motion: Array=[[0.5,0.7,0.2,0.3,0.2,0.1,0.1,0.2,0.1],[0.2,0.3,-0.1,0.3,0.1,-0.2,0,0,-0.1]]
	var source: Array=[1,0,0,5,5,5,5,5,5,2,2,3,3,4,4,3]
	for i in range(60):
		active.step(1.0/60.0,drive,pose_motion,[0,0,0,0,0,0],source,0.4,false)
		limp.step(1.0/60.0,drive,pose_motion,[0,0,0,0,0,0],source,0.4,true)
	check(active.activation[19]>limp.activation[19]*3.0,"Limp tissue loses active motor tension")
	check(absf(active.path_length[19]-limp.path_length[19])<0.0001,"Limp retains physical geometry")
	var start_time:=Time.get_ticks_usec()
	var samples: Array=[]
	for i in range(30):
		samples.append(T.new())
	var excitation:=PackedFloat32Array()
	excitation.resize(16); excitation.fill(0.5)
	var motion: Array=[[0.5,0.7,0.2,0.3,0.2,0.1,0.1,0.2,0.1],[0.2,0.3,-0.1,0.3,0.1,-0.2,0,0,-0.1]]
	for frame in range(60):
		for t in samples:
			t.step(1.0/60.0,excitation,motion,[0.5,0.5,0.5,0.5,0.5,0.5],[1,0,0,5,5,5,5,5,5,2,2,3,3,4,4,3],0.5,false)
	for t in samples:
		for i in range(T.COUNT):
			check(is_finite(t.force[i]) and t.radius[i]>0.0,"Crowd tissue finite")
	print("54 bundles x 30 athletes; 60 simulation ticks mean usec: ",float(Time.get_ticks_usec()-start_time)/60.0)
	print("Muscle tissue failures: ",failures)
	a.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
