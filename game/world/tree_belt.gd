extends RefCounted
## Switch only eligible deciduous plantings in the non-enterable outer ring.
## All billboards use four real depth slices with source-space normals, and
## shared stationary transforms. Grass/fruit, pines, roots and blockers are not replaced.
const SHADER=preload("res://environment/belt_canopy.gdshader")
const BASE=preload("res://assets/broadleaf/belt_volume.webp")
const NORMAL=preload("res://assets/broadleaf/belt_normals.webp")
static func mesh_for_volume()->ArrayMesh:
	var v:=PackedVector3Array();var uv:=PackedVector2Array();var uv2:=PackedVector2Array();var idx:=PackedInt32Array()
	for layer in 4:
		var z:float=-3.15+(float(layer)+.5)*1.575
		var b:=v.size()
		v.append_array(PackedVector3Array([Vector3(-3.15,-.15,z),Vector3(-3.15,4.77,z),Vector3(3.15,4.77,z),Vector3(3.15,-.15,z)]))
		uv.append_array(PackedVector2Array([Vector2(0,1),Vector2.ZERO,Vector2(1,0),Vector2.ONE]))
		for i in 4:uv2.append(Vector2(float(layer),0.))
		idx.append_array(PackedInt32Array([b,b+1,b+2,b,b+2,b+3]))
	var arr:=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=v;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_TEX_UV2]=uv2;arr[Mesh.ARRAY_INDEX]=idx
	var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	m.custom_aabb=AABB(Vector3(-3.55,-.16,-3.55),Vector3(7.10,5.02,7.10))
	return m
static func placement_chunks(park)->Dictionary:
	var chunks:={}
	for e in park.belt_origins:
		var p:Vector3=e[0];var height:float=e[1];var sy:=height/4.55
		var bit:=sin(p.x*.31+p.z*.41);var width:float=(.79+.14*bit)*sy
		var transform:=Transform3D(Basis(Vector3.UP,fposmod(p.x*.61+p.z*.47,TAU))*Basis.from_scale(Vector3(width,sy,width)),p+Vector3.UP*.021*sy)
		var grid:=Vector2i(floori(p.x/32.),floori(p.z/32.))
		if not chunks.has(grid):chunks[grid]=[]
		chunks[grid].append(transform)
	return chunks
static func build(park)->void:
	var m:=mesh_for_volume();var mat:=ShaderMaterial.new();mat.shader=SHADER;mat.set_shader_parameter("pigment",BASE);mat.set_shader_parameter("object_normals",NORMAL);mat.set_shader_parameter("kind",1);m.surface_set_material(0,mat)
	park.scenery_materials.append(mat);park.specimen_wind.append(mat)
	var chunks:=placement_chunks(park)
	for grid in chunks:
		var transforms:Array=chunks[grid];var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=m;mm.instance_count=transforms.size()
		var bounds:AABB=transforms[0]*m.custom_aabb
		for i in transforms.size():
			mm.set_instance_transform(i,transforms[i]);bounds=bounds.merge(transforms[i]*m.custom_aabb)
		mm.custom_aabb=bounds
		var node:=MultiMeshInstance3D.new();node.name="OuterDeciduous_%d_%d"%[grid.x,grid.y];node.multimesh=mm;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible=park.current_quality>=2;park.add_child(node);park.belt_lods.append(node)
static func sync(park)->void:
	for node in park.belt_lods:node.visible=park.current_quality>=2
	for node in park.belt_fallback:node.visible=park.current_quality<2
