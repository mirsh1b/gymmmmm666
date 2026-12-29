extends SceneTree
## Focused static-contract QA and optional real native game A/B witness.
## The same script runs against the unmodified baseline without loading new art.
const Yard=preload("res://yard.gd")
const District=preload("res://district_map.gd")
const Park=preload("res://workout_park.gd")
const Layout=preload("res://station_layout.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
const Scenery=preload("res://yard_scenery.gdshader")
const Coat=preload("res://environment/gym_powder_coat.gdshader")
var side:="after"
var output:=""
var native:=false
var checks:=0
var failures:=0

func _initialize()->void:
	call_deferred("run")

func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=24:push_error("HALL_CEILING "+why)

func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--side="):side=arg.trim_prefix("--side=")
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
		if arg=="--native":native=true
	ck(side in ["before","after"],"Known baseline or candidate side")
	if not output.is_empty():
		ck(output.is_absolute_path() and (DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)==OK),"Evidence directory")
	if failures>0:quit(1);return
	if native:await native_game()
	else:await headless()

func digest(value:Variant)->String:
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(value))
	return ctx.finish().hex_encode()

func report(label:String,data:Dictionary)->void:
	if output.is_empty():return
	var f:=FileAccess.open(output.path_join(label+".json"),FileAccess.WRITE)
	ck(f!=null,"Write evidence "+label)
	if f!=null:
		f.store_string(JSON.stringify(data,"",true,true))
		f.close()

func layout_hash(p)->String:
	# Ordered actual authored movement/eye boundaries, lamp registry and routes.
	return digest([p.obstacles,p.camera_solids,p.camera_padded,p.lamp_positions,
		p.path_bounds,p.path_local,p.path_half,p.road_bounds,p.paving_bounds,
		Layout.CENTERS,Layout.TYPES,Layout.FLOOR_POINTS])

func light_row(light:Light3D)->Array:
	var row:Array=[light.get_class(),light.transform,light.visible,light.shadow_enabled,
		light.light_color,light.light_energy,light.light_indirect_energy,light.shadow_bias,light.shadow_normal_bias]
	if light is OmniLight3D:
		row.append([light.omni_range,light.omni_attenuation])
	elif light is SpotLight3D:
		row.append([light.spot_range,light.spot_attenuation,light.spot_angle,light.spot_angle_attenuation])
	elif light is DirectionalLight3D:
		row.append([light.light_angular_distance,light.directional_shadow_max_distance,light.directional_shadow_mode])
	return row

func light_hash(y)->String:
	var rows:Array=[]
	for child in y.park.get_children():
		if child is Light3D:rows.append(light_row(child))
	for lamp in y.weather.night_lights:
		rows.append(light_row(lamp))
	rows.append(light_row(y.weather.sun))
	rows.append(light_row(y.weather.bounce))
	return digest(rows)

func layout_checks(p)->void:
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29,"Existing map and real lamp registry counts")
	ck(not p.blocked(Vector3(0,0,-5)) and not p.blocked(Vector3(0,0,-20)),"Both existing doors remain open")
	ck(p.blocked(Vector3(4,0,-5)) and p.blocked(Vector3(4,0,-20)),"Existing facade remains solid")
	ck(p.camera_distance(Vector3(2,1,-11),Vector3(2,9,-11))<4.6,"Existing camera roof remains")
	var author:=Park.new()
	District.hall(author)
	var seams:Array=author.batches.get("box:1",[])
	ck(seams.size()==22,"Original 22 exterior standing seams remain layer one")
	if seams.size()==22:
		for i in 22:
			var expected:=Transform3D(Basis.from_scale(Vector3(.06,.075,15.7)),Vector3(-9.+float(i),5.67,-12.5))
			ck(seams[i][0].is_equal_approx(expected),"Exact old outer roof seam transform")
	author.free()
	var total:=0
	for batch in p.render_batches:total+=batch.multimesh.instance_count
	ck(total==p.instance_count,"All authored instances accounted, including custom hall batches")
	for id:int in [2,5,8,9,10,11,16,17]:
		ck(not p.blocked(Layout.center(id)+Vector3.BACK*1.25),"Existing station approach "+str(id))

func named_batch(p,value:String)->MultiMeshInstance3D:
	for batch in p.render_batches:
		if String(batch.name)==value:return batch
	return null

