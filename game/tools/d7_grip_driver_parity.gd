extends SceneTree
## Deterministic production Athlete/BodyModel routes, all 34 exercises;
## same exact script and pinned engine on both independent source trees.
const Athlete=preload("res://athlete.gd")
const B=preload("res://training_balance.gd")
func _initialize():call_deferred("go")
func append_rig(hash:HashingContext,r:Skeleton3D):
 r.force_update_all_bone_transforms();var a:Array=[]
 for b in r.get_bone_count():a.append(r.get_bone_global_pose(b))
 hash.update(var_to_bytes(a))
func go():
 var args:=OS.get_cmdline_user_args()
 if args.size()!=1:quit(2);return
 var rows:Array=[];var failures:=0
 for profile in [[167,0.,9.],[178,.6,14.],[195,1.3,26.]]:
  seed(23129);var a:=Athlete.new();root.add_child(a);var m=a.anatomical_model
  a.set_height_cm(profile[0]);var growth:Array=[];growth.resize(6);growth.fill(profile[1]);var groups:Array=[];groups.resize(16);groups.fill(profile[1]);m.set_physique({"fat":profile[2],"tone":2,"groups":groups},growth)
  for ex in B.EXERCISE_COUNT:
   var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);var v:=HashingContext.new();v.start(HashingContext.HASH_SHA256)
   var held_before:int=m.cz_d7_visual.held_frames
   a.walk(0.,0.,growth);m.finish_pose_frame();m.wait_tissue()
   var actual:int=0 if ex in [7,8,9] else ex;var kg:float=80. if ex in [0,5,6,22] else (15. if ex in [1,2] else (18. if ex==23 else (8. if ex in [24,25,26,27] else (7.5 if ex==29 else 0.))))
   for frame in 61:
    var t:=float(frame)/60.;var phase:=.5-.5*cos(t*TAU) if ex not in B.STATICS else smoothstep(0.,.5,t)
    if ex in [7,8]:phase*=.4
    elif ex==9:phase=0.
    a.pose(actual,phase,.15*sin(t*TAU),.94,kg,growth,0,false,1.,1./60.,ex);m.finish_pose_frame();m.wait_tissue()
    append_rig(h,m.rig);append_rig(v,m.cz_d7_visual.render_rig)
    if not m.cz_d7_visual.valid or not m.cz_d7_visual.shape_mesh.is_visible_in_tree() or m.cz_d7_visual.held_frames!=held_before:failures+=1
   var row:={"profile":profile,"ex":ex,"frames":61,"driver":h.finish().hex_encode(),"visual":v.finish().hex_encode(),"guard_holds":m.cz_d7_visual.held_frames-held_before};rows.append(row);print("GRIP_PARITY ",JSON.stringify(row))
  a.queue_free();await process_frame
 var file:=FileAccess.open(args[0],FileAccess.WRITE);file.store_string(JSON.stringify({"rows":rows,"failures":failures}));file.close();quit(1 if failures else 0)
