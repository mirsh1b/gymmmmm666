extends SceneTree
## Actual input/GUI, visible D7 geometry and a synthetic save; no retired
## mesh or abstract elbow distance is used as a clearance substitute.
const Scene=preload("res://main.tscn")
const Saves=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var trunk:=PackedInt32Array()
var head:=PackedInt32Array()
var arms:Array[Vector2i]=[]
var previous:=PackedVector3Array()
var prior_wrists:Array[Quaternion]=[]
var shoes:Array=[]
var checks:=0
var failures:=0
var g:Node
var trace:HashingContext
var compare_only:=false
func _initialize():call_deferred("run")
func ck(ok:bool,why:String):
 checks+=1
 if not ok:failures+=1;if failures<=18:printerr("FAIL ",why)
func key(k:Key,on:bool):
 var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on
 Input.parse_input_event(e);Input.flush_buffered_events()
func topology(body):
 shoes=[[],[]]
 var footwear:MeshInstance3D=body.shoes
 for s in footwear.mesh.get_surface_count():
  var a:Array=footwear.mesh.surface_get_arrays(s);var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=a[Mesh.ARRAY_BONES]
  for i in vertices.size():
   var side:int=ids[i*4];shoes[side].append(footwear.skin.get_bind_pose(side)*vertices[i])
 if not trunk.is_empty():return
 var owners:=D7.owners(body);var arr:Array=D7.skin(body).mesh.surface_get_arrays(0);var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX];var seen:Dictionary={}
 for i in range(0,idx.size(),3):
  var torso:=true;var cranium:=true;var forearm:=true
  for j in 3:
   var owner:String=owners[idx[i+j]]
   torso=torso and owner in ["Pelvis","Spine","Chest"]
   cranium=cranium and (owner.begins_with("Head") or owner.begins_with("Neck"))
   forearm=forearm and (owner.begins_with("Forearm.") or owner.begins_with("Hand."))
  if torso:trunk.append_array(idx.slice(i,i+3))
  if cranium:head.append_array(idx.slice(i,i+3))
  if forearm:
   for j in 3:
    var a:int=idx[i+j];var b:int=idx[i+(j+1)%3];var edge:=Vector2i(mini(a,b),maxi(a,b))
    if not seen.has(edge):seen[edge]=true;arms.append(edge)
 ck(trunk.size()>600 and head.size()>120 and arms.size()>240,"real head, torso and forearm/hand topology")
 print("D7 TOPOLOGY torso/head triangles ",trunk.size()/3,"/",head.size()/3," arm edges=",arms.size())
func intersections(v:PackedVector3Array,ids:PackedInt32Array)->int:
 var faces:=PackedVector3Array();faces.resize(ids.size())
 for i in ids.size():faces[i]=v[ids[i]]
 var t:=TriangleMesh.new();t.create_from_faces(faces);var hits:=0
 for edge in arms:
  if not t.intersect_segment(v[edge.x],v[edge.y]).is_empty() or not t.intersect_segment(v[edge.y],v[edge.x]).is_empty():hits+=1
 return hits
