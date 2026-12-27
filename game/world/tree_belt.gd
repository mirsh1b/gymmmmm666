extends RefCounted
## Switch only eligible deciduous plantings in the non-enterable outer ring.
## Native camera review rejected four coarse full-tree billboards at the fence.
## Every trunk/fork is now true, continuous 3D geometry. The leaves retain all
## 431 physically distributed CC0 source clusters instead of a whole-tree card.
const SCAN=preload("res://assets/broadleaf/belt_woodland.gltf")
const SHADOW=preload("res://assets/broadleaf/belt_shadow.gltf")
static func mesh_for_volume(scene:PackedScene=SCAN)->ArrayMesh:
	var a=scene.instantiate();var node:MeshInstance3D=a as MeshInstance3D
	if node==null:
		var list:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
		if not list.is_empty():node=list[0] as MeshInstance3D
	var result:ArrayMesh=node.mesh if node else null;a.free()
	return result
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
	var src:=mesh_for_volume()
	if not src or park.specimen_lods.size()!=4:return
	# Mesh is duplicated once per world (three surface material bindings); the
	# six actual pigment/normal resources and three wind materials are reused.
	var m:=src.duplicate() as ArrayMesh
	for i in 3:m.surface_set_material(i,park.specimen_lods[0].get_surface_override_material(i))
	# High: one inexpensive opaque-only shadow contour from actual cutouts.
	# Ultra: cast the complete alpha-tested original, never both at once.
	var shell:=mesh_for_volume(SHADOW).duplicate() as ArrayMesh
	var blocker:=ShaderMaterial.new();blocker.shader=preload("res://environment/belt_shadow.gdshader")
	shell.surface_set_material(0,blocker);park.specimen_wind.append(blocker)
	var mesh_bounds:=m.get_aabb().grow(.17)
	var chunks:=placement_chunks(park)
	for grid in chunks:
		var transforms:Array=chunks[grid];var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=m;mm.instance_count=transforms.size()
		var bounds:AABB=transforms[0]*mesh_bounds
		for i in transforms.size():
			mm.set_instance_transform(i,transforms[i]);bounds=bounds.merge(transforms[i]*mesh_bounds)
		mm.custom_aabb=bounds
		var node:=MultiMeshInstance3D.new();node.name="OuterDeciduous_%d_%d"%[grid.x,grid.y];node.multimesh=mm;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.visible=park.current_quality>=2;park.add_child(node);park.belt_lods.append(node)
		var shadow_mm:=MultiMesh.new();shadow_mm.transform_format=MultiMesh.TRANSFORM_3D;shadow_mm.mesh=shell;shadow_mm.instance_count=transforms.size()
		for i in transforms.size():shadow_mm.set_instance_transform(i,transforms[i])
		shadow_mm.custom_aabb=bounds
		var shadow:=MultiMeshInstance3D.new();shadow.name="HighBeltShadow_%d_%d"%[grid.x,grid.y];shadow.multimesh=shadow_mm
		shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shadow.visible=park.current_quality==2;park.add_child(shadow);park.belt_high_shadows.append(shadow)
static func sync(park)->void:
	for node in park.belt_lods:
		node.visible=park.current_quality>=2
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if park.current_quality>=3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for shadow in park.belt_high_shadows:shadow.visible=park.current_quality==2
	for node in park.belt_fallback:node.visible=park.current_quality<2
