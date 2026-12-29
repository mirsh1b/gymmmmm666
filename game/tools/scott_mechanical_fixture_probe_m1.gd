extends SceneTree
## Actual, isolated mechanical M1 scene witness. No D7 fit, load safety,
## station authority, scoring, player controls, or gameplay integration.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Fixture=preload("res://tools/scott_mechanical_fixture_m1.gd")
const Scott=preload("res://world/scott_implement.gd")
const Layout=preload("res://station_layout.gd")
const EPS:=.000002 # 2 micrometres, far below every acceptance margin
var checks:=0
var failures:=0
var pair_checks:=0
var pair_failures:=0
var locked_count:=0
var height_sweep_count:=0
var rail_sweep_count:=0
var minima:Dictionary={}
var local_bounds:Dictionary={}
var bore_cache:Dictionary={}
var ray_totals:Dictionary={}
var f
var fixed_station:Dictionary={}
var fixed_nodes:Array[MeshInstance3D]=[]
var old_meshes:Dictionary={}
var shaft_radius:=0.
var snapped_proxy:=false
var raw_faces_cache:Dictionary={}
var proxy_vertices_cache:Dictionary={}
var proxy_edges_cache:Dictionary={}
var raw_proxy_min_gap:=INF
var proxy_min_bore:=INF
var proxy_max_center_error:=0.
var proxy_shaft_radius:=0.
var proxy_slot_bounds:=Rect2()
var proxy_bore_cache:Dictionary={}
var proxy_local_bounds:Dictionary={}
var proxy_clearance_minima:Dictionary={}
var proxy_risk_checks:=0
var proxy_risk_failures:=0
var proxy_strict_stop_failures:=0
var captive_bounds:=Rect2()
func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		if failures<=70:printerr("FAIL ",what)
	return ok
func stage(name:String)->void:
	print("SCOTT_M1_STAGE ",name," ms=",Time.get_ticks_msec()," checks=",checks," failures=",failures," detents=",locked_count," height_mm=",height_sweep_count," rail_mm=",rail_sweep_count," pairs=",pair_checks)
func min_value(key:String,value:float)->void:
	minima[key]=minf(float(minima.get(key,INF)),value)
func private_profile()->bool:
	var p:=OS.get_user_data_dir().replace("\\","/")
	var home:=OS.get_environment("XDG_DATA_HOME").replace("\\","/")
	var appdata:=OS.get_environment("APPDATA").replace("\\","/")
	return p.get_file().begins_with("DvorAudit_") or (not home.is_empty() and home.get_file().begins_with("dvor-scott-m1-qa") and p.begins_with(home+"/")) or (not appdata.is_empty() and appdata.get_file().begins_with("dvor-scott-m1-qa") and p.begins_with(appdata+"/"))
func settle(count:=5)->void:
	for i in range(count):await process_frame
func digest(g:Node)->String:
	return JSON.stringify([g.records,g.physique,g.growth,g.strength,g.endurance,g.mastery,g.mastered,g.economy.snapshot(),g.nutrition.status(),g.total_training,g.scott_stack,g.mass,g.exercise,g.station_id,g.mounted,g.npc_crowd.checkpoint_data()]).sha256_text()
# The indexed surface arrays are the vertices submitted to the renderer.
# Godot Mesh.get_faces() instead goes through TriangleMesh, welding on a
# 0.1mm grid in 4.7.2. Never substitute that proxy for microgeometry.
func raw_faces(mesh:Mesh,use_cache:=true)->PackedVector3Array:
	var id:=mesh.get_instance_id()
	if use_cache and raw_faces_cache.has(id):return raw_faces_cache[id]
	var out:=PackedVector3Array()
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and not ck(mesh.surface_get_primitive_type(surface)==Mesh.PRIMITIVE_TRIANGLES,"Exact raw surface must be triangles"):return PackedVector3Array()
		var arrays:=mesh.surface_get_arrays(surface)
		if not ck(arrays.size()==Mesh.ARRAY_MAX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array,"Exact actual raw surface vertex array present"):return PackedVector3Array()
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices:Variant=arrays[Mesh.ARRAY_INDEX]
		if indices==null or indices.size()==0:
			if not ck(vertices.size()>0 and vertices.size()%3==0,"Exact unindexed raw triangles"):return PackedVector3Array()
			out.append_array(vertices)
		else:
			if not ck(indices is PackedInt32Array and indices.size()%3==0,"Exact indexed raw triangles"):return PackedVector3Array()
			for idx in indices:
				if idx<0 or idx>=vertices.size():ck(false,"Raw triangle index out of bounds");return PackedVector3Array()
				out.append(vertices[idx])
	if not ck(out.size()>0 and out.size()%3==0,"Nonempty genuine rendered triangle stream"):return PackedVector3Array()
	if use_cache:raw_faces_cache[id]=out
	return out
func faces_for(mesh:Mesh)->PackedVector3Array:
	return mesh.get_faces() if snapped_proxy else raw_faces(mesh)
func faces_sha(mesh:Mesh)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(raw_faces(mesh,false)));h.update(var_to_bytes(mesh.get_faces()));return h.finish().hex_encode()
# Key actual proxy vertices on its known 0.1mm representation grid. Check
# their measured positions and actual proxy edge occurrence, never construct
# missing geometry or change the strict raw 10um/2um tolerances above/below.
func proxy_key(v:Vector3)->Vector3i:
	return Vector3i(roundi(v.x*10000.),roundi(v.y*10000.),roundi(v.z*10000.))
func raw_proxy_key(v:Vector3)->Vector3i:
	# Use engine Vector3 snapping before integer keying, including half-grid ties.
	return proxy_key(v.snapped(Vector3.ONE*.0001))
func proxy_edge(a:Vector3i,b:Vector3i)->String:
	var sa:=str(a);var sb:=str(b)
	return sa+"/"+sb if sa<sb else sb+"/"+sa
func proxy_arrays(mesh:Mesh)->Dictionary:
	var id:=mesh.get_instance_id()
	if not proxy_vertices_cache.has(id):
		var pts:=mesh.get_faces();var verts:Dictionary={};var edges:Dictionary={}
		for i in range(0,pts.size(),3):
			for j in 3:
				var a:=proxy_key(pts[i+j]);var b:=proxy_key(pts[i+(j+1)%3])
				verts[a]=pts[i+j];edges[proxy_edge(a,b)]=true
		proxy_vertices_cache[id]=verts;proxy_edges_cache[id]=edges
	return {"vertices":proxy_vertices_cache[id],"edges":proxy_edges_cache[id]}
func compare_proxy_meshes()->void:
	var seen:Dictionary={};var worst:=0.;var missing:=0;var extra:=0;var raw_count:=0;var proxy_count:=0;var max_bounds_delta:=0.
	for node in f.new_meshes+fixed_nodes:
		var mesh:Mesh=node.mesh;var id:=mesh.get_instance_id()
		if seen.has(id):continue
		seen[id]=true
		var raw:=raw_faces(mesh);var proxy:=mesh.get_faces();var witness:=proxy_arrays(mesh)
		raw_count+=raw.size();proxy_count+=proxy.size()
		var raw_keys:Dictionary={}
		for v in raw:
			var key:=raw_proxy_key(v)
			raw_keys[key]=true
			if not witness.vertices.has(key):missing+=1;continue
			worst=maxf(worst,v.distance_to(witness.vertices[key]))
		for key in witness.vertices.keys():
			if not raw_keys.has(key):extra+=1
		var a:=bounds_faces(raw);var b:=bounds_faces(proxy)
		max_bounds_delta=maxf(max_bounds_delta,maxf((a.position-b.position).length(),(a.end-b.end).length()))
	print("SCOTT_M1_RAW_PROXY vertices_raw=",raw_count," vertices_proxy=",proxy_count," missing_raw_snap_keys=",missing," extra_proxy_keys=",extra," worst_delta_mm=",worst*1000.," worst_aabb_corner_delta_mm=",max_bounds_delta*1000.," mesh_count=",seen.size())
	ck(missing==0 and extra==0 and raw_count>0 and raw_count==proxy_count and worst<=.0000875,"Complete two-way actual snapped proxy vertex correspondence within measured half-grid bound")
