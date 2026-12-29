extends RefCounted
## Static hall-only geometry. No light, collision, clock, weather or game-state owners.
const MeshScript = preload("res://environment/hall_ceiling_mesh.gd")
const Coat = preload("res://environment/gym_powder_coat.gdshader")

static func transforms_for(origins:Array[Vector3]) -> Array[Transform3D]:
	var transforms:Array[Transform3D]=[]
	for origin in origins:
		transforms.append(Transform3D(Basis.IDENTITY,origin))
	return transforms

static func _emit_batch(p,name:String,part:int,mat:ShaderMaterial,transforms:Array[Transform3D],tint:Color,scenery:bool) -> void:
	var mesh=MeshScript.new()
	mesh.part=part
	mesh.material=mat
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=mesh
	mm.instance_count=transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i,transforms[i])
		mm.set_instance_color(i,tint)
	var node:=MultiMeshInstance3D.new()
	node.name=name
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	p.add_child(node)
	p.render_batches.append(node)
	p.instance_count+=mm.instance_count
	# Coat is an immutable dry indoor material; it has no weather uniforms.
	# The other two share the existing world-local scenery material pool.
	if scenery and not p.scenery_materials.has(mat):
		p.scenery_materials.append(mat)

static func roof(p,center:Vector3) -> void:
	var mat:ShaderMaterial=p.resource_pool.mesh_for("box",0).material
	var origins:Array[Vector3]=[center]
	_emit_batch(p,"HallPressedRoof",MeshScript.Part.ROOF,mat,transforms_for(origins),Color.WHITE,true)

static func fixtures(p,origins:Array[Vector3]) -> void:
	var housing:=ShaderMaterial.new()
	housing.shader=Coat
	housing.set_shader_parameter("paint",Color("#304344"))
	housing.set_shader_parameter("bare_steel",0.)
	var diffuser:ShaderMaterial=p.resource_pool.mesh_for("lamp",0).material
	var transforms:=transforms_for(origins)
	_emit_batch(p,"HallChannelHousing",MeshScript.Part.HOUSING,housing,transforms,Color.WHITE,false)
	# Retain the original kind-8 emission/night semantics in this geometry-only stage.
	_emit_batch(p,"HallOpalDiffuser",MeshScript.Part.DIFFUSER,diffuser,transforms,Color("#fff1c8"),true)
