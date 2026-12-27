extends SceneTree
## Isolated actual career/key/button route witness. High-ability saved QA
## profiles explicitly exercise all 34 controllers; never a progression claim.
## Gameplay tick digest includes 44 driver transforms and all visible scores.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const L=preload("res://station_layout.gd")
const B=preload("res://training_balance.gd")
const DT=1./60.
var cases:Array=[];var g;var app;var body;var rig:Skeleton3D;var want_d7:=false
var keys:Dictionary={};var hash:HashingContext;var gameplay_hash:HashingContext;var count:=0;var bad_frame:=-1;var bad_diag:Dictionary={};var max_origin:=0.;var max_basis:=0.;var max_leg:=0.;var phase:="idle"
var max_shoe_origin:=0.;var max_shoe_basis:=0.;var max_visual_ankle:=0.;var max_visual_step:=0.;var max_ankle_step:=0.;var prev_visual:Array[Vector3]=[];var shoe_bad:=0
func _initialize()->void:call_deferred("go")
func key(k:Key,on:bool)->void:
 if keys.get(k,false)==on:return
 keys[k]=on;var ev:=InputEventKey.new();ev.keycode=k;ev.physical_keycode=k;ev.pressed=on;Input.parse_input_event(ev);Input.flush_buffered_events()
func step(n:int=1)->void:
 for i in n:
  g._physics_process(DT);g._process(DT);body.finish_pose_frame();body.wait_tissue();rig.force_update_all_bone_transforms();count+=1
  var pose:Array=[]
  for b in 44:
   var t:Transform3D=rig.get_bone_global_pose(b);pose.append([t.origin.x,t.origin.y,t.origin.z,t.basis.x.x,t.basis.x.y,t.basis.x.z,t.basis.y.x,t.basis.y.y,t.basis.y.z,t.basis.z.x,t.basis.z.y,t.basis.z.z])
  var state:Array=[phase,count,g.mount_blend,g.height,g.reps,g.hold_time,g.best_hold,g.reached_top,g.failed,g.exercise,g.mounted,g.dismounting,g.total_training,g.local_pump,g.strength,g.endurance,g.growth,g.records,g.mastery_work_seconds,g.body_mass(),g.fatigue,g.grip_fatigue,g.power_fatigue,g.message,g.form,g.sway,g.transitioned,g.trick_phase,g.nutrition.kcal,pose]
  hash.update(JSON.stringify(state).to_utf8_buffer())
  gameplay_hash.update(JSON.stringify(state.slice(0,state.size()-1)).to_utf8_buffer())
  if want_d7:
   var cz=body.cz_d7_visual
   if not is_instance_valid(cz) or not cz.valid or not cz.shape_mesh.is_visible_in_tree() or cz.render_rig.get_bone_count()!=39 or cz.shape_mesh.get_blend_shape_count()!=71 or body.body.mesh!=null or cz.held_frames!=0:
    if bad_frame<0:bad_frame=count;bad_diag={"phase":phase,"mounted":g.mounted,"mount":g.mount_blend,"height":g.height,"message":g.message}
   else:
    max_origin=maxf(max_origin,cz.max_primary_origin_error);max_basis=maxf(max_basis,cz.max_target_basis_error);max_leg=maxf(max_leg,cz.max_leg_stretch)
    max_visual_ankle=maxf(max_visual_ankle,cz.max_visual_ankle_offset)
    var sr:Skeleton3D=body.shoes.get_node(body.shoes.skeleton) as Skeleton3D
    if sr==null or sr.get_bone_count()!=2 or body.shoes.skin.get_bind_count()!=2:shoe_bad+=1
    else:
     for side_i in 2:
      var actual:Transform3D=sr.global_transform*sr.get_bone_global_pose(side_i);var foot:Transform3D=cz.render_rig.global_transform*cz.render_rig.get_bone_global_pose(cz.source_id("Foot."+["L","R"][side_i]));var control:Transform3D=rig.global_transform*rig.get_bone_global_pose([7,13][side_i])
      max_shoe_origin=maxf(max_shoe_origin,actual.origin.distance_to(foot.origin));max_shoe_basis=maxf(max_shoe_basis,actual.basis.x.distance_to(control.basis.x));max_shoe_basis=maxf(max_shoe_basis,actual.basis.y.distance_to(control.basis.y));max_shoe_basis=maxf(max_shoe_basis,actual.basis.z.distance_to(control.basis.z))
    var now:Array[Vector3]=[]
    for joint_i in cz.render_rig.get_bone_count():
     var q:Vector3=(cz.render_rig.global_transform*cz.render_rig.get_bone_global_pose(joint_i)).origin
     if prev_visual.size()==39:
      var move:float=q.distance_to(prev_visual[joint_i]);max_visual_step=maxf(max_visual_step,move)
      if cz.render_rig.get_bone_name(joint_i).begins_with("Foot."):max_ankle_step=maxf(max_ankle_step,move)
     now.append(q)
    prev_visual=now
