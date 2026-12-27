extends RefCounted
## Four existing planting pockets. Real-source geometry is shared and the Low
## and Medium display is kept. No blockers, roots or paths are generated here.
const Scan=preload("res://assets/broadleaf/broadleaf.gltf")
const ShaderScan=preload("res://environment/scan_broadleaf.gdshader")
const BASE=[preload("res://assets/broadleaf/stem_base.webp"),preload("res://assets/broadleaf/fork_base.webp"),preload("res://assets/broadleaf/canopy.webp")]
const NORMAL=[preload("res://assets/broadleaf/stem_normal.webp"),preload("res://assets/broadleaf/fork_normal.webp"),preload("res://assets/broadleaf/canopy_normal.webp")]
static func selected(pos:Vector3,layer:int)->bool:
	return layer==0 and ((is_equal_approx(absf(pos.x),5.9) and is_equal_approx(pos.z,23.6)) or (is_equal_approx(absf(pos.x),8.0) and is_equal_approx(pos.z,32.0)))
static func specimen_mesh()->Mesh:
	var a=Scan.instantiate()
	var inst:MeshInstance3D=a as MeshInstance3D
	if not inst:
		var list:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
		if not list.is_empty():inst=list[0] as MeshInstance3D
	var selected_mesh:Mesh=inst.mesh if inst else null;a.free();return selected_mesh
static func build(park)->void:
	var mesh:=specimen_mesh()
	if not mesh:return
	var materials:Array[ShaderMaterial]=[]
	for i in 3:
		var m:=ShaderMaterial.new();m.shader=ShaderScan;m.set_shader_parameter("leaves",i==2);m.set_shader_parameter("kind",1 if i==2 else 4)
		m.set_shader_parameter("pigment",BASE[i]);m.set_shader_parameter("relief",NORMAL[i]);materials.append(m);park.scenery_materials.append(m)
		park.specimen_wind.append(m)
	for h in park.specimen_origins:
		var p:Vector3=h[0];var height:float=h[1];var v:=MeshInstance3D.new();v.name="Broadleaf_%d"%park.specimen_lods.size()
		v.mesh=mesh
		for i in 3:v.set_surface_override_material(i,materials[i])
		var sy:=height/4.55
		var variation:=.63+.055*sin(p.x*3.1)
		v.transform=Transform3D(Basis(Vector3.UP,fposmod(p.x*.61+p.z*.47,TAU))*Basis.from_scale(Vector3(sy*variation,sy,sy*variation)),p+Vector3.UP*.021*sy)
		v.visible=park.current_quality>=2;park.add_child(v);park.specimen_lods.append(v)
static func sync(park)->void:
	for item in park.specimen_fallback:
		var n:MultiMeshInstance3D=item[0]
		n.visible=park.current_quality<2 and (item[1]!=1 or park.current_quality>0)
	for n in park.specimen_lods:n.visible=park.current_quality>=2
