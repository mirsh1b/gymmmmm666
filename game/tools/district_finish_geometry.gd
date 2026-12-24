extends SceneTree
# Topology / budget / state fixture, not a substitute for Forward+ photographs.
const Yard=preload("res://yard.gd")
var checks:=0
var bad:=0
func test(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		push_error(msg)
func _initialize()->void:call_deferred("run")
func run()->void:
	var y:=Yard.new();root.add_child(y)
	var p=y.park
	var before:Dictionary={}
	for d in p.crown_draws:
		var b:MultiMeshInstance3D=d[0]
		before[b]=[b.multimesh.mesh,b.multimesh.instance_count,b.multimesh.buffer,b.cast_shadow]
	var n:int=p.render_batches.size();var solid:Array=p.camera_solids.duplicate();var obstacles:Array=p.obstacles.duplicate()
	p.set_botanical_meshes(true)
	var unique:Dictionary={};var inst:=0;var oldtris:=0;var newtris:=0
	for d in p.crown_draws:
		var b:MultiMeshInstance3D=d[0]
		var mesh:PrimitiveMesh=b.multimesh.mesh
		var stock:PrimitiveMesh=before[b][0];var count:int=before[b][1]
		var verts:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var norm:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var idx:PackedInt32Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var old_idx:PackedInt32Array=stock.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		test(mesh!=stock and mesh.material==stock.material,"Appearance changed existing material bindings")
		test(b.multimesh.instance_count==count and b.multimesh.buffer==before[b][2],"Existing tree transforms, colors or counts changed")
		if not unique.has(mesh):
			unique[mesh]=[verts.size(),idx.size()/3];var mis:=0;var flat:=0
			for i in range(0,idx.size(),3):
				var a:=idx[i];var c:=idx[i+1];var e:=idx[i+2]
				var v:Vector3=(verts[c]-verts[a]).cross(verts[e]-verts[a])
				if v.length()<.000001:flat+=1
				if v.dot(norm[a]+norm[c]+norm[e])>0.:mis+=1
			test(flat==0,"Collapsed spray triangles")
			test(mis==0,"Crown winding opposes visible normals: "+str(mis))
			test(mesh.get_aabb().get_longest_axis_size()<1.25,"Spray exceeds original crown envelope")
		inst+=count;oldtris+=count*old_idx.size()/3;newtris+=count*idx.size()/3
	test(unique.size()==3 and inst>300,"Missing live near/far/needle vegetation")
	test(newtris<1500000 and newtris>oldtris,"Unexpected district triangle budget or no upgrade")
	test(n==p.render_batches.size() and solid==p.camera_solids and obstacles==p.obstacles,"District collisions or batch count changed")
	p.set_botanical_meshes(false)
	for b:MultiMeshInstance3D in before:
		test(b.multimesh.mesh==before[b][0] and b.cast_shadow==before[b][3],"Low fallback not identical")
	print("DISTRICT_FINISH ",JSON.stringify({"checks":checks,"failures":bad,"live_sprays":inst,"draw_batches":n,"geometry_variants":unique.values(),"old_triangles_entire_crowns":oldtris,"new_triangles_entire_crowns":newtris,"camera_solids":solid.size(),"obstacles":obstacles.size()}))
	y.free();quit(1 if bad else 0)