func run_case(cm:int,kg:int,ex:int)->void:
 seed(42872);count=0;bad_frame=-1;bad_diag={};max_origin=0.;max_basis=0.;max_leg=0.;phase="idle";max_shoe_origin=0.;max_shoe_basis=0.;max_visual_ankle=0.;max_visual_step=0.;max_ankle_step=0.;shoe_bad=0;prev_visual.clear();hash=HashingContext.new();hash.start(HashingContext.HASH_SHA256);gameplay_hash=HashingContext.new();gameplay_hash.start(HashingContext.HASH_SHA256)
 var folder:="user://all_route_%d_%d_%d_%d"%[cm,kg,ex,Time.get_ticks_usec()];app=Start.instantiate();app.store=Slots.new(folder,folder+"/unused.json")
 var growth:Array=[];growth.resize(6);growth.fill((kg-50.)/50.);var groups:Array=[];groups.resize(16);groups.fill((kg-50.)/50.);var mastery:Array=[];mastery.resize(34);mastery.fill(5400.0)
 var fixture:={"nickname":"D7 routes QA","height_cm":cm,"growth":growth,"physique":{"fat":12.,"tone":2,"groups":groups},"version":11,"yard_population":1,"strength":[240,240,240,240,240,240],"endurance":[180,180,180,180,180,180],"explosive_power":180.,"grip_strength":450.,"grip_endurance":240.,"mastery_work_seconds":mastery}
 if app.store.write_slot(0,fixture)!=OK:cases.append({"ex":ex,"error":"save write"});app.free();return
 root.add_child(app);await process_frame;await app.start_slot(0);g=app.game
 if not is_instance_valid(g) or not g.session_ready:cases.append({"ex":ex,"error":"career start"});app.queue_free();await process_frame;return
 g.set_process(false);g.set_physics_process(false);body=g.athlete.anatomical_model;rig=body.rig
 var floor:=ex==1 or ex in B.FLOOR_STATICS;var point:=Vector3.ZERO;var sid:=-1
 if floor:point=L.FLOOR_POINTS[1]
 else:
  var family:=L.family(ex)
  for n in L.TYPES.size():
   if L.TYPES[n]==family and n not in g.all_occupied_stations() and not g.npc_crowd.meet_lane_reserved(n):sid=n;break
  if sid>=0:point=L.center(sid)+Vector3(0,0,1.05)
 var err:=""
 if (floor and not g.floor_training_safe(point)) or (not floor and sid<0):err="station unavailable"
 if err.is_empty():
  g.walk_pos=point;g.athlete.position=point;step(5);phase="mount"
  var mount_key:=KEY_F if floor else KEY_E;key(mount_key,true);step();key(mount_key,false);step(111)
  if not g.mounted:err="real mount failed: "+g.message
 if err.is_empty() and g.exercise!=ex:
  g.refresh_hud();var button:Button=g.exercise_buttons[ex]
  if ex in B.FRONT_VARIANTS and g.front_select.visible and not g.front_select.disabled:
   var ix:int=B.FRONT_VARIANTS.find(ex)+1;g.front_select.select(ix);g.front_select.item_selected.emit(ix);phase="select";step(36)
  elif ex in B.MUSCLE_UPS and g.muscle_up_select.visible and not g.muscle_up_select.disabled:
   var ix:int=B.MUSCLE_UPS.find(ex)+1;g.muscle_up_select.select(ix);g.muscle_up_select.item_selected.emit(ix);phase="select";step(36)
  elif not button.visible or button.disabled:err="real selection disabled"
  else:button.pressed.emit();phase="select";step(36)
 if err.is_empty() and g.exercise!=ex:err="real selection failed"
 if err.is_empty():
  phase="settle";var wait:=0
  while not g.athlete.switch_source.is_empty() and wait<120:step();wait+=1
  if not g.athlete.switch_source.is_empty():err="selection unsettled"
 var best_reps:=0;var best_hold:=0.;var refused:=false;var reason:="";var walk:=false;var saved:=false;var before_mass:float=g.body_mass()
 if err.is_empty():
  phase="effort";key(KEY_SPACE,true);step()
  if ex in [5,22,32]:
   key(KEY_SPACE,false)
   for q in 360:
    step()
    if g.height<=.00001 and g.dip_lowered:break
   key(KEY_SPACE,true)
  for q in 900:
   var shift:=false
   if not bool(keys.get(KEY_SHIFT,false)):
    if ex in [7,8]:shift=(g.trick_phase==0 and g.trick_power>=.72) or (g.trick_phase==1 and g.trick_time/g.trick_duration()>=.82)
    elif ex in B.STATICS:shift=g.height>=.98 and g.form<=.945 and g.control_cooldown<=0.
    elif B.has_transfer(ex) and not g.transitioned:shift=g.transfer_blocker(true).is_empty()
    elif g.sway>=.34 and g.control_cooldown<=0.:shift=true
   key(KEY_SHIFT,shift)
   if ex not in B.STATICS and ex not in [7,8,9] and g.reached_top:key(KEY_SPACE,false)
   step();best_reps=maxi(best_reps,g.reps);best_hold=maxf(best_hold,g.best_hold)
   if best_reps>=1 or best_hold>=2.:break
   if g.failed or g.death_time>0. or g.slip_time>0. or not g.mounted:break
  refused=g.failed or g.death_time>0. or g.slip_time>0. or not g.mounted;reason=g.message
  phase="dismount";key(KEY_SHIFT,false);key(KEY_E,true);step();key(KEY_E,false);key(KEY_SPACE,false);step(240)
  walk=not g.mounted and not g.dismounting and g.death_time<=0. and g.slip_time<=0.
 key(KEY_E,false);key(KEY_F,false);key(KEY_SPACE,false);key(KEY_SHIFT,false)
 var saved_doc:Dictionary=app.store.read_slot(0);saved=not saved_doc.is_empty() and int(saved_doc.get("height_cm",0))==cm and saved_doc.get("records",{}).size()==g.records.size() and saved_doc.get("growth",[]).size()==g.growth.size()
 if saved:
  for n in g.growth.size():saved=saved and absf(float(saved_doc.growth[n])-float(g.growth[n]))<.00000001
  for k in g.records:saved=saved and saved_doc.records.has(k) and absf(float(saved_doc.records.get(k,-INF))-float(g.records[k]))<.00000001
 var row:={"cm":cm,"kg":kg,"ex":ex,"frames":count,"digest":hash.finish().hex_encode(),"gameplay_digest":gameplay_hash.finish().hex_encode(),"achieved":best_reps>=1 or best_hold>=2.,"reps":best_reps,"hold":best_hold,"walk":walk,"refused":refused,"reason":reason,"error":err,"bad_d7_frame":bad_frame,"bad_d7_diag":bad_diag,"max_origin":max_origin,"max_basis":max_basis,"max_leg":max_leg,"max_shoe_origin":max_shoe_origin,"max_shoe_basis":max_shoe_basis,"shoe_bad":shoe_bad,"max_visual_ankle":max_visual_ankle,"max_visual_step":max_visual_step,"max_ankle_step":max_ankle_step,"save_valid":saved,"before_mass":before_mass,"after_mass":g.body_mass()}
 cases.append(row);print("ALL_REAL_ROUTE ",JSON.stringify(row));await g.leave_to_menu();await process_frame;app.queue_free();await process_frame;await process_frame
func go()->void:
 var args:=OS.get_cmdline_user_args()
 if args.size()<3 or not OS.get_user_data_dir().contains("dvor-legacy-ring-qa"):push_error("isolated route test args required");quit(2);return
 want_d7=true # ordinary game startup, no candidate flag or old renderer
 var exs:Array=range(34)
 if args.size()>3 and not args[3].begins_with("--"):exs=[];for token in args[3].split(","):exs.append(int(token))
 for ex in exs:await run_case(int(args[1]),int(args[2]),ex)
 var f:=FileAccess.open(args[0],FileAccess.WRITE);f.store_string(JSON.stringify({"d7":want_d7,"rows":cases}));f.close();print("ALL_REAL_DONE ",cases.size());quit(0)
