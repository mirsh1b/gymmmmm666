extends SceneTree
## Proof-only real startup, production default actor and thirty live residents.
## No candidate argument, no studio, no old renderer; native viewport originals.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const L=preload("res://station_layout.gd")
const B=preload("res://training_balance.gd")
const DT=1./60.
var app;var g;var body;var out:String;var kg:int;var cm:int;var shots:Array=[];var keys:Dictionary={};var checks:=0;var bad:=0
func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
 checks+=1
 if not ok:bad+=1;push_error(msg)
func valid_actor(b)->bool:
 return is_instance_valid(b) and b.loaded and b.d7_ready() and b.body.mesh==null and b.base_vertices.is_empty() and b.rig.get_bone_count()==44 and b.cz_d7_visual.render_rig.get_bone_count()==39 and b.cz_d7_visual.shape_mesh.get_blend_shape_count()==71 and b.cz_d7_visual.shape_mesh.is_visible_in_tree() and b.cz_d7_visual.held_frames==0
func key(k:Key,on:bool)->void:
 if keys.get(k,false)==on:return
 keys[k]=on;var ev:=InputEventKey.new();ev.keycode=k;ev.physical_keycode=k;ev.pressed=on;Input.parse_input_event(ev);Input.flush_buffered_events()
func step(n:int=1,advance_residents:bool=false)->void:
 for i in n:
  g._physics_process(DT);g._process(DT);body.finish_pose_frame();body.wait_tissue()
  if advance_residents:
   for resident in g.npc_crowd.actors:
    if is_instance_valid(resident):resident.set_process(false);resident._process(DT);resident.actor.anatomical_model.finish_pose_frame();resident.actor.anatomical_model.wait_tissue()
func capture(label:String,angle:Vector3,target:Vector3)->void:
 var cam:Camera3D=g.yard.camera;cam.make_current();cam.fov=32.;cam.global_position=target+angle;cam.look_at(target,Vector3.UP)
 for i in 3:await process_frame;await RenderingServer.frame_post_draw
 var img:=root.get_texture().get_image();ck(img!=null and not img.is_empty() and img.get_width()>=900 and img.get_height()>=500,"Real native viewport image "+label)
 if img==null or img.is_empty():return
 var path:=out.path_join("D7_%d_%d_%s.png"%[cm,kg,label]);ck(img.save_png(path)==OK,"Original PNG "+label);shots.append({"path":path,"width":img.get_width(),"height":img.get_height()})
