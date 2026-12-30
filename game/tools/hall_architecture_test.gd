extends SceneTree
# Independently rebuilt Stage B architecture contract: actual mesh arrays,
# physical contacts/recesses, unchanged original world and render budgets.
const Yard=preload("res://yard.gd")
const Layout=preload("res://station_layout.gd")
const Profile=preload("res://environment/hall_architecture_mesh.gd")
const Art=preload("res://world/hall_architecture.gd")
const Room=preload("res://world/lifting_room_art.gd")
const NAMES=["HallFoldedVentilation","HallVentilationCollars","HallVentilationHangers","HallSteelIColumns","HallAcousticCassette","HallAcousticTimberSlats"]
const COUNTS=[1,5,5,8,12,12]
const TRIANGLES=[668,48,48,44,12,112]
const SKY_COUNTS={"FarSkyline_0_0":46,"FarSkyline_0_1":10,"FarSkyline_0_2":78,"FarSkyline_1_0":48,"FarSkyline_1_1":10,"FarSkyline_1_2":86,"FarSkyline_2_0":47,"FarSkyline_2_1":10,"FarSkyline_2_2":86,"FarSkyline_3_0":48,"FarSkyline_3_1":10,"FarSkyline_3_2":83}
var checks:=0
var bad:=0

func _initialize()->void:call_deferred("go")
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<=30:printerr("HALL_ARCH_FAIL ",why)
func near(a:Vector3,b:Vector3,tol:=.00003)->bool:return a.distance_to(b)<=tol
func named(p,name:String)->MultiMeshInstance3D:
	for b in p.render_batches:
		if String(b.name)==name:return b
	return null
func digest(v:Variant)->String:
	var ctx:=HashingContext.new();ctx.start(HashingContext.HASH_SHA256);ctx.update(var_to_bytes(v));return ctx.finish().hex_encode()

func nearest(a:Array,origin:Vector3,dir:Vector3)->Variant:
	var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var best:Variant=null;var distance:=INF
	for i in range(0,ids.size(),3):
		var hit:Variant=Geometry3D.ray_intersects_triangle(origin,dir,vs[ids[i]],vs[ids[i+1]],vs[ids[i+2]])
		if hit is Vector3:
			var d:=origin.distance_to(hit)
			if d<distance:distance=d;best=hit
	return best
func hit_y(hit:Variant,y:float,tol:=.00005)->bool:return hit is Vector3 and absf(hit.y-y)<=tol

func array_check(mesh:PrimitiveMesh,ix:int)->Array:
	var a:=mesh.surface_get_arrays(0)
	var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var cs:PackedColorArray=a[Mesh.ARRAY_COLOR]
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var tangents:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
	ck(mesh.get_surface_count()==1 and ids.size()==TRIANGLES[ix]*3,"One indexed physical batch surface "+NAMES[ix]+" tri="+str(ids.size()/3))
	ck(vs.size()==ns.size() and vs.size()==uv.size() and vs.size()==cs.size() and tangents.size()==vs.size()*4,"Complete actual tangent vertex data "+NAMES[ix])
	if tangents.size()!=vs.size()*4:return a
	var seams:Dictionary={}
	for i in vs.size():
		var t:=Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2])
		ck(vs[i].is_finite() and ns[i].is_finite() and absf(ns[i].length()-1.)<.0002 and uv[i].is_finite(),"Finite physical attributes "+NAMES[ix])
		ck(t.is_finite() and absf(t.length()-1.)<.001 and absf(t.dot(ns[i]))<.002 and absf(absf(tangents[i*4+3])-1.)<.001,"Real orthogonal metre tangent chart "+NAMES[ix])
		if ix==5 and absf(ns[i].x)<.001:
			ck(absf(t.x)>.999,"Actual long-grain U tangent follows acoustic slat length")
			var key:=str(vs[i])
			if seams.has(key):
				var old:Vector2=seams[key]
				ck(absf(uv[i].x-old.x)<.00001,"Preserve wood U across adjacent profile faces")
				if absf(uv[i].y-old.y)>.00001:
					ck(absf(vs[i].y-.012)<.00001,"Only UV closure seam is hidden inside rear panel")
			else:seams[key]=uv[i]
	var seen:Dictionary={}
	for i in range(0,ids.size(),3):
		var ia:int=ids[i];var ib:int=ids[i+1];var ic:int=ids[i+2]
		ck(ia>=0 and ia<vs.size() and ib>=0 and ib<vs.size() and ic>=0 and ic<vs.size(),"Valid source triangle indices")
		if mini(ia,mini(ib,ic))<0 or maxi(ia,maxi(ib,ic))>=vs.size():continue
		var aa:=vs[ia];var bb:=vs[ib];var cc:=vs[ic]
		var normal:Vector3=(cc-aa).cross(bb-aa)
		ck(normal.length_squared()>1.e-14 and normal.normalized().dot(ns[ia])>.998 and normal.normalized().dot(ns[ib])>.998 and normal.normalized().dot(ns[ic])>.998,"Finite clockwise triangle with actual outward normal "+NAMES[ix])
		ck(absf((uv[ib]-uv[ia]).cross(uv[ic]-uv[ia]))>1.e-10,"Every triangle has a real nondegenerate UV chart")
		var points:Array[String]=[str(aa),str(bb),str(cc)]
		points.sort();var key:String="|".join(points)
		ck(not seen.has(key),"No duplicate coplanar triangle "+NAMES[ix]);seen[key]=true
	return a

