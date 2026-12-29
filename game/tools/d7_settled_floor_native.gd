extends SceneTree
## Isolated actual career/key/button route witness. High-ability saved QA
## profiles explicitly exercise all 34 controllers; never a progression claim.
## Gameplay tick digest includes 44 driver transforms and all visible scores.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const L=preload("res://station_layout.gd")
const B=preload("res://training_balance.gd")
const DT=1./60.
const D=preload("res://tools/d7_render_contract.gd")
const Surf=preload("res://athlete_modules/visual_mat_support.gd")
var native:=OS.get_environment("FLOOR_NATIVE")=="1";var native_side:=OS.get_environment("FLOOR_SIDE");var native_out:=OS.get_environment("FLOOR_OUT");var captures:Array=[];var proof_bad:=0;var held_capture:=false
var local_owners:Array[String]=[];var hand_ids:Array[int]=[];var rails:Array=[];var contact_rows:Array=[];var current_ex:int=-1
const District=preload("res://district_map.gd")
var internal_hash:HashingContext;var hash_only:=OS.get_environment("RIG_HASH_ONLY")=="1";var shifted_frames:=0;var min_shifted_shoe_gap:=INF;var max_lift:=0.;var max_lift_step:=0.;var previous_lift:=0.
var leg_ids:Array[int]=[];var sample_ids:Array[int]=[];var sample_is_hand:Dictionary={}
var mesh:MeshInstance3D;var rendered:Skeleton3D;var base:PackedVector3Array;var rest:PackedVector3Array;var ids:PackedInt32Array;var weights:PackedFloat32Array;var stride:int;var morphs:Array;var last_morph:Array[float]=[];var sparse:Dictionary={};var by_vertex:Dictionary={};var bind_ids:Array[int]=[];var bind_poses:Array[Transform3D]=[];var max_oracle_error:=0.
func init_fast_skin():
 mesh=D.skin(body);rendered=body.cz_d7_visual.render_rig
 internal_hash=HashingContext.new();internal_hash.start(HashingContext.HASH_SHA256);shifted_frames=0;min_shifted_shoe_gap=INF;max_lift=0.;max_lift_step=0.;previous_lift=0.
 if hash_only:return
 var arrays:Array=mesh.mesh.surface_get_arrays(0);base=arrays[Mesh.ARRAY_VERTEX];ids=arrays[Mesh.ARRAY_BONES];weights=arrays[Mesh.ARRAY_WEIGHTS];stride=ids.size()/base.size();morphs=mesh.mesh.surface_get_blend_shape_arrays(0)
 sample_ids=hand_ids.duplicate();sample_ids.append_array(leg_ids);sample_is_hand.clear();for i in hand_ids:sample_is_hand[i]=true
 rest=D.vertices(body,false);last_morph.clear();sparse.clear();by_vertex.clear();bind_ids.clear();bind_poses.clear();max_oracle_error=0.
 for k in mesh.get_blend_shape_count():
  var q:float=mesh.get_blend_shape_value(k);last_morph.append(q if absf(q)>=.000001 else 0.);var target:PackedVector3Array=morphs[k][Mesh.ARRAY_VERTEX];var changed:PackedInt32Array=[]
  for i in sample_ids:
   if target[i].distance_squared_to(base[i])>0.:
    changed.append(i);var terms:Array=by_vertex.get(i,[]);terms.append([k,target[i]-base[i]]);by_vertex[i]=terms
  sparse[k]=changed
 for b in mesh.skin.get_bind_count():
  var n:int=mesh.skin.get_bind_bone(b);if n<0:n=rendered.find_bone(mesh.skin.get_bind_name(b))
  bind_ids.append(n);bind_poses.append(mesh.skin.get_bind_pose(b))
func visible_top(p:Vector3)->float:
 var y:=Surf.top_at(p);var xy:=Vector2(p.x,p.z)
 if District.COURT.has_point(xy):y=maxf(y,.025)
 elif District.HALL.has_point(xy):y=maxf(y,.029)
 return y