func record_nodes(node:Node,out:Dictionary)->void:
	if node is MeshInstance3D and is_instance_valid(node.mesh):
		out[node.get_instance_id()]={"node":node,"mesh":node.mesh,"material":node.material_override,"transform":node.global_transform,"visible":node.visible}
	for child in node.get_children():record_nodes(child,out)
func preserve_original()->void:
	var mismatch:=0
	for entry in old_meshes.values():
		var node:MeshInstance3D=entry.node
		if node==f.old_seat or node==f.old_post:
			if not is_instance_valid(node) or node.visible or node.mesh!=entry.mesh or node.global_transform!=entry.transform or node.material_override!=entry.material:mismatch+=1
			continue
		if not is_instance_valid(node) or node.mesh!=entry.mesh or node.material_override!=entry.material or node.global_transform!=entry.transform or node.visible!=entry.visible:mismatch+=1
	ck(mismatch==0 and old_meshes.size()>100,"All original world mesh/material/transform/visibility unchanged except the two hidden obsolete visuals")
	ck(f.parts.OriginalHallPadSeat.mesh==f.old_seat.mesh and f.parts.OriginalHallPadSeat.material_override==f.old_seat.material_override,"Actual reused original seat HallPad resource and finish")
func bounds_faces(points:PackedVector3Array)->AABB:
	if points.is_empty():return AABB()
	var out:=AABB(points[0],Vector3.ZERO)
	for v in points:out=out.expand(v)
	return out
func exact_bounds(node:MeshInstance3D)->AABB:
	var tr:Transform3D=f.root.global_transform.affine_inverse()*node.global_transform
	var points:=faces_for(node.mesh).duplicate() # Never mutate a mesh-local cached triangle stream.
	for i in points.size():points[i]=tr*points[i]
	return bounds_faces(points)
func box_for(node:MeshInstance3D)->AABB:
	# All new fixture meshes are axis-aligned in station coordinates
	# (identity or exact quarter-turn); transformed local vertex bounds
	# therefore equal their real extrema. Original rotated pad uses exact_bounds.
	var id:=node.mesh.get_instance_id()
	if not local_bounds.has(id):local_bounds[id]=bounds_faces(faces_for(node.mesh))
	var b:AABB=local_bounds[id]
	var tr:Transform3D=f.root.global_transform.affine_inverse()*node.global_transform
	var out:=AABB(tr*b.position,Vector3.ZERO)
	for i in 8:out=out.expand(tr*b.get_endpoint(i))
	return out
func overlap(a:AABB,b:AABB)->Vector3:
	return a.end.min(b.end)-a.position.max(b.position)
func penetrates(a:AABB,b:AABB)->bool:
	var d:=overlap(a,b);return d.x>EPS and d.y>EPS and d.z>EPS
func topology(faces:PackedVector3Array)->Dictionary:
	# Quantize actual mesh vertices, no source-parameter topology shortcut.
	# Each welded edge must have exactly two opposite directed incidences.
	var ids:Dictionary={};var points:Array[Vector3]=[];var edges:Dictionary={}
	var degenerate:=0;var bad_weld:=0;var volume:=0.
	for i in range(0,faces.size(),3):
		var face:Array[int]=[]
		for j in 3:
			var p:Vector3=faces[i+j]
			var key:=Vector3i(roundi(p.x*1000000.),roundi(p.y*1000000.),roundi(p.z*1000000.))
			if not ids.has(key):ids[key]=points.size();points.append(p)
			elif points[int(ids[key])].distance_to(p)>EPS:bad_weld+=1
			face.append(int(ids[key]))
		var a:Vector3=faces[i];var b:Vector3=faces[i+1];var c:Vector3=faces[i+2]
		volume+=a.dot(b.cross(c))/6.
		if face[0]==face[1] or face[1]==face[2] or face[2]==face[0] or (b-a).cross(c-a).length()<1.e-12:degenerate+=1
		for j in 3:
			var u:=face[j];var v:=face[(j+1)%3]
			var k:=Vector2i(mini(u,v),maxi(u,v))
			var stat:Vector2i=edges.get(k,Vector2i.ZERO)
			stat.x+=1;stat.y+=1 if u<v else -1;edges[k]=stat
	var bad:=0
	for value in edges.values():
		if value.x!=2 or value.y!=0:bad+=1
	return {"ok":faces.size()>0 and faces.size()%3==0 and bad==0 and bad_weld==0 and degenerate==0 and absf(volume)>1.e-12,"edges":edges.size(),"bad":bad,"weld":bad_weld,"degenerate":degenerate,"signed_volume":volume}
func closed_meshes()->void:
	var seen:Dictionary={};var triangles:=0;var edges:=0;var unmatched:=0;var degenerate:=0;var weld_errors:=0
	for node in f.new_meshes:
		if node==f.parts.OriginalHallPadSeat:continue
		var id:int=node.mesh.get_instance_id()
		if seen.has(id):continue
		seen[id]=true
		var faces:PackedVector3Array=faces_for(node.mesh)
		var result:=topology(faces)
		triangles+=floori(float(faces.size())/3.);edges+=int(result.edges);unmatched+=int(result.bad);degenerate+=int(result.degenerate);weld_errors+=int(result.weld)
		ck(result.ok,"Real closed conforming mesh "+str(node.name)+" "+str(result))
		if node.mesh is ArrayMesh:ck(float(result.signed_volume)<0.,"Real clockwise outward authored shell "+str(node.name))
	print("SCOTT_M1_TOPOLOGY meshes=",seen.size()," triangles=",triangles," welded_edges=",edges," unmatched=",unmatched," degenerate=",degenerate," weld_errors=",weld_errors)
func point_in_face(p:Vector2,a:Vector2,b:Vector2,c:Vector2)->bool:
	# Dimensionless barycentric inclusion. No absolute metre determinant cut.
	var u:=b-a;var v:=c-a;var den:=u.cross(v)
	if absf(den)<1.e-15:return false
	var q:=p-a
	var s:=q.cross(v)/den;var t:=u.cross(q)/den
	return s>=-.00001 and t>=-.00001 and s+t<=1.00001
func covered(faces:PackedVector3Array,p:Vector2,w:float)->bool:
	for i in range(0,faces.size(),3):
		var a:=faces[i];var b:=faces[i+1];var c:=faces[i+2]
		if absf(a.z-w)>EPS or absf(b.z-w)>EPS or absf(c.z-w)>EPS:continue
		if point_in_face(p,Vector2(a.x,a.y),Vector2(b.x,b.y),Vector2(c.x,c.y)):return true
	return false
func radial_edge_distance(center:Vector2,a:Vector2,b:Vector2)->float:
	var d:=b-a
	if d.length_squared()<1.e-16:return INF
	return center.distance_to(a+d*clampf((center-a).dot(d)/d.length_squared(),0.,1.))
func bore_measure(faces:PackedVector3Array,center:Vector2,thickness:float)->Dictionary:
	var vertices:Dictionary={};var edges:=0;var minimum:=INF;var max_r:=0.
	for i in range(0,faces.size(),3):
		var p:=[faces[i],faces[i+1],faces[i+2]]
		if absf(p[0].z-thickness*.5)>EPS or absf(p[1].z-thickness*.5)>EPS or absf(p[2].z-thickness*.5)>EPS:continue
		for j in 3:
			var a:=Vector2(p[j].x,p[j].y);var b:=Vector2(p[(j+1)%3].x,p[(j+1)%3].y)
			var ar:=a.distance_to(center);var br:=b.distance_to(center)
			if absf(ar-Fixture.HOLE_R)>.00001 or absf(br-Fixture.HOLE_R)>.00001:continue
			vertices[Vector2i(roundi(a.x*1000000.),roundi(a.y*1000000.))]=a
			vertices[Vector2i(roundi(b.x*1000000.),roundi(b.y*1000000.))]=b
			edges+=1;minimum=minf(minimum,radial_edge_distance(center,a,b));max_r=maxf(max_r,maxf(ar,br))
	var mean:=Vector2.ZERO
	for v in vertices.values():mean+=Vector2(v)
	if not vertices.is_empty():mean/=float(vertices.size())
	return {"ok":vertices.size()==Fixture.SUB*4 and edges==Fixture.SUB*4 and minimum<INF,"center":mean,"minimum":minimum,"max":max_r,"vertices":vertices.size(),"edges":edges}
