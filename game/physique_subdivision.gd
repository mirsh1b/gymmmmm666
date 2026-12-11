extends RefCounted
const MeshWorkers=preload("res://body_mesh_workers.gd")
# Up to two indexed refinement passes. All material surfaces share edge
# indices, bind data and rest coordinates, so clothing seams stay closed.
# This is a refined MakeHuman mesh, not a new scan or a replacement rig.
# Keep both levels resident; alternating near-player NPCs must not
# rebuild the same edge table and skin weights over and over.
static var topology: Dictionary={}
static var topology_cache: Dictionary={}
static var topology_build_count:=0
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
		var ix: PackedInt32Array=source[Mesh.ARRAY_INDEX] if surface==0 else mesh.surface_get_arrays(surface)[Mesh.ARRAY_INDEX]
		var out:=PackedInt32Array()
		out.resize(ix.size()*4)
		for k in range(0,ix.size(),3):
			var a:=ix[k]
			var b:=ix[k+1]
			var c:=ix[k+2]
			var ab:=0
			var bc:=0
			var ca:=0
			for edge in range(3):
				var x: int=a if edge==0 else (b if edge==1 else c)
				var y: int=b if edge==0 else (c if edge==1 else a)
				var p:=Vector2i(mini(x,y),maxi(x,y))
				if not edges.has(p):
					edges[p]=(pairs.size() >> 1)
					pairs.append(p.x)
					pairs.append(p.y)
				var mid:=n+int(edges[p])
				if edge==0:
					ab=mid
				elif edge==1:
					bc=mid
				else:
					ca=mid
			var dst:=k*4
			out[dst]=a
			out[dst+1]=ab
			out[dst+2]=ca
			out[dst+3]=ab
			out[dst+4]=b
			out[dst+5]=bc
			out[dst+6]=ca
			out[dst+7]=bc
			out[dst+8]=c
			out[dst+9]=ab
			out[dst+10]=bc
			out[dst+11]=ca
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

static func build_vertices(positions: PackedVector3Array,normals: PackedVector3Array,uv2: PackedVector2Array,pairs: PackedInt32Array,colors: PackedColorArray,uv: PackedVector2Array,n: int,threaded: bool) -> Array:
	var job:=MeshWorkers.new()
	job.positions=positions
	job.normals=normals
	job.uv2=uv2
	job.pairs=pairs
	job.colors=colors
	job.uv=uv
	job.n=n
	return job.subdivide(threaded)

static func refine_once(mesh: ArrayMesh) -> ArrayMesh:
	if mesh.has_meta("physique_refined"):
		return mesh.get_meta("physique_refined") as ArrayMesh
	var src: Array=mesh.surface_get_arrays(0)
	var positions: PackedVector3Array=src[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=src[Mesh.ARRAY_NORMAL]
	var uv2: PackedVector2Array=src[Mesh.ARRAY_TEX_UV2]
	# Only explicitly tagged body meshes share topology. Unrelated meshes
	# with the same vertex count are not assumed to be interchangeable.
	var family: String=str(mesh.get_meta("dvor_body_topology",""))
	var shared: bool=family in ["anatomy_v1","anatomy_v1:1"]
	if shared and topology_cache.has(family) and int(topology_cache[family].n)==positions.size():
		topology=topology_cache[family]
	else:
		topology=make_topology(mesh)
		topology_build_count+=1
		if shared:
			topology_cache[family]=topology
	var n: int=topology.n
	var pairs: PackedInt32Array=topology.pairs
	var colors: PackedColorArray=topology.colors
	var uv: PackedVector2Array=topology.uv
	var geometry: Array=build_vertices(positions,normals,uv2,pairs,colors,uv,n,MeshWorkers.enabled())
	positions=geometry[0]
	normals=geometry[1]
	uv2=geometry[2]
	var result:=ArrayMesh.new()
	if family=="anatomy_v1":
		result.set_meta("dvor_body_topology","anatomy_v1:1")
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

static func refined(mesh: ArrayMesh,levels: int=1) -> ArrayMesh:
	var count:=clampi(levels,0,2)
	if count==0:
		return mesh
	var cache_key: String="physique_refined_%d"%count
	if mesh.has_meta(cache_key):
		return mesh.get_meta(cache_key) as ArrayMesh
	var result:=mesh
	for _level in range(count):
		result=refine_once(result)
	mesh.set_meta(cache_key,result)
	return result
