extends SceneTree
## Actual rendered MultiMesh instance transforms, not duplicated source values.
## A/B script reads either commit and verifies the unchanged seats/navigation/grips.
const Yard=preload("res://yard.gd")
const District=preload("res://district_map.gd")
var checks:=0;var bad:=0
var side:="after"
func ck(ok:bool,message:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",message)
func _initialize()->void:call_deferred("go")
func digest(value:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(value));return h.finish().hex_encode()
func matching(entries:Array,at:Vector3,size:Vector3)->Array:
	return entries.filter(func(t:Transform3D)->bool:return t.origin.is_equal_approx(at) and t.basis.get_scale().is_equal_approx(size))
func hull(t:Transform3D)->AABB:
	return t*AABB(Vector3(-.5,-.5,-.5),Vector3.ONE)
func go()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--side="):side=arg.trim_prefix("--side=")
	var y:=Yard.new();root.add_child(y);var p=y.park
	var steel:Array=[];var oak:Array=[]
	var headless:=DisplayServer.get_name()=="headless"
	if headless:
		# Dummy renderer does not retain MultiMesh transforms. Run the same
		# district builder with its genuine pre-upload batch arrays instead.
		var pre=preload("res://workout_park.gd").new();pre.rng.seed=192703
		District.build(pre);pre.build_floor_mats()
		for entry in pre.batches.get("box:0",[]):steel.append(entry[0])
		for entry in pre.batches.get("wood:0",[]):oak.append(entry[0])
		pre.free()
	else:
		for n in p.render_batches:
			var mm:MultiMesh=n.multimesh
			if not mm.mesh is BoxMesh:continue
			var m:Material=mm.mesh.material
			if not m is ShaderMaterial or m.shader!=p.Scenery:continue
			var kind:int=m.get_shader_parameter("kind")
			if kind not in [0,6]:continue
			for i in mm.instance_count:
				var t:Transform3D=mm.get_instance_transform(i)
				if kind==0:steel.append(t)
				else:oak.append(t)
	var seat_transforms:=[];var count:=0;var supports:=0;var connected:=0
	for c:Vector3 in District.SEAT_CENTERS:
		var obstacle:=Rect2(Vector2(c.x,c.z)-Vector2(1.95+.48,.68+.48)*.5,Vector2(1.95+.48,.68+.48))
		ck(p.obstacles.has(obstacle) and p.blocked(c),"Original bench obstacle")
		var backs:=[];var seats:=[]
		for i in 4:
			var f:=matching(oak,c+Vector3(0,.48,-.18+.12*float(i)),Vector3(1.85,.065,.105))
			ck(f.size()==1,"Original four seat board transforms")
			if f.size()==1:seat_transforms.append(f[0]);seats.append(f[0])
		for i in 3:
			var f:=matching(oak,c+Vector3(0,.70+.12*float(i),-.21),Vector3(1.85,.10,.055))
			ck(f.size()==1,"Original three back board transforms")
			if f.size()==1:seat_transforms.append(f[0]);backs.append(f[0])
		for x:float in [-.74,.74]:
			var legs:=matching(steel,c+Vector3(x,.24,0),Vector3(.1,.48,.4))
			var plates:=matching(steel,c+Vector3(x,.021,0),Vector3(.18,.042,.51))
			var bracket:=matching(steel,c+Vector3(x,.405,-.184),Vector3(.085,.075,.24))
			var upright:=matching(steel,c+Vector3(x,.685,-.264),Vector3(.075,.64,.07))
			ck(legs.size()==1,"Original leg retained")
			var new_parts:=plates+bracket+upright;supports+=new_parts.size()
			if side=="before":ck(new_parts.is_empty(),"Before lacks the frame")
			else:
				ck(plates.size()==1 and bracket.size()==1 and upright.size()==1,"Real physical base, bracket, upright")
				if legs.size()==1 and new_parts.size()==3:
					ck(hull(legs[0]).intersects(hull(plates[0])) and hull(legs[0]).intersects(hull(bracket[0])) and hull(bracket[0]).intersects(hull(upright[0])),"Ground to backrest structural chain")
					for b:Transform3D in backs:
						ck(hull(b).intersects(hull(upright[0])),"Each back board really supported")
						if hull(b).intersects(hull(upright[0])):connected+=1
			for t:Transform3D in new_parts:
				var box:=hull(t)
				ck(absf(box.position.x-c.x)<.975 and absf(box.end.x-c.x)<.975 and absf(box.position.z-c.z)<.34 and absf(box.end.z-c.z)<.34 and box.position.y>=-.00001,"Within original unpadded footprint")
		for z:float in [-.105,.105]:
			var rail:=matching(steel,c+Vector3(0,.430,z),Vector3(1.61,.06,.09));supports+=rail.size()
			ck(rail.size()==(0 if side=="before" else 1),"Actual continuous underseat support")
			if rail.size()==1:ck(hull(rail[0]).end.y<.5125,"Support below original contact surface")
		count+=1
	for view in [[Vector3(-25.10,1.85,11.80),Vector3(-28.,.56,9.)],[Vector3(13.45,1.65,10.05),Vector3(11.1,.56,12.85)]]:
		ck(p.camera_distance(view[1],view[0])>=Vector3(view[1]).distance_to(view[0])-.001,"A/B camera unobstructed by actual opaque solids")
	var handles:=[]
	for n in y.get_children():
		if n is MeshInstance3D and n.mesh is CylinderMesh:
			var m:CylinderMesh=n.mesh
			if (is_equal_approx(m.top_radius,.034) or is_equal_approx(m.top_radius,.035)) and absf(n.transform.basis.y.y)<.002:handles.append([n.position,n.rotation,m.top_radius,m.bottom_radius,m.height,m.radial_segments,m.get_mesh_arrays()])
	ck(handles.size()==15,"All 15 original hand contact cylinders")
	ck(count==16 and seat_transforms.size()==112 and supports==(0 if side=="before" else 128) and connected==(0 if side=="before" else 96),"Expected actual frame inventory")
	print("BENCH_FRAME side=",side," checks=",checks," errors=",bad," benches=",count," supports=",supports," back_connections=",connected," seat_sha=",digest(seat_transforms)," rail_sha=",digest(handles)," nav_sha=",digest([p.obstacles,p.camera_solids,p.lamp_positions])," batches=",p.render_batches.size()," source=",("pre-upload" if headless else "actual-render"))
	y.free();await process_frame;quit(1 if bad else 0)
