extends SceneTree
# Select mutually exclusive trunk and upper-arm skins; a connected hinge seam
# is not a self-contact. Check actual posed triangle pairs, not joint distances.
const Actor=preload("res://athlete.gd")
const C=preload("res://body_composition.gd")
var defects:=0;var cases:=0;var pairs:=0
func _initialize()->void:call_deferred("_probe")
func touches(a:PackedVector3Array,b:PackedVector3Array)->bool:
	for k in 3:
		if Geometry3D.segment_intersects_triangle(a[k],a[(k+1)%3],b[0],b[1],b[2])!=null:return true
		if Geometry3D.segment_intersects_triangle(b[k],b[(k+1)%3],a[0],a[1],a[2])!=null:return true
	return false
func triangle(verts:Dictionary,ix:Vector3i)->Array:
	var tri:=PackedVector3Array([verts[ix.x],verts[ix.y],verts[ix.z]])
	var bound:=AABB(tri[0],Vector3.ZERO).expand(tri[1]).expand(tri[2]).grow(.000001)
	return [bound,tri]
func _probe()->void:
	var a:=Actor.new();root.add_child(a);a.set_height_cm(178);var m=a.anatomical_model
	var kinds:={};var surfaces:=[[],[]]
	for i in m.base_vertices.size():
		var p:Vector3=m.base_vertices[i];var x:=absf(p.x);var torso:=0.;var arm:=0.
		for j in 4:
			var id:int=m.bone_indices[i*4+j];var w:float=m.bone_weights[i*4+j]
			if id==0:torso+=w
			if id in [2,8]:arm+=w
		if torso>.78 and x>.035 and x<.231 and p.y>1.01 and p.y<1.414 and p.z>-.043:kinds[i]=0
		elif arm>.82 and x>.218 and x<.393 and p.y>1.165 and p.y<1.445:kinds[i]=1
	var tris:PackedInt32Array=m.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	for k in range(0,tris.size(),3):
		var id:int=kinds.get(tris[k],-1)
		if id>=0 and kinds.get(tris[k+1],-1)==id and kinds.get(tris[k+2],-1)==id:surfaces[id].append(Vector3i(tris[k],tris[k+1],tris[k+2]))
	for ix:int in [0,6,8]:
		var val:=C.preview_growth(ix);var g:Array=[val,val,val,val,val,val]
		m.set_physique(C.preview_profile(ix,3,178),g);a.walk(0.,0.,g)
		var vs:PackedVector3Array=m.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for pose in [[-1,0.],[5,.95],[5,.05],[26,.94],[0,.05],[0,.95],[32,.95]]:
			a.walk(0,0,g)
			if pose[0]>=0:
				for k in 46:a.pose(pose[0],pose[1],0.,.99,0.,g,0,false,1.,1./60.,pose[0],1.35)
			var ts:Array[Transform3D]=[]
			for j in m.rig.get_bone_count():ts.append(m.rig.get_bone_global_pose(j)*m.binds.get_bind_pose(j))
			var vv:={}
			for i:int in kinds:
				var p:=Vector3.ZERO
				for j in 4:
					var w:float=m.bone_weights[i*4+j]
					if w>0.:p+=(ts[m.bone_indices[i*4+j]]*vs[i])*w
				vv[i]=p
			var other:Array=[]
			for shape:Vector3i in surfaces[1]:other.append(triangle(vv,shape))
			var count:=0
			for shape:Vector3i in surfaces[0]:
				var tri:=triangle(vv,shape)
				for b:Array in other:
					if tri[0].intersects(b[0]):
						pairs+=1
						if touches(tri[1],b[1]):count+=1
			cases+=1;defects+=count
			if count>0:push_error("%d kg pose %s: %d true crossing triangle pairs"%[C.PREVIEW_KG[ix],pose,count])
	print("Posterior/upper-arm native skin: ",cases," cases on both sides; broadphase candidates=",pairs,"; crossings=",defects)
	a.free();quit(0 if defects==0 and cases==21 else 1)
