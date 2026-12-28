extends SceneTree
const Yard=preload("res://yard.gd")
const Frames=preload("res://world/gym_frames.gd")
const Stations=preload("res://station_layout.gd")
var checks:=0;var bad:=0
func ck(b:bool,m:String)->void:
	checks+=1
	if not b:bad+=1;if bad<=16:push_error(m)
func crossings(faces:PackedVector3Array,a:Vector3,b:Vector3)->int:
	var seen:Array[Vector3]=[]
	for i in range(0,faces.size(),3):
		var hit=Geometry3D.segment_intersects_triangle(a,b,faces[i],faces[i+1],faces[i+2])
		if hit==null:continue
		var duplicate:=false
		for q in seen:
			if hit.distance_to(q)<.00001:duplicate=true;break
		if not duplicate:seen.append(hit)
	return seen.size()
func test_winding(m:ArrayMesh)->void:
	var a:=m.surface_get_arrays(0);var vv:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var nn:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var ii:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	for i in range(0,ii.size(),3):
		var p:=ii[i];var q:=ii[i+1];var r:=ii[i+2];var cw:Vector3=(vv[r]-vv[p]).cross(vv[q]-vv[p]);ck(cw.length_squared()>1e-20 and cw.dot(nn[p])>0.,"Real indexed triangle and consistent outward/cavity normal")
func original_beams()->Array:
	# Literal envelope/center contract from pre-art #726 stationary frames;
	# do not infer expected geometry from the candidate's metadata.
	var expected:Array=[]
	for sid in [2,5,8]:
		var p:=Stations.center(sid)
		for z:float in [-.48,.75]:
			expected.append([p+Vector3(0,.22,z),Vector3(.10,.44,.12)]);expected.append([p+Vector3(0,.045,z),Vector3(.62,.09,.13)])
	for sid in [9,10,11]:
		var p:=Stations.center(sid)
		for x:float in [-.86,.86]:
			for z:float in [-.54,.82]:expected.append([p+Vector3(x,.05,z),Vector3(.25,.10,.36)])
			expected.append([p+Vector3(x,.79,.14),Vector3(.10,.085,1.45)]);expected.append([p+Vector3(x,2.12,.14),Vector3(.12,.12,1.45)])
		for z:float in [-.54,.82]:expected.append([p+Vector3(0,2.12,z),Vector3(1.82,.12,.12)])
	var p:=Stations.center(16);expected.append([p+Vector3(0,.045,.02),Vector3(.32,.09,1.40)]);expected.append([p+Vector3(0,.245,.39),Vector3(.12,.42,.12)]);expected.append([p+Vector3(0,.43,-.23),Vector3(.12,.78,.12)])
	for z:float in [-.54,.48]:expected.append([p+Vector3(0,.055,z),Vector3(.78,.11,.14)])
	p=Stations.center(17)
	for z:float in [-.48,.75]:
		expected.append([p+Vector3(0,.22,z),Vector3(.12,.44,.12)]);expected.append([p+Vector3(0,.045,z),Vector3(.68,.09,.13)])
	return expected