func append_internal_rig():
 var cz=body.cz_d7_visual;var rr:Skeleton3D=cz.render_rig;var packet:Array=[]
 for b in rr.get_bone_count():
  var t:=rr.get_bone_global_pose(b);packet.append([t.origin.x,t.origin.y,t.origin.z,t.basis.x.x,t.basis.x.y,t.basis.x.z,t.basis.y.x,t.basis.y.y,t.basis.y.z,t.basis.z.x,t.basis.z.y,t.basis.z.z])
 for i in mesh.get_blend_shape_count():packet.append(mesh.get_blend_shape_value(i))
 var sr:Skeleton3D=cz.shoe_rig
 for n in 2:
  var t:=sr.get_bone_global_pose(n);packet.append([t.origin.x,t.origin.y,t.origin.z,t.basis.x.x,t.basis.x.y,t.basis.x.z,t.basis.y.x,t.basis.y.y,t.basis.y.z,t.basis.z.x,t.basis.z.y,t.basis.z.z])
 internal_hash.update(JSON.stringify(packet).to_utf8_buffer())
 var lift:float=cz.position.y*body.global_basis.y.length();max_lift=maxf(max_lift,lift);max_lift_step=maxf(max_lift_step,absf(lift-previous_lift));previous_lift=lift
 if lift>.000001:
  shifted_frames+=1;var gap:=INF
  for n in 2:
   var tf:Transform3D=sr.global_transform*sr.get_bone_global_pose(n)
   for v:Vector3 in cz.shoe_neutral_points[[7,13][n]]:
    var p:=tf*v;gap=minf(gap,p.y-visible_top(p))
  min_shifted_shoe_gap=minf(min_shifted_shoe_gap,gap)
func inspect_hands()->void:
 append_internal_rig()
 if hash_only:return
 # Exact same actual indexed morphed D7 bind transform as D.vertices,
 # only cached sparse deltas and selected actual vertex IDs per frame.
 var touched:Dictionary={}
 for k in mesh.get_blend_shape_count():
  var q:float=mesh.get_blend_shape_value(k);if absf(q)<.000001:q=0.
  if q==last_morph[k]:continue
  for i in sparse[k]:touched[i]=true
  last_morph[k]=q
 for i in touched:
  var v:Vector3=base[i]
  for term in by_vertex[i]:v+=Vector3(term[1])*last_morph[int(term[0])]
  rest[i]=v
 rendered.force_update_all_bone_transforms();var transforms:Array[Transform3D]=[]
 for b in bind_ids.size():transforms.append(mesh.global_transform*rendered.get_bone_global_pose(bind_ids[b])*bind_poses[b])
 var hand_floor:=0.;var hand_visible:=0.;var leg_floor:=0.;var leg_visible:=0.;var hand_min:=INF;var leg_min:=INF;var hand_worst:=-1;var leg_worst:=-1;var body_floor:=0.;var body_visible:=0.;var exact_full:=count%8==0
 var full:PackedVector3Array=[];if exact_full:full=D.vertices(body,true)
 for i in sample_ids:
  var p:=Vector3.ZERO
  for n in stride:
   var k:=i*stride+n
   if weights[k]>0.:p+=(transforms[ids[k]]*rest[i])*weights[k]
  if exact_full:max_oracle_error=maxf(max_oracle_error,p.distance_to(body.to_global(full[i])))
  var floor:=Surf.top_at(p)-p.y;var vis:=visible_top(p)-p.y
  if sample_is_hand.has(i):
   hand_min=minf(hand_min,-floor);if floor>hand_floor:hand_floor=floor;hand_worst=i
   hand_visible=maxf(hand_visible,vis)
  else:
   leg_min=minf(leg_min,-floor);if floor>leg_floor:leg_floor=floor;leg_worst=i
   leg_visible=maxf(leg_visible,vis)
 if exact_full:
  for v in full:
   var p:Vector3=body.to_global(v);body_floor=maxf(body_floor,Surf.top_at(p)-p.y);body_visible=maxf(body_visible,visible_top(p)-p.y)
 contact_rows.append({"frame":count,"phase":phase,"mount":g.mount_blend,"height":g.height,"exercise":g.exercise,"floor_mm":hand_floor*1000.,"hand_visible_mm":hand_visible*1000.,"leg_floor_mm":leg_floor*1000.,"leg_visible_mm":leg_visible*1000.,"body_floor_mm":body_floor*1000.,"body_visible_mm":body_visible*1000.,"whole_body_sample":exact_full,"hand_gap_mm":hand_min*1000.,"leg_gap_mm":leg_min*1000.,"hand_vertex":hand_worst,"leg_vertex":leg_worst})

