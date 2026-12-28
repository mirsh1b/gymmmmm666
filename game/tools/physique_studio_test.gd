extends SceneTree
const Studio=preload("res://physique_studio.gd")
const A=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const ORIGINAL=["Расслабленная","Двойной бицепс спереди","Двойной бицепс сзади","Грудь сбоку","Широчайшие","Пресс и бедро"]
var failures:=0
var checks:=0
var soles:=[[],[]]
var zone:=[Vector2.ZERO,Vector2.ZERO]
var proven_views:={};var min_visible_shin:=999999
var frame_count:=0;var min_ground:=INF;var min_heel:=INF;var max_heel:=0.;var max_toe:=0.;var peak_speed:=0.
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var studio:=Studio.new()
	root.add_child(studio)
	check(not studio.visible and studio.pose_select.item_count==7 and Studio.POSES.slice(0,6)==ORIGINAL and Studio.POSES[6]=="Икры сзади","Six original pose IDs intact, rear calf pose appended")
	check(Studio.profile_folder(0,"host")!=Studio.profile_folder(0,"guest"),"Separate profile archives")
	check(Studio.profile_folder(0,"local")!=Studio.profile_folder(1,"local"),"Separate slot archives")
	var a:=A.new()
	studio.scene.add_child(a)
	studio.athlete=a
	var g: Array=[0.7,0.7,0.7,0.7,0.7,0.7]
	a.walk(0.0,0.0,g)
	for index in range(7):
		var p:=studio.make_pose(index)
		p.gait.physique_flex=1.0 if index>0 else 0.0
		for i in range(25):
			a.anatomical_model.contraction_dt=1.0/60.0
			a.draw_targets(p,g,-1,0,0.0)
		check(Vector3(p.hip).is_finite(),"Finite pose")
		for i in range(a.anatomical_model.rig.get_bone_count()):
			check(a.anatomical_model.rig.get_bone_pose_position(i).is_finite(),"Finite posed bones")
	await calf_contacts(studio,a)
	studio.show_anatomy(true)
	check(studio.volume_view.volumes.instance_count==54,"Separate volumetric muscle geometry")
	for i in range(54):
		var transform: Transform3D=studio.volume_view.volumes.get_instance_transform(i)
		check(transform.origin.is_finite() and transform.basis.determinant()>0.0,"Finite volume geometry")
	check(not a.anatomical_model.body.visible,"Internal view")
	studio.show_anatomy(false)
	check(a.anatomical_model.body.visible,"Skin restored")
	var image:=Image.create(32,32,false,Image.FORMAT_RGBA8)
	image.fill(Color("#30343a"))
	var dir_path: String="user://physique_test_%d/"%Time.get_ticks_usec()
	check(Studio.write_photo(dir_path,image,{"mass":75.0,"date":"test"})==OK,"Archive writes real image and metadata")
	for name_ in [ORIGINAL[2],Studio.POSES[6]]:
		check(Studio.write_photo(dir_path,image,{"mass":75.0,"date":"test","pose":name_,"growth":g.duplicate(),"anatomy":false})==OK,"Independent legacy and new archive metadata")
	var directory:=DirAccess.open(dir_path)
	if directory!=null:
		check(directory.get_files().size()==6,"Three photos and three metadata files")
		var labels:={}
		for f in directory.get_files():
			if f.ends_with(".json"):
				var info:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir_path+f))
				labels[str(info.get("pose",""))]=true
		check(labels.has(ORIGINAL[2]) and labels.has(Studio.POSES[6]),"Original pose caption and new photo ID coexist")
		for file in directory.get_files():
			directory.remove(file)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path))
	studio.queue_free()
	await process_frame
	await live_mirror()
	print("Physique studio failures: ",failures," (",checks," checks); real shoe frames ",frame_count,"; lowest shoe mm ",min_ground*1000.,"; heel mm ",min_heel*1000.,"..",max_heel*1000.,"; peak held toe mm ",max_toe*1000.,"; max rigid shoe m/s ",peak_speed,"; least directly visible calf triangles ",min_visible_shin)
	quit(0 if failures==0 else 1)

func gather_shoes(model)->void:
	var shoe:MeshInstance3D=model.shoes
	for s in shoe.mesh.get_surface_count():
		var arr:Array=shoe.mesh.surface_get_arrays(s);var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=arr[Mesh.ARRAY_BONES];var weights:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
		for i in vertices.size():
			var side:=ids[i*4];check(side in [0,1] and weights[i*4]>.9999,"Real single-foot weight")
			if side in [0,1]:soles[side].append(vertices[i])
	for side in 2:
		var low_z:=INF;var high_z:=-INF
		for v:Vector3 in soles[side]:low_z=minf(low_z,v.z);high_z=maxf(high_z,v.z)
		zone[side]=Vector2(lerpf(low_z,high_z,.30),lerpf(low_z,high_z,.75))
