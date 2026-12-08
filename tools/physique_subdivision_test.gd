extends SceneTree
const A=preload("res://athlete.gd")
const S=preload("res://physique_subdivision.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var a:=A.new()
	var b:=A.new()
	root.add_child(a)
	root.add_child(b)
	var g: Array=[0.6,0.6,0.6,0.6,0.6,0.6]
	a.walk(0.0,0.0,g)
	b.walk(0.0,0.0,g)
	var m=a.anatomical_model
	var original: ArrayMesh=m.body.mesh
	var base: Array=original.surface_get_arrays(0)
	var bones: int=m.rig.get_bone_count()
	m.apply_skin_quality(3,true)
	m.set_high_geometry(true)
	var refined: ArrayMesh=m.body.mesh
	var fine: Array=refined.surface_get_arrays(0)
	var topology: Dictionary=S.topology
	var args: Array=[base[Mesh.ARRAY_VERTEX],base[Mesh.ARRAY_NORMAL],base[Mesh.ARRAY_TEX_UV2],topology.pairs,topology.colors,topology.uv,int(topology.n)]
	var serial: Array=S.build_vertices(args[0],args[1],args[2],args[3],args[4],args[5],args[6],false)
	var parallel: Array=S.build_vertices(args[0],args[1],args[2],args[3],args[4],args[5],args[6],true)
	check(serial==parallel,"Threaded subdivision identical to serial geometry")
	check(refined.get_surface_count()==original.get_surface_count(),"Same material surfaces")
	check(fine[Mesh.ARRAY_VERTEX].size()>base[Mesh.ARRAY_VERTEX].size()*3,"Dense geometry")
	check(fine[Mesh.ARRAY_INDEX].size()==base[Mesh.ARRAY_INDEX].size()*4,"Four triangles per original")
	var weights: PackedFloat32Array=fine[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array=fine[Mesh.ARRAY_BONES]
	for i in range(fine[Mesh.ARRAY_VERTEX].size()):
		var total:=0.0
		for j in range(4):
			total+=weights[i*4+j]
			check(indices[i*4+j]>=0 and indices[i*4+j]<bones,"Valid bone binding")
		check(absf(total-1.0)<0.001,"Normalized skin weights")
	for i in range(base[Mesh.ARRAY_VERTEX].size()):
		check(fine[Mesh.ARRAY_VERTEX][i]==base[Mesh.ARRAY_VERTEX][i],"Original landmarks preserved")
	b.anatomical_model.apply_skin_quality(3,true)
	b.anatomical_model.set_high_geometry(true)
	check(b.anatomical_model.body.mesh==refined,"Shared dense geometry")
	a.pose(0,1.0,0.0,1.0,0.0,g)
	check(m.rig.get_bone_count()==bones and m.last_target_errors[0]<0.04,"Grip and rig unchanged")
	check(m.joint_bends.x>0.0,"Pose drives corrective angle")
	var traits: Vector4=m.material_slots[0].get_shader_parameter("shape_traits")
	check(traits==m.Traits.for_identity(-1,m.stature),"Stable anatomy traits")
	check(m.Traits.for_identity(1,m.stature)!=m.Traits.for_identity(2,m.stature),"Resident anatomical variation")
	check(m.shared_skin_microdetail.get_width()==4096 and m.shared_skin_microdetail.get_height()==4096,"Shared 4K microdetail resource")
	m.apply_skin_quality(2,true)
	check(m.body.mesh==original,"Lower preset returns original geometry")
	print("Original vertices: ",base[Mesh.ARRAY_VERTEX].size()," Refined vertices: ",fine[Mesh.ARRAY_VERTEX].size()," Triangles: ",fine[Mesh.ARRAY_INDEX].size()/3)
	print("Physique subdivision failures: ",failures)
	a.queue_free()
	b.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