func valid_arrays(mesh:PrimitiveMesh)->Array:
	var a:Array=mesh.get_mesh_arrays()
	ck(a.size()==Mesh.ARRAY_MAX,"CPU source arrays exist")
	if a.size()!=Mesh.ARRAY_MAX:return []
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=a[Mesh.ARRAY_COLOR]
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	ck(not v.is_empty() and n.size()==v.size() and colors.size()==v.size() and ids.size()%3==0 and not ids.is_empty(),"Indexed positions with explicit normal/tint for every vertex")
	if v.is_empty() or n.size()!=v.size() or colors.size()!=v.size() or ids.size()%3!=0:return []
	var seen:Dictionary={}
	for i in range(0,ids.size(),3):
		var ia:int=ids[i];var ib:int=ids[i+1];var ic:int=ids[i+2]
		if mini(ia,mini(ib,ic))<0 or maxi(ia,maxi(ib,ic))>=v.size():
			ck(false,"Index in vertex range");continue
		var cross:Vector3=(v[ic]-v[ia]).cross(v[ib]-v[ia])
		ck(v[ia].is_finite() and v[ib].is_finite() and v[ic].is_finite() and cross.length_squared()>1.e-14 and cross.dot(n[ia]+n[ib]+n[ic])>0.,"Finite clockwise physical triangle")
		ck(absf(n[ia].length()-1.)<.001 and absf(n[ib].length()-1.)<.001 and absf(n[ic].length()-1.)<.001,"Normal unit length")
		var points:Array[String]=[str(v[ia]),str(v[ib]),str(v[ic])]
		points.sort()
		var key:String="|".join(points)
		ck(not seen.has(key),"No duplicate coplanar triangle")
		seen[key]=true
	return a

func nearest_hit(a:Array,origin:Vector3,finish:Vector3)->Variant:
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var best:Variant=null
	var distance:=INF
	for i in range(0,ids.size(),3):
		var hit:Variant=Geometry3D.segment_intersects_triangle(origin,finish,v[ids[i]],v[ids[i+1]],v[ids[i+2]])
		if hit is Vector3:
			var d:float=origin.distance_squared_to(hit)
			if d<distance:distance=d;best=hit
	return best

# Classify geometry using its authored boundary planes, not the sign of a
# decoded render normal. Godot packs normals into 16-bit octahedral coordinates;
# exact +Z returns a tiny negative Y after unpacking.
func roof_on_plane(a:Vector3,b:Vector3,c:Vector3,axis:int,value:float)->bool:
	return absf(a[axis]-value)<=.00001 and absf(b[axis]-value)<=.00001 and absf(c[axis]-value)<=.00001

func roof_face(a:Vector3,b:Vector3,c:Vector3)->int:
	if roof_on_plane(a,b,c,1,.11):return 0
	if roof_on_plane(a,b,c,0,-11.35):return 1
	if roof_on_plane(a,b,c,0,11.35):return 2
	if roof_on_plane(a,b,c,2,-7.85):return 3
	if roof_on_plane(a,b,c,2,7.85):return 4
	return -1

func roof_tint_matches(face:int,c0:Color,c1:Color,c2:Color)->bool:
	var want:=Color("#304344") if face>=0 else Color("#626b69")
	return c0.is_equal_approx(want) and c1.is_equal_approx(want) and c2.is_equal_approx(want)

func roof_in_press(pos:Vector3)->bool:
	return pos.y<=-.06699

func roof_normal_matches(face:int,n:Vector3)->bool:
	if face<0:return n.y<0.
	const WANTED=[Vector3.UP,Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]
	return n.dot(WANTED[face])>.999