func triangle_tree(faces:PackedVector3Array)->TriangleMesh:
	var result:=TriangleMesh.new();result.create_from_faces(faces);return result
func tree_hit(tree:TriangleMesh,a:Vector3,b:Vector3)->bool:
	var hit:Variant=tree.call("intersect_segment",a,b)
	return hit is Dictionary and not hit.is_empty()
func per_face_hit(faces:PackedVector3Array,a:Vector3,b:Vector3)->bool:
	for i in range(0,faces.size(),3):
		var hit:Variant=Geometry3D.segment_intersects_triangle(a,b,faces[i],faces[i+1],faces[i+2])
		if hit!=null:return true
	return false
func ray_context(node:MeshInstance3D,length_m:float)->Dictionary:
	var faces:PackedVector3Array=faces_for(node.mesh)
	var tr:Transform3D=node.global_transform
	var world:=PackedVector3Array();var mm:=PackedVector3Array()
	# Reproduce the original metre-scale/snapped-local proxy ray separately.
	for v in node.mesh.get_faces():world.append(tr*v)
	# Raw/per-face and scaled tree use the selected actual triangle stream.
	for v in faces:
		var p:Vector3=tr*v
		mm.append((p-tr.origin)*1000.)
	return {"local":faces,"tr":tr,"meter":triangle_tree(world),"mm":triangle_tree(mm),"mm_faces":mm,"length":length_m}
func probe(ctx:Dictionary,p:Vector2,thickness:float,metal:bool,tag:String)->void:
	var tr:Transform3D=ctx.tr
	var a:Vector3=tr*Vector3(p.x,p.y,-float(ctx.length)*.5)
	var b:Vector3=tr*Vector3(p.x,p.y,float(ctx.length)*.5)
	var mm_a:Vector3=(a-tr.origin)*1000.;var mm_b:Vector3=(b-tr.origin)*1000.
	var old:=tree_hit(ctx.meter,a,b)
	var scaled:=tree_hit(ctx.mm,mm_a,mm_b)
	var face:=per_face_hit(ctx.mm_faces,mm_a,mm_b)
	var front:=covered(ctx.local,p,thickness*.5)
	var back:=covered(ctx.local,p,-thickness*.5)
	var entry:Dictionary=ray_totals.get(tag,{"metal":0,"lumen":0,"old_metal_miss":0,"old_false_positive":0,"scaled_mismatch":0,"face_mismatch":0,"coverage_mismatch":0})
	if metal:
		entry.metal+=1
		if not old:entry.old_metal_miss+=1
	else:
		entry.lumen+=1
		if old:entry.old_false_positive+=1
	if scaled!=metal:entry.scaled_mismatch+=1
	if face!=metal:entry.face_mismatch+=1
	if front!=metal or back!=metal:entry.coverage_mismatch+=1
	ray_totals[tag]=entry
	ck(scaled==metal and face==metal and front==metal and back==metal and (metal or not old),"Actual projected two-face+scaled tree/per-face oracle, raw lumen clear "+tag+" point="+str(p)+" metal="+str(metal))
func proxy_bore_measure(mesh:Mesh,center:Vector2,thickness:float)->Dictionary:
	var observed:=proxy_arrays(mesh);var raw:=raw_faces(mesh)
	var points:Dictionary={};var actual_edges:=0;var missing:=0;var min_r:=INF;var max_r:=0.
	for i in range(0,raw.size(),3):
		var p:=[raw[i],raw[i+1],raw[i+2]]
		if absf(p[0].z-thickness*.5)>EPS or absf(p[1].z-thickness*.5)>EPS or absf(p[2].z-thickness*.5)>EPS:continue
		for j in 3:
			var ar:=Vector2(p[j].x,p[j].y);var br:=Vector2(p[(j+1)%3].x,p[(j+1)%3].y)
			if absf(ar.distance_to(center)-Fixture.HOLE_R)>.00001 or absf(br.distance_to(center)-Fixture.HOLE_R)>.00001:continue
			var ak:=raw_proxy_key(p[j]);var bk:=raw_proxy_key(p[(j+1)%3])
			if not observed.vertices.has(ak) or not observed.vertices.has(bk) or not observed.edges.has(proxy_edge(ak,bk)):missing+=1;continue
			var av:Vector3=observed.vertices[ak];var bv:Vector3=observed.vertices[bk]
			var a:=Vector2(av.x,av.y);var b:=Vector2(bv.x,bv.y)
			points[ak]=a;points[bk]=b;actual_edges+=1
			min_r=minf(min_r,radial_edge_distance(center,a,b));max_r=maxf(max_r,maxf(a.distance_to(center),b.distance_to(center)))
	var mean:=Vector2.ZERO
	for v in points.values():mean+=Vector2(v)
	if not points.is_empty():mean/=float(points.size())
	return {"ok":points.size()==Fixture.SUB*4 and actual_edges==Fixture.SUB*4 and missing==0 and is_finite(min_r),"gap":min_r-proxy_shaft_radius,"minimum":min_r,"maximum":max_r,"nominal_center":center,"actual_center":mean,"center_error":mean.distance_to(center),"missing":missing,"observed_edges":actual_edges}
func panel_oracle(name:String,centers:Array,thickness:float,pitch:float,category:String,length_m:float)->void:
	var node:MeshInstance3D=f.parts[name]
	var faces:PackedVector3Array=faces_for(node.mesh)
	var ctx:=ray_context(node,length_m)
	if not ck(ctx.meter.has_method("intersect_segment") and ctx.mm.has_method("intersect_segment"),"Original and scaled TriangleMesh oracle API available"):return
	var rows:Array=[];var proxy_rows:Array=[]
	for value in centers:
		var center:Vector2=value
		var measured:=bore_measure(faces,center,thickness)
		ck(measured.ok and Vector2(measured.center).distance_to(center)<.00001,"Actual complete faceted bore boundary "+name+str(center))
		ck(float(measured.minimum)-shaft_radius>=.000999,"Actual >=1mm bore/pin clearance "+name)
		min_value("bore_pin_gap",float(measured.minimum)-shaft_radius)
		rows.append(measured)
		if not snapped_proxy:
			var proxy:=proxy_bore_measure(node.mesh,center,thickness)
			ck(proxy.ok,"Actual corresponding snapped proxy bore perimeter edges "+name+str(center))
			proxy_min_bore=minf(proxy_min_bore,float(proxy.minimum));raw_proxy_min_gap=minf(raw_proxy_min_gap,float(proxy.gap));proxy_max_center_error=maxf(proxy_max_center_error,float(proxy.center_error))
			proxy_rows.append(proxy)
		probe(ctx,center,thickness,false,category)
		# Actual shaft radius plus extra 0.1mm must remain air.
		for i in 32:
			var angle:=TAU*float(i)/32.
			probe(ctx,center+Vector2(cos(angle),sin(angle))*(shaft_radius+.0001),thickness,false,category)
		for p in [Vector2(-.008,0),Vector2(.008,0),Vector2(0,-.008),Vector2(0,.008)]:
			probe(ctx,center+p,thickness,true,category)
		# Both sides of the old tiny annular/seam-ray miss points.
		for dy in [-pitch*.5-.0005,-pitch*.5+.0005,pitch*.5-.0005,pitch*.5+.0005]:
			var p:Vector2=center+Vector2(0,dy)
			var bounds:=bounds_faces(faces)
			if p.y>bounds.position.y+EPS and p.y<bounds.end.y-EPS:
				probe(ctx,p+Vector2(-.0005,0),thickness,true,category)
				probe(ctx,p+Vector2(.0005,0),thickness,true,category)
	bore_cache[name]=rows
	if not snapped_proxy:proxy_bore_cache[name]=proxy_rows
func pin_radius(node:MeshInstance3D)->float:
	var r:=0.
	for v in faces_for(node.mesh):r=maxf(r,Vector2(v.x,v.z).length())
	return r
