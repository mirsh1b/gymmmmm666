extends SceneTree
const Athlete=preload("res://athlete.gd")
const BodyModel=preload("res://body_model.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(ok:bool,msg:String)->void:
	if not ok:failures+=1;push_error(msg)
func checkpoint_matches(actual:Variant,expected:Dictionary)->bool:
	return actual is Dictionary and JSON.stringify(actual)==JSON.stringify(JSON.parse_string(JSON.stringify(expected)))
func _run()->void:
	var start:=Time.get_ticks_usec();var a:=Athlete.new();root.add_child(a);var first_time:=Time.get_ticks_usec()-start
	start=Time.get_ticks_usec();var actors:Array[Athlete]=[a]
	for i in 5:var x:=Athlete.new();root.add_child(x);actors.append(x)
	var cached_time:=Time.get_ticks_usec()-start
	var m:BodyModel=a.anatomical_model;var n:BodyModel=actors[1].anatomical_model
	var mesh:Mesh=D7.skin(m).mesh;var neutral:=D7.vertices(n);var old_anchors:=n.rest_a.duplicate()
	check(m.d7_ready() and n.d7_ready() and BodyModel.asset_decode_count==1 and BodyModel.mesh_build_count==0,"One immutable controller decode and zero retired mesh builds")
	for actor in actors:
		var b:BodyModel=actor.anatomical_model
		check(b.d7_ready() and b.body.mesh==null and D7.skin(b).mesh==mesh and b.rig.get_bone_count()==44,"Shared exact new source, no alternate body")
	check(m.rig!=n.rig and m.binds!=n.binds and m.cz_d7_visual.render_rig!=n.cz_d7_visual.render_rig,"Mutable driver/render skeletons remain independent")
	check(m.cz_d7_visual.skin_material!=n.cz_d7_visual.skin_material and a.parts.size()==1 and a.parts.has("belt"),"Private materials and only real equipment parts")
	for i in m.cz_d7_visual.hair_nodes.size():check(m.cz_d7_visual.hair_nodes[i].mesh==n.cz_d7_visual.hair_nodes[i].mesh,"Identical source groom geometry shared")
	var g:Array=[.71,.30,.65,.40,.20,.92];a.walk(0.,0.,g)
	check(D7.vertices(n)==neutral and n.rest_a==old_anchors,"Changing one body leaves another's actual shape and anchors bit exact")
	var changed:=D7.vertices(m);var moved:=0
	for i in changed.size():
		if changed[i].distance_to(neutral[i])>.001:moved+=1
	check(moved>500,"Growth drives genuine source geometry")
	actors[1].walk(0.,0.,g)
	check(D7.vertices(n)==changed and D7.skin(m).mesh==D7.skin(n).mesh,"Matching profiles yield bit-identical source blend positions without mesh copies")
	m.refresh_muscle_uniforms(true);m.sweat=.37;m.physiology_time=Time.get_ticks_msec()-100;m.refresh_muscle_uniforms();var partial:Array=m.last_muscle_uniforms.duplicate(true);m.refresh_muscle_uniforms(true)
	check(partial==m.last_muscle_uniforms and is_equal_approx(float(partial[4]),.37),"Incremental tissue state equals forced complete state")
	m.set_visual_pump(.8);check(n.visual_pump==0.,"Pump state is per body")
	var other_color:Color=n.cz_d7_visual.briefs_materials[0].albedo_color;m.set_outfit([2,0,0,0]);check(n.cz_d7_visual.briefs_materials[0].albedo_color==other_color,"Private actual garment material")
	for i in 15:
		var v:=float(i)/15.;a.walk(0.,0.,[v,v,v,v,v,v])
	check(BodyModel.mesh_build_count==0 and BodyModel.shape_cache.is_empty() and D7.vertices(n)==changed,"No shape cache growth or corruption")
	# Fresh identical histories, not the previously diverged cache actors.
	# Compare the real 44 pose worker and the independently posed source.
	var serial_actor:=Athlete.new();var parallel_actor:=Athlete.new();root.add_child(serial_actor);root.add_child(parallel_actor)
	var sm:BodyModel=serial_actor.anatomical_model;var pm:BodyModel=parallel_actor.anatomical_model
	for actor in [serial_actor,parallel_actor]:actor.set_height_cm(195);actor.anatomical_model.set_face_identity(7);actor.walk(0.,0.,g)
	pm.parallel_pose=true;pm.parallel_tissue=true
	for frame in 12:
		var p:=float(frame)/12.;serial_actor.pose(0,p,0.,1.,20.,g);parallel_actor.pose(0,p,0.,1.,20.,g);pm.finish_pose_frame();pm.wait_tissue()
		for bone in 44:check(sm.rig.get_bone_pose(bone)==pm.rig.get_bone_pose(bone),"Actual serial/parallel driver parity")
		for bone in 39:check(sm.cz_d7_visual.render_rig.get_bone_pose(bone)==pm.cz_d7_visual.render_rig.get_bone_pose(bone),"Actual serial/parallel D7 pose parity")
	check(D7.vertices(sm)==D7.vertices(pm),"Exact source deform positions remain independent of pose workers")
	serial_actor.queue_free();parallel_actor.queue_free()
	var save_path: String=ProjectSettings.globalize_path("user://worker_save_test_%d.json"%OS.get_process_id())
	var save_data: Dictionary={"profiles":[{"name":"Test","records":{"0":12}}],"checkpoint":[{"position":[1,2,3]}]}
	var disk=preload("res://npc_disk_save.gd")
	var task: int=WorkerThreadPool.add_task(disk.write.bind(save_path,save_data.duplicate(true)))
	WorkerThreadPool.wait_for_task_completion(task)
	check(checkpoint_matches(disk.read(save_path),save_data),"Worker checkpoint contents")
	var changed_save: Dictionary=save_data.duplicate(true)
	changed_save.profiles[0].records["0"]=14
	check(disk.write(save_path,changed_save)==OK and checkpoint_matches(disk.read(save_path),changed_save),"Second checkpoint write")
	check(checkpoint_matches(disk.read(save_path+".bak"),save_data),"Previous NPC checkpoint retained")
	var corrupt:=FileAccess.open(save_path,FileAccess.WRITE)
	if corrupt!=null:
		corrupt.store_string("{truncated")
		corrupt.close()
	check(disk.read(save_path)==null and checkpoint_matches(disk.read(save_path+".bak"),save_data),"Corrupt primary does not prevent backup recovery")
	check(disk.write(save_path,changed_save)==OK and checkpoint_matches(disk.read(save_path+".bak"),save_data),"Corrupt primary cannot replace readable backup")
	for suffix in ["",".bak",".tmp",".bak.tmp"]:
		if FileAccess.file_exists(save_path+suffix):
			DirAccess.remove_absolute(save_path+suffix)
	print("D7 Optimization: first actor usec=",first_time," five cached actors usec=",cached_time," decoded controllers=",BodyModel.asset_decode_count," actual moved vertices=",moved," failures=",failures)
	for actor in actors:actor.queue_free()
	await process_frame;quit(0 if failures==0 else 1)
