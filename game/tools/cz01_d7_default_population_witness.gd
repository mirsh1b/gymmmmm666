extends SceneTree
## Actual default solo slot, live 30 residents, actual wardrobe and mirror,
## original 19-field remote packet, save/reopen. No candidate flag or old mesh.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const Remote=preload("res://remote_athlete.gd")
const Phys=preload("res://anatomical_physique.gd")
const Cosmetics=preload("res://cosmetic_catalog.gd")
const Body=preload("res://body_model.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const Face=preload("res://athlete_modules/d7_face_variants.gd")
const DT=1./60.
var checks:=0;var fails:Array=[];var rows:Array=[];var g;var app;var remote;var source_mesh:Mesh
func _initialize()->void:call_deferred("go")
func ck(ok:bool,msg:String)->void:
 checks+=1
 if not ok:fails.append(msg);push_error(msg)
func valid_body(b,name:String)->bool:
 var ok:bool=is_instance_valid(b) and b.loaded and b.d7_ready() and b.rig.get_bone_count()==44 and b.cz_d7_visual.render_rig.get_bone_count()==39 and b.cz_d7_visual.shape_mesh.get_blend_shape_count()==(79 if b.face_identity>=0 else 71) and b.cz_d7_visual.shape_mesh.is_visible_in_tree() and b.body.mesh==null and b.source_body_mesh==null and b.base_vertices.is_empty() and not is_instance_valid(b.head_accessories) and b.shoes.get_node(b.shoes.skeleton).get_bone_count()==2
 ck(ok,name+" sole D7 source and unchanged driver")
 if ok:ck(b.cz_d7_visual.held_frames==0,name+" no held or rejected pose")
 return ok
func step(n:int)->void:
 for i in n:
  g._physics_process(DT);g._process(DT);g.athlete.anatomical_model.finish_pose_frame();g.athlete.anatomical_model.wait_tissue()
  for resident in g.npc_crowd.actors:
   if is_instance_valid(resident):resident.set_process(false);resident._process(DT);resident.actor.anatomical_model.finish_pose_frame();resident.actor.anatomical_model.wait_tissue()
func go()->void:
 var args:=OS.get_cmdline_user_args()
 if args.size()!=1 or not OS.get_user_data_dir().contains("dvor-legacy-ring-qa"):push_error("isolated default witness args required");quit(2);return
 seed(42872);var folder:="user://default_population_%d"%Time.get_ticks_usec();app=Start.instantiate();app.store=Slots.new(folder,folder+"/unused.json")
 var growth:Array=[1.,1.,1.,1.,1.,1.]
 var fixture:={"nickname":"D7 population QA","height_cm":178,"growth":growth,"physique":{"fat":12.,"tone":2},"version":11,"yard_population":30,"strength":[160,160,160,160,160,160],"endurance":[120,120,120,120,120,120],"explosive_power":140.,"grip_strength":290.,"grip_endurance":180.,"hairstyle":2}
 ck(app.store.write_slot(0,fixture)==OK,"private slot initial write");root.add_child(app);await process_frame;await app.start_slot(0);g=app.game
 if not is_instance_valid(g) or not g.session_ready:ck(false,"actual game startup failed");quit(2);return
 g.set_process(false);g.set_physics_process(false);var b=g.athlete.anatomical_model
 if not valid_body(b,"local player"):quit(2);return
 source_mesh=b.cz_d7_visual.shape_mesh.mesh
 g.npc_crowd._render_local_roster(true);var before:=Time.get_ticks_usec();step(180);var elapsed:=Time.get_ticks_usec()-before
 var residents:=0;var colors:Dictionary={};var material_ids:Dictionary={};var positions:Array=[];var source_refs:=0;var identity_weights:Dictionary={};var props_count:=0;var holds:=0
 for resident in g.npc_crowd.actors:
  if not is_instance_valid(resident):continue
  var m=resident.actor.anatomical_model;residents+=1
  if valid_body(m,"resident %d"%resident.npc_identity):
   source_refs+=int(m.cz_d7_visual.shape_mesh.mesh==Face.cached_resident and m.cz_d7_visual.shape_mesh.mesh!=source_mesh)
   var weights:=PackedFloat32Array()
   for k in range(71,79):weights.append(m.cz_d7_visual.shape_mesh.get_blend_shape_value(k))
   identity_weights[hash(weights)]=true
   material_ids[m.cz_d7_visual.skin_material.get_instance_id()]=true
   colors[str(D7.actual_tone(m))]=true
   props_count+=int(is_instance_valid(m.cz_d7_visual.props))
  if is_instance_valid(m.cz_d7_visual):holds+=m.cz_d7_visual.held_frames
  positions.append([resident.npc_identity,resident.actor.height_cm,m.face_identity,m.physique.tone,Array(m.physique.groups),m.cz_d7_visual.shape_mesh.get_blend_shape_value(7) if m.d7_ready() else -1.])
 ck(residents==30,"thirty live local residents");ck(source_refs==30 and identity_weights.size()==30,"all resident source meshes share cached geometry with unique face weights");ck(material_ids.size()==30,"resident material state private");ck(colors.size()>1,"resident complexion varieties distinct");ck(Body.mesh_build_count==0 and Body.asset_decode_count==1,"old mesh not decoded/built, one shared driver decode")
 rows.append({"stage":"live_population","residents":residents,"shared_meshes":source_refs,"individual_materials":material_ids.size(),"distinct_tones":colors.size(),"headwear_models":props_count,"held_frames":holds,"180_ticks_cpu_ms":elapsed/1000.,"profiles":positions})
 print("D7_DEFAULT_NPC ",JSON.stringify(rows.back()))
 # Actual keeper wardrobe UI entry. No purchase (preview/cancel) and durable tone save.
 var old_outfit:Array=g.outfit.duplicate();var old_tone:int=g.physique.tone;var point:Vector3=g.yard.locker_position+Vector3(0,0,-.65);g.walk_pos=point;g.athlete.position=point;g.open_wardrobe()
 ck(g.wardrobe_open,"actual wardrobe open");var initial_mat:Color=D7.actual_tone(b)
 g.tone_select.select(7);g.tone_select.item_selected.emit(7);ck(g.physique_preview.tone==7 and D7.actual_tone(b)!=initial_mat,"actual tone preview changes source material")
 g.hair_select.select(0);g.hair_select.item_selected.emit(0)
 ck(not b.cz_d7_visual.hair_nodes[0].visible and not b.cz_d7_visual.hair_nodes[1].visible,"actual bald preview hides source groom only")
 g.hair_select.select(2);g.hair_select.item_selected.emit(2);ck(b.cz_d7_visual.hair_nodes[0].visible,"actual source crop returns")
 var old_color:Color=b.cz_d7_visual.briefs_materials[0].albedo_color;g.outfit_selects[0].select(1);g.outfit_selects[0].item_selected.emit(1);ck(b.cz_d7_visual.briefs_materials[0].albedo_color!=old_color,"actual alternate garment color preview")
 g.close_wardrobe(false);ck(not g.wardrobe_open and g.outfit==old_outfit and int(g.physique.tone)==old_tone and b.cz_d7_visual.briefs_materials[0].albedo_color==old_color,"cancel restores durable appearance")
 g.open_wardrobe();g.tone_select.select(4);g.tone_select.item_selected.emit(4);g.hair_select.select(0);g.hair_select.item_selected.emit(0);g.wardrobe_save.pressed.emit();ck(not g.wardrobe_open and int(g.physique.tone)==4 and g.hairstyle==0,"ordinary save outfit button commits tone and hairstyle")
 # Existing studio and diagnostic muscle-volume switch use the same D7.
 g.toggle_physique_studio();var studio=g.physique_studio
 ck(is_instance_valid(studio) and studio.visible,"actual physique mirror opened")
 if is_instance_valid(studio) and is_instance_valid(studio.athlete):
  var mirror=studio.athlete.anatomical_model;valid_body(mirror,"physique mirror");ck(mirror.cz_d7_visual.shape_mesh.mesh==source_mesh,"mirror shares exact source mesh")
  studio.show_anatomy(true);ck(not mirror.cz_d7_visual.visible and not mirror.shoes.visible and studio.volume_view.visible,"anatomy view hides D7 and trainers, shows diagnostic volumes")
  studio.show_anatomy(false);ck(mirror.cz_d7_visual.visible and mirror.shoes.visible,"D7 and trainer visible again")
  g.toggle_physique_studio()
 # Original network snapshot shape is unchanged, with the actual Remote actor,
 # not a server impersonation. This is local packet compatibility, not WAN play.
 remote=Remote.new();root.add_child(remote);remote.set_process(false)
 var remote_g:Array=[.6,.6,.6,.6,.6,.6];var pr:=Phys.clean({"tone":6,"fat":15.},remote_g)
 var snapshot:Array=[1.,0.,1.,0.,0,0,0.,0.,1.,0.,0,0,0.,remote_g,2,-1.,0.,0,0.]
 remote.set_snapshot(snapshot,"qa_guest");remote.set_motion({"height_cm":195,"physique":Phys.packet(pr,Phys.zero6(),0.),"profile":{"nickname":"QA guest","power":120.}});remote.set_outfit([1,1,1,1])
 for i in 12:remote._process(DT);remote.actor.anatomical_model.finish_pose_frame();remote.actor.anatomical_model.wait_tissue()
 var rm=remote.actor.anatomical_model;valid_body(rm,"remote packet athlete");ck(rm.physique.tone==6 and remote.actor.height_cm==195 and rm.outfit==[1,1,1,1],"real 19-field remote packet appearance/height retained");ck(rm.cz_d7_visual.shape_mesh.mesh==source_mesh and rm.cz_d7_visual.skin_material!=b.cz_d7_visual.skin_material,"remote shared mesh and private material")
 ck(is_instance_valid(rm.cz_d7_visual.props) and rm.cz_d7_visual.props.cap.visible and rm.cz_d7_visual.props.headphones.visible,"separate actual headwear/accessories render")
 remote.queue_free();await process_frame
 var saved:Dictionary=app.store.read_slot(0);ck(int(saved.get("height_cm",0))==178 and int(saved.physique.tone)==4 and int(saved.hairstyle)==0 and Cosmetics.clean(saved.outfit)==old_outfit,"actual slot file preserves appearance/height and outfit IDs")
 var prior_records:Dictionary=saved.records.duplicate(true);var prior_growth:Array=saved.growth.duplicate();await g.leave_to_menu();await process_frame;await app.start_slot(0);g=app.game
 ck(is_instance_valid(g) and g.session_ready,"real save reopens")
 if is_instance_valid(g) and g.session_ready:
  g.set_process(false);g.set_physics_process(false);valid_body(g.athlete.anatomical_model,"reopened local athlete");ck(g.height_cm==178 and int(g.physique.tone)==4 and g.hairstyle==0 and g.growth==prior_growth and g.records==prior_records and g.outfit==old_outfit,"existing exact career metadata survives D7 reload")
  await g.leave_to_menu();await process_frame
 var f:=FileAccess.open(args[0],FileAccess.WRITE);f.store_string(JSON.stringify({"checks":checks,"failures":fails,"rows":rows}));f.close();print("D7_DEFAULT_WITNESS ",checks," checks failures=",fails.size());app.queue_free();await process_frame;quit(0 if fails.is_empty() else 2)
