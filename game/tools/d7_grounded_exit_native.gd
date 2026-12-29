extends SceneTree
## Isolated actual career/key/button route witness. High-ability saved QA
## profiles explicitly exercise all 34 controllers; never a progression claim.
## Gameplay tick digest includes 44 driver transforms and all visible scores.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const L=preload("res://station_layout.gd")
const B=preload("res://training_balance.gd")
const DT=1./60.
const Mat=preload("res://athlete_modules/visual_mat_support.gd")
const District=preload("res://district_map.gd")
const SkinOracle=preload("res://tools/d7_render_contract.gd")
var native:=OS.get_environment("LEG_NATIVE")=="1"
var native_out:=OS.get_environment("LEG_NATIVE_OUT")
var native_side:=OS.get_environment("LEG_NATIVE_SIDE")
var captures:Array=[]
var proof_bad:=0
var leg_stats:Dictionary={}
var leg_indices:PackedInt32Array=[]
var prev_phase:=""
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
    leg_probe(cz)
  if native:await capture_tick()
func capture_tick()->void:
 var wanted:Dictionary={2:[340],3:[370],4:[370],10:[370],11:[370],12:[370],13:[370],17:[335],18:[355],19:[351],20:[370],21:[369]}
 if count not in wanted.get(g.exercise,[]):return
 var camera:Camera3D=g.yard.camera;var old:=camera.global_transform;var old_fov:=camera.fov;var pos:Vector3=g.athlete.global_position
 var was_visible:bool=g.hud_root.visible;g.hud_root.hide();camera.fov=43.
 for view in ["full","sole"]:
  var offset:=Vector3(2.4,1.35,2.4) if view=="full" else Vector3(1.05,.42,1.24)
  var aim:=Vector3(0,.92,0) if view=="full" else Vector3(0,.25,0)
  camera.global_position=pos+offset;camera.look_at(pos+aim);camera.current=true
  for i in 4:await process_frame
  root.grab_focus();RenderingServer.force_draw(true,DT);await process_frame;RenderingServer.force_draw(true,DT)
  var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
  var im:=root.get_texture().get_image();var source:="exact root framebuffer"
  if im==null or im.is_empty() or im.get_size()!=client.size:im=DisplayServer.screen_get_image_rect(client);source="actual focused Windows client pixels"
  if im==null or im.is_empty() or im.get_size()!=client.size:proof_bad+=1;continue
  var lo:=1.;var hi:=0.
  for x in range(3,im.get_width(),19):
   for y in range(3,im.get_height(),19):
    var lum:=im.get_pixel(x,y).get_luminance();lo=minf(lo,lum);hi=maxf(hi,lum)
  if hi-lo<.25 or not DisplayServer.window_is_focused():proof_bad+=1;continue
  var name:="%s-ex%d-%d-%s-%dx%d.png"%[native_side,g.exercise,count,view,client.size.x,client.size.y];var path:=native_out.path_join(name)
  if im.save_png(path)!=OK:proof_bad+=1;continue
  captures.append({"file":name,"ex":g.exercise,"tick":count,"phase":phase,"view":view,"width":im.get_width(),"height":im.get_height(),"window":[client.size.x,client.size.y],"sha256":FileAccess.get_sha256(path),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"os":OS.get_name(),"source":source})
  print("NATIVE LEG CONTACT ORIGINAL ",name)
 camera.global_transform=old;camera.fov=old_fov;g.hud_root.visible=was_visible
