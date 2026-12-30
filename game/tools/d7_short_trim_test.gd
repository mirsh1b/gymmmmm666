extends SceneTree
## Uses an isolated slot, the sports counter, locker, mirror and resident.
## Geometry witnesses are posed vertex/triangle observations, not GPU pixels.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Map=preload("res://district_map.gd")
const Catalog=preload("res://cosmetic_catalog.gd")
const Data=preload("res://anatomical_physique.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const Remote=preload("res://remote_athlete.gd")
var checks:=0
var bad:=0
var min_seen:=9999
var total_seen:=0
var observations:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<16:push_error(msg)
func garment(m)->MeshInstance3D:
	for n:MeshInstance3D in m.cz_d7_visual.render_meshes:
		if String(n.name).contains("briefs"):return n
	return null
func colors(m)->Array:
	var g:=garment(m);var result:=[]
	for s in g.mesh.get_surface_count():
		result.append((g.get_active_material(s) as StandardMaterial3D).albedo_color)
	return result
func palette(m,id:int)->void:
	var actual:=colors(m);var body:Color=Catalog.COLORS[0][id]
	if id==4:ck(actual==[body,Color("#56709a"),Color("#b8d2ea")],"Blue knit, blue elastic and pale woven cuff rings")
	elif id==6:ck(actual==[body,Color("#c6cad1"),Color("#334862")],"White knit, light elastic and dark woven piping")
	elif id==0:ck(actual==m.cz_d7_visual.briefs_colors,"Reset defaults are exact source colors")
	else:ck(actual==[body,body*.70,body*1.15],"Non-targeted original palette "+str(id))
func appearance_state(g)->Array:
	return [g.growth.duplicate(),g.physique.duplicate(true),g.strength.duplicate(),g.fatigue.duplicate(),g.nutrition_status().duplicate(true),g.economy.snapshot()]
func equip(g,id:int)->void:
	g.outfit_selects[0].select(id);g.outfit_selects[0].item_selected.emit(id)
func locker(g)->void:
	g.walk_pos=g.yard.locker_position+Vector3(0.,0.,-.65);g.athlete.position=g.walk_pos
	g.open_wardrobe();ck(g.wardrobe_open,"Real locker opens only at its position")
func start(store):
	var app:=Startup.new();app.store=store;root.add_child(app);await process_frame
	await app.start_slot(0,"Тест формы");return app
func freeze(g)->void:
	g.set_process(false);g.set_physics_process(false)
# Identity plus content protects the shared licensed source and original material
# resources even if an accidental in-place edit kept their instance IDs intact.
func source_stamp(node:MeshInstance3D)->Array:
	var m:ArrayMesh=node.mesh;var out:=[m,node.skin,m.get_blend_shape_count(),m.blend_shape_mode]
	for s in m.get_surface_count():
		var mat:StandardMaterial3D=m.surface_get_material(s)
		out.append([m.surface_get_name(s),hash(m.surface_get_arrays(s)),hash(m.surface_get_blend_shape_arrays(s)),mat,mat.albedo_color,mat.roughness,mat.metallic])
	return out
func pose_stamp(model,node:MeshInstance3D)->Array:
	var out:=[node.mesh,node.skin,node.skeleton,node.transform]
	for k in node.get_blend_shape_count():out.append(node.get_blend_shape_value(k))
	var rig:Skeleton3D=model.cz_d7_visual.render_rig
	for b in rig.get_bone_count():out.append(rig.get_bone_global_pose(b))
	return out
func original_shape(model,node:MeshInstance3D,s:int)->PackedVector3Array:
	var mesh:ArrayMesh=node.mesh;var arrays:=mesh.surface_get_arrays(s)
	var rest:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var points:=rest.duplicate()
	var shapes:=mesh.surface_get_blend_shape_arrays(s)
	for k in node.get_blend_shape_count():
		var w:=node.get_blend_shape_value(k)
		if w==0.:continue
		var target:PackedVector3Array=shapes[k][Mesh.ARRAY_VERTEX]
		for v in rest.size():points[v]+=(target[v]-rest[v])*w
	var rig:Skeleton3D=model.cz_d7_visual.render_rig;rig.force_update_all_bone_transforms()
	var binds:Array[Transform3D]=[]
	for i in node.skin.get_bind_count():
		var idx:=node.skin.get_bind_bone(i)
		if idx<0:idx=rig.find_bone(node.skin.get_bind_name(i))
		binds.append(model.global_transform.affine_inverse()*node.global_transform*rig.get_bone_global_pose(idx)*node.skin.get_bind_pose(i))
	var bones:PackedInt32Array=arrays[Mesh.ARRAY_BONES];var weights:PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS];var step:=floori(float(bones.size())/points.size())
	for i in points.size():
		var at:=Vector3.ZERO
		for j in step:
			var ix:=i*step+j
			if weights[ix]>0.:at+=(binds[bones[ix]]*points[i])*weights[ix]
		points[i]=at
	return points