func go()->void:
 var args:=OS.get_cmdline_user_args()
 if args.size()!=3 or not OS.get_user_data_dir().contains("dvor-d7-native-qa") or DisplayServer.get_name()=="headless":push_error("isolated native args required, no headless");quit(2);return
 out=args[0];cm=int(args[1]);kg=int(args[2]);if not kg in [50,100,130] or not cm in [167,190,195]:quit(2);return
 root.size=Vector2i(1280,720);DisplayServer.window_set_size(Vector2i(1280,720));DirAccess.make_dir_recursive_absolute(out)
 seed(42872);app=Start.instantiate();var folder:="user://default_native_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()];app.store=Slots.new(folder,folder+"/legacy.json")
 var growth:Array=[];growth.resize(6);growth.fill((kg-50.)/50.);var groups:Array=[];groups.resize(16);groups.fill((kg-50.)/50.);var mastery:Array=[];mastery.resize(34);mastery.fill(5400.)
 var fixture:={"nickname":"D7 QA","height_cm":cm,"growth":growth,"physique":{"fat":12.,"tone":2,"groups":groups},"version":11,"yard_population":30,"strength":[240,240,240,240,240,240],"endurance":[180,180,180,180,180,180],"explosive_power":180.,"grip_strength":450.,"grip_endurance":240.,"mastery_work_seconds":mastery,"hairstyle":2}
 ck(app.store.write_slot(0,fixture)==OK,"Actual isolated old-format slot");root.add_child(app);await process_frame;await app.start_slot(0);g=app.game
 if not is_instance_valid(g) or not g.session_ready:push_error("Actual game start failed");quit(2);return
 g.set_process(false);g.set_physics_process(false);body=g.athlete.anatomical_model
 ck(valid_actor(body),"New model is ordinary default, 44 driver unchanged");ck(g.height_cm==cm and absf(g.body_mass()-kg)<.001,"Actual saved height/mass")
 if bad:quit(2);return
 g.npc_crowd._render_local_roster(true);step(180,true)
 var residents:=0;var shared:=0;var materials:Dictionary={};var holds:=0;var source:Mesh=body.cz_d7_visual.shape_mesh.mesh
 for resident in g.npc_crowd.actors:
  if not is_instance_valid(resident):continue
  residents+=1;var b=resident.actor.anatomical_model;ck(valid_actor(b),"Actual resident D7 %d"%resident.npc_identity)
  if b.d7_ready():shared+=int(b.cz_d7_visual.shape_mesh.mesh==source);materials[b.cz_d7_visual.skin_material.get_instance_id()]=true;holds+=b.cz_d7_visual.held_frames
 ck(residents==30 and shared==30 and materials.size()==30 and holds==0,"Thirty real live actors; one cached source, private materials and no rejected frames")
 ck(body.cz_d7_visual.skin_material==body.material_slots[0],"Actual PBR skin material is active")
 var place:=Vector3(4.5,0,5.2)
 ck(g.floor_training_safe(place),"Actual yard point available");g.walk_pos=place;g.athlete.position=place;g.athlete.rotation.y=0.;g.refresh_hud();step(10)
 g.yard.set_process(false);var target:Vector3=g.athlete.global_position+Vector3(0,cm*.005,0)
 for pair in [["front",Vector3(2.4,.28,-3.9)],["side",Vector3(4.6,.24,0)],["back",Vector3(2.4,.28,3.9)]]:await capture(pair[0],pair[1],target)
 # Actual local floor route, actual input events and physical credited repetition.
 var point:=Vector3.ZERO;var found:=false
 for p:Vector3 in L.FLOOR_POINTS:
  if g.floor_training_safe(p):point=p;found=true;break
 ck(found,"Physical floor approach available")
 if not found:quit(2);return
 g.walk_pos=point;g.athlete.position=point;step(5);key(KEY_F,true);step();key(KEY_F,false);step(111)
 ck(g.mounted and g.exercise==1,"Physical F selected push-up")
 if not g.mounted:quit(2);return
 key(KEY_SPACE,true);step();var best:=0
 for q in 900:
  if g.reached_top:key(KEY_SPACE,false)
  step();best=maxi(best,g.reps)
  if best>=1 or g.failed or not g.mounted:break
 ck(best==1 and not g.failed and valid_actor(body),"Physical Space credited one real clean rep, visible D7 uninterrupted")
 await capture("pushup",Vector3(3.0,1.3,-3.1),g.athlete.global_position+Vector3(0,.43,0))
 key(KEY_E,true);step();key(KEY_E,false);key(KEY_SPACE,false);step(240)
 ck(not g.mounted and not g.dismounting and valid_actor(body),"Physical E returns walking, new body remains visible")
 var records:Dictionary=g.records.duplicate(true);var final_growth:Array=g.growth.duplicate();await g.leave_to_menu();await process_frame
 var saved:Dictionary=app.store.read_slot(0);ck(int(saved.height_cm)==cm and saved.records.size()==records.size(),"Real career save after repetition")
 await app.start_slot(0);g=app.game;ck(is_instance_valid(g) and g.session_ready,"Saved career reopens")
 if is_instance_valid(g) and g.session_ready:
  g.set_process(false);g.set_physics_process(false);body=g.athlete.anatomical_model;ck(valid_actor(body) and g.height_cm==cm and g.growth==final_growth and g.records==records,"Reopened save and default source exact");await g.leave_to_menu();await process_frame
 var f:=FileAccess.open(out.path_join("D7_%d_%d_receipt.json"%[cm,kg]),FileAccess.WRITE);f.store_string(JSON.stringify({"checks":checks,"failures":bad,"kg":kg,"cm":cm,"no_candidate_flag":true,"old_mesh_null":true,"resident_count":residents,"shared_source":shared,"private_materials":materials.size(),"real_reps":best,"held_frames":holds,"renderer":RenderingServer.get_current_rendering_method(),"shots":shots}));f.close();app.queue_free();await process_frame;print("D7_DEFAULT_NATIVE checks=",checks," failures=",bad," residents=",residents," actual_rep=",best);quit(1 if bad else 0)
