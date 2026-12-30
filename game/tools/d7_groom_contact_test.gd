extends SceneTree
# Fit guard on actual imported source head triangles, not a fictional scalp.
const Athlete=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures:=0
func _initialize()->void:call_deferred("go")
func go()->void:
 var a:=Athlete.new();root.add_child(a)
 var b=a.anatomical_model;var skin:MeshInstance3D=D7.skin(b)
 var base:Array=skin.mesh.surface_get_arrays(0);var v:PackedVector3Array=base[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=base[Mesh.ARRAY_INDEX]
 var triangles:=PackedVector3Array()
 for i in range(0,ids.size(),3):
  if minf(v[ids[i]].y,minf(v[ids[i+1]].y,v[ids[i+2]].y))<1.53:continue
  for k in 3:triangles.append(v[ids[i+k]])
 var surface:=TriangleMesh.new()
 if not surface.create_from_faces(triangles):push_error("Real head triangle BVH failed");quit(2);return
 var scalp:=(Vector3(0,1.67,-.013))
 var src:ArrayMesh=b.cz_d7_visual.groom_source
 for style in [3,9,10]:
  b.set_hairstyle(style)
  var groom:MeshInstance3D=b.cz_d7_visual.hair_nodes[0];var total:=0;var new_in:=0;var worst:=0.;var old_in:=0
  for s in src.get_surface_count():
   var original:PackedVector3Array=src.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
   var now:PackedVector3Array=groom.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
   for i in range(now.size()):
    if original[i].distance_to(now[i])<.001:continue
    total+=1
    var u:Vector3=(original[i]-scalp).normalized();var t:Vector3=(now[i]-scalp).normalized()
    var old:=surface.intersect_segment(original[i]+u*.18,original[i]);var hit:=surface.intersect_segment(now[i]+t*.18,now[i])
    var op:=0. if old.is_empty() else Vector3(old.position).distance_to(original[i])
    var np:=0. if hit.is_empty() else Vector3(hit.position).distance_to(now[i])
    if op>.003:old_in+=1
    if np>.003 and op<=.003:new_in+=1
    worst=maxf(worst,np-op)
  print("GROOM_FIT style=",style," edited_sample=",total," old_inside=",old_in," new_inside=",new_in," worst_extra_mm=",worst*1000.)
  if new_in>0 or worst>.003:failures+=1;push_error("New groom penetration")
 # Check head face variants preserve triangle orientation and all eye/brow geometry.
 var neutral:=D7.vertices(b)
 for style in range(1,8):
  b.set_player_look(style,0)
  var neo:=D7.vertices(b);var minimum:=1.;var flipped:=0;var changed:=0
  for i in range(0,ids.size(),3):
   var x:=ids[i];var y:=ids[i+1];var z:=ids[i+2]
   if neo[x]==neutral[x] and neo[y]==neutral[y] and neo[z]==neutral[z]:continue
   var n:Vector3=(neutral[y]-neutral[x]).cross(neutral[z]-neutral[x]);var m:Vector3=(neo[y]-neo[x]).cross(neo[z]-neo[x])
   if n.length_squared()<1e-14 or m.length_squared()<1e-14:continue
   var ratio:=m.length()/n.length();minimum=minf(minimum,ratio);changed+=1
   if n.dot(m)<=0:flipped+=1
  print("FACE_FIT style=",style," changed_triangles=",changed," flipped=",flipped," min_area_ratio=",minimum)
  if flipped>0 or minimum<.3:failures+=1;push_error("Face variant triangle inversion")
 print("GROOM_FIT_END failures=",failures)
 a.queue_free();await process_frame;quit(0 if failures==0 else 1)
