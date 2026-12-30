extends SceneTree
# Active D7 vertex and indexed triangle comparisons; no retired head.
const Athlete=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const Faces=preload("res://npc_faces.gd")
const Face=preload("res://athlete_modules/d7_face_variants.gd")
const Groom=preload("res://athlete_modules/d7_cc0_groom.gd")
var checks:=0
var bad:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
 checks+=1
 if not ok:bad+=1;push_error(msg)
func head_bvh(points:PackedVector3Array,ix:PackedInt32Array)->TriangleMesh:
 var tri:=PackedVector3Array()
 for i in range(0,ix.size(),3):
  if minf(points[ix[i]].y,minf(points[ix[i+1]].y,points[ix[i+2]].y))<1.455:continue
  for k in 3:tri.append(points[ix[i+k]])
 var mesh:=TriangleMesh.new()
 ck(mesh.create_from_faces(tri),"Actual face triangle BVH")
 return mesh
func probe(mesh:TriangleMesh,m:MeshInstance3D,label:String)->void:
 if not is_instance_valid(m) or not m.visible:return
 ck(m.mesh!=null and m.material_override is StandardMaterial3D,label+" actual textured mesh")
 var inside:=0;var total:=0;var worst:=0.
 for s in m.mesh.get_surface_count():
  var a:Array=m.mesh.surface_get_arrays(s);var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
  var samples:=vertices.duplicate()
  for i in range(0,ix.size(),3):samples.append((vertices[ix[i]]+vertices[ix[i+1]]+vertices[ix[i+2]])/3.)
  for p in samples:
   var ray:=Vector3(p.x,0,p.z+.012).normalized()
   if ray.length_squared()<.9:continue
   total+=1
   var hit:=mesh.intersect_segment(p+ray*.21,p)
   if hit.is_empty():continue
   var depth:=Vector3(hit.position).distance_to(p)
   worst=maxf(worst,depth)
   if depth>.003:inside+=1
 print("RESIDENT_GROOM ",label," points=",total," penetration>3mm=",inside," worst_mm=",worst*1000.)
 ck(inside==0,label+" no groom sample >3mm inside face")
