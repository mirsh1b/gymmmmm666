extends SceneTree
## Actual D7 source and pose: mixed source elbow vertices, author source
## skin weights and live render rig. No controller-only proxy.
const Actor=preload("res://athlete.gd")
const Profile=preload("res://anatomical_physique.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func elbow_radius(m,side:String)->Vector2:
 var cz=m.cz_d7_visual;var mesh:MeshInstance3D=D7.skin(m);var a:Array=mesh.mesh.surface_get_arrays(0);var ids:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS];var bn:=D7.bind_names(m);var posed:=D7.vertices(m,true);var neutral:=D7.vertices(m,false);var upper:int=cz.source_id("UpperArm."+side);var fore:int=cz.source_id("Forearm."+side);var hand:int=cz.source_id("Hand."+side)
 var pivot:Vector3=cz.targets[fore].origin;var axis:Vector3=pivot.direction_to(cz.targets[hand].origin);var rest_pivot:Vector3=cz.render_rest[fore].origin;var rest_dir:Vector3=cz.render_rest[upper].origin.direction_to(rest_pivot);var spans:=Vector2.ZERO;var n:=0;var stride:int=ids.size()/neutral.size()
 for i in neutral.size():
  var first:=0.;var second:=0.
  for j in stride:
   var k:=i*stride+j;var name:String=bn[ids[k]]
   if name=="UpperArm."+side:first+=w[k]
   elif name=="Forearm."+side:second+=w[k]
  if minf(first,second)<.37 or first+second<.999:continue
  var q:Vector3=posed[i]-pivot;var rest:Vector3=cz.face_turn*neutral[i]-rest_pivot;spans+=Vector2(q.slide(axis).length(),rest.slide(rest_dir).length());n+=1
 if n<12:failures+=1;push_error("Insufficient actual mixed source elbow vertices: "+str(n))
 return spans/maxf(n,1)
func _run()->void:
 for cm:int in [167,195]:
  var a:=Actor.new();root.add_child(a);var m=a.anatomical_model;var g:Array=[1.6,1.6,1.6,1.6,1.6,1.6]
  a.set_height_cm(cm);m.set_physique(Profile.clean({"fat":14.,"tone":3},g),g);a.walk(0.,0.,g)
  for phase:float in [0.,.22,.63,1.,.18,0.]:
   for i in 12:a.pose(0,phase,0.,1.,15.,g,0,false,1.,1./60.,0,1.08)
   for side in ["L","R"]:
    var ring:=elbow_radius(m,side);var limit:=.64 if phase<=.22 else .43
    if ring.x<limit*ring.y or not ring.is_finite():failures+=1;push_error("D7 elbow collapse: %s %s %s %s"%[cm,phase,side,ring])
    print("actual D7 height=",cm," phase=",phase," side=",side," radius posed/rest mm=",ring*1000.)
  a.free()
 print("D7 elbow surface errors=",failures);quit(0 if failures==0 else 1)
