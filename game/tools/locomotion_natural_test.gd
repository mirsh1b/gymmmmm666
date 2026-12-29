extends SceneTree
# Slow travel and pivot, with production D7 and actual shoe mesh bind points.
const Athlete=preload("res://athlete.gd")
const DT:=1./60.
func _initialize():call_deferred("run")
func run():
 var failed:=0
 for profile in [[167,0.,0.35],[180,0.8,0.60],[195,1.6,0.50]]:
  var a:=Athlete.new();root.add_child(a)
  var g:Array=[];g.resize(6);g.fill(profile[1]);a.set_height_cm(profile[0]);a.walk(0.,0.,g)
  var m=a.anatomical_model;var cz=m.cz_d7_visual
  if not cz.valid:quit(1);return
  var contact_frames:=0;var expected_frames:=0;var no_contact:=0;var max_slip:=0.;var floor_pen:=0.;var max_driver_err:=0.;var max_stop_snap:=0.;var max_pivot_snap:=0.;var prev:Array[Vector3]=[];var prev_pivot:=false;var was_planted:Array[bool]=[false,false]
  for i in 420:
   var speed:float=profile[2] if i<220 else 0.
   a.position+=Vector3.FORWARD*speed*DT
   if i>=280 and i<340:a.rotation.y+=PI/2./60.
   a.walk(DT,speed,g);m.finish_pose_frame();m.wait_tissue();m.rig.force_update_all_bone_transforms()
   var sr:Skeleton3D=cz.shoe_rig
   sr.force_update_all_bone_transforms()
   var pivot:bool=a.turn_motion.active
   var points:Array[Vector3]=[]
   var count:=0
   for n in 2:
    var control:int=[7,13][n];var t:Transform3D=sr.global_transform*sr.get_bone_global_pose(n);var foot:Transform3D=cz.render_rig.global_transform*cz.render_rig.get_bone_global_pose(cz.source_id("Foot."+["L","R"][n]))
    max_driver_err=maxf(max_driver_err,t.origin.distance_to(foot.origin))
    var ankle:Vector3=a.last_pose.ankles[n];var h:float=(m.rest_a[7].y+m.rest_a[13].y)*.5
    var patch:Vector3=a.to_global(ankle-a.shoe_roll_offset(float(a.last_pose.pitch[n]),float(a.last_pose.gait.get("foot_yaws",[0.,0.])[n]),h))
    points.append(patch)
    if i>=60 and i<210:
     if a.gait_was_support[n]:expected_frames+=1
     if a.planted[n]:
      contact_frames+=1;count+=1
      if was_planted[n] and prev.size()==2:max_slip=maxf(max_slip,Vector2(patch.x-prev[n].x,patch.z-prev[n].z).length())
    if i>=220 and i<280 and prev.size()==2:max_stop_snap=maxf(max_stop_snap,patch.distance_to(prev[n]))
    if (pivot or prev_pivot) and prev.size()==2:max_pivot_snap=maxf(max_pivot_snap,patch.distance_to(prev[n]))
    for pt in cz.shoe_neutral_points[control]:floor_pen=maxf(floor_pen,-(t*pt).y)
    was_planted[n]=a.planted[n]
   if i>=60 and i<210 and count==0:no_contact+=1
   prev=points;prev_pivot=pivot
  print("LOCOMOTION ",profile," contact=",contact_frames," expected=",expected_frames," no_contact=",no_contact," max_slip_mm=",max_slip*1000.," floor_mm=",floor_pen*1000.," shoe_err_mm=",max_driver_err*1000.," stop_step_mm=",max_stop_snap*1000.," pivot_step_mm=",max_pivot_snap*1000.)
  if OS.get_environment("NATURAL_STRICT")=="1" and (contact_frames!=expected_frames or no_contact!=0 or max_slip>.008 or floor_pen>.015 or max_driver_err>.004 or max_pivot_snap>.065):failed+=1
  a.queue_free();await process_frame
 print("LOCOMOTION failures=",failed);quit(failed)