func frame(dt:float,region:String,mesh:bool)->Dictionary:
 g._physics_process(dt);g._process(dt);var body=g.athlete.anatomical_model
 body.finish_pose_frame();body.wait_tissue();var cz=body.cz_d7_visual;var rig:Skeleton3D=cz.render_rig
 ck(cz.consecutive_held==0 and rig.get_bone_count()==39 and cz.shape_mesh.is_visible_in_tree() and body.body.mesh==null,"genuine uninterrupted D7 frame "+region)
 var q:={"trunk":0,"head":0,"jump":0.,"bone":"","hand_turn":0.,"ik":maxf(body.last_target_errors[0],body.last_target_errors[1])*g.athlete.stature_scale,"sole":INF}
 var now:=PackedVector3Array()
 for n in rig.get_bone_count():
  var p:Vector3=(rig.global_transform*rig.get_bone_global_pose(n)).origin;now.append(p)
  if previous.size()==39 and previous[n].distance_to(p)>q.jump:q.jump=previous[n].distance_to(p);q.bone=rig.get_bone_name(n)
 previous=now
 var wrists:Array[Quaternion]=[]
 for side in 2:
  var hand_idx:int=cz.source_id("Hand."+["L","R"][side])
  var hand_rot:Quaternion=(rig.global_transform.basis*rig.get_bone_global_pose(hand_idx).basis).orthonormalized().get_rotation_quaternion()
  if prior_wrists.size()==2:q.hand_turn=maxf(q.hand_turn,prior_wrists[side].angle_to(hand_rot))
  wrists.append(hand_rot)
 prior_wrists=wrists
 var footwear:MeshInstance3D=body.shoes;var feet:Skeleton3D=footwear.get_node(footwear.skeleton)
 for side in 2:
  var sh:Transform3D=feet.global_transform*feet.get_bone_global_pose(side)
  var matching:Vector3=(rig.global_transform*rig.get_bone_global_pose(cz.source_id("Foot."+["L","R"][side]))).origin
  ck(sh.origin.distance_to(matching)<.000003,"shoe remains on corresponding D7 foot")
  for point:Vector3 in shoes[side]:q.sole=minf(q.sole,(sh*point).y)
 if mesh:
  var v:=D7.vertices(body,true);q.trunk=intersections(v,trunk);q.head=intersections(v,head)
 trace.update(JSON.stringify([region,g.mounted,g.dismounting,g.station_id,g.mount_blend,g.exercise,g.height,g.mass,g.growth,g.records,g.total_training,g.fatigue,g.economy.snapshot(),g.mastery_work_seconds,g.message]).to_utf8_buffer())
 return q
func record(dt:float,n:int,region:String,mesh:bool,settled:bool=false)->Dictionary:
 var r:={"frames":n,"trunk":0,"head":0,"first_jump":0.,"max_jump":0.,"max_bone":"","max_hand_turn":0.,"sole":INF,"end_ik":-1.,"last_trunk":0,"last_head":0}
 for i in n:
  var q:=frame(dt,region,mesh)
  r.trunk+=q.trunk;r.head+=q.head;r.last_trunk=q.trunk;r.last_head=q.head;r.end_ik=q.ik;r.sole=minf(r.sole,q.sole)
  if i==0:r.first_jump=q.jump
  if q.jump>r.max_jump:r.max_jump=q.jump;r.max_bone=q.bone
  r.max_hand_turn=maxf(r.max_hand_turn,q.hand_turn)
 if mesh and not compare_only:
  ck(r.trunk==0,"forearm/hand cannot cross actual torso surface "+region)
  ck(r.head==0,"forearm/hand cannot cross actual head or neck surface "+region)
  ck(r.first_jump<4.2*dt and r.max_jump<13.*dt,"continuous visible skeleton through "+region+" "+str(r))
  ck(r.max_hand_turn<30.*dt,"actual rendered wrist rotation cannot flip through "+region+" "+str(r))
 if settled:ck(r.end_ik<.003 and g.athlete.switch_source.is_empty(),"settled grip, exact to three mm")
 print("ROUTE ",region," ",JSON.stringify(r));return r
func choose(dest:int):
 g.refresh_hud();var button:Button=g.exercise_buttons[dest]
 ck(button.is_visible_in_tree() and not button.disabled,"real available selection "+str(dest));button.pressed.emit()
 ck(g.exercise==dest,"accepted actual choice")