func roof_negative_controls(vertices:PackedVector3Array,normals:PackedVector3Array,colors:PackedColorArray,indices:PackedInt32Array,outer_start:int,inner_start:int)->void:
	ck(outer_start>=0 and inner_start>=0,"Actual outer and underside triangle negative witnesses")
	if outer_start<0 or inner_start<0:return
	var oa:int=indices[outer_start];var ob:int=indices[outer_start+1];var oc:int=indices[outer_start+2]
	var ia:int=indices[inner_start];var ib:int=indices[inner_start+1];var ic:int=indices[inner_start+2]
	var top:=roof_face(vertices[oa],vertices[ob],vertices[oc])
	var fold:=roof_face(vertices[ia],vertices[ib],vertices[ic])
	ck(top==0 and fold==-1,"Actual roof top/fold controls originate in correct physical faces")
	# The deliberate corruptions are copies/scalars, never production arrays.
	var displaced:Vector3=vertices[oa]
	displaced.y-=.02
	var moved_face:=roof_face(displaced,vertices[ob],vertices[oc])
	ck(moved_face==-1 and not roof_tint_matches(moved_face,colors[oa],colors[ob],colors[oc]),"Moving one true top corner off its plane fails exterior classification and tint")
	ck(not roof_tint_matches(top,Color("#626b69"),colors[ob],colors[oc]),"Wrong steel-plane vertex tint is rejected")
	ck(not roof_tint_matches(fold,Color("#304344"),colors[ib],colors[ic]),"Wrong pressed-deck vertex tint is rejected")
	var protruding:Vector3=vertices[ia]
	protruding.y=-.06
	ck(not roof_in_press(protruding),"A real underside corner lifted above 43mm recess limit is rejected")
	ck(not roof_normal_matches(top,-normals[oa]),"An inverted exterior normal is rejected")
	ck(not roof_normal_matches(fold,-normals[ia]),"An inverted underside normal is rejected")

func roof_rays(a:Array)->void:
	var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var colors:PackedColorArray=a[Mesh.ARRAY_COLOR]
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var exterior:=0
	var face_counts:=PackedInt32Array([0,0,0,0,0])
	var outer_start:=-1
	var inner_start:=-1
	var back_y_min:=INF
	var back_y_max:=-INF
	for i in range(0,indices.size(),3):
		var ia:int=indices[i];var ib:int=indices[i+1];var ic:int=indices[i+2]
		var face:=roof_face(vertices[ia],vertices[ib],vertices[ic])
		var is_outer:bool=face>=0
		if is_outer:
			exterior+=1
			face_counts[face]+=1
			if face==0 and outer_start<0:outer_start=i
		elif inner_start<0:inner_start=i
		ck(roof_tint_matches(face,colors[ia],colors[ib],colors[ic]),"Original exterior vs pressed underside authored tint")
		for idx:int in [ia,ib,ic]:
			var pos:Vector3=vertices[idx]
			ck(pos.y>=-.11001 and pos.y<=.11001,"No added volume outside original roof slab")
			if not is_outer:ck(roof_in_press(pos),"Pressed folds remain 43mm inside original slab")
			ck(roof_normal_matches(face,normals[idx]),"Read-back normal independently faces actual roof plane")
			if face==4:
				back_y_min=minf(back_y_min,normals[idx].y)
				back_y_max=maxf(back_y_max,normals[idx].y)
	ck(exterior==10 and indices.size()/3==1150,"Five original exterior planes and exactly pressed roof tessellation")
	ck(face_counts==PackedInt32Array([2,2,2,2,2]),"Exactly two physical triangles per original exterior plane")
	print("HALL_CEILING_ROOF_PLANES counts=",face_counts," back_normal_y=",back_y_min,"..",back_y_max)
	roof_negative_controls(vertices,normals,colors,indices,outer_start,inner_start)
	var breaks:Array[float]=[0.,.14,.22,.46,.54,1.]
	var depth:Array[float]=[0.,0.,.043,.043,0.,0.]
	for cell in range(38):
		for strip in range(5):
			var x:float=-11.35+(cell+(breaks[strip]+breaks[strip+1])*.5)*22.7/38.
			var expected:float=-.11+(depth[strip]+depth[strip+1])*.5
			for z:float in [-7.8,0.,7.8]:
				var lower:Variant=nearest_hit(a,Vector3(x,-.20,z),Vector3(x,0,z))
				ck(lower is Vector3 and absf(lower.y-expected)<.0001,"Real folded underside height")
			var upper:Variant=nearest_hit(a,Vector3(x,.20,0),Vector3(x,0,0))
			ck(upper is Vector3 and absf(upper.y-.11)<.0001,"Original outer slab top")
			for z:float in [-7.84,7.84]:
				var rim:Variant=nearest_hit(a,Vector3(x,-.20,z),Vector3(x,0,z))
				ck(rim is Vector3 and rim.y>=-.1101 and rim.y<=-.0669,"Closed pressed end transition")
	for x:float in [-11.34,0.,11.34]:
		for z:float in [-7.849,7.849]:
			var rim:Variant=nearest_hit(a,Vector3(x,-.20,z),Vector3(x,0,z))
			ck(rim is Vector3 and absf(rim.y+.11)<.002,"Ends return to original rim")
	ck(nearest_hit(a,Vector3(11.45,-.20,0),Vector3(11.45,0,0))==null,"No overhanging new geometry")