func shoe_frame(model,side:int)->Transform3D:
	var shoe:MeshInstance3D=model.shoes;var rig:Skeleton3D=model.cz_d7_visual.shoe_rig
	return rig.global_transform*rig.get_bone_global_pose(side)*shoe.skin.get_bind_pose(side)
func sole(side:int,t:Transform3D)->Vector3:
	var h:=Vector3(INF,INF,INF)
	for v:Vector3 in soles[side]:
		var y:float=(t*v).y;h.x=minf(h.x,y)
		if v.z<zone[side].x:h.y=minf(h.y,y)
		if v.z>zone[side].y:h.z=minf(h.z,y)
	return h
func endpoint(studio,a,id:int)->void:
	var m=a.anatomical_model;var l:=sole(0,shoe_frame(m,0));var r:=sole(1,shoe_frame(m,1))
	if id!=6:return
	min_heel=minf(min_heel,r.z);max_heel=maxf(max_heel,r.z);max_toe=maxf(max_toe,r.y)
	check(l.x>=0. and l.x<.001 and l.y<.002 and l.z<.002 and r.x>=0. and r.y<.001,"Flat shoe and opposite actual forefoot contact ground plane; neither sole clips")
	check(r.z>.056 and r.z<.071 and r.z-r.y>.055,"Back shoe clearly rises onto the toe")
	check(studio.camera.position.z>2.8 and studio.camera.position.x>1.0 and studio.camera.global_basis.z.z>.80,"Default rear three-quarter view looks at the raised leg")
	check(float(a.last_pose.hip.x)<-.045 and Vector3(a.last_pose.ankles[1]).z>.105,"Stance shifts toward the flat shoe, raised heel behind")
# Orthographic rays through the posed skin and trainer triangles, not a
# projected joint or camera-angle guess. Verify both visible lower legs.
func visible_calves(studio,a)->void:
	var m=a.anatomical_model;var mesh:=D7.skin(m);var verts:=D7.vertices(m,true)
	var names:=D7.owners(m);var ix:PackedInt32Array=mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var tri:=PackedVector3Array();var centers:=[PackedVector3Array(),PackedVector3Array()]
	var src:PackedVector3Array=mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in verts.size():verts[i]=m.global_transform*verts[i]
	for i in range(0,ix.size(),3):
		var i0:=ix[i];var i1:=ix[i+1];var i2:=ix[i+2]
		tri.append(verts[i0]);tri.append(verts[i1]);tri.append(verts[i2])
		var owner:=names[i0]
		if owner in ["Shin.L","Shin.R"] and names[i1]==owner and names[i2]==owner and src[i0].y>.22 and src[i0].y<.48:
			centers[0 if owner=="Shin.L" else 1].append((verts[i0]+verts[i1]+verts[i2])/3.)
	var shoe:MeshInstance3D=m.shoes
	for s in shoe.mesh.get_surface_count():
		var arr:Array=shoe.mesh.surface_get_arrays(s);var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=arr[Mesh.ARRAY_BONES];var qi:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
		var tf:=[shoe_frame(m,0),shoe_frame(m,1)]
		for j in qi:tri.append(tf[ids[j*4]]*v[j])
	var scene:=TriangleMesh.new();check(scene.create_from_faces(tri),"Actual skinned body/footwear geometry for the mirror camera")
	var dir:Vector3=studio.camera.global_transform.basis.z.normalized()
	for side in 2:
		var seen:=0
		for c:Vector3 in centers[side]:
			var hit:=scene.intersect_segment(c+4.*dir,c-.008*dir)
			if not hit.is_empty() and Vector3(hit.position).distance_to(c)<.00015:seen+=1
		min_visible_shin=mini(min_visible_shin,seen);check(seen>15,"Both actual calves visibly exposed in the default view")
