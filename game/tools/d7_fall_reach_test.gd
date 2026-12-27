extends SceneTree
## Actual production fall/getup solver paired against exact frozen D7.
## Includes full 44 driver digest, actual D7 shoe floor, and sampled real
## skin vertices in the problematic getup transition. No gameplay writes.
const A=preload("res://athlete.gd")
const P=preload("res://anatomical_physique.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var rows:Array=[]
var failures:=0
var checks:=0
func ck(ok:bool,message:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(message)
func _initialize()->void:call_deferred("go")
func shoe_floor(b)->Array:
 var m:MeshInstance3D=b.shoes;var r:Skeleton3D=m.get_node(m.skeleton) as Skeleton3D;var result:Array=[INF,INF]
 for surf in m.mesh.get_surface_count():
  var x:Array=m.mesh.surface_get_arrays(surf);var v:PackedVector3Array=x[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=x[Mesh.ARRAY_BONES]
  var trs:Array[Transform3D]=[]
  for n in 2:trs.append(m.global_transform*r.get_bone_global_pose(n)*m.skin.get_bind_pose(n))
  for i in v.size():var n:int=ids[i*4];result[n]=minf(result[n],(trs[n]*v[i]).y)
 return result
func go()->void:

 for cm in [167,178,195]:
  for kg in [50,100,130]:
   for heavy in [false,true]:
    var a:=A.new();root.add_child(a);a.set_height_cm(cm);var g:Array=[];g.resize(6);g.fill((kg-50.)/50.);var b=a.anatomical_model;b.set_physique(P.clean({},g),g);a.walk(0.,0.,g)
    if heavy:a.pose(0,.70,0.,1.,0.,g)
    var cz=b.cz_d7_visual;var violations:Array=[];var max_delta:=0.;var prev:Array[Vector3]=[];var ticks:=0;var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);var shoe_floors:Array=[];var skin_samples:Array=[];var max_ankle:=0.;var max_shoe:=0.;var owners:=D7.owners(b)
    for phase in ["fall","getup"]:
     for n in range(45):
      var p:float=float(n)/44.
      if phase=="fall":a.physical_fall_pose(p,g,1./60.,Vector3(.12,0,1.) if not heavy else Vector3(.80,0,.60),heavy)
      else:a.physical_getup_pose(p,g)
      b.finish_pose_frame();b.wait_tissue();ticks+=1
      if cz.consecutive_held>0:violations.append([phase,n,cz.last_reject_reason])
      ck(cz.consecutive_held==0 and cz.shape_mesh.is_visible_in_tree() and b.body.mesh==null,"Actual sole-default D7 fall frame must not retain a stale pose %d/%d/%s/%s/%d"%[cm,kg,heavy,phase,n])
      var mechanical:Array=[phase,n,a.motion_mode,a.physical_fall_progress,a.last_pose]
      for j in 44:mechanical.append(b.rig.get_bone_pose(j))
      hash.update(JSON.stringify(mechanical).to_utf8_buffer())
      shoe_floors.append(shoe_floor(b));max_ankle=maxf(max_ankle,cz.max_visual_ankle_offset)
      for side in 2:
       var sh:Vector3=(cz.shoe_rig.global_transform*cz.shoe_rig.get_bone_global_pose(side)).origin;var fo:Vector3=(cz.render_rig.global_transform*cz.render_rig.get_bone_global_pose(cz.source_id("Foot."+["L","R"][side]))).origin;max_shoe=maxf(max_shoe,sh.distance_to(fo))
      var now:Array[Vector3]=[]
      for j in 39:
       var pos:Vector3=(cz.render_rig.global_transform*cz.render_rig.get_bone_global_pose(j)).origin
       if prev.size()==39:max_delta=maxf(max_delta,pos.distance_to(prev[j]))
       now.append(pos)
      prev=now
      if phase=="getup" and n<=5 and heavy and cm==195:
       var v:=D7.vertices(b,true);var min_y:=INF;var lower_min:=INF;var lower_bad:=0
       for i in v.size():
        var y:float=(b.global_transform*v[i]).y;min_y=minf(min_y,y)
        if owners[i].begins_with("Thigh") or owners[i].begins_with("Shin") or owners[i].begins_with("Foot"):
         lower_min=minf(lower_min,y);lower_bad+=int(y<-.002)
       skin_samples.append([n,min_y,lower_min,lower_bad])
       ck(lower_bad==0 and lower_min>=-.002,"Actual lower skin above support during tall heavy get-up")
    var row:={"cm":cm,"kg":kg,"heavy":heavy,"frames":ticks,"held":cz.held_frames,"violations":violations,"max_step_mm":max_delta*1000.,"max_visual_ankle_mm":max_ankle*1000.,"max_shoe_alignment_mm":max_shoe*1000.,"shoe_floors":shoe_floors,"skin_samples":skin_samples,"driver_digest":hash.finish().hex_encode(),"visible":cz.shape_mesh.is_visible_in_tree() and b.body.mesh==null};rows.append(row);ck(cz.held_frames==0 and max_shoe<.000002 and max_ankle<=.020,"Full fall/get-up exact visual shoe fit and bounded horizontal reach %d/%d/%s"%[cm,kg,heavy]);print("D7_FALL_PAIR ",cm,"/",kg," heavy=",heavy," held=",cz.held_frames," offset=",max_ankle*1000.);a.queue_free();await process_frame
 print("D7_FALL_REACH checks=",checks," failures=",failures," routes=",rows.size());quit(1 if failures>0 or rows.size()!=18 else 0)