func expected_origins()->Array[Vector3]:
	var expected:Array[Vector3]=[]
	for z:float in [-17.2,-11.8,-6.8]:
		for x:float in [-4.7,2.4,9.3]:
			expected.append(Vector3(x,4.78,z))
	return expected

func candidate_shape(y,expensive:bool,readback:bool)->void:
	var p=y.park
	var roof:=named_batch(p,"HallPressedRoof")
	var housing:=named_batch(p,"HallChannelHousing")
	var lens:=named_batch(p,"HallOpalDiffuser")
	ck(roof!=null and housing!=null and lens!=null,"Three actual hall render batches")
	if roof==null or housing==null or lens==null:return
	var batches:Array[MultiMeshInstance3D]=[roof,housing,lens]
	ck(roof.multimesh.instance_count==1 and housing.multimesh.instance_count==9 and lens.multimesh.instance_count==9,"One roof and nine real fixture housings/lenses")
	for b in batches:
		ck(b.multimesh.mesh is PrimitiveMesh and b.multimesh.mesh.get_surface_count()==1 and b.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON and not b in p.detail_nodes and b.visible,"Existing layer-zero shadow and primitive material contract")
	var r:PrimitiveMesh=roof.multimesh.mesh
	var h:PrimitiveMesh=housing.multimesh.mesh
	var l:PrimitiveMesh=lens.multimesh.mesh
	ck(r.get_aabb().is_equal_approx(AABB(Vector3(-11.35,-.11,-7.85),Vector3(22.7,.22,15.7))),"Roof same exact outer envelope")
	ck(h.get_aabb().merge(l.get_aabb()).is_equal_approx(AABB(Vector3(-1.375,-.0175,-.12),Vector3(2.75,.1775,.24))),"Fixture same combined old envelope")
	ck(l.get_aabb().size.is_equal_approx(Vector3(2.60,.0325,.16)),"Actual opal aperture bounds")
	ck(r.material==p.resource_pool.mesh_for("box",0).material and l.material==p.resource_pool.mesh_for("lamp",0).material and h.material.shader==Coat,"Real original generic/lamp materials and dry powder coating")
	ck(h.material not in p.scenery_materials and h.material not in y.wet_materials and r.material in p.scenery_materials and l.material in p.scenery_materials,"Do not feed wetness into dry fixture housing")
	var expected:=expected_origins()
	for i in expected.size():
		ck(p.lamp_positions.has(expected[i]-Vector3.UP*.16),"Same real night lamp position "+str(i))
	if expensive:
		var art=load("res://environment/hall_ceiling_art.gd")
		var transforms:Array[Transform3D]=art.transforms_for(expected)
		for i in expected.size():ck(transforms[i].is_equal_approx(Transform3D(Basis.IDENTITY,expected[i])),"Production fixture transform builder exact")
		var ra:=valid_arrays(r);var ha:=valid_arrays(h);var la:=valid_arrays(l)
		if not ra.is_empty() and not ha.is_empty() and not la.is_empty():
			var tris:int=ra[Mesh.ARRAY_INDEX].size()/3+9*(ha[Mesh.ARRAY_INDEX].size()/3+la[Mesh.ARRAY_INDEX].size()/3)
			ck(tris<=3000,"Capped physical static triangle cost")
			print("HALL_CEILING_TRIANGLES actual=",tris)
			roof_rays(ra)
		var other:=Park.new()
		District.hall(other)
		var other_roof:=named_batch(other,"HallPressedRoof")
		var other_lens:=named_batch(other,"HallOpalDiffuser")
		var other_housing:=named_batch(other,"HallChannelHousing")
		ck(other_roof!=null and other_lens!=null and other_housing!=null,"Second isolated park owns its materials")
		if other_roof!=null and other_lens!=null and other_housing!=null:
			ck(other_roof.multimesh.mesh.material!=r.material and other_lens.multimesh.mesh.material!=l.material and other_housing.multimesh.mesh.material!=h.material,"No cross-world mutable material share")
		other.free()
	if readback:
		ck(roof.multimesh.get_instance_transform(0).is_equal_approx(Transform3D(Basis.IDENTITY,Vector3(2,5.54,-12.5))),"Actual native roof transform")
		for i in expected.size():
			ck(housing.multimesh.get_instance_transform(i).is_equal_approx(Transform3D(Basis.IDENTITY,expected[i])) and lens.multimesh.get_instance_transform(i).is_equal_approx(Transform3D(Basis.IDENTITY,expected[i])),"Actual native paired fixture transform")
			ck(lens.multimesh.get_instance_color(i).is_equal_approx(Color("#fff1c8")),"Original lens authored color")