func append_faces(all:PackedVector3Array,p:PackedVector3Array,ix:PackedInt32Array)->void:
	for i in ix:all.append(p[i])
func sightlines(model,skin:MeshInstance3D,cloth:MeshInstance3D)->void:
	var faces:=PackedVector3Array();var centers:=PackedVector3Array()
	append_faces(faces,D7.vertices(model,true),skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX])
	for s in cloth.mesh.get_surface_count():
		var vertices:=original_shape(model,cloth,s);var ix:PackedInt32Array=cloth.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		append_faces(faces,vertices,ix)
		if s==2:
			for i in range(0,ix.size(),3):centers.append((vertices[ix[i]]+vertices[ix[i+1]]+vertices[ix[i+2]])/3.)
	var scene:=TriangleMesh.new();ck(scene.create_from_faces(faces),"Acceleration structure from real skin and garment triangles")
	for yaw in [0.,45.,90.,135.,180.,225.,270.,315.]:
		var dir:=Vector3(sin(deg_to_rad(yaw)),.08,cos(deg_to_rad(yaw))).normalized()
		var count:=0;var sides:={}
		for p in centers:
			var hit:=scene.intersect_segment(p+dir*3.,p-dir*.01)
			if not hit.is_empty() and Vector3(hit.position).distance_to(p)<.00015:
				count+=1;sides[signf(p.x)]=true
		ck(count>=3,"Cuff binding accessible from orbit angle "+str(yaw))
		if yaw in [0.,180.]:ck(sides.size()==2,"Both physical leg openings visible front/back")
		min_seen=mini(min_seen,count);total_seen+=count;observations+=1
func geometry(actor)->void:
	var m=actor.anatomical_model;var g:=garment(m);var skin:=D7.skin(m)
	var stamp:=source_stamp(g);var skin_source:=source_stamp(skin)
	ck(g.mesh.get_surface_count()==3 and g.get_blend_shape_count()==20,"Original three real garment surfaces and 20 keys")
	var active:=g.get_active_material(2) as StandardMaterial3D
	for id in range(10):
		m.set_outfit([id,0,0,0]);palette(m,id)
		ck(g.get_active_material(2)==active and g.get_active_material(2)!=g.mesh.surface_get_material(2),"Existing private material, never original source")
	# Nine stature/mass pairs cover two fat extremes and a median profile.
	for cm in [167,178,195]:
		actor.set_height_cm(cm)
		for p in [[50.,9.],[75.,14.],[130.,26.]]:
			var growth:=Data.zero6();growth.fill((p[0]-50.)/50.)
			actor.walk(0.,0.,growth);m.set_physique({"fat":p[1]},growth);m.finish_pose_frame()
			m.set_outfit([0,0,0,0]);var original:=pose_stamp(m,g);var bare:=pose_stamp(m,skin)
			for id in [4,6,0]:
				m.set_outfit([id,0,0,0]);palette(m,id)
				ck(pose_stamp(m,g)==original and pose_stamp(m,skin)==bare,"All active morph weights, bones/binds and transformations unchanged; same deformed triangles and clipping")
			sightlines(m,skin,g)
	ck(source_stamp(g)==stamp and source_stamp(skin)==skin_source,"Every indexed input, weight, target array and original material resource remains unchanged")
