extends RefCounted
## Keep the four existing entrance specimens. Extend the same licensed source
## to fourteen genuinely existing in-park trees with economical raised crowns.
## No planting roots, blockers, RNG, or paths are generated or relocated here.
const Scan=preload("res://assets/broadleaf/broadleaf.gltf")
const Middle=preload("res://assets/broadleaf/belt_woodland.gltf")
const Shadow=preload("res://assets/broadleaf/belt_shadow.gltf")
const ShaderScan=preload("res://environment/scan_broadleaf.gdshader")
const BASE=[preload("res://assets/broadleaf/stem_base.webp"),preload("res://assets/broadleaf/fork_base.webp"),preload("res://assets/broadleaf/canopy.webp")]
const NORMAL=[preload("res://assets/broadleaf/stem_normal.webp"),preload("res://assets/broadleaf/fork_normal.webp"),preload("res://assets/broadleaf/canopy_normal.webp")]
const SOURCE_HEIGHT:=4.55
const CROWN_LIFT:=1.23
static func detailed(pos:Vector3)->bool:
	return (is_equal_approx(absf(pos.x),5.9) and is_equal_approx(pos.z,23.6)) or (is_equal_approx(absf(pos.x),8.0) and is_equal_approx(pos.z,32.0))
static func middle(pos:Vector3)->bool:
	# Six existing close-to-court plantings and eight existing promenade trees.
	if is_equal_approx(absf(pos.x),20.8) and pos.z in [6.5,16.0,32.5]:return true
	for side:float in [-1.,1.]:
		for z:float in [-9.,0.,9.,18.]:
			var existing:=Vector3(side*30.5+.6*sin(z*.7),0,z+.6*sin(30.5))
			if pos.distance_to(existing)<.001:return true
	return false
static func selected(pos:Vector3,layer:int)->bool:
	return layer==0 and (detailed(pos) or middle(pos))
static func mesh_from(scene:PackedScene)->Mesh:
	var a=scene.instantiate()
	var inst:MeshInstance3D=a as MeshInstance3D
	if not inst:
		var list:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
		if not list.is_empty():inst=list[0] as MeshInstance3D
	var selected_mesh:Mesh=inst.mesh if inst else null;a.free();return selected_mesh
static func specimen_mesh()->Mesh:return mesh_from(Scan)
# Monotone analytic deformation keeps true 3D source connectivity and roots;
# lower branches/canopy move above player head while top height stays fixed.
# One shared mesh and shadow contour are generated, never per-tree copies.
static func raised_y(y:float)->float:
	if y<=0. or y>=SOURCE_HEIGHT:return y
	return y+CROWN_LIFT*sin(PI*y/SOURCE_HEIGHT)
static func y_derivative(y:float)->float:
	if y<=0. or y>=SOURCE_HEIGHT:return 1.
	return 1.+CROWN_LIFT*PI/SOURCE_HEIGHT*cos(PI*y/SOURCE_HEIGHT)
static func raised_mesh(source:Mesh)->ArrayMesh:
	if not source:return null
	var result:=ArrayMesh.new()
	for idx in source.get_surface_count():
		var a:=source.surface_get_arrays(idx)
		var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL]!=null else PackedVector3Array()
		var tangent:PackedFloat32Array=a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT]!=null else PackedFloat32Array()
		for i in vertices.size():
			var v:=vertices[i];var scale:=y_derivative(v.y);v.y=raised_y(v.y);vertices[i]=v
			if normals.size()==vertices.size():
				var n:=normals[i];normals[i]=Vector3(n.x,n.y/scale,n.z).normalized()
			if tangent.size()==vertices.size()*4:
				var at:=4*i;var t:=Vector3(tangent[at],tangent[at+1]*scale,tangent[at+2]).normalized()
				tangent[at]=t.x;tangent[at+1]=t.y;tangent[at+2]=t.z
		a[Mesh.ARRAY_VERTEX]=vertices
		if normals.size()>0:a[Mesh.ARRAY_NORMAL]=normals
		if tangent.size()>0:a[Mesh.ARRAY_TANGENT]=tangent
		result.add_surface_from_arrays(source.surface_get_primitive_type(idx),a)
	return result
static func build(park)->void:
	var mesh:=specimen_mesh();var mid:=raised_mesh(mesh_from(Middle));var shell:=raised_mesh(mesh_from(Shadow))
	if not mesh or not mid or not shell:return
	var materials:Array[ShaderMaterial]=[]
	for i in 3:
		var m:=ShaderMaterial.new();m.shader=ShaderScan;m.set_shader_parameter("leaves",i==2);m.set_shader_parameter("kind",1 if i==2 else 4)
		m.set_shader_parameter("pigment",BASE[i]);m.set_shader_parameter("relief",NORMAL[i]);materials.append(m);park.scenery_materials.append(m)
		park.specimen_wind.append(m)
	var proxy:=ShaderMaterial.new();proxy.shader=preload("res://environment/belt_shadow.gdshader")
	shell.surface_set_material(0,proxy);park.specimen_wind.append(proxy)
	# Keep the four previous detailed models first and exactly unchanged.
	var origins:=[]
	for full in [true,false]:
		for h in park.specimen_origins:
			if detailed(h[0])==full:origins.append(h)
	park.specimen_origins=origins
	for h in park.specimen_origins:
		var p:Vector3=h[0];var height:float=h[1];var v:=MeshInstance3D.new();v.name="Broadleaf_%d"%park.specimen_lods.size()
		var full:=detailed(p);v.mesh=mesh if full else mid
		for i in 3:v.set_surface_override_material(i,materials[i])
		var sy:=height/SOURCE_HEIGHT
		# Previous exact entrance variation; new source crowns are constrained
		# to their existing narrow planting pockets even at high quality.
		var variation:=.63+.055*sin(p.x*3.1) if full else .64+.05*sin(p.x*.61+p.z*.47)
		v.transform=Transform3D(Basis(Vector3.UP,fposmod(p.x*.61+p.z*.47,TAU))*Basis.from_scale(Vector3(sy*variation,sy,sy*variation)),p+Vector3.UP*.021*sy)
		v.set_meta("mid_canopy",not full);v.visible=park.current_quality>=2;park.add_child(v);park.specimen_lods.append(v)
		if not full:
			var sh:=MeshInstance3D.new();sh.name="ParkCanopyHighShadow_%d"%park.specimen_high_shadows.size();sh.mesh=shell
			sh.transform=v.transform;sh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			sh.visible=park.current_quality==2;park.add_child(sh);park.specimen_high_shadows.append(sh)
static func sync(park)->void:
	for item in park.specimen_fallback:
		var n:MultiMeshInstance3D=item[0]
		n.visible=park.current_quality<2 and (item[1]!=1 or park.current_quality>0)
	for n in park.specimen_lods:
		n.visible=park.current_quality>=2
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if n.get_meta("mid_canopy",false) and park.current_quality==2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for sh in park.specimen_high_shadows:sh.visible=park.current_quality==2
