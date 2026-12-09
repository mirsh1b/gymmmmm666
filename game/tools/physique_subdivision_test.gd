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
	var topology_builds_before: int=S.topology_build_count
	var once_mesh: ArrayMesh=S.refined(original,1)
	var once: Array=once_mesh.surface_get_arrays(0)
	var twice_mesh: ArrayMesh=S.refined(original,2)
	m.apply_skin_quality(3,true)
	m.set_high_geometry(true)
	var refined: ArrayMesh=m.body.mesh
	var fine: Array=refined.surface_get_arrays(0)
	var topology: Dictionary=S.topology
	var args: Array=[once[Mesh.ARRAY_VERTEX],once[Mesh.ARRAY_NORMAL],once[Mesh.ARRAY_TEX_UV2],topology.pairs,topology.colors,topology.uv,int(topology.n)]
	var serial: Array=S.build_vertices(args[0],args[1],args[2],args[3],args[4],args[5],args[6],false)
	var parallel: Array=S.build_vertices(args[0],args[1],args[2],args[3],args[4],args[5],args[6],true)
	check(serial==parallel,"Threaded second-level subdivision identical to serial geometry")
	check(refined==twice_mesh and m.geometry_level==2,"Ultra player uses two refinement levels")
	check(S.refined(original,1)==once_mesh and S.refined(original,2)==twice_mesh,"Both refinement levels are cached")
	check(S.topology_build_count-topology_builds_before==2,"Only two immutable topology levels built")
	# A different growth mesh has the same edge table and skin weights.
	# Switching levels used to discard the first table and rebuild it.
	b.walk(0.0,0.0,[0.61,0.6,0.6,0.6,0.6,0.6])
	var other_base: ArrayMesh=b.anatomical_model.source_body_mesh
	var other_once: ArrayMesh=S.refined(other_base,1)
	check(other_once!=once_mesh,"Different growth retains distinct vertex geometry")
	check(S.topology_build_count-topology_builds_before==2 and S.topology_cache.size()==2,"Alternating growth meshes reuse both topology levels")
	b.walk(0.0,0.0,g)
	check(refined.get_surface_count()==original.get_surface_count(),"Same material surfaces")
	check(once[Mesh.ARRAY_VERTEX].size()>base[Mesh.ARRAY_VERTEX].size()*3,"First refinement increases surface density")
	check(fine[Mesh.ARRAY_VERTEX].size()>once[Mesh.ARRAY_VERTEX].size()*3,"Second refinement increases surface density")
	check(once[Mesh.ARRAY_INDEX].size()==base[Mesh.ARRAY_INDEX].size()*4,"First pass creates four triangles per original")
	check(fine[Mesh.ARRAY_INDEX].size()==once[Mesh.ARRAY_INDEX].size()*4,"Second pass creates four triangles per first-level triangle")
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
	for i in range(once[Mesh.ARRAY_VERTEX].size()):
		check(fine[Mesh.ARRAY_VERTEX][i]==once[Mesh.ARRAY_VERTEX][i],"First-level landmarks preserved")
	b.anatomical_model.apply_skin_quality(3,true)
	b.anatomical_model.set_high_geometry(true)
	check(b.anatomical_model.body.mesh==refined,"Shared Ultra geometry cache")
	m.set_geometry_level(1)
	check(m.body.mesh==once_mesh,"Near-character LOD uses one refinement level")
	m.set_geometry_level(0)
	check(m.body.mesh==original,"Distant-character LOD uses source mesh")
	m.set_geometry_level(2)
	a.pose(0,1.0,0.0,1.0,0.0,g)
	check(m.rig.get_bone_count()==bones and m.last_target_errors[0]<0.04,"Grip and rig unchanged")
	check(m.joint_bends.x>0.0,"Pose drives corrective angle")
	var shape_traits: Vector4=m.material_slots[0].get_shader_parameter("shape_traits")
	var muscle_traits: Vector4=m.material_slots[0].get_shader_parameter("muscle_traits")
	check(shape_traits==m.Traits.for_identity(-1,m.stature),"Stable anatomy traits")
	check(muscle_traits==m.Traits.muscle_for_identity(-1,m.stature),"Stable muscle insertion traits")
	check(m.Traits.for_identity(1,m.stature)!=m.Traits.for_identity(2,m.stature),"Resident anatomical variation")
	check(m.Traits.muscle_for_identity(1,m.stature)!=m.Traits.muscle_for_identity(2,m.stature),"Resident muscle shape variation")
	for component in [muscle_traits.x,muscle_traits.y,muscle_traits.z,muscle_traits.w]:
		check(component>=0.95 and component<=1.05,"Muscle traits stay subtle")
	var pigment: Texture2D=m.material_slots[0].get_shader_parameter("skin_pigment_map") as Texture2D
	var normal_map: Texture2D=m.material_slots[0].get_shader_parameter("skin_normal_map") as Texture2D
	var surface_map: Texture2D=m.material_slots[0].get_shader_parameter("skin_surface_map") as Texture2D
	check(is_instance_valid(pigment) and is_instance_valid(normal_map) and is_instance_valid(surface_map),"All shared PBR skin maps are bound")
	if is_instance_valid(pigment) and is_instance_valid(normal_map) and is_instance_valid(surface_map):
		check(pigment.get_width()==512 and pigment.get_height()==512,"512 px pigment map")
		check(normal_map.get_width()==512 and normal_map.get_height()==512,"512 px normal map")
		check(surface_map.get_width()==512 and surface_map.get_height()==512,"512 px surface map")
		check(pigment==b.anatomical_model.material_slots[0].get_shader_parameter("skin_pigment_map"),"PBR textures are shared between bodies")
	check(is_instance_valid(m.shared_skin_microdetail) and m.shared_skin_microdetail.get_width()==4096 and m.shared_skin_microdetail.get_height()==4096,"Shared 4K seamless microdetail is loaded")
	check(m.shared_skin_microdetail==b.anatomical_model.shared_skin_microdetail,"4K microdetail is shared between bodies")
	m.apply_skin_quality(2,true)
	check(m.body.mesh==original,"Lower preset returns original geometry")
	print("Original vertices: ",base[Mesh.ARRAY_VERTEX].size()," One-level: ",once[Mesh.ARRAY_VERTEX].size()," Ultra vertices: ",fine[Mesh.ARRAY_VERTEX].size()," Ultra triangles: ",fine[Mesh.ARRAY_INDEX].size()/3)
	print("Physique subdivision failures: ",failures)
	a.queue_free()
	b.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