func set_state(y,q:int,mode:int,time:int)->void:
	var w=y.weather
	w.set_quality(q)
	# Exact synthetic moisture/time for both source roots, no real player state.
	w.climate.choose(mode,.55 if mode==1 else 0.,0.)
	w.set_weather(mode)
	w.set_time_mode(time)
	w.update_surface_water()
	w.follow(Vector3(35,0,35))
	w.follow(Vector3(2,0,-12))
	y.sync_time_visuals()
	y.park.set_visuals(q,w.mode if w.mode<=2 else 0)
	for emitter in [w.rain,w.snow,w.rain_gpu,w.snow_gpu]:
		if is_instance_valid(emitter):ck(not emitter.visible,"Actual roof still shelters all local precipitation")

func check_state(y,q:int,mode:int)->void:
	if side!="after":return
	var p=y.park
	var roof:=named_batch(p,"HallPressedRoof")
	var housing:=named_batch(p,"HallChannelHousing")
	var lens:=named_batch(p,"HallOpalDiffuser")
	if roof==null or housing==null or lens==null:ck(false,"Hall batch presence across presets");return
	for b in [roof,lens]:
		var mat:ShaderMaterial=b.multimesh.mesh.material
		ck(b.visible and float(mat.get_shader_parameter("weather"))==float(mode if mode<=2 else 0) and is_equal_approx(float(mat.get_shader_parameter("detail")),[0.,.45,1.,1.][q]),"Existing scenery quality and weather mapping")
		ck(is_equal_approx(float(mat.get_shader_parameter("night")),p.current_night),"Existing per-world night uniform")
	ck(housing.visible and housing.multimesh.mesh.material.shader==Coat,"Dry housing persistent at every quality")

func headless()->void:
	seed(270612)
	var y:=Yard.new()
	root.add_child(y)
	y.set_process(false)
	var p=y.park
	layout_checks(p)
	if side=="after":candidate_shape(y,true,false)
	else:ck(named_batch(p,"HallPressedRoof")==null,"True unmodified old scene")
	var rows:Array=[]
	for q:int in [0,2,1,3]:
		for mode in range(7):
			for time:int in [2,4]:
				set_state(y,q,mode,time)
				check_state(y,q,mode)
				rows.append([q,mode,time,light_hash(y)])
	var layout:String=layout_hash(p)
	var lamps:String=digest(rows)
	print("HALL_CEILING_HEADLESS side=",side," layout=",layout," lights=",lamps," checks=",checks," errors=",failures)
	report("headless",{"side":side,"layout_sha":layout,"light_sha":lamps,"checks":checks,"errors":failures})
	y.free()
	await process_frame
	quit(1 if failures>0 else 0)

func key(code:Key,unicode_value:=0)->void:
	for down:bool in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down;e.keycode=code;e.physical_keycode=code;e.unicode=unicode_value if down else 0
		Input.parse_input_event(e);Input.flush_buffered_events()

func frames(count:int)->void:
	for i in count:await process_frame

func rendered_frames(count:int)->void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw

func saved_gameplay(data:Dictionary)->String:
	# Compare the real, stable career fields across fresh runs; time-derived
	# generated career IDs, climate and current save timestamp are not conflated.
	var fields:Dictionary={}
	for k:String in ["nickname","height_cm","physique","composition_v1","strength","endurance","growth","records","record_details","training","bench_weight","squat_weight","bench_plates","squat_plates","scott_stack","dumbbells","ring_weight","outfit","weekly_program_v1","version"]:
		if data.has(k):fields[k]=data[k]
	return JSON.stringify(fields,"",true,true).sha256_text()