func slit_oracle()->void:
	var node:MeshInstance3D=f.parts.OuterRearSlot
	var faces:PackedVector3Array=faces_for(node.mesh)
	var bounds:=Rect2();var seen:=false
	for v in faces:
		if absf(v.z-.005)>EPS:continue
		if v.x>=-Fixture.CAPTIVE_HALF_W-EPS and v.x<=Fixture.CAPTIVE_HALF_W+EPS and v.y>=Fixture.CAPTIVE_LOW-EPS and v.y<=Fixture.CAPTIVE_HIGH+EPS and (absf(absf(v.x)-Fixture.CAPTIVE_HALF_W)<EPS or absf(v.y-Fixture.CAPTIVE_LOW)<EPS or absf(v.y-Fixture.CAPTIVE_HIGH)<EPS):
			if not seen:bounds=Rect2(Vector2(v.x,v.y),Vector2.ZERO);seen=true
			else:bounds=bounds.expand(Vector2(v.x,v.y))
	captive_bounds=bounds
	if not snapped_proxy:
		var actual:=proxy_arrays(node.mesh);var pb:=Rect2();var have_proxy:=false;var count:=0;var missing:=0
		for v in raw_faces(node.mesh):
			if absf(v.z-.005)>EPS:continue
			if v.x>=-Fixture.CAPTIVE_HALF_W-EPS and v.x<=Fixture.CAPTIVE_HALF_W+EPS and v.y>=Fixture.CAPTIVE_LOW-EPS and v.y<=Fixture.CAPTIVE_HIGH+EPS and (absf(absf(v.x)-Fixture.CAPTIVE_HALF_W)<EPS or absf(v.y-Fixture.CAPTIVE_LOW)<EPS or absf(v.y-Fixture.CAPTIVE_HIGH)<EPS):
				var key:=raw_proxy_key(v)
				if not actual.vertices.has(key):missing+=1;continue
				var vp:Vector3=actual.vertices[key];var uv:=Vector2(vp.x,vp.y);count+=1
				if not have_proxy:pb=Rect2(uv,Vector2.ZERO);have_proxy=true
				else:pb=pb.expand(uv)
		proxy_slot_bounds=pb
		ck(have_proxy and missing==0 and count>0,"Actual corresponding snapped slot boundary points all present")
		print("SCOTT_M1_RAW_PROXY_SLOT raw_mm=",bounds.position*1000.,"..",bounds.end*1000.," proxy_mm=",pb.position*1000.,"..",pb.end*1000.," missing=",missing)
	ck(seen and absf(bounds.position.x+Fixture.CAPTIVE_HALF_W)<EPS and absf(bounds.end.x-Fixture.CAPTIVE_HALF_W)<EPS and absf(bounds.position.y-Fixture.CAPTIVE_LOW)<EPS and absf(bounds.end.y-Fixture.CAPTIVE_HIGH)<EPS,"Actual rectangular captive slot extents")
	var ctx:=ray_context(node,.18)
	if not ck(ctx.meter.has_method("intersect_segment") and ctx.mm.has_method("intersect_segment"),"Original and scaled slot TriangleMesh oracle API available"):return
	for y in [.172,.18,.22,.28,.34,.38,.388]:
		for x in [-.008,0.,.008]:probe(ctx,Vector2(x,y),.010,false,"slot")
		for x in [-.012,.012]:probe(ctx,Vector2(x,y),.010,true,"slot")
	probe(ctx,Vector2(0.,Fixture.CAPTIVE_LOW-.0005),.010,true,"slot")
	probe(ctx,Vector2(0.,Fixture.CAPTIVE_HIGH+.0005),.010,true,"slot")
func member_faces_mm(names:Array)->PackedVector3Array:
	var faces:=PackedVector3Array()
	var inv:Transform3D=f.root.global_transform.affine_inverse()
	for name in names:
		var node:MeshInstance3D=f.parts[name]
		var tr:Transform3D=inv*node.global_transform
		for v in faces_for(node.mesh):faces.append((tr*v)*1000.)
	return faces
func axial_member_oracle(names:Array,lo_y:float,hi_y:float,bore_half:float,metal_x:float,tag:String)->void:
	var faces:=member_faces_mm(names)
	for x in [-bore_half,0.,bore_half]:
		for z in [-bore_half,0.,bore_half]:
			var a:=Vector3(float(x),lo_y,f.rail_z+float(z))*1000.
			var b:=Vector3(float(x),hi_y,f.rail_z+float(z))*1000.
			ck(not per_face_hit(faces,a,b),"Actual full-length hollow axial ray "+tag)
	var a:=Vector3(metal_x,lo_y,f.rail_z)*1000.
	var b:=Vector3(metal_x,hi_y,f.rail_z)*1000.
	ck(per_face_hit(faces,a,b),"Actual axial metal wall negative "+tag)
func hollow_axial_oracles()->void:
	var before:=failures
	axial_member_oracle(["OuterSideL","OuterSideR","OuterFront","OuterRearSlot"],Fixture.SLEEVE_BOTTOM-.01,Fixture.SLEEVE_TOP+.01,.049,.055,"outer")
	var bottom:float=f.height_top-Fixture.INNER_BOTTOM_FROM_TOP
	axial_member_oracle(["InnerSideL","InnerSideR","InnerEndF","InnerEndB"],bottom-.01,bottom+Fixture.INNER_LENGTH+.01,.034,.040,"inner")
	axial_member_oracle(["FlangeWingL","FlangeWingR","FlangeEndL","FlangeEndR"],.115,.145,.049,.060,"flange")
	print("SCOTT_M1_HOLLOW_AXIAL actual_members_and_metal_controls=",before==failures)
func geometry_oracles()->void:
	var pin:MeshInstance3D=f.parts.HeightPinShaft
	var rail:MeshInstance3D=f.parts.RailPinShaft
	shaft_radius=maxf(pin_radius(pin),pin_radius(rail))
	for node in [pin,rail]:
		for v in node.mesh.get_faces():proxy_shaft_radius=maxf(proxy_shaft_radius,Vector2(v.x,v.z).length())
	ck(absf(shaft_radius-Fixture.PIN_R)<.00001,"Actual physical shaft diameter 10mm")
	panel_oracle("OuterSideL",[Vector2(0,.34)],.010,Fixture.H_PITCH,"height_outer_left",.18)
	panel_oracle("OuterSideR",[Vector2(0,.34)],.010,Fixture.H_PITCH,"height_outer_right",.18)
	var holes:Array=[]
	for i in 11:holes.append(Vector2(0,.02+.02*float(i)))
	panel_oracle("InnerSideL",holes,.010,Fixture.H_PITCH,"height_inner_left",.18)
	panel_oracle("InnerSideR",holes,.010,Fixture.H_PITCH,"height_inner_right",.18)
	var rails:Array=[]
	for i in 7:rails.append(Vector2(0,.310-(Fixture.Z_MIN+Fixture.Z_PITCH*float(i))))
	panel_oracle("RailDetentPlate",rails,.008,Fixture.Z_PITCH,"rail_detents",.06)
	panel_oracle("RailMovingGuide",[Vector2.ZERO],.012,Fixture.Z_PITCH,"rail_guide",.06)
	slit_oracle()
	hollow_axial_oracles()
	print("SCOTT_M1_RAY_ORACLES ",JSON.stringify(ray_totals)," shaft_radius_mm=",shaft_radius*1000.)
	if not snapped_proxy:print("SCOTT_M1_RAW_PROXY_BORE raw_shaft_mm=",shaft_radius*1000.," proxy_shaft_mm=",proxy_shaft_radius*1000.," proxy_min_bore_mm=",proxy_min_bore*1000.," proxy_min_radial_gap_mm=",raw_proxy_min_gap*1000.," proxy_max_center_error_mm=",proxy_max_center_error*1000.," proxy_1mm_radial_gate=",raw_proxy_min_gap>=.000999)