func go()->void:
 var a:=Athlete.new();root.add_child(a)
 var b=a.anatomical_model;var cz=b.cz_d7_visual
 var source:ArrayMesh=D7.skin(b).mesh;var src:Array=source.surface_get_arrays(0);var src_shapes:Array=source.surface_get_blend_shape_arrays(0)
 var indices:PackedInt32Array=src[Mesh.ARRAY_INDEX];var all_vertices:PackedVector3Array=src[Mesh.ARRAY_VERTEX]
 var seen:Dictionary={};var min_ratio:=1.;var max_delta:=0.;var build_usec:=0
 var min_changed:=999999;var max_changed:=0
 for fixture in [[167,[.0,.0,.0,.0,.0,.0],26.],[195,[1.6,1.6,1.6,1.6,1.6,1.6],9.]]:
  a.set_height_cm(fixture[0]);var growth:Array=fixture[1]
  b.set_physique({"fat":fixture[2],"tone":2},growth);a.walk(0.,0.,growth);b.finish_pose_frame();b.wait_tissue()
  b.set_face_identity(-1)
  var neutral:=D7.vertices(b);var posed:=D7.vertices(b,true)
  for id in 30:
   var begin:=Time.get_ticks_usec()
   b.set_face_identity(id)
   if id==0 and build_usec==0:build_usec=Time.get_ticks_usec()-begin
   var mesh:ArrayMesh=D7.skin(b).mesh
   ck(mesh==Face.cached_resident and mesh.get_blend_shape_count()==79,"Exactly one shared resident visual palette")
   ck(b.rig.get_bone_count()==44 and cz.render_rig.get_bone_count()==39,"Native driver and render rig unchanged")
   if id==0:
    var arr:Array=mesh.surface_get_arrays(0);var shapes:Array=mesh.surface_get_blend_shape_arrays(0)
    for k in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_INDEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:ck(arr[k]==src[k],"Source vertex, index, UV, bind arrays unchanged")
    for k in 71:ck(shapes[k][Mesh.ARRAY_VERTEX]==src_shapes[k][Mesh.ARRAY_VERTEX],"Source 71 body morph vertices unchanged")
   var points:=D7.vertices(b);var pose:=D7.vertices(b,true);var changed:=0;var outside:=0;var flipped:=0;var delta:=0.;var ratio:=1.
   var coefficients:=Face.resident_weights(Faces.profile(id))
   var expected:=neutral.duplicate()
   for k in coefficients.size():
    if coefficients[k]<=0.:continue
    for v in expected.size():expected[v]+=Face.resident_delta(all_vertices[v],k)*coefficients[k]
   var max_error:=0.
   for v in points.size():
    var dist:=neutral[v].distance_to(points[v])
    max_error=maxf(max_error,expected[v].distance_to(points[v]));delta=maxf(delta,dist)
    if dist>1e-6:changed+=1
    if all_vertices[v].y<1.55 or all_vertices[v].y>1.647:
     if points[v]!=neutral[v] or pose[v]!=posed[v]:outside+=1
   for k in range(0,indices.size(),3):
    var x:=indices[k];var y:=indices[k+1];var z:=indices[k+2]
    if points[x]==neutral[x] and points[y]==neutral[y] and points[z]==neutral[z]:continue
    var u:Vector3=(neutral[y]-neutral[x]).cross(neutral[z]-neutral[x]);var v:Vector3=(points[y]-points[x]).cross(points[z]-points[x])
    if u.length_squared()<1e-14 or v.length_squared()<1e-14:continue
    ratio=minf(ratio,v.length()/u.length())
    if u.dot(v)<=0.:flipped+=1
   min_ratio=minf(min_ratio,ratio);max_delta=maxf(max_delta,delta);min_changed=mini(min_changed,changed);max_changed=maxi(max_changed,changed)
   ck(changed>40 and delta>.001 and delta<.02 and outside==0 and flipped==0 and ratio>.30,"Resident "+str(id)+" isolated real head shape")
   ck(max_error<.00001,"Resident coefficients reproduce actual source morph data")
   if fixture[0]==167:
    seen[hash(points)]=true
   var face:=head_bvh(points,indices)
   # Existing bald slot plus each fitted CC0 hair and active beard across
   # the actual demographics. No reauthoring of scalp/hair attachment.
   b.set_hairstyle(0)
   ck(not cz.hair_nodes[0].visible and not cz.hair_nodes[1].visible,"Actual bald variant")
   for style in [11,12,13,14,15]:
    b.set_hairstyle(style)
    probe(face,cz.addon_hair,"hair"+str(id)+"/"+str(style))
   probe(face,cz.addon_beard,"beard"+str(id))
   probe(face,cz.addon_moustache,"moustache"+str(id))
   var head:int=cz.source_id("Head")
   var expected_head:Transform3D=cz.targets[head]*cz.render_rest[head].affine_inverse()*cz.face_turn
   for groom:MeshInstance3D in [cz.addon_hair,cz.addon_beard,cz.addon_moustache]:
    if is_instance_valid(groom) and groom.visible:ck(cz.transform_delta(groom.transform,expected_head)<.00001,"Actual head transform")
   print("RESIDENT_FACE id=",id," stature=",fixture[0]," moved=",changed," max_mm=",delta*1000.," flipped=",flipped," min_area=",ratio," outside=",outside)
   b.set_face_identity(-1)
   ck(D7.skin(b).mesh==source and D7.vertices(b)==neutral,"Exact player default restoration")
 ck(seen.size()==30,"Thirty distinct actual resident geometry buffers")
 print("RESIDENT_FIT_END unique=",seen.size()," changed_range=",min_changed,"..",max_changed," max_mm=",max_delta*1000.," min_area=",min_ratio," initial_build_ms=",build_usec/1000.," checks=",checks," errors=",bad)
 a.queue_free();await process_frame;quit(0 if bad==0 else 1)
