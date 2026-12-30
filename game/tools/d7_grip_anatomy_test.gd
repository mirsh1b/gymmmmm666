extends SceneTree
## Contact / anatomy test on actual skinned D7 across stature, growth, fat
## and both verified pullup grips plus both hands on the parallel station. Underhand is
## intentionally not claimed as repaired: its existing pose is unchanged.
const Athlete=preload("res://athlete.gd")
const D=preload("res://tools/d7_render_contract.gd")
const DIGITS=["Thumb","Index","Middle","Ring","Little"]
func _initialize():call_deferred("go")
func dist(p:Vector3,ex:int)->float:return (Vector2(p.y-2.65,p.z).length()-.034) if ex==0 else (Vector2(absf(p.x)-.35,p.y-1.20).length()-.035)
func go():
 var args:=OS.get_cmdline_user_args()
 if args.size()!=2 or args[1] not in ["before","after"]:quit(2);return
 var rows:Array=[];var failures:=0;var a:=Athlete.new();root.add_child(a);var m=a.anatomical_model
 for profile in [[167,0.,9.],[167,1.6,28.],[178,.6,14.],[190,1.6,9.],[195,1.6,28.]]:
  a.set_height_cm(profile[0]);var growth:Array=[];growth.resize(6);growth.fill(profile[1]);var groups:Array=[];groups.resize(16);groups.fill(profile[1]);m.set_physique({"fat":profile[2],"tone":2,"groups":groups},growth)
  for mode in [[0,0],[0,1],[0,2],[5,0]]:
   var ex:int=mode[0];var grip:int=mode[1]
   a.walk(0.,0.,growth);m.finish_pose_frame();m.wait_tissue()
   var owner:=D.owners(m);var rr:Skeleton3D=m.cz_d7_visual.render_rig;var rows_before:=int(m.cz_d7_visual.held_frames)
   for phase in [0.,.50,1.]:
    for _i in 12:a.pose(ex,phase,0.,1.,80.,growth,grip,false,1.,1./60.,ex,1.65);m.finish_pose_frame();m.wait_tissue()
    var vertices:=D.vertices(m,true);var sides:Array=[]
    for s in 2:
     var label:String=["L","R"][s];var wrist:=rr.get_bone_global_pose(rr.find_bone("Hand."+label));var elbow:=rr.get_bone_global_pose(rr.find_bone("Forearm."+label));var driver_wrist:Transform3D=m.rig.get_bone_global_pose([4,10][s]);var fixed:Vector3=(m.cz_d7_visual.face_turn*wrist).origin
     var wrist_gap:float=fixed.distance_to(driver_wrist.origin)*1000.;var wrist_angle:float=rad_to_deg((wrist.origin-elbow.origin).normalized().angle_to(wrist.basis.y.normalized()))
     var bones:Array=[];var min_gap:=INF;var palm_gap:=INF;var deep:=0;var palm_deep:=0;var n:=0
     for digit in DIGITS:
      var base:=rr.get_bone_global_pose(rr.find_bone(digit+"_01."+label));var tip:=rr.get_bone_global_pose(rr.find_bone(digit+"_02."+label))
      var hinge:float=rad_to_deg(base.basis.y.normalized().angle_to(tip.basis.y.normalized()))
      bones.append([digit,base.origin.distance_to(tip.origin)*1000.,wrist.origin.distance_to(base.origin)*1000.,hinge])
     for i in vertices.size():
      var name:String=owner[i];if not name.ends_with("."+label):continue
      var palm:=name.begins_with("Hand.")
      if not (palm or name.begins_with("Thumb") or name.begins_with("Index") or name.begins_with("Middle") or name.begins_with("Ring") or name.begins_with("Little")):continue
      var p:Vector3=m.to_global(vertices[i]);var gap:float=dist(p,ex)*1000.;min_gap=minf(min_gap,gap);n+=1
      if gap < -3.:deep+=1
      if palm:
       palm_gap=minf(palm_gap,gap)
       if gap < -3.:palm_deep+=1
     if n<1000 or wrist_gap>1. or m.cz_d7_visual.held_frames!=rows_before:failures+=1
     # After threshold applies only to actual fixed-bar grips this patch fits.
     if args[1]=="after" and ((ex==0 and grip in [0,1]) or ex==5) and (deep!=0 or min_gap< -3. or palm_gap< -2. or palm_gap>4. or wrist_angle>60.):failures+=1
     sides.append({"wrist_origin_mm":wrist_gap,"wrist_angle_deg":wrist_angle,"fingers":bones,"skin_min_mm":min_gap,"palm_min_mm":palm_gap,"deep":deep,"palm_deep":palm_deep,"samples":n})
    rows.append({"profile":profile,"mode":mode,"phase":phase,"sides":sides,"held":m.cz_d7_visual.held_frames});print("GRIP_ANATOMY ",JSON.stringify(rows[-1]))
 var f:=FileAccess.open(args[0],FileAccess.WRITE);f.store_string(JSON.stringify({"rows":rows,"failures":failures}));f.close();quit(1 if failures else 0)