func remaining_mesh(faces:PackedVector3Array)->ArrayMesh:
	var arrays:Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=faces
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);return mesh
func negative_oracles()->void:
	# Shift an actual closed bore 8mm. The nominal pin axis must hit real
	# metal even though the mutated object is still a closed physical mesh.
	var shifted:=Fixture.panel(.090,0.,.040,.010,[.020],.020,.008)
	var faces:PackedVector3Array=faces_for(shifted)
	var sample:=Vector2(0,.020)
	var shifted_ok:=ck(topology(faces).ok and covered(faces,sample,.005) and covered(faces,sample,-.005),"Mutated shifted bore rejects nominal pin lumen")
	var mm:=PackedVector3Array()
	for v in faces:mm.append(v*1000.)
	shifted_ok=ck(per_face_hit(mm,Vector3(0,20,-90),Vector3(0,20,90)),"Actual shifted bore per-face ray hits metal") and shifted_ok
	# Remove actual front AND back triangles containing one known metal
	# sample; actual mesh topology and projected/ray metal gates must fail.
	var original:PackedVector3Array=faces_for(f.parts.InnerSideL.mesh)
	sample=Vector2(.012,.020)
	ck(covered(original,sample,.005) and covered(original,sample,-.005),"Known sound control sample")
	var cut:=PackedVector3Array();var removed:=0
	for i in range(0,original.size(),3):
		var a:=original[i];var b:=original[i+1];var c:=original[i+2]
		var planar:bool=absf(absf(a.z)-.005)<EPS and absf(a.z-b.z)<EPS and absf(a.z-c.z)<EPS
		if planar and point_in_face(sample,Vector2(a.x,a.y),Vector2(b.x,b.y),Vector2(c.x,c.y)):
			removed+=1
		else:cut.append(a);cut.append(b);cut.append(c)
	var mutant:=remaining_mesh(cut)
	var cut_faces:PackedVector3Array=faces_for(mutant)
	var cut_ok:=ck(removed>=2 and not topology(cut_faces).ok and not covered(cut_faces,sample,.005) and not covered(cut_faces,sample,-.005),"Actual missing face mutant cannot pass topology or two-face coverage")
	mm=PackedVector3Array()
	for v in cut_faces:mm.append(v*1000.)
	var gap_ok:=ck(not per_face_hit(mm,Vector3(sample.x*1000.,sample.y*1000.,-90),Vector3(sample.x*1000.,sample.y*1000.,90)),"Actual through-gap mutant lacks required metal ray")
	print("SCOTT_M1_NEGATIVE_ORACLES shifted_bore_metal=",shifted_ok," removed_faces=",removed," removed_face_rejected=",cut_ok," actual_gap=",gap_ok)
func current_bore(name:String,pin_world:Vector3)->Dictionary:
	# Actual axis center from rendered pin transform against actual mesh's
	# measured bore centers, using the plate's real global transform.
	var node:MeshInstance3D=f.parts[name]
	var local:Vector3=node.global_transform.affine_inverse()*pin_world
	var p:=Vector2(local.x,local.y)
	var best:=INF;var radius:=0.
	for row in bore_cache[name]:
		var d:=p.distance_to(Vector2(row.center))
		if d<best:best=d;radius=float(row.minimum)
	return {"align":best,"gap":radius-shaft_radius-best}
# Independently audit the measured *actual* snapped proxy geometry for
# dynamic collision risk. Same nonpenetration, ≥1mm pin and strict .4–.5mm
# stop envelopes, separately reported. A proxy diagnostic never overrides raw.
func proxy_minimum(key:String,value:float)->void:
	proxy_clearance_minima[key]=minf(float(proxy_clearance_minima.get(key,INF)),value)
func proxy_risk(ok:bool,what:String)->void:
	proxy_risk_checks+=1
	if not ok:
		proxy_risk_failures+=1
		if proxy_risk_failures<=20:print("SCOTT_M1_PROXY_RISK ",what)
func proxy_stop_gap(key:String,gap:float)->void:
	proxy_minimum(key,gap)
	if not (gap>=.00040 and gap<=.00050):
		proxy_strict_stop_failures+=1
		if proxy_strict_stop_failures<=12:print("SCOTT_M1_PROXY_STRICT_STOP_NOT_CERTIFIED ",key," gap_mm=",gap*1000.)
func proxy_box(node:MeshInstance3D)->AABB:
	var id:=node.mesh.get_instance_id()
	if not proxy_local_bounds.has(id):proxy_local_bounds[id]=bounds_faces(node.mesh.get_faces())
	var b:AABB=proxy_local_bounds[id]
	var tr:Transform3D=f.root.global_transform.affine_inverse()*node.global_transform
	var out:=AABB(tr*b.position,Vector3.ZERO)
	for i in 8:out=out.expand(tr*b.get_endpoint(i))
	return out
func check_proxy_bore(name:String,pin_world:Vector3,kind:String)->void:
	var node:MeshInstance3D=f.parts[name]
	var local:Vector3=node.global_transform.affine_inverse()*pin_world
	var p:=Vector2(local.x,local.y)
	var best:=INF;var radius:=0.
	for row in proxy_bore_cache[name]:
		# Radius measured from nominal center along actual observed proxy edge,
		# subtract real axis offset to produce conservative available clearance.
		var d:=p.distance_to(Vector2(row.nominal_center))
		if d<best:best=d;radius=float(row.minimum)
	var gap:=radius-proxy_shaft_radius-best
	proxy_minimum(kind+"_bore_gap",gap)
	proxy_risk(best<=.0001 and gap>=.000999,"actual locked proxy radius/gap "+name)
func proxy_clearance_checks(tag:String)->void:
	var lug:=proxy_box(f.parts.CaptiveLug)
	var lower:=lug.position.y-proxy_slot_bounds.position.y
	var upper:=proxy_slot_bounds.end.y-lug.end.y
	var lateral:=minf(lug.position.x-proxy_slot_bounds.position.x,proxy_slot_bounds.end.x-lug.end.x)
	proxy_minimum("slot_legal_lower",lower);proxy_minimum("slot_legal_upper",upper);proxy_minimum("slot_lateral",lateral)
	proxy_risk(lower>=-EPS and upper>=-EPS and lateral>=.0029,"actual proxy slot during legal travel "+tag)
	if absf(f.height_top-Fixture.H_MIN)<.00002:proxy_stop_gap("height_lower_stop_gap",lower)
	if absf(f.height_top-Fixture.H_MAX)<.00002:proxy_stop_gap("height_upper_stop_gap",upper)
	var wing:=proxy_box(f.parts.FlangeWingL)
	var front:=proxy_box(f.parts["RailStopL"+str(Fixture.FRONT_STOP)])
	var rear:=proxy_box(f.parts["RailStopL"+str(Fixture.REAR_STOP)])
	var fg:=wing.position.z-front.end.z;var rg:=rear.position.z-wing.end.z
	proxy_risk(fg>=-EPS and rg>=-EPS,"actual proxy rail travel stops "+tag)
	if absf(f.rail_z-Fixture.Z_MIN)<.00002:proxy_stop_gap("rail_front_stop_gap",fg)
	if absf(f.rail_z-Fixture.Z_MAX)<.00002:proxy_stop_gap("rail_rear_stop_gap",rg)
	var hp:Vector3=f.parts.HeightPinShaft.global_position;var rp:Vector3=f.parts.RailPinShaft.global_position
	for name in ["OuterSideL","OuterSideR","InnerSideL","InnerSideR"]:
		if f.unlocked=="height" and name!="OuterSideR":continue
		check_proxy_bore(name,hp,"height")
	for name in ["RailDetentPlate","RailMovingGuide"]:
		if f.unlocked=="rail" and name=="RailDetentPlate":continue
		check_proxy_bore(name,rp,"rail")
func pin_alignment()->void:
	var h:MeshInstance3D=f.parts.HeightPinShaft
	var r:MeshInstance3D=f.parts.RailPinShaft
	var hp:Vector3=h.global_position;var rp:Vector3=r.global_position
	for name in ["OuterSideL","OuterSideR","InnerSideL","InnerSideR"]:
		if f.unlocked=="height" and name!="OuterSideR":continue
		var witness:=current_bore(name,hp)
		ck(float(witness.align)<=.0001 and float(witness.gap)>=.000999,"Actual height pin axis in aligned real bore "+name)
		min_value("locked_height_bore_gap",float(witness.gap))
	for name in ["RailDetentPlate","RailMovingGuide"]:
		if f.unlocked=="rail" and name=="RailDetentPlate":continue
		var witness:=current_bore(name,rp)
		ck(float(witness.align)<=.0001 and float(witness.gap)>=.000999,"Actual rail pin axis in aligned real bore "+name)
		min_value("locked_rail_bore_gap",float(witness.gap))
func allowed_pair(a:String,b:String)->bool:
	var n:=[a,b]
	if n.has("CaptiveLug") and n.has("OuterRearSlot"):return true # real slot, tested separately
	if n.has("HeightPinShaft"):
		if n.has("OuterSideR"):return true # retained guide bore in both states
		if f.unlocked!="height" and (n.has("OuterSideL") or n.has("InnerSideL") or n.has("InnerSideR")):return true
	if n.has("RailPinShaft"):
		if n.has("RailMovingGuide"):return true
		if f.unlocked!="rail" and n.has("RailDetentPlate"):return true
	return false