func capture_floor_tick()->void:
 var label:=""
 if count==125 or count==126:label="select-%d"%count
 elif phase=="effort" and g.height>=.99 and not held_capture:held_capture=true;label="held-%d"%count
 if label.is_empty():return
 var y=g.yard;var was_processing:bool=y.is_processing();y.set_process(false)
 var camera:Camera3D=y.camera;var old:=camera.global_transform;var old_fov:=camera.fov;var pos:Vector3=g.athlete.global_position
 var was_visible:bool=g.hud_root.visible;g.hud_root.hide()
 for view in ["full","contact"]:
  camera.fov=52. if view=="full" else 48.
  var offset:=Vector3(2.35,1.56,2.50) if view=="full" else (Vector3(1.33,.55,1.58) if label.begins_with("select") else Vector3(.94,.48,.76))
  var aim:=Vector3(0,.80,.52) if view=="full" else Vector3(0,.20,.55 if label.begins_with("select") else .04)
  camera.global_position=pos+offset;camera.look_at(pos+aim);camera.current=true
  for i in 4:await process_frame
  root.grab_focus();RenderingServer.force_draw(true,DT);await process_frame;RenderingServer.force_draw(true,DT)
  var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
  var im:=root.get_texture().get_image();var source:="exact root framebuffer"
  if im==null or im.is_empty() or im.get_size()!=client.size:im=DisplayServer.screen_get_image_rect(client);source="actual focused Windows client pixels"
  if im==null or im.is_empty() or im.get_size()!=client.size:proof_bad+=1;continue
  var lo:=1.;var hi:=0.
  for x in range(3,im.get_width(),19):
   for z in range(3,im.get_height(),19):
    var lum:=im.get_pixel(x,z).get_luminance();lo=minf(lo,lum);hi=maxf(hi,lum)
  if hi-lo<.25 or not DisplayServer.window_is_focused():proof_bad+=1;continue
  var name:="%s-ex%d-%s-%s-%dx%d.png"%[native_side,current_ex,label,view,client.size.x,client.size.y];var path:=native_out.path_join(name)
  if im.save_png(path)!=OK:proof_bad+=1;continue
  captures.append({"file":name,"ex":current_ex,"tick":count,"phase":phase,"view":view,"width":im.get_width(),"height":im.get_height(),"window":[client.size.x,client.size.y],"sha256":FileAccess.get_sha256(path),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"os":OS.get_name(),"source":source,"eye":camera.global_position,"aim":pos+aim})
  print("NATIVE FLOOR ORIGINAL ",name)
 camera.global_transform=old;camera.fov=old_fov;g.hud_root.visible=was_visible;y.set_process(was_processing)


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
  inspect_hands()
  if native:await capture_floor_tick()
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
 held_capture=false;seed(42872);count=0;bad_frame=-1;bad_diag={};max_origin=0.;max_basis=0.;max_leg=0.;phase="idle";max_shoe_origin=0.;max_shoe_basis=0.;max_visual_ankle=0.;max_visual_step=0.;max_ankle_step=0.;shoe_bad=0;prev_visual.clear();hash=HashingContext.new();hash.start(HashingContext.HASH_SHA256);gameplay_hash=HashingContext.new();gameplay_hash.start(HashingContext.HASH_SHA256)
 var folder:="user://all_route_%d_%d_%d_%d"%[cm,kg,ex,Time.get_ticks_usec()];app=Start.instantiate();app.store=Slots.new(folder,folder+"/unused.json")
 var growth:Array=[];growth.resize(6);growth.fill((kg-50.)/50.);var groups:Array=[];groups.resize(16);groups.fill((kg-50.)/50.);var mastery:Array=[];mastery.resize(34);mastery.fill(5400.0)
 var fixture:={"nickname":"D7 routes QA","height_cm":cm,"growth":growth,"physique":{"fat":float(OS.get_cmdline_user_args()[4]) if OS.get_cmdline_user_args().size()>4 else 12.,"tone":2,"groups":groups},"version":11,"yard_population":1,"strength":[240,240,240,240,240,240],"endurance":[180,180,180,180,180,180],"explosive_power":180.,"grip_strength":450.,"grip_endurance":240.,"mastery_work_seconds":mastery}
 if app.store.write_slot(0,fixture)!=OK:cases.append({"ex":ex,"error":"save write"});app.free();return
 root.add_child(app);await process_frame;await app.start_slot(0);g=app.game
 if not is_instance_valid(g) or not g.session_ready:cases.append({"ex":ex,"error":"career start"});app.queue_free();await process_frame;return
 g.set_process(false);g.set_physics_process(false);body=g.athlete.anatomical_model;rig=body.rig
 current_ex=ex;contact_rows=[];local_owners=D.owners(body);hand_ids=[];leg_ids=[];rails=[]
 for j in local_owners.size():
  if local_owners[j].begins_with("Hand.") or local_owners[j].begins_with("Thumb_") or local_owners[j].begins_with("Index_") or local_owners[j].begins_with("Middle_") or local_owners[j].begins_with("Ring_") or local_owners[j].begins_with("Little_"):hand_ids.append(j)
  if local_owners[j].begins_with("Thigh") or local_owners[j].begins_with("Shin") or local_owners[j].begins_with("Foot"):leg_ids.append(j)
 init_fast_skin()
 var floor:=ex==1 or ex in B.FLOOR_STATICS;var point:=Vector3.ZERO;var sid:=-1
 if floor:point=L.FLOOR_POINTS[1]
 else:
  var family:=L.family(ex)
  for n in L.TYPES.size():
   if L.TYPES[n]==family and n not in g.all_occupied_stations() and not g.npc_crowd.meet_lane_reserved(n):sid=n;break
  if sid>=0:point=L.center(sid)+Vector3(0,0,1.05)
 var err:=""
 if (floor and not g.floor_training_safe(point)) or (not floor and sid<0):err="station unavailable"
 if sid>=0 and L.family(ex) in [0,5]:
  for n in g.yard.get_children():
   if n is MeshInstance3D and n.mesh is CylinderMesh and n.global_position.distance_to(L.center(sid))<2.8 and absf(n.global_basis.y.y)<.01 and n.mesh.height>=1.6 and absf(n.mesh.top_radius-(.034 if L.family(ex)==0 else .035))<.0001:rails.append(n)
 if err.is_empty():
  g.walk_pos=point;g.athlete.position=point;await step(5);phase="mount"
  var mount_key:=KEY_F if floor else KEY_E;key(mount_key,true);await step();key(mount_key,false);await step(111)
  if not g.mounted:err="real mount failed: "+g.message
 if err.is_empty() and g.exercise!=ex:
  g.refresh_hud();var button:Button=g.exercise_buttons[ex]
  if ex in B.FRONT_VARIANTS and g.front_select.visible and not g.front_select.disabled:
   var ix:int=B.FRONT_VARIANTS.find(ex)+1;g.front_select.select(ix);g.front_select.item_selected.emit(ix);phase="select";await step(36)
  elif ex in B.MUSCLE_UPS and g.muscle_up_select.visible and not g.muscle_up_select.disabled:
   var ix:int=B.MUSCLE_UPS.find(ex)+1;g.muscle_up_select.select(ix);g.muscle_up_select.item_selected.emit(ix);phase="select";await step(36)
  elif not button.visible or button.disabled:err="real selection disabled"
  else:button.pressed.emit();phase="select";await step(36)
 if err.is_empty() and g.exercise!=ex:err="real selection failed"
 if err.is_empty():
  phase="settle";var wait:=0
  while not g.athlete.switch_source.is_empty() and wait<120:await step();wait+=1
  if not g.athlete.switch_source.is_empty():err="selection unsettled"
 var best_reps:=0;var best_hold:=0.;var refused:=false;var reason:="";var walk:=false;var saved:=false;var before_mass:float=g.body_mass()
 if err.is_empty():
  if ex in [0,1,2,3,4,5]:
   for w in 8:g.change_weight(1)
   phase="load";await step(20)
  phase="effort";key(KEY_SPACE,true);await step()
  if ex in [5,22,32]:
   key(KEY_SPACE,false)
   for q in 360:
    await step()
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
   await step();best_reps=maxi(best_reps,g.reps);best_hold=maxf(best_hold,g.best_hold)
   if best_reps>=1 or best_hold>=2.:break
   if g.failed or g.death_time>0. or g.slip_time>0. or not g.mounted:break
  refused=g.failed or g.death_time>0. or g.slip_time>0. or not g.mounted;reason=g.message
  phase="dismount";key(KEY_SHIFT,false);key(KEY_E,true);await step();key(KEY_E,false);key(KEY_SPACE,false);await step(240)
  walk=not g.mounted and not g.dismounting and g.death_time<=0. and g.slip_time<=0.
 key(KEY_E,false);key(KEY_F,false);key(KEY_SPACE,false);key(KEY_SHIFT,false)
 var saved_doc:Dictionary=app.store.read_slot(0);saved=not saved_doc.is_empty() and int(saved_doc.get("height_cm",0))==cm and saved_doc.get("records",{}).size()==g.records.size() and saved_doc.get("growth",[]).size()==g.growth.size()
 if saved:
  for n in g.growth.size():saved=saved and absf(float(saved_doc.growth[n])-float(g.growth[n]))<.00000001
  for k in g.records:saved=saved and saved_doc.records.has(k) and absf(float(saved_doc.records.get(k,-INF))-float(g.records[k]))<.00000001
 var row:={"cm":cm,"kg":kg,"fat":float(OS.get_cmdline_user_args()[4]) if OS.get_cmdline_user_args().size()>4 else 12.,"ex":ex,"frames":count,"digest":hash.finish().hex_encode(),"gameplay_digest":gameplay_hash.finish().hex_encode(),"achieved":best_reps>=1 or best_hold>=2.,"reps":best_reps,"hold":best_hold,"walk":walk,"refused":refused,"reason":reason,"error":err,"bad_d7_frame":bad_frame,"bad_d7_diag":bad_diag,"max_origin":max_origin,"max_basis":max_basis,"max_leg":max_leg,"max_shoe_origin":max_shoe_origin,"max_shoe_basis":max_shoe_basis,"shoe_bad":shoe_bad,"max_visual_ankle":max_visual_ankle,"max_visual_step":max_visual_step,"max_ankle_step":max_ankle_step,"save_valid":saved,"before_mass":before_mass,"after_mass":g.body_mass()}
 row["internal_rig_digest"]=internal_hash.finish().hex_encode();row["shifted_frames"]=shifted_frames;row["min_shifted_shoe_gap_mm"]=min_shifted_shoe_gap*1000. if shifted_frames>0 else 0.;row["max_lift_mm"]=max_lift*1000.;row["max_lift_step_mm"]=max_lift_step*1000.;row["oracle_max_error_m"]=max_oracle_error;row["hand_vertex_count"]=hand_ids.size();row["leg_vertex_count"]=leg_ids.size();row["contacts"]=contact_rows;row["rails"]=rails.size();cases.append(row);var result:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE);result.store_string(JSON.stringify({"rows":cases}));result.close();print("ALL_REAL_SETTLED ",ex," frames ",count," internal ",row.internal_rig_digest);await g.leave_to_menu();await process_frame;app.queue_free();await process_frame;await process_frame
func go()->void:
 var args:=OS.get_cmdline_user_args()
 if args.size()<3 or not OS.get_user_data_dir().contains("dvor-legacy-ring-qa"):push_error("isolated route test args required");quit(2);return
 want_d7=true # ordinary game startup, no candidate flag or old renderer
 if native:
  if OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12":quit(3);return
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await process_frame;root.size=Vector2i(1024,600);root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await process_frame
 var exs:Array=range(34)
 if args.size()>3 and not args[3].begins_with("--"):exs=[];for token in args[3].split(","):exs.append(int(token))
 for ex in exs:await run_case(int(args[1]),int(args[2]),ex)
 var f:=FileAccess.open(args[0],FileAccess.WRITE);f.store_string(JSON.stringify({"d7":want_d7,"rows":cases,"images":captures,"proof_bad":proof_bad}));f.close();print("ALL_REAL_DONE ",cases.size());quit(int(proof_bad>0))
