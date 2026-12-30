extends SceneTree
# Actual licensed fitted mesh resources: vertex + triangle centroid probes
# against the same indexed D7 head mesh, all 4 face choices.
const Athlete=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var bad:=0
var checks:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
 checks+=1
 if not ok:bad+=1;push_error(msg)
func head_bvh(b)->TriangleMesh:
 var p:=D7.vertices(b);var indices:PackedInt32Array=D7.skin(b).mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
 var tri:=PackedVector3Array()
 for i in range(0,indices.size(),3):
  if minf(p[indices[i]].y,minf(p[indices[i+1]].y,p[indices[i+2]].y))<1.455:continue
  for k in 3:tri.append(p[indices[i+k]])
 var mesh:=TriangleMesh.new();ck(mesh.create_from_faces(tri),"Actual face triangle BVH")
 return mesh
func probe(mesh:TriangleMesh,m:MeshInstance3D,label:String)->void:
 ck(is_instance_valid(m) and m.visible and m.mesh!=null and m.material_override is StandardMaterial3D,"Actual textured 3D groom "+label)
 if not is_instance_valid(m) or m.mesh==null:return
 var center:=Vector3(0,0,-.012)
 var worst:=0.;var inside:=0;var total:=0
 for s in m.mesh.get_surface_count():
  var a:Array=m.mesh.surface_get_arrays(s);var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
  var samples:=vertices.duplicate()
  for i in range(0,ix.size(),3):samples.append((vertices[ix[i]]+vertices[ix[i+1]]+vertices[ix[i+2]])/3.)
  for p in samples:
   var ray:=Vector3(p.x,0,p.z-center.z).normalized()
   if ray.length_squared()<.9:continue
   total+=1
   var hit:=mesh.intersect_segment(p+ray*.21,p)
   if hit.is_empty():continue
   var depth:=Vector3(hit.position).distance_to(p)
   worst=maxf(worst,depth)
   if depth>.003:inside+=1
 var bounds:=m.mesh.get_aabb()
 print("CC0_FIT ",label," points=",total," inside>3mm=",inside," worst_mm=",worst*1000.," aabb=",bounds)
 ck(inside==0,label+" no groom sample >3mm inside face")
 if label.begins_with("moustache"):
  ck(bounds.position.y>=1.588 and bounds.end.y<=1.601 and bounds.position.z>.085,"Actual 3D moustache below nostril and above lip")
func go()->void:
 var a:=Athlete.new();root.add_child(a)
 var b=a.anatomical_model;var cz=b.cz_d7_visual
 a.set_height_cm(190);var growth:Array=[1.6,1.6,1.6,1.6,1.6,1.6];b.set_physique({"fat":9.},growth);a.walk(0.,0.,growth);b.finish_pose_frame();b.wait_tissue()
 var scene:=head_bvh(b)
 for style in [11,12,13,14,15]:
  b.set_hairstyle(style);probe(scene,cz.addon_hair,"hair"+str(style))
  var head:int=cz.source_id("Head")
  var expected:Transform3D=cz.targets[head]*cz.render_rest[head].affine_inverse()*cz.face_turn
  ck(cz.transform_delta(cz.addon_hair.transform,expected)<.00001,"Groom follows actual head control")
 for face in 8:
  b.set_player_look(face,4)
  scene=head_bvh(b)
  if face>=4:
   for hair in [11,12,13,14,15]:
    b.set_hairstyle(hair);probe(scene,cz.addon_hair,"hair"+str(hair)+"/face"+str(face))
  probe(scene,cz.addon_moustache,"moustache-face"+str(face))
  probe(scene,cz.addon_beard,"beard-face"+str(face))
 print("CC0_FIT_END checks=",checks," errors=",bad)
 a.queue_free();await process_frame;quit(0 if bad==0 else 1)