func leg_probe(cz)->void:
 var row:Dictionary=leg_stats.get(phase,{"frames":0,"max_shoe_depth_mm":0.0,"max_skin_depth_mm":0.0,"skin_samples":0,"max_pad_box_depth_mm":0.0,"max_shoe_pad_box_depth_mm":0.0,"shoe_over_10mm":0,"late_max_shoe_depth_mm":0.,"late_visible_shoe_depth_mm":0.,"late_over_10mm":0,"visible_max_shoe_depth_mm":0.,"skin_over_10mm_samples":0,"max_ankle_step_mm":0.0,"min_knee_angle_deg":180.0,"max_knee_angle_deg":0.0})
 row.frames+=1
 var shoe_depth:=0.0;var visible_depth:=0.0
 var sr:Skeleton3D=body.shoes.get_node(body.shoes.skeleton)
 var pad:=L.center(g.station_id) if g.station_id>=0 else Vector3(999,999,999)
 var bench:bool=g.exercise==6
 for side_i in 2:
  var tf:Transform3D=sr.global_transform*sr.get_bone_global_pose(side_i)
  for v:Vector3 in cz.shoe_neutral_points[[7,13][side_i]]:
   var p:=tf*v
   var dep:float=(Mat.top_at(p)-p.y)*1000.0
   shoe_depth=maxf(shoe_depth,dep)
   var ground:=Mat.top_at(p);var xy:=Vector2(p.x,p.z)
   if District.HALL.has_point(xy):ground=maxf(ground,.029)
   elif District.COURT.has_point(xy):ground=maxf(ground,.025)
   visible_depth=maxf(visible_depth,(ground-p.y)*1000.)
   if dep>float(row.max_shoe_depth_mm):row.max_shoe_depth_mm=dep;row.shoe_tick=count;row.shoe_xyz=[p.x,p.y,p.z];row.shoe_mount=g.mount_blend
   if bench and absf(p.x-pad.x)<.17 and absf(p.z-pad.z-.15)<.78 and p.y>.4 and p.y<.52:
    row.max_shoe_pad_box_depth_mm=maxf(row.max_shoe_pad_box_depth_mm,minf(.52-p.y,p.y-.4)*1000.)
  var side:String=["L","R"][side_i]
  var a:Vector3=cz.render_rig.get_bone_global_pose(cz.source_id("Thigh."+side)).origin
  var b:Vector3=cz.render_rig.get_bone_global_pose(cz.source_id("Shin."+side)).origin
  var c:Vector3=cz.render_rig.get_bone_global_pose(cz.source_id("Foot."+side)).origin
  var angle:=rad_to_deg((a-b).angle_to(c-b))
  row.min_knee_angle_deg=minf(row.min_knee_angle_deg,angle)
  row.max_knee_angle_deg=maxf(row.max_knee_angle_deg,angle)
 row.visible_max_shoe_depth_mm=maxf(row.visible_max_shoe_depth_mm,visible_depth)
 if phase=="dismount" and g.mount_blend<=.001:
  row.late_max_shoe_depth_mm=maxf(row.late_max_shoe_depth_mm,shoe_depth);row.late_visible_shoe_depth_mm=maxf(row.late_visible_shoe_depth_mm,visible_depth)
  if shoe_depth>10.:row.late_over_10mm+=1
 if shoe_depth>10.:row.shoe_over_10mm+=1
 if count%30==0 or prev_phase!=phase:
  if leg_indices.is_empty():
   var owners:=SkinOracle.owners(body)
   for i in owners.size():
    if owners[i].begins_with("Thigh") or owners[i].begins_with("Shin") or owners[i].begins_with("Foot"):leg_indices.append(i)
  row.skin_samples+=1
  var verts:=SkinOracle.vertices(body,true)
  var skin_dep:=0.0
  for i in leg_indices:
   var p:Vector3=body.global_transform*verts[i]
   var dep:float=(Mat.top_at(p)-p.y)*1000.
   skin_dep=maxf(skin_dep,dep)
   if dep>float(row.max_skin_depth_mm):row.max_skin_depth_mm=dep;row.skin_tick=count;row.skin_xyz=[p.x,p.y,p.z];row.skin_mount=g.mount_blend
   if bench and absf(p.x-pad.x)<.17 and absf(p.z-pad.z-.15)<.78 and p.y>.4 and p.y<.52:
    row.max_pad_box_depth_mm=maxf(row.max_pad_box_depth_mm,minf(.52-p.y,p.y-.4)*1000.)
  if skin_dep>10.:row.skin_over_10mm_samples+=1
 leg_stats[phase]=row
 prev_phase=phase

func run_case(cm:int,kg:int,ex:int)->void:
 leg_stats.clear();leg_indices.clear();prev_phase="";seed(42872);count=0;bad_frame=-1;bad_diag={};max_origin=0.;max_basis=0.;max_leg=0.;phase="idle";max_shoe_origin=0.;max_shoe_basis=0.;max_visual_ankle=0.;max_visual_step=0.;max_ankle_step=0.;shoe_bad=0;prev_visual.clear();hash=HashingContext.new();hash.start(HashingContext.HASH_SHA256);gameplay_hash=HashingContext.new();gameplay_hash.start(HashingContext.HASH_SHA256)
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
 var row:={"cm":cm,"kg":kg,"ex":ex,"frames":count,"digest":hash.finish().hex_encode(),"gameplay_digest":gameplay_hash.finish().hex_encode(),"achieved":best_reps>=1 or best_hold>=2.,"reps":best_reps,"hold":best_hold,"walk":walk,"refused":refused,"reason":reason,"error":err,"bad_d7_frame":bad_frame,"bad_d7_diag":bad_diag,"max_origin":max_origin,"max_basis":max_basis,"max_leg":max_leg,"max_shoe_origin":max_shoe_origin,"max_shoe_basis":max_shoe_basis,"shoe_bad":shoe_bad,"max_visual_ankle":max_visual_ankle,"max_visual_step":max_visual_step,"max_ankle_step":max_ankle_step,"save_valid":saved,"before_mass":before_mass,"after_mass":g.body_mass()}
 row["leg_stats"]=leg_stats.duplicate(true);row["leg_vertex_count"]=leg_indices.size();cases.append(row);print("ALL_REAL_ROUTE ",JSON.stringify(row));await g.leave_to_menu();await process_frame;app.queue_free();await process_frame;await process_frame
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