func calf_contacts(studio,a)->void:
	var m=a.anatomical_model;gather_shoes(m);studio.show();studio.set_process(false)
	var checked_old:={}
	for centimeters in [167,178,195]:
		a.set_height_cm(centimeters)
		for dose in [0.,.5,1.6]:
			var g:=[dose,dose,dose,dose,dose,dose];a.walk(0.,0.,g);m.set_physique({"fat":9.+dose*10.},g);studio.current_growth=g
			for hz in [30.,60.,120.]:
				var path:=[0,6,0,5,6,2,6];var dt:float=1./hz
				for id in path:
					studio.pose_select.select(id);studio.pose_select.item_selected.emit(id)
					check(studio.pose_index==id and studio.pose_select.get_item_text(id)==Studio.POSES[id],"Real selection signal and stable index")
					var f0:=shoe_frame(m,1);var best_step:=0.;var highest:=0.
					for frame in range(ceili(.34*hz)):
						studio._process(dt);m.finish_pose_frame();var t0:=shoe_frame(m,0);var t1:=shoe_frame(m,1)
						var h0:=sole(0,t0);var h1:=sole(1,t1);min_ground=minf(min_ground,minf(h0.x,h1.x))
						check(minf(h0.x,h1.x)>=-.00015,"Neither actual shoe crosses ground during entry, exit or return")
						highest=maxf(highest,h1.x)
						# Compare the SAME original vertices across frames, not the
						# current lowest vertex (those legitimately swap on a roll).
						for v:Vector3 in soles[1]:best_step=maxf(best_step,(t1*v).distance_to(f0*v)/dt)
						f0=t1;frame_count+=1
					peak_speed=maxf(peak_speed,best_step);check(best_step<1.6,"Continuous exact mesh-vertex speeds, even at 30 Hz")
					if id==6:check(highest>.020,"Travelling shoe clears floor instead of sliding")
					endpoint(studio,a,id)
					var key_:="%d:%.2f"%[centimeters,dose]
					if id==6 and not proven_views.has(key_):
						visible_calves(studio,a);proven_views[key_]=true
					if id in [0,2,5]:
						var p:Dictionary=studio.make_pose(id);if checked_old.has(id):check(p==checked_old[id],"Legacy pose target and archived index independent of visit")
						checked_old[id]=p.duplicate(true)
	# Interrupt in mid-step, then change again. No lazy end-pose substitution.
	studio.select_pose(6);studio._process(.08);studio.select_pose(0);studio._process(.06);studio.select_pose(6)
	for i in 25:
		studio._process(1./60.);m.finish_pose_frame()
		check(minf(sole(0,shoe_frame(m,0)).x,sole(1,shoe_frame(m,1)).x)>=-.00015,"Interrupted transition remains above the ground")
	endpoint(studio,a,6)
func key(code:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new();e.physical_keycode=code;e.keycode=code;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
func live_mirror()->void:
	var path:="user://rear_calf_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()];var g:=Game.new();g.save_store=Slots.new(path,path+"/unused.json");g.slot_index=0;g.nickname="Мира";check(g.save_game(),"Unique synthetic slot")
	root.add_child(g);await process_frame;g.set_physics_process(false);g.set_process(false)
	var before:Array=[g.growth.duplicate(),g.physique.duplicate(true),g.strength.duplicate(),g.fatigue.duplicate(),g.economy.snapshot(),g.records.duplicate(true),g.preview_stage]
	var archive:Dictionary=g.save_store.read_slot(0);var real=g.athlete;key(KEY_F4);var mirror=g.physique_studio
	check(is_instance_valid(mirror) and mirror.visible,"Actual F4 opens private physique studio")
	if is_instance_valid(mirror) and mirror.visible:
		check(mirror.athlete!=real,"New pose is never applied to live player")
		mirror.mirror_tabs.current_tab=1;mirror.pose_select.select(6);mirror.pose_select.item_selected.emit(6)
		for i in 24:mirror._process(1./60.)
		mirror.rotation_slider.value=.73;mirror.zoom_slider.value=1.65;check(absf(mirror.camera.size-1.65)<.01 and mirror.camera.position.z<0.,"Manual orbit and zoom remain interactive")
		mirror.anatomy_toggle.button_pressed=true;check(mirror.volume_view.visible,"Same pose supports anatomy view")
		mirror.anatomy_toggle.button_pressed=false;key(KEY_F4);check(not mirror.visible and not is_instance_valid(mirror.athlete),"Second F4 closes mirror and frees its copy")
	check(before==[g.growth,g.physique,g.strength,g.fatigue,g.economy.snapshot(),g.records,g.preview_stage] and archive==g.save_store.read_slot(0),"Local athlete, fatigue, progression, F2 preview and on-disk slot unchanged")
	g.queue_free();await process_frame
	for f in DirAccess.get_files_at(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path.path_join(f)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