func go()->void:
	seed(270612)
	var y:=Yard.new();root.add_child(y);y.set_process(false)
	var p=y.park
	var fields:Array=[p.obstacles.slice(0,117),p.camera_solids.slice(0,30),p.camera_padded.slice(0,30),p.lamp_positions,p.path_bounds,p.path_local,p.path_half,p.road_bounds,p.paving_bounds.slice(0,3),Layout.CENTERS,Layout.TYPES,Layout.FLOOR_POINTS]
	var layout:=digest(fields)
	ck(digest(fields+[p.rng.state])=="abff2e9208c1ec1a76b7fbd71d8d2ed617a1e2186d5890dca49621d4ffd795f9","Exact original RNG and contact layout")
	ck(layout=="72c52f1c9e063d0fb11239010fb07d77bef2235744e32f65b4a30748f0221fa3","Exact original movement, camera, stations, lamps and roads excluding independently validated stage additions")
	ck(preload("res://tools/stage_registry_contract.gd").valid(p) and p.specimen_lods.size()==18,"Original map/canopy counts")
	var total:=0;var original:=0;var triangles:=0;var arrays:Array=[];var authored:Array=[];var meshes:Array[PrimitiveMesh]=[]
	var readback:=DisplayServer.get_name()!="headless"
	var sky:Dictionary={}
	for b in p.render_batches:
		var name:=String(b.name)
		if SKY_COUNTS.has(name):
			ck(not sky.has(name) and b.multimesh.instance_count==int(SKY_COUNTS[name]) and b.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Keep each of the 12 exact original Skyline sector batches")
			sky[name]=true
		elif not NAMES.has(name):original+=1
		total+=b.multimesh.instance_count
	ck(original==222 and sky.size()==12 and p.render_batches.size()==240 and total==p.instance_count,"Complete original 219+roof3, exactly 12 Skyline and six Stage B draws")
	var parts:Array=[Profile.Part.DUCT,Profile.Part.FLANGE,Profile.Part.HANGER,Profile.Part.COLUMN,Profile.Part.BAFFLE_BACK,Profile.Part.BAFFLE_WOOD]
	for i in NAMES.size():
		var b:=named(p,NAMES[i])
		ck(b!=null,"Named actual architecture batch")
		if b==null:quit(1);return
		var mm:MultiMesh=b.multimesh;var mesh:PrimitiveMesh=mm.mesh;meshes.append(mesh)
		ck(mm.instance_count==COUNTS[i] and mm.use_colors and b.visible and b.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON,"Physical count and original indoor shadow class")
		ck(mesh.get_script()==Profile and mesh.part==parts[i] and not mesh.material in p.scenery_materials,"Correct actual dry profile")
		if i<5:ck(mesh.material.shader.resource_path=="res://environment/gym_powder_coat.gdshader","Actual indoor coated metal")
		else:
			ck(mesh.material==Room.material(4,Color("#d1b188")) and int(mesh.material.get_shader_parameter("surface_kind"))==4,"Actual existing PBR oak material, dedicated underside chart")
			for key in ["pigment","surface_map"]:
				var tex:Texture2D=mesh.material.get_shader_parameter(key)
				ck(tex.resource_path.begins_with("res://assets/hall_finishes/oak-") and tex.get_image().has_mipmaps(),"Actual oak texture and mip chain")
		arrays.append(array_check(mesh,i))
		triangles+=arrays[-1][Mesh.ARRAY_INDEX].size()/3*mm.instance_count
		var origins:Array[Vector3]=Art.origins_for(parts[i]);authored.append(origins)
		ck(origins.size()==mm.instance_count,"Exact authored origin count")
		if readback:ck(not mm.buffer.is_empty(),"Actual physical native buffer")
		for j in mm.instance_count:
			ck(origins[j].is_finite(),"Every actual origin finite")
			if readback or not mm.buffer.is_empty():
				var t:=mm.get_instance_transform(j)
				ck(t.is_equal_approx(Transform3D(Basis.IDENTITY,origins[j])) and mm.get_instance_color(j).is_equal_approx(Color.WHITE),"Actual native transform and tint")
		print("HALL_ARCH_PART ",NAMES[i]," triangles=",arrays[-1][Mesh.ARRAY_INDEX].size()/3," aabb=",mesh.get_aabb())
	ck(triangles==2988 and triangles<5000,"Exact static geometry budget 2,988 triangles")
	ck(near(meshes[0].get_aabb().position,Vector3(-.26,-.19,-6.3)) and near(meshes[0].get_aabb().end,Vector3(.26,.19,6.3)),"Actual duct within exact previous envelope")
	ck(near(meshes[1].get_aabb().position,Vector3(-.28,-.205,-.0375)) and near(meshes[1].get_aabb().end,Vector3(.28,.205,.0375)),"Collar within exact previous envelope")
	ck(near(meshes[3].get_aabb().position,Vector3(-.08,-2.623,-.10)) and near(meshes[3].get_aabb().end,Vector3(.08,2.623,.10)),"I columns within old footprint plus ground extension")
	for origin:Vector3 in authored[3]:
		ck(absf(origin.y+meshes[3].get_aabb().position.y-.029)<.00003 and absf(origin.y+meshes[3].get_aabb().end.y-5.275)<.00003,"Actual each column meets original rubber; previous upper end retained")
	var mid:Variant=nearest(arrays[3],Vector3(.2,0,0),Vector3.LEFT)
	var flange:Variant=nearest(arrays[3],Vector3(.2,0,.085),Vector3.LEFT)
	ck(mid is Vector3 and flange is Vector3 and absf(mid.x-.023)<.00005 and absf(flange.x-.08)<.00005,"Actual I-profile recess and full-width flange")
	for z:float in Profile.VENT_CENTRES:
		ck(hit_y(nearest(arrays[0],Vector3(0,-.32,z),Vector3.UP),-.164),"Real open vent rear visible through 48 louvers")
		for i in 12:
			var blade:float=z+(float(i)-5.5)*.064
			ck(hit_y(nearest(arrays[0],Vector3(0,-.32,blade),Vector3.UP),-.188),"Actual individual louver undersurface")
		ck(hit_y(nearest(arrays[0],Vector3(.18,-.32,z),Vector3.UP),-.19),"Solid duct around opening")
	for z:float in [-.1575,-.0525,.0525,.1575]:
		ck(hit_y(nearest(arrays[5],Vector3(0,-.2,z),Vector3.UP),-.070),"Four physical slat undersides")
	for z:float in [-.105,0.,.105]:
		ck(nearest(arrays[5],Vector3(0,-.2,z),Vector3.UP)==null,"Real between-slat gap")
		ck(hit_y(nearest(arrays[4],Vector3(0,-.2,z),Vector3.UP),.008),"Actual dark backing visible between slats")
	ck(near(meshes[4].get_aabb().position,Vector3(-1.115,.008,-.21)) and near(meshes[4].get_aabb().end,Vector3(1.115,.070,.21)),"Backing inside original overhead envelope")
	ck(meshes[5].get_aabb().position.y>=-.07003 and meshes[5].get_aabb().end.y<=.01203 and meshes[5].get_aabb().size.x<=2.23003 and meshes[5].get_aabb().size.z<=.42003,"Slats inside prior overhead envelope; hidden 4 mm attachment")
	var roof:=named(p,"HallPressedRoof")
	ck(roof!=null,"Actual earlier roof shape")
	if roof!=null:
		var ra:Array=roof.multimesh.mesh.surface_get_arrays(0);var center:=Vector3(2,5.54,-12.5)
		for h:Vector3 in authored[2]:
			ck(is_equal_approx(h.y,4.29) and hit_y(nearest(arrays[2],Vector3(0,-.1,0),Vector3.UP),0.),"Actual lower rod sits on old duct top")
			for x:float in [-.054,-.032,-.010,0.,.010,.032,.054]:
				for z:float in [-.05,0.,.05]:
					var underside:Variant=nearest(ra,Vector3(h.x+x,4.8,h.z+z)-center,Vector3.UP)
					var top:Variant=nearest(arrays[2],Vector3(x,2.,z),Vector3.DOWN)
					ck(underside is Vector3 and top is Vector3 and absf(h.y+top.y-(center.y+underside.y)-.003)<.00006,"Actual saddle top follows every sampled roof slope, embeds just 3mm")
	for q in [0,1,2,3]:
		for mode in [0,1,2,3,4,5,6]:
			y.weather.set_quality(q);y.weather.set_weather(mode)
			p.set_visuals(q,mode if mode<=2 else 0)
			for name in NAMES:ck(named(p,name).visible and not named(p,name).multimesh.mesh.material in p.scenery_materials,"Dry interior remains visible at each quality/weather mode")
	print("HALL_ARCH_REBUILT geometry=",triangles," draws=6 checks=",checks," errors=",bad," layout=",layout," native_transform_readback=",readback)
	y.free();await process_frame
	quit(1 if bad else 0)