func run()->void:
	var path:="user://d7_trim_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()];var store:=Slots.new(path,path+"/unused.json")
	var app=await start(store);var g=app.game
	if not is_instance_valid(g) or not g.session_ready:push_error("Isolated game did not start");quit(1);return
	freeze(g);var model=g.athlete.anatomical_model;var baseline:=appearance_state(g);var initial:int=g.economy.balance
	locker(g);ck(g.outfit_selects[0].is_item_disabled(6),"40 push-up achievement locked at startup")
	g.select_outfit_item(6,0);palette(model,0)
	equip(g,4);palette(model,4);ck(g.wardrobe_save.disabled and int(g.outfit[0])==0,"Unowned blue is preview only")
	g.close_wardrobe(false);palette(model,0);ck(appearance_state(g)==baseline,"Cancel does not persist, train, debit or acquire")
	g.walk_pos=Map.SHOP_POINTS.sports;g.athlete.position=g.walk_pos
	var shop=g.campus_shop;ck(shop.enter() and shop.visible and shop.buttons["0:4"].is_visible_in_tree() and not shop.buttons.has("0:6"),"Actual sports counter stocks blue, not achievement white")
	shop.buttons["0:4"].pressed.emit();shop.buy("0:4");shop.close()
	ck(g.economy.balance==initial-75 and g.economy.owned.get("0:4",false) and int(store.read_slot(0).economy.balance)==initial-75,"Real 75-ruble purchase/debit once, persisted receipt, no second charge")
	baseline=appearance_state(g)
	locker(g);equip(g,4);ck(not g.wardrobe_save.disabled,"Owned blue may be worn");g.wardrobe_save.pressed.emit()
	palette(model,4);ck(int(store.read_slot(0).outfit[0])==4 and appearance_state(g)==baseline,"Equipped item saved; physiology and owned wallet unchanged")
	# Physics was frozen before the normal first crowd presentation tick.
	g.npc_crowd._render_local_roster(true)
	var npc=null
	for resident in g.npc_crowd.actors:
		if is_instance_valid(resident) and is_instance_valid(resident.actor):npc=resident;break
	ck(npc!=null,"Production resident scene present")
	var peer:=Remote.new();root.add_child(peer);peer.set_outfit([0,0,0,0])
	g.toggle_physique_studio();var mirror=g.physique_studio;ck(mirror.visible,"Actual mirror open");var copy=mirror.athlete.anatomical_model
	palette(copy,4)
	if npc!=null:
		npc.set_outfit([6,0,0,0]);palette(npc.actor.anatomical_model,6);peer.set_outfit([4,0,0,0]);palette(peer.actor.anatomical_model,4)
		var unique:={};var actors:=[model,npc.actor.anatomical_model,peer.actor.anatomical_model,copy]
		for x in actors:
			var cloth:=garment(x);unique[cloth.get_active_material(2).get_instance_id()]=true
			ck(cloth.mesh==garment(model).mesh and preload("res://tools/d7_original_face_source_contract.gd").matches(model,x),"Exact shared original garment and D7 source; resident head-only shared palette preserves all old body arrays")
		ck(unique.size()==4,"Four independent active material instances")
		copy.set_outfit([6,0,0,0]);peer.set_outfit([0,0,0,0]);palette(model,4);palette(copy,6);palette(peer.actor.anatomical_model,0);palette(npc.actor.anatomical_model,6)
	geometry(mirror.athlete);mirror.close_studio();ck(appearance_state(g)==baseline,"Mirror/remote/NPC dressing does not affect local body or inventory")
	g.records["1:0"]=39.;locker(g);ck(g.outfit_selects[0].is_item_disabled(6),"Thirty-nine is still locked");g.close_wardrobe(false)
	# Synthetic career record at the exact production achievement threshold, not a purported 40-rep workout.
	g.records["1:0"]=40.;locker(g);ck(not g.outfit_selects[0].is_item_disabled(6),"Existing achievement unlocks white at forty")
	equip(g,6);palette(model,6);g.close_wardrobe(false);palette(model,4)
	locker(g);equip(g,6);g.wardrobe_save.pressed.emit();palette(model,6)
	ck(appearance_state(g)==baseline and not g.economy.owned.has("0:6"),"Free achievement equip creates no purchase and no attribute changes")
	app.queue_free();peer.queue_free();await process_frame;await process_frame
	app=await start(store);g=app.game;freeze(g);palette(g.athlete.anatomical_model,6)
	ck(int(g.outfit[0])==6 and g.economy.balance==initial-75 and g.economy.owned.has("0:4") and not g.economy.owned.has("0:6") and float(g.records["1:0"])==40.,"Actual fresh game reloaded white and paid blue receipt")
	locker(g);equip(g,4);g.wardrobe_save.pressed.emit();palette(g.athlete.anatomical_model,4)
	ck(g.economy.balance==initial-75 and int(store.read_slot(0).outfit[0])==4,"Paid blue re-equips after reload without another debit")
	app.queue_free();await process_frame
	for file in DirAccess.get_files_at(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("D7_SHORT_TRIM ",checks," checks, ",bad," failures; views ",observations,", visible real cuff triangle centroid counts: min ",min_seen,", total ",total_seen)
	quit(1 if bad else 0)
