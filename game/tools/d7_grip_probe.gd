extends SceneTree
const Athlete=preload("res://athlete.gd")
const D=preload("res://tools/d7_render_contract.gd")
func _initialize():call_deferred("go")
func go():
 var a=Athlete.new();root.add_child(a)
 var m=a.anatomical_model
 var rows:Array=[]
 for profile in [[167,0.,9.],[178,.6,14.],[195,1.3,26.]]:
  a.set_height_cm(profile[0]);var growth:Array=[];growth.resize(6);growth.fill(profile[1]);var groups:Array=[];groups.resize(16);groups.fill(profile[1]);m.set_physique({"fat":profile[2],"tone":2,"groups":groups},growth)
  a.walk(0.,0.,growth);m.finish_pose_frame();m.wait_tissue()
  if not m.cz_d7_visual.valid:push_error("D7 unavailable");quit(2);return
  var owners:=D.owners(m)
  for ex in [0,5]:
   for weight in [0.,80.]:
    a.walk(0.,0.,growth)
    for phase in [0.,.20,.40,.60,.80,1.,.80,.60,.40,.20,0.]:
     for _i in 8:a.pose(ex,phase,0.,1.,weight,growth,0,false,1.,1./60.,ex,1.65);m.finish_pose_frame();m.wait_tissue()
     var vertices:=D.vertices(m,true);var sides:Array=[]
     for s in 2:
      var min_dist:=INF;var palm_min:=INF;var depths:=0;var palm_depths:=0;var label:String=["L","R"][s];var n:=0
      for i in vertices.size():
       if not owners[i].ends_with("."+label):continue
       if not (owners[i].begins_with("Hand.") or owners[i].begins_with("Finger") or owners[i].begins_with("Thumb") or owners[i].begins_with("Index") or owners[i].begins_with("Middle") or owners[i].begins_with("Ring") or owners[i].begins_with("Pinky") or owners[i].begins_with("Little")):continue
       var p:Vector3=m.to_global(vertices[i]);var dist:float=Vector2(p.y-2.65,p.z).length() if ex==0 else Vector2(absf(p.x)-.35,p.y-1.20).length()
       min_dist=minf(min_dist,dist);n+=1
       var r:float=.034 if ex==0 else .035
       if dist<r-.003:depths+=1
       if owners[i].begins_with("Hand."):
        palm_min=minf(palm_min,dist)
        if dist<r-.003:palm_depths+=1
      sides.append([min_dist,palm_min,depths,palm_depths,n])
     var row:=[profile,ex,weight,phase,sides,m.cz_d7_visual.held_frames];rows.append(row);print("GRIP_PROBE ",JSON.stringify(row))
 var file:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE);file.store_string(JSON.stringify(rows));file.close();quit(0)
