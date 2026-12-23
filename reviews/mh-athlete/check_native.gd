extends SceneTree
var sk:Skeleton3D
var meshes:Array[MeshInstance3D]=[]
func seek(n:Node)->void:
	if n is Skeleton3D:sk=n
	if n is MeshInstance3D:meshes.append(n)
	for c:Node in n.get_children():seek(c)
func _initialize()->void:go.call_deferred()
func go()->void:
	var doc:=GLTFDocument.new();var state:=GLTFState.new()
	var path:=OS.get_environment("BODY_STUDY_SOURCE").path_join("athlete.glb")
	if doc.append_from_file(path,state)!=OK:quit(1);return
	var n:=doc.generate_scene(state);root.add_child(n);seek(n)
	print("Skeleton ",sk.get_bone_count(),"; nodes ",meshes.size(),"; native names ",sk.get_bone_name(0)," ",sk.get_bone_name(2))
	var bad:=0;var tris:=0;var total:=0
	var labels:={}
	for a in meshes:
		print(a.name," ",a.get_blend_shape_count()," keys; skin ",a.skin.get_bind_count()," binds; first ",a.mesh.get_blend_shape_name(0))
		total+=a.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size();tris+=a.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3
		var verts:PackedVector3Array=a.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var weights:PackedFloat32Array=a.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS];var bones:PackedInt32Array=a.mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES]
		if a.mesh.get_surface_count()!=1 or weights.size()!=4*verts.size() or bones.size()!=weights.size() or a.get_blend_shape_count()!=23:bad+=1
		for i in verts.size():
			var s:=0.
			for j in 4:
				s+=weights[i*4+j]
				if bones[i*4+j]<0 or bones[i*4+j]>=163 or not is_finite(weights[i*4+j]):bad+=1
			if absf(s-1.0)>.001:bad+=1
		var m:=a.mesh.surface_get_material(0) as BaseMaterial3D
		if m==null:bad+=1
		elif a.name in ["Body","Eyes","Hair","Brows","Trainers"] and m.albedo_texture==null:bad+=1
		for i in a.get_blend_shape_count():labels[String(a.mesh.get_blend_shape_name(i))]=true
	if sk.get_bone_count()!=163 or labels.size()!=23 or meshes.size()!=9 or tris>35000:bad+=1
	print("NATIVE ATHLETE IMPORT: ",total," vertices; ",tris," triangles; ",labels.keys(),"; ",bad," failures")
	n.free();quit(1 if bad>0 else 0)
