extends RefCounted
# One indexed refinement pass. All material surfaces share the same edge
# indices, bind data and rest coordinates, so clothing seams stay closed.
# This is a subdivided MakeHuman mesh, not a new scan or rig.
static var topology: Dictionary={}
static var build_count:=0

static func make_topology(mesh: ArrayMesh) -> Dictionary:
	var source: Array=mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=source[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray=source[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array=source[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array=source[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=source[Mesh.ARRAY_WEIGHTS]
	var n:=vertices.size()
	var edges: Dictionary={}
	var pairs:=PackedInt32Array()
	var split: Array=[]
	for surface in range(mesh.get_surface_count()):
		var ix: PackedInt32Array=mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX]
		var out:=PackedInt32Array()
		out.resize(ix.size()*4)
		for k in range(0,ix.size(),3):
			var a:=ix[k]
			var b:=ix[k+1]
			var c:=ix[k+2]
			var mids:=PackedInt32Array()
			for endpoints in [Vector2i(a,b),Vector2i(b,c),Vector2i(c,a)]:
				var p:=Vector2i(mini(endpoints.x,endpoints.y),maxi(endpoints.x,endpoints.y))
				if not edges.has(p):
					edges[p]=(pairs.size() >> 1)
					pairs.append(p.x)
					pairs.append(p.y)
				mids.append(n+int(edges[p]))
			var ab:=mids[0]
			var bc:=mids[1]
			var ca:=mids[2]
			var triangles: Array=[a,ab,ca,ab,b,bc,ca,bc,c,ab,bc,ca]
			for j in range(12):
				out[k*4+j]=triangles[j]
		split.append(out)
	var count:=n+(pairs.size() >> 1)
	colors.resize(count); uv.resize(count); bones.resize(count*4); weights.resize(count*4)
	for k in range(0,pairs.size(),2):
		var a:=pairs[k]
		var b:=pairs[k+1]
		var dst:=n+(k >> 1)
		colors[dst]=colors[a].lerp(colors[b],0.5)
		# A cloth/skin boundary edge is pinned at both endpoints. Interpolated
		# alpha is a deformation envelope, never material transparency.
		uv[dst]=uv[a].lerp(uv[b],0.5)
		var total: Dictionary={}
		for source_index in [a,b]:
			for j in range(4):
				var bi:=bones[source_index*4+j]
				total[bi]=float(total.get(bi,0.0))+weights[source_index*4+j]*0.5
		var ranked: Array=total.keys()
		ranked.sort_custom(func(x,y): return float(total[x])>float(total[y]))
		var sum:=0.0
		for j in range(mini(4,ranked.size())):
			sum+=float(total[ranked[j]])
		for j in range(4):
			bones[dst*4+j]=int(ranked[j]) if j<ranked.size() else 0
			weights[dst*4+j]=float(total[ranked[j]])/maxf(sum,0.000001) if j<ranked.size() else 0.0
	return {"n":n,"pairs":pairs,"indices":split,"colors":colors,"uv":uv,"bones":bones,"weights":weights}

static func refined(mesh: ArrayMesh) -> ArrayMesh:
	if mesh.has_meta("physique_refined"):
		return mesh.get_meta("physique_refined") as ArrayMesh
	var src: Array=mesh.surface_get_arrays(0)
	var positions: PackedVector3Array=src[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=src[Mesh.ARRAY_NORMAL]
	var uv2: PackedVector2Array=src[Mesh.ARRAY_TEX_UV2]
	if topology.is_empty() or int(topology.n)!=positions.size():
		topology=make_topology(mesh)
	var n: int=topology.n
	var pairs: PackedInt32Array=topology.pairs
	var colors: PackedColorArray=topology.colors
	var uv: PackedVector2Array=topology.uv
	var count:=n+(pairs.size() >> 1)
	positions.resize(count); normals.resize(count); uv2.resize(count)
	for k in range(0,pairs.size(),2):
		var a:=pairs[k]
		var b:=pairs[k+1]
		var dst:=n+(k >> 1)
		var p:=positions[a].lerp(positions[b],0.5)
		var na:=normals[a]
		var nb:=normals[b]
		var normal: Vector3=(na+nb).normalized()
		if normal.length_squared()<0.0001:
			normal=na
		# Tangent-plane midpoint projection rounds the silhouette without
		# moving original vertices or changing rig landmarks.
		var tangent_a:=p-na*(p-positions[a]).dot(na)
		var tangent_b:=p-nb*(p-positions[b]).dot(nb)
		var rounding:=((tangent_a+tangent_b)*0.5-p).limit_length(0.0025)
		var safe:=minf(colors[a].a,colors[b].a)
		if uv[dst].y>1.52:
			safe*=0.25
		positions[dst]=p+rounding*safe*0.65
		normals[dst]=normal
		uv2[dst]=uv2[a].lerp(uv2[b],0.5)
	var result:=ArrayMesh.new()
	for ix in topology.indices:
		var arrays: Array=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=positions
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_TEX_UV]=uv
		arrays[Mesh.ARRAY_TEX_UV2]=uv2
		arrays[Mesh.ARRAY_BONES]=topology.bones
		arrays[Mesh.ARRAY_WEIGHTS]=topology.weights
		arrays[Mesh.ARRAY_INDEX]=ix
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	build_count+=1
	mesh.set_meta("physique_refined",result)
	return result
