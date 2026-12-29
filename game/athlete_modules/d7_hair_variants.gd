extends RefCounted
## D7-native grooming variations of its licensed combed locks. The source
## scalp/crop, skin binds and head anchor are retained; no old face/hair asset.
static var cached:Dictionary={}
static func styled_vertex(p:Vector3,style:int)->Vector3:
	var q:=p
	var top:=smoothstep(1.675,1.795,p.y)
	var center:=1.0-smoothstep(.018,.075,absf(p.x))
	var front:=smoothstep(-.035,.095,p.z)
	var back:=1.0-front
	# Groom roots below the crown stay on the identical fitted scalp.
	match style:
		2: q.y-=top*.023 # crew
		3: q.y-=top*.016; q.z+=top*front*.009 # French crop
		4: q.x+=top*.018*(.45+.55*front);q.y+=top*(.008-.012*smoothstep(-.04,.04,p.x)) # side part
		5: q.z-=top*.023;q.y-=top*.010 # slick back
		6: q.y+=top*front*.031;q.z-=top*front*.008 # quiff
		7: q.y-=top*.008*(1.-center);q.x*=1.-top*.12 # undercut
		8: q.y+=top*.009*(1.+sin(p.x*142.+p.z*98.));q.x+=top*.003*sin(p.z*170.);q.z+=top*.003*cos(p.x*150.) # curls
		9: q.y+=top*(.004+.041*center);q.x*=1.-top*.05 # safe moderate crest; no scalp compression
		10: q.y+=top*back*.024;q.z-=top*back*.018;q.x*=1.-top*.15 # swept back for tied top
	return q
static func variant(source:ArrayMesh,style:int)->ArrayMesh:
	if style<=1:return source
	if cached.has(style):return cached[style]
	var result:=ArrayMesh.new()
	for surf:int in source.get_surface_count():
		var arrays:Array=source.surface_get_arrays(surf)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		for i:int in vertices.size():
			var p:=vertices[i]
			vertices[i]=styled_vertex(p,style)
			# Inverse-transpose of the same local deformation keeps strand
			# normals consistent with the changed genuine 3-D silhouette.
			if i<normals.size():
				var h:=.0001
				var basis:=Basis((styled_vertex(p+Vector3(h,0,0),style)-vertices[i])/h,(styled_vertex(p+Vector3(0,h,0),style)-vertices[i])/h,(styled_vertex(p+Vector3(0,0,h),style)-vertices[i])/h)
				if absf(basis.determinant())>.04:normals[i]=(basis.inverse().transposed()*normals[i]).normalized()
		arrays[Mesh.ARRAY_VERTEX]=vertices
		if not normals.is_empty():arrays[Mesh.ARRAY_NORMAL]=normals
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		result.surface_set_material(surf,source.surface_get_material(surf))
	cached[style]=result
	return result
