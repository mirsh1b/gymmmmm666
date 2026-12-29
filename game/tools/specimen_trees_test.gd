extends SceneTree
const Yard=preload("res://yard.gd")
const S=preload("res://world/specimen_trees.gd")
var total:=0;var bad:=0
func ck(result:bool,label:String)->void:
	total+=1
	if not result:
		bad+=1
		if bad<=30:printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func digest(value:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(value));return h.finish().hex_encode()
func go()->void:
	var y:=Yard.new();root.add_child(y);var p=y.park
	ck(p.specimen_lods.size()==18 and p.specimen_origins.size()==18 and p.specimen_high_shadows.size()==14,"Original four + fourteen exact existing park plantings")
	if p.specimen_lods.size()!=18:quit(1);return
	var m:Mesh=p.specimen_lods[0].mesh;var mid:Mesh=p.specimen_lods[4].mesh
	var area:=m.get_aabb();var tri:=0;var mid_tri:=0
	ck(area.size.y>4.5 and area.size.y<4.7 and area.size.z>4.1 and area.size.x>2.8,"Actual unchanged asymmetric source canopy")
	ck(m.get_surface_count()==3 and mid.get_surface_count()==3,"Separate stem, bough and crown for both shared meshes")
	for i in m.get_surface_count():
		var a=m.surface_get_arrays(i);var n:int=a[Mesh.ARRAY_INDEX].size()/3;tri+=n
		var b=mid.surface_get_arrays(i);var nn:int=b[Mesh.ARRAY_INDEX].size()/3;mid_tri+=nn
		ck(n==[2899,6100,862][i],"Unchanged full source triangles by material "+str(n))
		ck(nn==[299,700,862][i],"Economical source mid triangles by material "+str(nn))
		var mat:ShaderMaterial=p.specimen_lods[0].get_surface_override_material(i)
		ck(mat.get_shader_parameter("leaves")==(i==2),"No bark printed on leaf fans")
		ck(y.wildlife.near_wind_materials.has(mat) and y.wet_materials.has(mat),"Weather/wind synch to the same actual world")
		for prop in ["pigment","relief"]:ck(mat.get_shader_parameter(prop).get_image().has_mipmaps(),"Mipmap physical data "+prop)
		for nrm:Vector3 in b[Mesh.ARRAY_NORMAL]:ck(nrm.is_finite() and absf(nrm.length()-1.)<.001,"Transformed accurate normalized normal")
	ck(tri==9861 and mid_tri==1861,"Shared source LOD not 2.06M-triangle original")
	var old:=0
	for entry in p.specimen_fallback:old+=entry[0].multimesh.instance_count
	ck(old==18*(1+4+6+6),"Exactly eighteen original 17-part fallback trees, no changes to other vegetation")
	var expected:=[]
	for x:float in [-20.8,20.8]:
		for z:float in [6.5,16.,32.5]:expected.append(Vector3(x,0,z))
	for side:float in [-1.,1.]:
		for z:float in [-9.,0.,9.,18.]:expected.append(Vector3(side*30.5+.6*sin(z*.7),0,z+.6*sin(30.5)))
	var seen:=[];var original:=[];var safe_height:=INF;var checked_vertices:=0;var lower_bad:=0
	for i in p.specimen_lods.size():
		var n:MeshInstance3D=p.specimen_lods[i];var pp:Vector3=p.specimen_origins[i][0];var height:float=p.specimen_origins[i][1]
		ck(n.mesh==(m if i<4 else mid) and n.get_child_count()==0,"One shared detailed or mid mesh, no per-leaf nodes or collisions")
		ck(Vector2(n.position.x,n.position.z).distance_to(Vector2(pp.x,pp.z))<.0001 and S.selected(pp,0),"Original rooted coordinates unchanged")
		ck(absf(n.transform.basis.y.length()*4.55-height)<.0001,"Original tree height unchanged")
		var at:=false
		for ob in p.obstacles:
			if ob is Rect2 and ob.get_center().distance_to(Vector2(pp.x,pp.z))<.001:at=true
		ck(at,"Original obstacle backs up each planted root")
		if i<4:
			ck(S.detailed(pp) and not n.get_meta("mid_canopy"),"Original four remain detailed without deformation")
			original.append([pp,n.transform])
		else:
			var hit:=false
			for wanted:Vector3 in expected:
				if pp.distance_to(wanted)<.001 and not seen.has(wanted):seen.append(wanted);hit=true;break
			ck(hit and n.get_meta("mid_canopy"),"Actual explicit existing middle tree exactly once")
			var shadow:MeshInstance3D=p.specimen_high_shadows[i-4]
			ck(shadow.transform==n.transform and shadow.mesh.get_surface_count()==1 and shadow.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"One matched opaque shadow contour with same raised transform")
			for s in mid.get_surface_count():
				for v:Vector3 in mid.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var world:Vector3=n.transform*v;checked_vertices+=1
					if s>0:safe_height=minf(safe_height,world.y);ck(world.y>=2.20,"Entire actual raised branch/canopy above max avatar")
					elif world.y<2.15:
						if not p.blocked(world):lower_bad+=1
						ck(p.blocked(world),"Actual low stem vertices within existing blocker")
	ck(seen.size()==14 and lower_bad==0,"All fourteen exact roots and no low visible trunk outside existing blocker")
	for q in [0,1,2,3,2,0]:
		for weather in [0,1,2]:
			p.set_visuals(q,weather)
			for n in p.specimen_lods:
				ck(n.visible==(q>=2),"Specimen High/Ultra only")
				if n.get_meta("mid_canopy"):ck((n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)==(q==2),"High does not double-cast expensive alpha geometry")
			for e in p.specimen_fallback:ck(e[0].visible==(q<2 and (e[1]!=1 or q>0)),"No doubled crowns; complete fallback on Low/Medium")
			for sh in p.specimen_high_shadows:ck(sh.visible==(q==2),"Opaque mid shadow High only")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29,"Gameplay geometry registrations unchanged")
	print("SPECIMEN checks=",total," errors=",bad," source_tris=2062487 actual_tris=",tri," mid_tris=",mid_tri," separate_tree_positions=",p.specimen_lods.size()," fallback_parts=",old," min_middle_crown_m=",safe_height," low_outside=",lower_bad," vertices_checked=",checked_vertices," original_sha=",digest(original)," nav_sha=",digest([p.obstacles,p.camera_solids,p.lamp_positions]))
	y.free();await process_frame;quit(1 if bad else 0)