func native_game()->void:
	ck(DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus" and not output.is_empty(),"Need actual non-headless Forward+ and evidence output")
	if failures>0:quit(1);return
	seed(270612)
	# Exercise the real shipping settings in the isolated QA profile only.
	var prefs:=PC.load_values()
	prefs["hud_text"]=1
	prefs["resolution"]=0
	ck(PC.save_values(prefs)==OK and int(PC.load_values().hud_text)==1,"Actual synthetic desktop settings use FullHD/100% HUD preference")
	if failures>0:quit(1);return
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var path:="user://hall-ceiling-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/unused.json")
	root.add_child(app)
	await frames(4)
	ck(is_instance_valid(app.menu) and app.menu.visible and not app.store.occupied(0),"Actual new-career menu with empty synthetic slot")
	if failures>0:quit(1);return
	key(KEY_1)
	await frames(2)
	ck(is_instance_valid(app.menu.nickname_dialog) and app.menu.nickname_dialog.visible,"Actual nickname dialog")
	if failures>0:quit(1);return
	app.menu.nickname_input.grab_focus()
	for item in [[KEY_M,109],[KEY_A,97],[KEY_P,112]]:key(item[0],item[1])
	ck(app.menu.nickname_input.text=="map","Actual keyboard nickname")
	if failures>0:quit(1);return
	await frames(2)
	app.menu.nickname_input.grab_focus()
	key(KEY_ENTER)
	await frames(2)
	var deadline:=Time.get_ticks_msec()+90000
	while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
	ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0),"Actual saved playable solo game")
	if failures>0:quit(1);return
	var g=app.game
	ck(g.hud_text_index==1 and is_equal_approx(float(PC.HUD_TEXT[g.hud_text_index]),1.0),"Actual game honors owner primary HUD100%")
	var y=g.yard
	var p=y.park
	var crowd_deadline:=Time.get_ticks_msec()+60000
	while g.npc_crowd.actors.size()<30 and Time.get_ticks_msec()<crowd_deadline:await process_frame
	ck(g.nickname=="map" and p.render_batches.size()>100 and g.npc_crowd.actors.size()==30,"Actual game and all 30 resident actors")
	# Freeze only after all genuine resident visual rigs finish their first pose.
	await frames(10)
	var pose_deadline:=Time.get_ticks_msec()+90000
	var ready:=0
	while ready<30 and Time.get_ticks_msec()<pose_deadline:
		ready=0
		for npc in g.npc_crowd.actors:
			if is_instance_valid(npc) and npc.visual_ready and not npc.actor.last_pose.is_empty() and npc.actor.anatomical_model.pose_task<0:ready+=1
		if ready<30:await process_frame
	ck(ready==30,"All actual resident first runtime poses are complete")
	app.process_mode=Node.PROCESS_MODE_DISABLED
	layout_checks(p)
	if side=="after":candidate_shape(y,false,true)
	else:ck(named_batch(p,"HallPressedRoof")==null,"Native true original baseline")
	var raw:=FileAccess.get_file_as_string(app.store.path_for(0))
	var stable:=saved_gameplay(app.store.read_slot(0))
	ck(not raw.is_empty() and not stable.is_empty(),"Existing synthetic career disk read")
	if failures>0:quit(1);return
	# Godot's Windows backend can report a two-pixel client-height deficit on
	# borderless MoveWindow. Keep this ONLY the private QA window, offset so
	# its outer rect cannot become auto-fullscreen, and measure real OS client.
	# No display mode, desktop setting, viewport scaling, or output resampling.
	var wanted:=Vector2i(1920,1080)
	var window_id:=root.get_window_id()
	root.mode=Window.MODE_WINDOWED
	await frames(4)
	root.min_size=Vector2i.ZERO
	root.unresizable=false
	root.borderless=false
	# Establish a small ordinary window first: the Windows backend treats
	# an exact screen-covering outer rectangle as fullscreen and refuses size/
	# position changes. Only the final measured FullHD client is captured.
	DisplayServer.window_set_size(Vector2i(960,540),window_id)
	await frames(4)
	ck(DisplayServer.window_get_mode(window_id)==DisplayServer.WINDOW_MODE_WINDOWED,"Own QA window can be resized without changing screen mode")
	if failures>0:quit(1);return
	var screen:=DisplayServer.window_get_current_screen(window_id)
	DisplayServer.window_set_position(DisplayServer.screen_get_position(screen)+Vector2i(16,16),window_id)
	await frames(2)
	root.borderless=true
	await frames(4)
	var request:=wanted
	DisplayServer.window_set_size(request,window_id)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED,window_id)
	Engine.max_fps=0
	await frames(4)
	var client:=DisplayServer.window_get_size(window_id)
	var initial_root:=root.size
	print("HALL_CEILING_CLIENT_INITIAL request=",request," client=",client," root=",initial_root)
	var delta:=wanted-client
	if client!=wanted:
		# One bounded correction based solely on measured actual client pixels.
		# Refuse anomalous deltas or stale root/OS size state.
		ck(client==initial_root and absi(delta.x)<=8 and absi(delta.y)<=8 and DisplayServer.window_get_mode(window_id)==DisplayServer.WINDOW_MODE_WINDOWED,"Measured own-window client delta within 8 pixels")
		if failures>0:quit(1);return
		request+=delta
		DisplayServer.window_set_size(request,window_id)
		await frames(4)
		client=DisplayServer.window_get_size(window_id)
	print("HALL_CEILING_CLIENT_FINAL request=",request," client=",client," root=",root.size)
	print("HALL_CEILING_RENDER side=",side," project=",ProjectSettings.globalize_path("res://")," version=",Engine.get_version_info().string," backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," display=",DisplayServer.screen_get_size()," root=",root.size)
	ck(root.size==wanted and client==wanted,"Actual OS client and game window reach requested FullHD; no upscale")
	if failures>0:quit(1);return
	# Fixed camera centres inside the existing walls. The wide witness is
	# explicitly diagnostic; the other two use ordinary game FOV 52.
	var cameras:Array=[
		["bench",Vector3(-6.3,2.0,-13.6),Vector3(-3.7,1.2,-16.2),52.],
		["squat",Vector3(5.6,2.1,-10.7),Vector3(9.4,1.4,-14.5),52.],
		["wide",Vector3(0,1.8,-6.2),Vector3(2,2.4,-14.0),62.]]
	var states:Array=[["clear-high",2,0,2],["rain-ultra",3,1,2],["night-high",2,0,4]]
	var manifests:Array=[]
	var lights:Array=[]
	for state:Array in states:
		set_state(y,int(state[1]),int(state[2]),int(state[3]))
		check_state(y,int(state[1]),int(state[2]))
		lights.append([state[0],light_hash(y)])
		for view:Array in cameras:
			# Hosted software renderer: all three ordinary clear views plus
			# matched wide rain/night. Geometry and weather matrix stay full.
			if String(state[0])!="clear-high" and String(view[0])!="wide":continue
			var eye:Vector3=view[1];var target:Vector3=view[2]
			ck(District.HALL.has_point(Vector2(eye.x,eye.z)) and District.HALL.has_point(Vector2(target.x,target.z)),"Camera and aim are inside hall")
			y.camera.position=eye
			y.camera.look_at(target)
			y.camera.fov=float(view[3])
			y.camera.current=true
			await rendered_frames(8)
			var times:Array[float]=[]
			var dc:Array[int]=[]
			for i in range(4):
				var t:=Time.get_ticks_usec()
				await process_frame
				await RenderingServer.frame_post_draw
				times.append((Time.get_ticks_usec()-t)/1000.)
				dc.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			times.sort();dc.sort()
			var im:Image=root.get_texture().get_image()
			var filename:String=str(state[0])+"-"+str(view[0])+".png"
			var real:bool=im!=null and not im.is_empty() and im.get_width()==1920 and im.get_height()==1080
			ck(real and im.save_png(output.path_join(filename))==OK,"Exact 1920x1080 raw original root framebuffer "+filename)
			if real:
				var record:={ "file":filename,"width":im.get_width(),"height":im.get_height(),"eye":str(eye),"target":str(target),"fov":y.camera.fov }
				manifests.append(record)
				print("HALL_CEILING_FRAME side=",side," ",record," diagnostic_p50_ms=",(times[1]+times[2])*.5," draw_calls_median=",(dc[1]+dc[2])*.5)
	ck(FileAccess.get_file_as_string(app.store.path_for(0))==raw,"Frozen visual witness never rewrites the real synthetic save")
	report("native",{"side":side,"layout_sha":layout_hash(p),"light_sha":digest(lights),"gameplay_sha":stable,"hud_scale":float(PC.HUD_TEXT[g.hud_text_index]),"frames":manifests,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"checks":checks,"errors":failures})
	print("HALL_CEILING_NATIVE side=",side," checks=",checks," errors=",failures," originals=",manifests.size())
	app.queue_free()
	await frames(3)
	quit(1 if failures>0 else 0)
