extends RefCounted
## Low-luminance oral/canthus backing only shows through open boundaries of
## the source head. Actual skin, eyelids and lips remain the front surfaces.
static func patch(parent:Node3D, tag:String, center:Vector3, scale:Vector3, tint:Color, bend:float) -> void:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var indices:=PackedInt32Array()
	const N=24
	for i in N+1:
		var t:=float(i)/N*2.0-1.0
		var thick:=sqrt(maxf(0.0,1.0-t*t))
		for sign_y:float in [-1.,1.]:
			vertices.append(center+Vector3(scale.x*t,sign_y*scale.y*thick-scale.y*.22*t*t,bend*t*t))
			normals.append(Vector3.FORWARD)
		if i<N:
			var a:=i*2
			indices.append_array(PackedInt32Array([a,a+1,a+2,a+1,a+3,a+2]))
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat:=StandardMaterial3D.new();mat.albedo_color=tint;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=.97;mat.metallic_specular=.04
	var node:=MeshInstance3D.new();node.name=tag;node.mesh=mesh;node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node)

static func build(parent:Node3D) -> void:
	patch(parent,"OralInterior",Vector3(0,1.598,-.148),Vector3(.034,.009,0.),Color("#42252b"),.013)
	for side:int in [-1,1]:
		patch(parent,"CanthusLeft" if side<0 else "CanthusRight",Vector3(.031*side,1.668,-.133),Vector3(.022,.007,0.),Color("#985f58"),.003)

# Fray the open scalp perimeter, not the top seams/style accessories. Small
# tapered ribbons share the hair draw call and are cached with each haircut.
static func feather_hairline(vertices:PackedVector3Array, normals:PackedVector3Array, colors:PackedColorArray, indices:PackedInt32Array) -> void:
	var counts:Dictionary={}
	for i in range(0,indices.size(),3):
		for j in 3:
			var a:=indices[i+j];var b:=indices[i+(j+1)%3]
			var key:=Vector2i(mini(a,b),maxi(a,b))
			counts[key]=int(counts.get(key,0))+1
	for key:Vector2i in counts:
		if counts[key]!=1:continue
		var a:=vertices[key.x];var b:=vertices[key.y];var center:=(a+b)*.5
		if center.y<1.666 or center.y>1.754 or center.z>-.005:continue
		var v:=b-a;var length:=v.length()
		if length<.001 or length>.028:continue
		var tangent:=v/length
		var pieces:=clampi(ceili(length/.00135),2,12)
		for j in pieces:
			var t:=(j+.45)/pieces
			var n:=normals[key.x].lerp(normals[key.y],t).normalized()
			var seed_value:=sin((key.x+3)*17.31+(j+2)*83.71)*4783.213
			var jitter:=seed_value-floorf(seed_value)
			var pos:=a.lerp(b,t)+n*.00026
			var w:=tangent*(.00023+.00012*jitter)
			var reach:=.00065+.00145*jitter
			var root_pos:=pos+Vector3.UP*.0008
			var tip:=pos+Vector3.DOWN*reach+tangent*(reach*(.20+.40*jitter))
			var start:=vertices.size()
			vertices.append_array(PackedVector3Array([root_pos-w,root_pos+w,tip]))
			var c:Color=colors[key.x].lerp(colors[key.y],t)
			for k in 3: normals.append(n);colors.append(c.darkened(.04))
			indices.append_array(PackedInt32Array([start,start+1,start+2]))
