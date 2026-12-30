extends SceneTree
# Native A/B only. Both revisions use the exact same actual saved career,
# game scene, physical camera/light settings and original owned mesh.
const Slots=preload("res://save_slots.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var side:=""
var out:=""
var checks:=0
var failures:=0
var validate_only:=false
func _initialize()->void:call_deferred("go")
func ck(ok:bool,reason:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(reason)
func frames(n:int)->void:
 for i in n:await process_frame
func snap(y,origin:Vector3,name:String,direction:Vector3,aim:Vector3,size:float)->void:
 y.camera.position=origin+direction
 y.camera.look_at(origin+aim)
 y.camera.projection=Camera3D.PROJECTION_ORTHOGONAL
 y.camera.size=size
 y.camera.current=true
 for n in 4:
  await process_frame;await RenderingServer.frame_post_draw
 var times:Array=[]
 var draws:Array=[]
 for n in 6:
  var t:=Time.get_ticks_usec()
  await process_frame;await RenderingServer.frame_post_draw
  times.append((Time.get_ticks_usec()-t)/1000.)
  draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
 times.sort();draws.sort()
 var im:=root.get_texture().get_image()
 ck(im!=null and not im.is_empty() and im.get_width()>=940 and im.get_height()>=530 and im.save_png(out.path_join(name+".png"))==OK,"Actual unscaled native viewport "+name)
 print("LOOK_FRAME ",side," ",name," px=",im.get_size()," p50=",times[3]," p95=",times[5]," draw_calls=",draws[3])
func go()->void:
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--side="):side=arg.trim_prefix("--side=")
  if arg.begins_with("--png="):out=arg.trim_prefix("--png=")
  if arg=="--validate-only":validate_only=true
 if not side in ["before","after"] or out.is_empty() or (DisplayServer.get_name()=="headless" and not validate_only):
  push_error("Native side/output required");quit(2);return
 seed(42872)
 var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
 var path:="user://look-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
 app.store=Slots.new(path,path+"/unused.json")
 var growth:Array=[];growth.resize(6);growth.fill(1.6);var groups:Array=[];groups.resize(16);groups.fill(1.6)
 var fixture:={"nickname":"D7 QA","height_cm":190,"growth":growth,"physique":{"fat":9.,"tone":2,"groups":groups},"version":11,"yard_population":30,"strength":[160,160,160,160,160,160],"endurance":[120,120,120,120,120,120],"explosive_power":140.,"grip_strength":290.,"grip_endurance":180.,"hairstyle":1,"outfit":[0,0,0,0]}
 ck(app.store.write_slot(0,fixture)==OK and app.store.occupied(0) and not app.store.read_slot(0).is_empty(),"Isolated 190cm/130kg fixture saved and readable")
 if failures:app.free();quit(1);return
 root.add_child(app);await frames(4)
 var menu_deadline:=Time.get_ticks_msec()+90000
 while not is_instance_valid(app.menu) and Time.get_ticks_msec()<menu_deadline:await process_frame
 ck(is_instance_valid(app.menu) and app.menu.store.occupied(0),"Actual menu loaded the isolated occupied slot")
 if failures:quit(1);return
 await app.start_slot(0)
 var deadline:=Time.get_ticks_msec()+90000
 while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
 ck(is_instance_valid(app.game) and app.game.session_ready,"Actual saved career startup")
 if failures:quit(1);return
 var g=app.game;var y=g.yard;var a=g.athlete;var body=a.anatomical_model
 var crowd_deadline:=Time.get_ticks_msec()+60000
 while g.npc_crowd.actors.size()<30 and Time.get_ticks_msec()<crowd_deadline:await process_frame
 ck(g.npc_crowd.actors.size()==30 and g.height_cm==190 and absf(g.body_mass()-130.)<.0001 and body.d7_ready(),"Real 30 residents, 190cm/130kg actual D7")
 if failures:quit(1);return
 y.weather.set_quality(2);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();y.park.set_visuals(2,0)
 # Freeze the matched camera scenes after actual game entry; no fake stand.
 app.process_mode=Node.PROCESS_MODE_DISABLED
 # Choose an open middle-court standing location, far from the glass
 # facade and upright apparatus, so the real silhouette is unobstructed.
 # Diagnostic angles of the real player: hide only the CanvasLayer UI.
 a.position=Vector3(0.,.04,10.5);a.rotation_degrees=Vector3.ZERO
 for node in g.get_children():
  if node is CanvasLayer:node.visible=false
 body.apply_skin_quality(3,true);a.walk(0.,0.,growth);body.finish_pose_frame();body.wait_tissue()
 var skin:MeshInstance3D=D7.skin(body)
 var original:=D7.vertices(body,true);var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(original.to_byte_array())
 print("LOOK_GEOMETRY side=",side," vertices=",original.size()," shape_hash=",hash.finish().hex_encode()," groups=",body.physique.groups," fat=",body.physique.fat," mass=",g.body_mass()," 44=",body.rig.get_bone_count()," 39=",body.cz_d7_visual.render_rig.get_bone_count())
 ck(original.size()==19679 and skin.mesh.get_blend_shape_count()==71 and body.body.mesh==null,"Exact underlying production mesh")
 var original_growth:Array=g.growth.duplicate();var original_stats:Array=g.strength.duplicate();var original_wallet:int=g.economy.balance
 var initial_hair:int=g.hairstyle
 # Exercise the actual wardrobe UI rather than calling a mock selector.
 app.process_mode=Node.PROCESS_MODE_INHERIT;g.set_process(false);g.set_physics_process(false)
 var locker:Vector3=g.yard.locker_position+Vector3(0,0,-.65)
 a.position=locker;g.walk_pos=locker;g.open_wardrobe()
 ck(g.wardrobe_open,"Real locker opens at physical position")
 if side=="after":
  ck(g.face_select.item_count==8 and g.beard_select.item_count==5 and g.hair_select.item_count==16,"Actual wardrobe options")
  g.face_select.select(6);g.face_select.item_selected.emit(6)
  g.beard_select.select(4);g.beard_select.item_selected.emit(4)
  ck(body.player_face==6 and body.player_beard==4 and skin.mesh.get_blend_shape_count()==79,"Actual face and beard preview")
 g.hair_select.select(9);g.hair_select.item_selected.emit(9);g.close_wardrobe(false)
 ck(not g.wardrobe_open and g.hairstyle==initial_hair and body.hairstyle==initial_hair,"Esc restores actual original appearance")
 if side=="after":ck(g.player_face==0 and g.player_beard==0 and body.player_face==0 and body.player_beard==0 and skin.mesh.get_blend_shape_count()==71,"Cancel restores original face and beard")
 if not validate_only:
  app.process_mode=Node.PROCESS_MODE_DISABLED
  root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(1280,720)
  DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
  await frames(4)
  ck(RenderingServer.get_current_rendering_method()=="forward_plus","Forward+ native backend")
  DirAccess.make_dir_recursive_absolute(out)
  a.position=Vector3(0.,.04,10.5);a.rotation_degrees=Vector3.ZERO
  for node in g.get_children():
   if node is CanvasLayer:node.visible=false
  var o:Vector3=a.position
  await snap(y,o,"default_face",Vector3(1.05,1.74,-1.7),Vector3(0,1.73,0),.56)
  for spec in [[0,0,1,1,"bald_stubble"],[9,12,4,2,"alternative_moustache"],[10,13,6,4,"long_swept_full_beard"],[2,11,5,3,"crew_goatee"]]:
   body.set_hairstyle(spec[1] if side=="after" else spec[0])
   if side=="after":body.call("set_player_look",spec[2],spec[3])
   await snap(y,o,spec[4],Vector3(.80,1.75,-1.8),Vector3(0,1.73,0),.56)
  body.set_hairstyle(13 if side=="after" else 10)
  if side=="after":body.call("set_player_look",6,4)
  await snap(y,o,"long_swept_profile",Vector3(-1.8,1.75,-.20),Vector3(0,1.73,0),.56)
  await snap(y,o,"beard_front",Vector3(0,1.72,-1.8),Vector3(0,1.70,0),.47)
  body.set_hairstyle(12 if side=="after" else 9)
  if side=="after":body.call("set_player_look",4,2)
  await snap(y,o,"moustache_lips_detail",Vector3(.32,1.64,-1.7),Vector3(0,1.64,0),.30)
 # Durable selected ID must survive actual slot/menu restart with original stats.
 app.process_mode=Node.PROCESS_MODE_INHERIT
 a.position=locker;g.walk_pos=locker
 g.open_wardrobe();ck(g.wardrobe_open,"Reopen actual locker")
 var chosen_hair:int=15 if side=="after" else 10
 g.hair_select.select(chosen_hair);g.hair_select.item_selected.emit(chosen_hair)
 if side=="after":
  g.face_select.select(7);g.face_select.item_selected.emit(7)
  g.beard_select.select(4);g.beard_select.item_selected.emit(4)
 g.wardrobe_save.pressed.emit()
 ck(not g.wardrobe_open and g.hairstyle==chosen_hair,"Actual Save look button")
 var saved:Dictionary=app.store.read_slot(0)
 ck(int(saved.get("hairstyle",0))==chosen_hair and saved.growth==original_growth and saved.strength==original_stats and g.economy.balance==original_wallet,"Durable hair and exact original training coordinates/wallet")
 if side=="after":ck(int(saved.get("player_face",-1))==7 and int(saved.get("player_beard",-1))==4,"Durable face/beard")
 await g.leave_to_menu();await frames(3);await app.start_slot(0);g=app.game
 ck(is_instance_valid(g) and g.session_ready and g.hairstyle==chosen_hair,"Actual saved career reopens")
 if side=="after" and is_instance_valid(g):
  var model=g.athlete.anatomical_model
  ck(g.player_face==7 and g.player_beard==4 and model.player_face==7 and model.player_beard==4 and model.cz_d7_visual.shape_mesh.get_blend_shape_count()==79 and int(model.cz_d7_visual.skin_material.get_shader_parameter("beard_style"))==4 and model.cz_d7_visual.addon_hair.visible and model.cz_d7_visual.addon_beard.visible and model.cz_d7_visual.addon_moustache.visible,"Saved face/beard rendered after actual reopen")
 print("LOOK_END side=",side," checks=",checks," errors=",failures)
 app.queue_free();await frames(3);quit(1 if failures else 0)