func collision_pairs(boxes:Dictionary)->void:
	var keys:Array=boxes.keys()
	for i in keys.size():
		var a:String=keys[i]
		var aa:AABB=boxes[a]
		for j in range(i+1,keys.size()):
			var b:String=keys[j];var bb:AABB=boxes[b];pair_checks+=1
			if not penetrates(aa,bb) or allowed_pair(a,b):continue
			pair_failures+=1
			if pair_failures<=30:printerr("FAIL new part volume overlap ",a," ",b," mm=",overlap(aa,bb)*1000.," h=",f.height_top," z=",f.rail_z," unlocked=",f.unlocked)
		for name in fixed_station:
			if name=="bumper_union":continue
			var bb:AABB=fixed_station[name];pair_checks+=1
			if not penetrates(aa,bb):continue
			pair_failures+=1
			if pair_failures<=30:printerr("FAIL part/original station volume overlap ",a," ",name," mm=",overlap(aa,bb)*1000.," h=",f.height_top," z=",f.rail_z," unlocked=",f.unlocked)
func collect_fixed_station(g:Node)->void:
	for name in ["beam","front_foot","rear_foot","pad_post","pad"]:
		var n:MeshInstance3D=f.original[name]
		fixed_station[name]=exact_bounds(n);fixed_nodes.append(n)
	for node in f.original.cradles:
		fixed_station["cradle_"+str(node.get_instance_id())]=exact_bounds(node);fixed_nodes.append(node)
	var bumpers:=0;var bumper_bounds:=AABB()
	for child in f.original.parked.get_children():
		if not child is MeshInstance3D or not child.visible:continue
		var b:=exact_bounds(child)
		fixed_station["parked_"+str(child.get_instance_id())]=b;fixed_nodes.append(child)
		if child in g.yard.specialty.scott_discs:
			ck(absf(b.size.y-.450)<.00015 and absf(b.size.z-.450)<.00015,"Actual real 450mm parked bumper silhouette")
			bumper_bounds=b if bumpers==0 else bumper_bounds.merge(b);bumpers+=1
	ck(bumpers==2,"Exactly two visible actual 450mm bumpers")
	fixed_station.bumper_union=bumper_bounds # comparison/clearance envelope only
	print("SCOTT_M1_FIXED station=",Layout.center(16)," beam=",fixed_station.beam," rear_foot=",fixed_station.rear_foot," pad=",fixed_station.pad," bumper_union=",fixed_station.bumper_union)
func fixed_hashes()->Dictionary:
	var out:Dictionary={}
	for node in fixed_nodes:out[node.get_instance_id()]=faces_sha(node.mesh)
	return out
func group_extents(boxes:Dictionary,names:Array)->AABB:
	var out:AABB=boxes[names[0]]
	for i in range(1,names.size()):out=out.merge(boxes[names[i]])
	return out
func clearance_checks(tag:String)->void:
	var boxes:Dictionary={}
	for name in f.parts:boxes[name]=box_for(f.parts[name])
	var seat:AABB=boxes.OriginalHallPadSeat
	var low:float=f.height_top-Fixture.INNER_BOTTOM_FROM_TOP
	var outer_l:AABB=boxes.OuterSideL;var outer_r:AABB=boxes.OuterSideR
	var inner_l:AABB=boxes.InnerSideL;var inner_r:AABB=boxes.InnerSideR
	var outer_front:AABB=boxes.OuterFront;var outer_rear:AABB=boxes.OuterRearSlot
	var inner_front:AABB=boxes.InnerEndF;var inner_rear:AABB=boxes.InnerEndB
	var wing_l:AABB=boxes.FlangeWingL;var wing_r:AABB=boxes.FlangeWingR
	var flange_front:AABB=boxes.FlangeEndL;var flange_rear:AABB=boxes.FlangeEndR
	var guide_l:AABB=boxes.GuideWallL;var guide_r:AABB=boxes.GuideWallR
	var crown_l:AABB=boxes.GuideCrownL;var crown_r:AABB=boxes.GuideCrownR
	var track_l:AABB=boxes.TrackBearingL;var track_r:AABB=boxes.TrackBearingR
	var lug:AABB=boxes.CaptiveLug;var head:AABB=boxes.CaptiveHead
	var hpin:AABB=boxes.HeightPinShaft;var rpin:AABB=boxes.RailPinShaft
	var detent:AABB=boxes.RailDetentPlate;var railguide:AABB=boxes.RailMovingGuide
	var rear:AABB=fixed_station.rear_foot;var beam:AABB=fixed_station.beam
	ck(absf(seat.end.y-f.height_top)<.0001 and absf(seat.get_center().z-f.rail_z)<.0001,"Actual seat height/travel within 0.1mm "+tag)
	ck(absf(inner_l.position.y-low)<.0001 and absf(inner_l.size.y-Fixture.INNER_LENGTH)<.0001 and absf(inner_l.end.y-seat.position.y)<.0001,"Actual inner post bottom/length/seat support plane "+tag)
	var tube_overlap:=minf(outer_l.end.y,inner_l.end.y)-maxf(outer_l.position.y,inner_l.position.y)
	ck(tube_overlap>=.0799,"Actual telescoping overlap >=79.9mm "+tag)
	min_value("overlap",tube_overlap)
	var hollow:=[inner_l.position.x-outer_l.end.x,outer_r.position.x-inner_r.end.x,inner_front.position.z-outer_front.end.z,outer_rear.position.z-inner_rear.end.z]
	var min_hollow:float=hollow.min()
	ck(min_hollow>=.0049,"Actual 5mm per-side hollow clearance, not solid tube "+tag)
	min_value("outer_bore_side_clearance",min_hollow)
	var flange_gaps:=[inner_l.position.x-wing_l.end.x,wing_r.position.x-inner_r.end.x,inner_front.position.z-flange_front.end.z,flange_rear.position.z-inner_rear.end.z]
	var min_flange:float=flange_gaps.min()
	ck(min_flange>=.0049,"Actual moving flange bore around inner post "+tag)
	min_value("flange_bore_side_clearance",min_flange)
	ck(absf(wing_l.end.y-outer_l.position.y)<.0001 and absf(wing_l.position.y-track_l.end.y)<.0001 and absf(wing_r.position.y-track_r.end.y)<.0001 and overlap(wing_l,track_l).x>.011 and overlap(wing_r,track_r).x>.011,"Actual intended sleeve-to-flange and 11mm+ rail-bearing face contact "+tag)
	var side_gap:=minf(wing_l.position.x-guide_l.end.x,guide_r.position.x-wing_r.end.x)
	var crown_gap:=minf(crown_l.position.y-wing_l.end.y,crown_r.position.y-wing_r.end.y)
	ck(side_gap>=.0035 and crown_gap>=.0045,"Actual retained rail side/crown clearance >=3.5/4.5mm "+tag)
	ck(overlap(wing_l,crown_l).x>.005 and overlap(wing_r,crown_r).x>.005,"Actual overhead capturing crown overlaps both flange wing x ranges "+tag)
	min_value("rail_side_gap",side_gap);min_value("rail_crown_gap",crown_gap)
	var front:MeshInstance3D=f.parts["RailStopL"+str(Fixture.FRONT_STOP)]
	var back:MeshInstance3D=f.parts["RailStopL"+str(Fixture.REAR_STOP)]
	var front_b:=box_for(front);var back_b:=box_for(back)
	var stop_front:=wing_l.position.z-front_b.end.z;var stop_rear:=back_b.position.z-wing_l.end.z
	ck(stop_front>=-.000002 and stop_rear>=-.000002,"Real positive rail stops not penetrated at legal travel "+tag)
	if absf(f.rail_z-Fixture.Z_MIN)<.00002:ck(stop_front>=.00040 and stop_front<=.00050,"Actual <=0.5mm front stop legal gap "+tag);min_value("rail_front_stop_gap",stop_front)
	if absf(f.rail_z-Fixture.Z_MAX)<.00002:ck(stop_rear>=.00040 and stop_rear<=.00050,"Actual <=0.5mm rear stop legal gap "+tag);min_value("rail_rear_stop_gap",stop_rear)
	var slot_center_z:=outer_rear.get_center().z
	var lower:=lug.position.y-captive_bounds.position.y
	var upper:=captive_bounds.end.y-lug.end.y
	ck(lower>=-.000002 and upper>=-.000002 and lug.position.x>=captive_bounds.position.x+.0029 and lug.end.x<=captive_bounds.end.x-.0029,"Actual captive lug sits inside the real rear slot "+tag)
	ck(head.position.z>=outer_rear.end.z+.0109 and head.position.x<captive_bounds.position.x-.0059 and head.end.x>captive_bounds.end.x+.0059 and absf(lug.end.z-head.position.z)<.0001,"Actual wider retention head outside sleeve, welded to lug "+tag)
	if absf(f.height_top-Fixture.H_MIN)<.00002:ck(lower>=.00040 and lower<=.00050,"Actual <=0.5mm lower height stop legal gap "+tag);min_value("height_lower_stop_gap",lower)
	if absf(f.height_top-Fixture.H_MAX)<.00002:ck(upper>=.00040 and upper<=.00050,"Actual <=0.5mm upper height stop legal gap "+tag);min_value("height_upper_stop_gap",upper)
	ck(absf(lug.get_center().z-(f.rail_z+.058))<.0001 and absf(slot_center_z-(f.rail_z+.055))<.0001,"Actual lug follows inner/sleeve travel together "+tag)
	if f.unlocked=="height":
		var gap:=hpin.position.x-inner_r.end.x
		ck(gap>=.0019 and hpin.position.x<outer_r.position.x and hpin.end.x>outer_r.end.x,"Actual withdrawn height pin clears moving inner, retained in guide "+tag)
		min_value("withdrawn_height_gap",gap)
	else:ck(hpin.position.x<outer_l.position.x-.010 and hpin.end.x>outer_r.end.x+.010,"Actual height shaft penetrates all four bores "+tag)
	if f.unlocked=="rail":
		var gap:=rpin.position.y-detent.end.y
		ck(gap>=.0039 and rpin.position.y<railguide.position.y and rpin.end.y>railguide.end.y,"Actual withdrawn rail pin clears fixed plate, retained in moving guide "+tag)
		min_value("withdrawn_rail_gap",gap)
	else:ck(rpin.position.y<detent.position.y-.005 and rpin.end.y>railguide.end.y+.010,"Actual rail shaft passes plate and moving guide "+tag)
	pin_alignment()
	var rear_gap:=inner_l.position.y-rear.end.y
	ck(rear_gap>=.0095 and inner_l.position.y>beam.end.y+.025,"Actual lowest inner steel clears rear foot/central beam "+tag)
	min_value("inner_rear_foot_vertical_gap",rear_gap)
	# Exact rotated original pad and actual parked bumper triangle bounds.
	var gap_pad:=seat.position.z-Vector3(fixed_station.pad.end).z
	var gap_bumper:=seat.position.z-Vector3(fixed_station.bumper_union.end).z
	ck(gap_pad>=.0365 and gap_bumper>=.3145,"Actual Scott pad and 450mm bumper fore/aft clearance "+tag)
	min_value("rotated_pad_gap",gap_pad);min_value("parked_450_gap",gap_bumper)
	for name in boxes:
		var b:AABB=boxes[name]
		if str(name).begins_with("TrackStandoff") or str(name).begins_with("DetentStand"):
			var z_gap:float=rear.position.z-b.end.z
			ck(z_gap>=.0019 and absf(b.position.y-beam.end.y)<.0001,"Original rear foot untouched by fixed standoff, beam bearing "+str(name))
			min_value("fixed_standoff_rear_gap",z_gap)
		var d:=overlap(b,rear)
		if d.x>EPS and d.z>EPS:
			var y_gap:=b.position.y-rear.end.y
			ck(y_gap>=.0069,"Actual over-foot rail or moving component vertical clearance "+str(name))
			min_value("overfoot_vertical_gap",y_gap)
	ck(absf(boxes.SeatSaddleSideL.end.y-seat.position.y)<.0001 and absf(boxes.SeatSaddleSideR.end.y-seat.position.y)<.0001,"Real saddle frame supports original HallPad underside "+tag)
	collision_pairs(boxes)
	if not snapped_proxy:proxy_clearance_checks(tag)

