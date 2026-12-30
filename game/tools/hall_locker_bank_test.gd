extends SceneTree
## CPU production-mesh witness. Can run on #778 without the new artist script:
## --side=before selects the preserved legacy branch, not a reconstruction.
const Yard=preload("res://yard.gd")
const Registry=preload("res://tools/stage_registry_contract.gd")
const REGISTRY_HASH:="99ef71de59ca82b1a9e20b85945df28341a27e31d06d5eb5bb762007f90b0c6e"
var total:=0;var bad:=0;var faces:Array=[]
func ck(ok:bool,why:String)->void:
	total+=1
	if not ok:bad+=1;printerr("LOCKER_FAIL ",why)
func vertical_face_max(y:float,z:float)->float:
	var result:=-INF
	for f:Array in faces:
		var hit=Geometry3D.ray_intersects_triangle(Vector3(.1,y,z),Vector3.LEFT,f[0],f[1],f[2]);if hit!=null:result=maxf(result,hit.x)
	return result
func traverses(start:Vector3,finish:Vector3)->bool:
	for f:Array in faces:
		if Geometry3D.segment_intersects_triangle(start,finish,f[0],f[1],f[2])!=null:return false
	return true
func _initialize()->void:call_deferred("go")
func go()->void:
	var before:=OS.get_cmdline_user_args().has("--side=before");var y:=Yard.new();root.add_child(y);var p=y.park
	ck(Registry.valid(p),"Actual baseline movement/camera/lighting registry")
	ck(Registry.digest([p.obstacles,p.camera_solids,p.camera_padded,p.lamp_positions,p.path_bounds,p.paving_bounds,p.road_bounds])==REGISTRY_HASH,"Exact full registered bounds, including movement, cameras and navigation paving")
	var n:MeshInstance3D=p.get_node_or_null("WestHallLockerFronts")
	var old:=0
	for node in p.find_children("*","MeshInstance3D",true,false):
		var part:=node as MeshInstance3D
		if part.mesh is BoxMesh and part.position.x>-8.23 and part.position.x< -8.21 and absf(part.position.y-1.06)<.0001 and part.position.z>=-17.21 and part.position.z<=-14.59 and part.mesh.size.is_equal_approx(Vector3(.035,1.79,.57)):old+=1
	ck(old==(5 if before else 0),"Old five actual plain cover panels are present only before")
	ck((n==null)==before,"Exactly one joined bank after; never layered over old covers")
	ck(p.render_batches.size()==240 and p.instance_count==(5518 if before else 5493),"Preserve 240 campus batches, remove exactly 25 superseded inserts")
	if not before and n!=null:
		var mesh:=n.mesh;var bound:=mesh.get_aabb()
		ck(mesh.get_surface_count()==3,"Single mesh; three finishes (paint/zinc/oak)")
		ck(n.transform.origin.is_equal_approx(Vector3(-8.235,0.,-15.9)),"Attach to exact front of original row")
		ck(bound.position.x>=-.5501 and bound.end.x<=.0706 and bound.position.z>=-1.6201 and bound.end.z<=1.6201,"All horizontal extremities stay inside the previous art footprint with original pulls")
		ck(bound.position.y>=.034 and bound.end.y<=2.065,"Grounded within 6 mm of 29 mm rubber floor; 39 mm raised top cap")
		ck(n.get_child_count()==0 and not n.is_processing() and not n.is_physics_processing(),"Zero per-door nodes, processing, physics and extra lights")
		var coat:=mesh.surface_get_material(0) as StandardMaterial3D;var zinc:=mesh.surface_get_material(1) as StandardMaterial3D;var oak:=mesh.surface_get_material(2) as ShaderMaterial
		ck(coat!=null and zinc!=null and oak!=null,"Three expected materials")
		ck(coat.metallic==0. and zinc.metallic>.6 and zinc.roughness<coat.roughness,"Dielectric paint and satin zinc have different physical response")
		var pack:=coat.roughness_texture;var im:=pack.get_image();ck(pack==zinc.roughness_texture and pack==coat.normal_texture and im.get_size()==Vector2i(128,128) and im.has_mipmaps(),"Shared authored packed map, actual mip chain, no external sources")
		ck(coat.normal_enabled and not zinc.normal_enabled and coat.normal_scale<=.2,"Only physically subtle paint microroughness disturbs the shading normal")
		ck(oak.get_shader_parameter("surface_kind")==4 and str(oak.get_shader_parameter("pigment").resource_path)=="res://assets/hall_finishes/oak-pigment.jpg","Existing licensed physical oak")
		# Verify the actual saved mesh's Godot 4.7.2 LOD index buffers, not a
		# number computed by the offline builder. With <65,536 vertices per
		# surface these buffers store 16-bit indices, six bytes per triangle.
		var actual_surfaces:Array=mesh.get("_surfaces");var expected_lods:=[[48],[456,222,88,12],[12]]
		for idx in 3:
			var surf:Dictionary=actual_surfaces[idx];var levels:Array=surf.get("lods",[]);var got:=[];var prev:=0.
			ck(int(surf.vertex_count)<65536 and levels.size()%2==0,"Readable saved 16-bit LOD buffers")
			for z in range(0,levels.size(),2):
				var val:float=levels[z];var bytes:PackedByteArray=levels[z+1];ck(val>prev and bytes.size()%6==0,"Ordered real LOD error and valid triangle indices");prev=val;got.append(bytes.size()/6)
			ck(got==expected_lods[idx],"Saved surface LOD triangles 48 / 456,222,88,12 / 12")
		for i in mesh.get_surface_count():
			var a:=mesh.surface_get_arrays(i);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var norm:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
			ck(v.size()==norm.size() and uv.size()==v.size() and ix.size()%3==0,"Indexed, mapped production surface")
			var broken:=0;var reversed:=0
			for start in range(0,ix.size(),3):
				var u:=ix[start];var b:=ix[start+1];var c:=ix[start+2];var g:=(v[c]-v[u]).cross(v[b]-v[u]);var nn:=norm[u]+norm[b]+norm[c]
				if not g.is_finite() or not nn.is_finite() or g.length_squared()<1e-17:broken+=1
				if g.dot(nn)<0.:reversed+=1
				faces.append([v[u],v[b],v[c]])
			ck(broken==0 and reversed==0,"All real faces finite, nondegenerate, front-facing to their normals: surface %d broken %d reverse %d"%[i,broken,reversed])
		for i in 5:
			var mid:float=(i-2)*.65
			for cy:float in [.338,.391,1.623,1.676,1.729]:
				ck(absf(vertical_face_max(cy-.006,mid)-.0008)<.0002,"View ray reaches recessed back inside actual slot")
				ck(vertical_face_max(cy+.006,mid)>.029,"Stamped steel hood projects beyond paint")
				ck(absf(vertical_face_max(cy+.027,mid)-.024)<.0002,"Uncut sheet immediately above the opening")
			var latch:=mid+.19;ck(traverses(Vector3(.045,1.05,latch-.036),Vector3(.045,1.05,latch+.036)),"Real free space behind grip")
			ck(vertical_face_max(1.05,latch)>.068 and vertical_face_max(1.05,latch)<.071,"Graspable curved rail inside original envelope")
		ck(faces.size()>=1500 and faces.size()<=2350,"Budget for five lockers combined: at most 2350 triangles")
		for q in range(4):
			p.set_visuals(q,0);p.set_night(0.);ck(n.visible and Registry.valid(p),"All four real quality presets preserve this bank and exact original barriers")
	var batch_count:int=p.render_batches.size();var instances:int=p.instance_count;y.free();await process_frame
	print("WEST_HALL_LOCKERS side=",("before" if before else "after")," checks=",total," errors=",bad," new_bank_triangles=",faces.size()," bank_surfaces_excluding_legacy_shared_boxes=",(5 if before else 3)," campus_batches=",batch_count," batched_instances=",instances," registry=",REGISTRY_HASH);quit(1 if bad else 0)
