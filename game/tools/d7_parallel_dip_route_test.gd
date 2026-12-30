extends SceneTree
## Dedicated presentation envelope. 'walk' can be entered directly for
## NPC/remote actors; never pop out of a held grip or re-grip after real E.
const Athlete=preload("res://athlete.gd")
func _initialize():call_deferred("go")
func rotation_at(a)->Quaternion:
 var m=a.anatomical_model;m.finish_pose_frame();m.wait_tissue();var cz=m.cz_d7_visual;var rr:Skeleton3D=cz.render_rig
 var id:=rr.find_bone("Hand.L");var ref:Transform3D=cz.primary(id,4);var current:Transform3D=cz.face_turn*rr.get_bone_global_pose(id)
 return (current.basis.orthonormalized()*ref.basis.orthonormalized().transposed()).get_rotation_quaternion()
func go():
 var args:=OS.get_cmdline_user_args()
 if args.size()!=2:quit(2);return
 var rows:Array=[];var failures:=0
 for cm in [167,178,195]:
  for mode in ["held_walk","partial_walk","released_walk","slip","partial_slip","ring_dip"]:
   var a=Athlete.new();root.add_child(a);a.set_height_cm(cm);var g=[.65,.65,.65,.65,.65,.65]
   a.walk(0.,0.,g);rotation_at(a)
   var start:float=.60 if mode in ["partial_walk","partial_slip"] else 1.;var real_ex:int=29 if mode=="ring_dip" else 5
   for k in 18:a.pose(real_ex,.45,0.,1.,20.,g,0,false,start,1./60.,real_ex);rotation_at(a)
   if mode=="released_walk":
    for k in 31:a.pose(5,.45,0.,1.,20.,g,0,false,1.-k/30.,1./60.,5);rotation_at(a)
   var old:=rotation_at(a);var begin:=rad_to_deg(old.angle_to(Quaternion.IDENTITY));var lim:=0.;var peak:=0.;var end:=0.
   for i in 45:
    if mode in ["slip","partial_slip"]:a.slip_pose(float(i)/44.,g)
    elif mode=="ring_dip":a.pose(29,.5-.5*cos(float(i)/44.*TAU),0.,1.,7.5,g,0,false,1.,1./60.,29)
    else:a.walk(1./60.,.8,g)
    var now:=rotation_at(a);var step:=rad_to_deg(old.angle_to(now));lim=maxf(lim,step);old=now
    end=rad_to_deg(now.angle_to(Quaternion.IDENTITY));peak=maxf(peak,end)
   var row:={"cm":cm,"route":mode,"initial_deg":begin,"end_deg":end,"max_step_deg":lim,"peak_deg":peak,"held":a.anatomical_model.cz_d7_visual.held_frames};rows.append(row)
   var ok:bool=row.held==0 and end<.15
   if args[1]=="after":
    if mode=="held_walk":ok=ok and begin>70. and lim<18.
    elif mode=="partial_walk":ok=ok and begin>25. and lim<12.
    elif mode=="slip":ok=ok and begin>70. and lim<18.
    elif mode=="partial_slip":ok=ok and begin>25. and peak<=begin+.15 and lim<12.
    else:ok=ok and begin<.15 and peak<.15
   if not ok:failures+=1
   a.queue_free();await process_frame
 var f:=FileAccess.open(args[0],FileAccess.WRITE);f.store_string(JSON.stringify({"rows":rows,"failures":failures}));f.close();print("DIP_ROUTES ",rows.size()," failures ",failures);quit(1 if failures else 0)