func move_to(h:float,z:float)->bool:
	if not f.unlocked.is_empty():return false
	if absf(f.height_top-h)>.00001:
		if not f.unlock_axis("height") or not f.move_height(h) or not f.lock_axis("height"):return false
	if absf(f.rail_z-z)>.00001:
		if not f.unlock_axis("rail") or not f.move_rail(z) or not f.lock_axis("rail"):return false
	return true
func legal_detents_and_sweeps()->void:
	for j in 7:
		var z:=Fixture.Z_MIN+Fixture.Z_PITCH*float(j)
		for i in 11:
			var h:=Fixture.H_MIN+Fixture.H_PITCH*float(i)
			if not ck(move_to(h,z) and f.unlocked.is_empty(),"Both physical locks at valid detent"):return
			locked_count+=1
			clearance_checks("locked h%d z%d"%[i,j])
		stage("locked_rail_detent_%d"%j)
	# Every adjacent millimetre along one axis with the other still
	# truly pinned, not a simultaneous diagonal adjustment.
	for j in 7:
		var z:=Fixture.Z_MIN+Fixture.Z_PITCH*float(j)
		if not ck(move_to(Fixture.H_MIN,z) and f.unlock_axis("height"),"Begin 1mm height sweep with rail pinned"):return
		ck(not f.unlock_axis("rail") and not f.move_rail(z+.001),"Cannot unlock/move other axis during height travel")
		for i in 201:
			if not ck(f.move_height(Fixture.H_MIN+.001*float(i)) and f.unlocked=="height","Height stroke legal mm sample"):return
			height_sweep_count+=1
			clearance_checks("height mm%d z%d"%[i,j])
		if not ck(f.lock_axis("height"),"Physical height pin re-engages maximum detent"):return
		stage("height_1mm_sweep_rail_%d"%j)
	for i in 11:
		var h:=Fixture.H_MIN+Fixture.H_PITCH*float(i)
		if not ck(move_to(h,Fixture.Z_MIN) and f.unlock_axis("rail"),"Begin 1mm rail sweep with height pinned"):return
		ck(not f.unlock_axis("height") and not f.move_height(h+.001),"Cannot unlock/move other axis during rail travel")
		for j in 181:
			if not ck(f.move_rail(Fixture.Z_MIN+.001*float(j)) and f.unlocked=="rail","Rail stroke legal mm sample"):return
			rail_sweep_count+=1
			clearance_checks("rail mm%d h%d"%[j,i])
		if not ck(f.lock_axis("rail"),"Physical rail pin re-engages maximum detent"):return
		stage("rail_1mm_sweep_height_%d"%i)
	ck(locked_count==77 and height_sweep_count==1407 and rail_sweep_count==1991,"Exact 77 detents, 1407 height + 1991 rail 1mm samples")
	ck(pair_failures==0,"All actual conservative AABB forbidden part/structure pairs clear; only independently verified through-holes exempted")