func trial(hz:int,cm:int,kg:int):
 seed(88350);previous=PackedVector3Array();prior_wrists.clear();trace=HashingContext.new();trace.start(HashingContext.HASH_SHA256)
 var dt:=1./float(hz);var app:=Scene.instantiate();var path:="user://gym2r4_%d_%d_%d_%d"%[hz,cm,kg,Time.get_ticks_usec()]
 var growth:Array=[];growth.resize(6);growth.fill((kg-50.)/50.);var groups:Array=[];groups.resize(16);groups.fill((kg-50.)/50.)
 var doc:={"version":11,"nickname":"Gym Selection QA","meet_career_key":"career:g2r4","height_cm":cm,"growth":growth,"physique":{"fat":12.,"tone":2,"groups":groups},"yard_population":1,"strength":[240,240,240,240,240,240],"endurance":[180,180,180,180,180,180]}
 app.store=Saves.new(path,path+"/legacy.json");ck(app.store.write_slot(0,doc)==OK,"synthetic slot")
 root.add_child(app);await process_frame;await app.start_slot(0);g=app.game
 ck(is_instance_valid(g) and g.session_ready,"real startup/slot");if not is_instance_valid(g):app.queue_free();return
 g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
 var sid:=Stations.TYPES.find(24);g.athlete.bench_entry_style=0 if kg==130 else 1
 g.walk_pos=Stations.center(sid)+Vector3.BACK*1.05;g.athlete.position=g.walk_pos
 topology(g.athlete.anatomical_model);print("TRIAL ",hz," ",cm," ",kg)
 record(dt,4,"walk",false);var records:Dictionary=g.records.duplicate(true);var work:float=g.total_training
 key(KEY_E,true);record(dt,1,"mount_start",false);key(KEY_E,false);record(dt,ceili(1.05/dt),"mount",false)
 ck(g.mounted and g.exercise==24 and g.station_id==sid,"real E mounts original dumbbell station")
 choose(25);record(dt,ceili(.4/dt),"bench_to_row_unchanged",false,true)
 for dest:int in [27,25,26,27,26,25]:
  var src:int=g.exercise;choose(dest);var overhead:=src==27 or dest==27
  var r:=record(dt,ceili(.4/dt),str(src)+"_to_"+str(dest),overhead,true)
  ck(g.athlete.hand_equipment.visible and g.athlete.hand_equipment.active_ex==dest,"equipment belongs to actual settled selection")
  ck(g.station_id==sid and not g.active,"same inactive reservation")
 # Reverse three ways, including a third selection during a reverse:
 # physically presented frames must not restart at an old target.
 choose(27);record(dt,ceili(.12/dt),"rapid_up",true)
 choose(25);record(dt,ceili(.09/dt),"rapid_reverse",true)
 choose(26);record(dt,ceili(.4/dt),"rapid_redirect",true,true)
 choose(27);record(dt,ceili(.16/dt),"rapid_left_up",true)
 choose(26);record(dt,ceili(.4/dt),"rapid_left_return",true,true)
 key(KEY_E,true);record(dt,1,"release_start",false);key(KEY_E,false);record(dt,ceili(.75/dt),"release",false)
 ck(not g.mounted and not g.dismounting and g.station_id==-1 and g.records==records and g.total_training==work,"no passive work/rewards after release")
 ck(g.save_game(),"real saved slot");var stored:Dictionary=app.store.read_slot(0);stored.erase("saved_at")
 print("TRACE ",hz," ",cm," ",kg," controller=",trace.finish().hex_encode()," save=",JSON.stringify(stored).sha256_text())
 await g.leave_to_menu();await process_frame;app.queue_free();await process_frame
# Never create a standing-dumbbell witness in a personal career. Accept dedicated CI
# roots or the actual generated private project_audit profile only.
func isolated_profile()->bool:
 var env_name:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
 var env_root:=OS.get_environment(env_name)
 if env_root.is_empty():return false
 var root_dir:=env_root.replace("\\","/").simplify_path().trim_suffix("/")
 var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
 if not root_dir.is_absolute_path() or not folder.begins_with(root_dir+"/"):return false
 for part in root_dir.split("/",false):
  if part=="dvor-bench-qa" or part.begins_with("dvor-bench-qa."):return true
 var audit_name:=folder.get_file()
 var audit_pattern:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
 var project_root:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
 return (audit_pattern.search(audit_name)!=null
  and root_dir.get_file()=="data"
  and root_dir.get_base_dir().get_file().begins_with("dvor-audit-project-")
  and project_root==root_dir.get_base_dir().path_join("project")
  and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
  and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==audit_name)
func run():
 if not isolated_profile():printerr("Dedicated dvor-bench-qa or project_audit private profile required");quit(2);return
 var args:=OS.get_cmdline_user_args();compare_only=args.has("--compare-only")
 var rates:Array=[int(args[0])] if args.size()>0 and args[0].is_valid_int() else [30,60,120]
 var bodies:Array=[[195,130]] if args.has("--large") else ([[167,50]] if args.has("--small") else [[167,50],[195,130]])
 for hz:int in rates:
  for body:Array in bodies:await trial(hz,body[0],body[1])
 print("STANDING DB SUMMARY ",checks," checks; failures=",failures);quit(1 if failures>0 else 0)
