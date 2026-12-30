extends SceneTree
## Active-skinned D7: five exercise phases, empty to +80kg, intermediate
## statures, both hands. Never infer contact from controller points alone.
const Athlete=preload("res://athlete.gd")
const D=preload("res://tools/d7_render_contract.gd")
func _initialize():call_deferred("go")
func go():
 var args:=OS.get_cmdline_user_args()
 if args.size()!=2 or args[1] not in ["before","after"]:quit(2);return
 var a=Athlete.new();root.add_child(a);var m=a.anatomical_model
 var rows:Array=[];var failures:=0
 for cm in [167,170,174,178,182,186,190,195]:
  for setup in [[0.,9.,0.],[.65,14.,20.],[1.6,28.,80.]]:
   var growth:Array=[];growth.resize(6);growth.fill(setup[0]);var groups:Array=[];groups.resize(16);groups.fill(setup[0])
   a.set_height_cm(cm);m.set_physique({"fat":setup[1],"groups":groups,"tone":2},growth)
   a.walk(0.,0.,growth);m.finish_pose_frame();m.wait_tissue()
   var rr:Skeleton3D=m.cz_d7_visual.render_rig;var owners:=D.owners(m);var ids:Array=[[],[]]
   for i in owners.size():
    var name:=owners[i]
    if name.get_slice(".",0).get_slice("_",0) in ["Hand","Thumb","Index","Middle","Ring","Little"]:ids[0 if name.ends_with(".L") else 1].append(i)
   var start:int=m.cz_d7_visual.held_frames
   for ph in [0.,.25,.5,.75,1.]:
    for k in 6:a.pose(5,ph,0.,1.,setup[2],growth,0,false,1.,1./60.,5,1.65);m.finish_pose_frame();m.wait_tissue()
    var v:=D.vertices(m,true)
    for side in 2:
     var label:String=["L","R"][side];var wid:=rr.find_bone("Hand."+label);var eid:=rr.find_bone("Forearm."+label)
     var hand:Transform3D=m.cz_d7_visual.face_turn*rr.get_bone_global_pose(wid)
     var elbow:Transform3D=m.cz_d7_visual.face_turn*rr.get_bone_global_pose(eid)
     var base_hand:Transform3D=m.rig.get_bone_global_pose([4,10][side]);var base_elbow:Transform3D=m.rig.get_bone_global_pose([3,9][side])
     var wrist_gap:float=hand.origin.distance_to(base_hand.origin)*1000.;var elbow_gap:float=elbow.origin.distance_to(base_elbow.origin)*1000.
     var bend:=rad_to_deg((hand.origin-elbow.origin).normalized().angle_to(hand.basis.y.normalized()))
     var min_d:=INF;var palm:=INF;var deep:=0;var palm_r:=Vector2.ZERO;var skins:=0;var thumb:=INF;var opposition:float=-INF;var index_gap:=INF;var ring_gap:=INF
     for i in ids[side]:
      var world:Vector3=m.to_global(v[i]);var radial:=Vector2(absf(world.x)-.35,world.y-1.20);var d:float=(radial.length()-.035)*1000.
      min_d=minf(min_d,d);skins+=1
      if d < -3.:deep+=1
      if owners[i].begins_with("Hand.") and d<palm:palm=d;palm_r=radial*1000.
      if owners[i].begins_with("Thumb"):thumb=minf(thumb,d)
      if owners[i].begins_with("Thumb_02."):opposition=maxf(opposition, -radial.x*1000.)
      if owners[i].begins_with("Index"):index_gap=minf(index_gap,d)
      if owners[i].begins_with("Ring"):ring_gap=minf(ring_gap,d)
     var bad:bool=skins<1500 or wrist_gap>.001 or elbow_gap>.001 or m.cz_d7_visual.held_frames!=start
     if args[1]=="after":bad=bad or deep!=0 or palm < -2.0 or palm>4.0 or palm_r.y<20. or bend>60. or thumb >6. or opposition<8. or index_gap>6. or ring_gap>4.
     else:bad=bad or deep==0 or palm >-10.
     if bad:failures+=1
     rows.append({"cm":cm,"growth":setup[0],"fat":setup[1],"kg":setup[2],"phase":ph,"side":label,"samples":skins,"min_mm":min_d,"palm_mm":palm,"palm_rise_mm":palm_r.y,"thumb_mm":thumb,"opposed_thumb_inner_mm":opposition,"index_mm":index_gap,"ring_mm":ring_gap,"deep":deep,"angle":bend,"wrist_mm":wrist_gap,"elbow_mm":elbow_gap,"held":m.cz_d7_visual.held_frames-start,"passed":not bad})
 var f:=FileAccess.open(args[0],FileAccess.WRITE);f.store_string(JSON.stringify({"rows":rows,"failures":failures}));f.close()
 print("PARALLEL_SUPPORT rows=",rows.size()," failures=",failures);quit(1 if failures>0 else 0)