func _initialize()->void:call_deferred("run")
func run()->void:
	var y:=Yard.new();root.add_child(y);await process_frame
	var uprights:=y.find_children("GymBoredUpright*","MeshInstance3D",true,false);var beams:=y.find_children("GymFabricatedBeam*","MeshInstance3D",true,false);var bolts:=y.find_children("GymPedestalFasteners*","MeshInstance3D",true,false);var mats:=y.find_children("GymLiftingMat*","MeshInstance3D",true,false)
	ck(uprights.size()==12 and beams.size()==51 and mats.size()==3 and bolts.size()==3,"All six frames/Scott/dumbbell and exactly twelve squat uprights, three mats and fastener groups: "+str([uprights.size(),beams.size(),mats.size(),bolts.size()]))
	var seen:={};var holes:=0
	for n:MeshInstance3D in uprights:
		var exact:=false
		for station in [9,10,11]:
			for x:float in [-.86,.86]:
				for z:float in [-.54,.82]:
					if (Stations.center(station)+Vector3(x,1.08,z)).distance_to(n.position)<.00001:exact=true
		ck(exact and n.mesh.get_aabb().size.is_equal_approx(Vector3(.09,2.16,.09)),"Original post position and no expanded collision envelope")
		var f:=n.mesh.get_faces()
		for row in 12:
			var c:float=-.44+row*.115
			for offset in [Vector2.ZERO,Vector2(.009,.004),Vector2(-.008,-.006),Vector2(.0,.012)]:
				var point:Vector3=Vector3(offset.x,c+offset.y,0)
				ck(crossings(f,point-Vector3.BACK*.06,point+Vector3.BACK*.06)==0,"True unobstructed bore through both sides")
			for dx:float in [-.022,.022]:
				var point:=Vector3(dx,c+.001,0);ck(crossings(f,point-Vector3.BACK*.06,point+Vector3.BACK*.06)==2,"Solid steel surrounds adjustment bore")
			holes+=1
		if not seen.has(n.mesh):test_winding(n.mesh);seen[n.mesh]=true
	var prior:=original_beams();ck(prior.size()==51,"Independent literal pre-art contracts")
	for n:MeshInstance3D in beams:
		var match_index:=-1
		for i in prior.size():
			if n.position.distance_to(prior[i][0])<.00002 and n.mesh.get_aabb().size.is_equal_approx(prior[i][1]):match_index=i;break
		ck(match_index>=0,"New beam exactly matches a unique former center and AABB")
		if match_index>=0:prior.remove_at(match_index)
		var envelope:Vector3=n.get_meta("original_frame_envelope");ck(n.mesh.get_aabb().size.is_equal_approx(envelope),"Beveled beam retains exact prior AABB")
		ck(n.mesh.get_faces().size()>=96 and n.material_override.shader==Frames.Coat,"True bevel and physical paint on current runtime")
		if not seen.has(n.mesh):test_winding(n.mesh);seen[n.mesh]=true
	ck(prior.is_empty(),"No prior frame member is missing or moved")
	var heads:=0
	for batch:MeshInstance3D in bolts:
		test_winding(batch.mesh)
		var aa:=batch.mesh.surface_get_arrays(0);var vv:PackedVector3Array=aa[Mesh.ARRAY_VERTEX];var seen_heads:Dictionary={}
		for v:Vector3 in vv:
			var p:=batch.to_global(v);var close:=false
			for n:MeshInstance3D in uprights:
				for dx:float in [-.083,.083]:
					for dz:float in [-.12,.12]:
						var c:=Vector3(n.position.x+dx,.101,n.position.z+dz)
						if Vector2(p.x-c.x,p.z-c.z).length()<=.01801 and p.y>=.09599 and p.y<=.11101:close=true;seen_heads[c]=true
			ck(close,"Real footing fastener vertex inside earlier blocked post pedestal")
		heads+=seen_heads.size();ck(seen_heads.size()==16,"16 actual complete hex bolt heads per cage")
	ck(heads==48 and holes==144,"Three cages with 48 real hex fasteners and 144 through-bores")
	for n:MeshInstance3D in mats:ck(n.mesh is BoxMesh and n.mesh.size.is_equal_approx(Vector3(2.55,.025,2.4)) and n.material_override.shader==preload("res://environment/hall_rubber.gdshader"),"Same lifting mat envelope with real rubber texture")
	ck(y.park.obstacles.size()==117 and y.park.camera_solids.size()==30 and y.park.lamp_positions.size()==29,"Course, camera, light registries untouched")
	# Current #726 contact-bearing fixtures are not replaced with the old shelf or straight bar.
	var rails:=y.find_children("DumbbellShelf*","MeshInstance3D",true,false);var contacts:=0
	for rail:MeshInstance3D in rails:
		if rail.mesh is BoxMesh and rail.mesh.size.is_equal_approx(Vector3(.08,.08,1.84)):contacts+=1
	ck(contacts==12,"Six tiers retain all twelve original uncut dumbbell contact rails")
	ck(y.find_children("RackBell*","Node3D",true,false).size()==18 and y.find_children("RackMate*","Node3D",true,false).size()==18,"All eighteen pairs mounted")
	ck(y.find_children("ScottCradleStem*","MeshInstance3D",true,false).size()==2 and y.find_children("ScottCradleBed*","MeshInstance3D",true,false).size()==2 and y.find_children("ScottCradleLip*","MeshInstance3D",true,false).size()==4 and y.find_children("ParkedEZ","Node3D",true,false).size()==1,"Bent EZ bar before use retains both double-lipped receiving cradles")
	print("GYM_FRAMES checks=",checks," errors=",bad," through_bores=",holes," bolts=",heads," uprights=",uprights.size()," beams=",beams.size()," shared_meshes=",seen.size())
	y.free();await process_frame;quit(1 if bad else 0)