func negative_stops()->void:
	var before:=failures
	var proxy_negative_before:=proxy_risk_failures
	ck(move_to(Fixture.H_MIN,Fixture.Z_MIN),"Reset physical negative fixture")
	ck(not f.move_height(.51) and not f.move_rail(.23) and not f.unlock_axis("invalid"),"No adjustment while both locks engaged")
	ck(f.unlock_axis("height") and not f.unlock_axis("rail") and not f.move_rail(.23),"Single-axis height lock state")
	ck(f.move_height(.505) and not f.lock_axis("height") and not f.move_height(NAN) and not f.move_height(Fixture.H_MIN-.001),"Height pin rejects non-detent and illegal travel")
	ck(f.move_height(Fixture.H_MIN),"Height lower legal endpoint")
	var old:Vector3=f.inner.position
	# Deliberately force the *scratch* mesh 1mm past the stop to show
	# actual metal collision independent of numerical bounds.
	f.inner.position.y=old.y-.001
	var lug:=box_for(f.parts.CaptiveLug)
	var slot_faces:PackedVector3Array=faces_for(f.parts.OuterRearSlot.mesh)
	var y:float=(lug.position.y+captive_bounds.position.y)*.5
	ck(lug.position.y<captive_bounds.position.y-.00040 and covered(slot_faces,Vector2(0,y),.005) and covered(slot_faces,Vector2(0,y),-.005),"Actual lower captive lug collides with real closed slot metal")
	if not snapped_proxy:
		var p_lug:=proxy_box(f.parts.CaptiveLug)
		var p_y:float=(p_lug.position.y+proxy_slot_bounds.position.y)*.5
		var pf:PackedVector3Array=f.parts.OuterRearSlot.mesh.get_faces()
		proxy_risk(p_lug.position.y<proxy_slot_bounds.position.y-.00040 and covered(pf,Vector2(0,p_y),.005) and covered(pf,Vector2(0,p_y),-.005),"actual corresponding lower snapped proxy positive-stop negative")
	f.inner.position=old
	ck(f.move_height(Fixture.H_MAX),"Height upper legal endpoint")
	old=f.inner.position;f.inner.position.y=old.y+.001
	lug=box_for(f.parts.CaptiveLug);y=(lug.end.y+captive_bounds.end.y)*.5
	ck(lug.end.y>captive_bounds.end.y+.00040 and covered(slot_faces,Vector2(0,y),.005) and covered(slot_faces,Vector2(0,y),-.005),"Actual upper captive lug collides with real closed slot metal")
	if not snapped_proxy:
		var p_lug:=proxy_box(f.parts.CaptiveLug)
		var p_y:float=(p_lug.end.y+proxy_slot_bounds.end.y)*.5
		var pf:PackedVector3Array=f.parts.OuterRearSlot.mesh.get_faces()
		proxy_risk(p_lug.end.y>proxy_slot_bounds.end.y+.00040 and covered(pf,Vector2(0,p_y),.005) and covered(pf,Vector2(0,p_y),-.005),"actual corresponding upper snapped proxy positive-stop negative")
	f.inner.position=old
	ck(f.lock_axis("height") and f.unlock_axis("rail") and not f.unlock_axis("height") and not f.move_height(.68),"Single-axis rail lock state")
	ck(f.move_rail(.225) and not f.lock_axis("rail") and not f.move_rail(NAN) and not f.move_rail(Fixture.Z_MAX+.001),"Rail pin rejects non-detent and illegal travel")
	ck(f.move_rail(Fixture.Z_MIN),"Rail front legal endpoint")
	var pos:Vector3=f.carriage.position
	f.carriage.position.z=pos.z-.001
	var front:MeshInstance3D=f.parts["RailStopL"+str(Fixture.FRONT_STOP)]
	var wing:=box_for(f.parts.FlangeWingL);var stop_box:=box_for(front)
	ck(penetrates(wing,stop_box) and overlap(wing,stop_box).z>=.00040,"Actual front flange stop blocks beyond legal travel")
	if not snapped_proxy:
		var p_wing:=proxy_box(f.parts.FlangeWingL);var p_stop:=proxy_box(front)
		proxy_risk(penetrates(p_wing,p_stop) and overlap(p_wing,p_stop).z>=.00040,"actual corresponding front snapped proxy positive-stop negative")
	f.carriage.position=pos
	ck(f.move_rail(Fixture.Z_MAX),"Rail rear legal endpoint")
	pos=f.carriage.position;f.carriage.position.z=pos.z+.001
	var rear:MeshInstance3D=f.parts["RailStopR"+str(Fixture.REAR_STOP)]
	wing=box_for(f.parts.FlangeWingR);stop_box=box_for(rear)
	ck(penetrates(wing,stop_box) and overlap(wing,stop_box).z>=.00040,"Actual rear flange stop blocks beyond legal travel")
	if not snapped_proxy:
		var p_wing:=proxy_box(f.parts.FlangeWingR);var p_stop:=proxy_box(rear)
		proxy_risk(penetrates(p_wing,p_stop) and overlap(p_wing,p_stop).z>=.00040,"actual corresponding rear snapped proxy positive-stop negative")
	f.carriage.position=pos
	ck(f.lock_axis("rail"),"Both pins re-engaged after positive-stop negative controls")
	print("SCOTT_M1_PHYSICAL_STOPS all_four_actual_pass=",failures==before)
	if not snapped_proxy:print("SCOTT_M1_PROXY_PHYSICAL_STOPS all_four_actual_negative_controls=",proxy_risk_failures==proxy_negative_before)

func run()->void:
	# The preloaded class name is used for static constants/new(); instance
	# methods of the Script resource must be called on a Script-typed object.
	var fixture_script:Script=load("res://tools/scott_mechanical_fixture_m1.gd") as Script
	if not is_instance_valid(fixture_script) or not fixture_script.can_instantiate():printerr("FAIL mechanical fixture script cannot instantiate");quit(1);return
	snapped_proxy=OS.get_cmdline_user_args().has("--snapped-proxy")
	print("SCOTT_M1_GEOMETRY_MODE ","engine_get_faces_snapped_diagnostic" if snapped_proxy else "rendered_surface_arrays_raw")
	stage("start")
	if not private_profile():printerr("Refusing nonprivate user-data root ",OS.get_user_data_dir());quit(2);return
	seed(42872)
	var app:=Startup.new()
	var folder:="user://scott_m1_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(folder,folder.path_join("unused.json"))
	root.add_child(app);await settle();await app.start_slot(0,"Скамья")
	var g=app.game
	if not ck(is_instance_valid(g) and g.session_ready and is_instance_valid(g.yard) and is_instance_valid(g.athlete),"Fresh actual Game fixture"):quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	stage("actual_game_ready")
	var before:=digest(g)
	var saved_before:Dictionary=app.store.read_slot(0)
	var stack_before:Array=g.scott_stack.duplicate()
	# Synthetic mesh-only 28kg stack with two actual 450mm discs.
	Scott.layout(g.yard.specialty.scott_discs,[10.])
	record_nodes(g.yard,old_meshes)
	f=Fixture.new()
	if not ck(f.build(g.yard),"Exact actual station16 original seat/post/pad/cradle found and isolated fixture constructed"):quit(1);return
	stage("isolated_fixture_built")
	collect_fixed_station(g)
	# Bumper union is a reporting AABB, not an actual solid spanning x.
	var union:AABB=fixed_station.bumper_union
	fixed_station.erase("bumper_union")
	var hash_before:=fixed_hashes()
	if not snapped_proxy:compare_proxy_meshes()
	stage("closed_meshes_begin");closed_meshes();stage("closed_meshes_end")
	stage("geometry_oracles_begin");geometry_oracles();stage("geometry_oracles_end")
	stage("negative_oracles_begin");negative_oracles();stage("negative_oracles_end")
	# Store separate reporting envelope; do not treat it as collision solid.
	fixed_station.bumper_union=union
	stage("full_detents_and_mm_sweeps_begin");legal_detents_and_sweeps();stage("full_detents_and_mm_sweeps_end")
	stage("physical_stop_negatives_begin");negative_stops();stage("physical_stop_negatives_end")
	preserve_original();stage("preserve_original_end")
	ck(fixed_hashes()==hash_before,"Actual non-seat fixed mesh arrays byte-identical")
	ck(digest(g)==before and app.store.read_slot(0)==saved_before and g.scott_stack==stack_before and not g.mounted,"No controller, progression, preferred stack, NPC or save change")
	var mm:Dictionary={}
	for name in minima:mm[name]=float(minima[name])*1000.
	print("SCOTT_M1_MINIMA_MM ",JSON.stringify(mm))
	if not snapped_proxy:
		var pm:Dictionary={}
		for name in proxy_clearance_minima:pm[name]=float(proxy_clearance_minima[name])*1000.
		print("SCOTT_M1_PROXY_MEASURED_SWEEP ",JSON.stringify(pm)," checks=",proxy_risk_checks," penetration_or_bore_failures=",proxy_risk_failures," strict_stop_not_certified=",proxy_strict_stop_failures)
	print("SCOTT_M1_COVERAGE detents=",locked_count," height_mm=",height_sweep_count," rail_mm=",rail_sweep_count," actual_pairs=",pair_checks," forbidden_overlaps=",pair_failures)
	print("SCOTT_M1_STATIC ",checks," checks, ",failures," failures. Isolated static only; no fit or safety rating.")
	app.queue_free();await settle()
	quit(0 if failures==0 else 1)
