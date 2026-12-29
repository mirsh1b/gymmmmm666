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
 for n in 10:
  await process_frame;await RenderingServer.frame_post_draw
 var times:Array=[]
 var draws:Array=[]
 for n in 12:
  var t:=Time.get_ticks_usec()
  await process_frame;await RenderingServer.frame_post_draw
  times.append((Time.get_ticks_usec()-t)/1000.)
  draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
 times.sort();draws.sort()
 var im:=root.get_texture().get_image()
 ck(im!=null and not im.is_empty() and im.get_width()>=940 and im.get_height()>=530 and im.save_png(out.path_join(name+".png"))==OK,"Actual unscaled native viewport "+name)
 print("MICRO_FRAME ",side," ",name," px=",im.get_size()," p50=",times[6]," p95=",times[11]," draw_calls=",draws[6])
func go()->void:
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--side="):side=arg.trim_prefix("--side=")
  if arg.begins_with("--png="):out=arg.trim_prefix("--png=")
  if arg=="--validate-only":validate_only=true
 if not side in ["before","after"] or out.is_empty() or (DisplayServer.get_name()=="headless" and not validate_only):
  push_error("Native side/output required");quit(2);return
 seed(42872)
 var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
 var path:="user://microdetail-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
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
 print("MICRO_GEOMETRY side=",side," vertices=",original.size()," shape_hash=",hash.finish().hex_encode()," groups=",body.physique.groups," fat=",body.physique.fat," mass=",g.body_mass()," 44=",body.rig.get_bone_count()," 39=",body.cz_d7_visual.render_rig.get_bone_count())
 ck(original.size()==19679 and skin.mesh.get_blend_shape_count()==71 and body.body.mesh==null,"Exact underlying production mesh")
 ck((skin.get_active_material(0) as ShaderMaterial).shader.code.contains("micro_reorient")== (side=="after"),"Actual microdetail candidate shader only after")
 if validate_only:
  print("MICRO_VALIDATE_END side=",side," checks=",checks," errors=",failures)
  app.queue_free();await frames(3);quit(1 if failures else 0);return
 DirAccess.make_dir_recursive_absolute(out)
 root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(1280,720)
 DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
 await frames(4)
 print("MICRO_RENDER backend=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," viewport=",root.size)
 ck(RenderingServer.get_current_rendering_method()=="forward_plus","Forward+ native backend")
 # Current physical physique, full silhouette and regional skin in identical
 # real world illumination. Side-lit face/ear, arms/abs, quadriceps/calf.
 var o:Vector3=a.position
 await snap(y,o,"full_athlete",Vector3(1.05,1.10,-3.0),Vector3(0,1.04,0),2.24)
 await snap(y,o,"face_ear",Vector3(1.10,1.74,-1.35),Vector3(0,1.75,0),.44)
 await snap(y,o,"torso_forearms",Vector3(.66,1.29,-3.),Vector3(0,1.30,0),.93)
 await snap(y,o,"lower_legs",Vector3(1.15,.62,-3.),Vector3(0,.61,0),1.25)
 # Detailed shoulder surface at an identical angle; Low uses that exact
 # camera, no new material samples, no geometry or UI modifications.
 await snap(y,o,"shoulder_micro_high",Vector3(.42,1.47,-1.7),Vector3(.20,1.45,0),.44)
 body.apply_skin_quality(0,true)
 await snap(y,o,"shoulder_micro_low",Vector3(.42,1.47,-1.7),Vector3(.20,1.45,0),.44)
 ck(int((skin.get_active_material(0) as ShaderMaterial).get_shader_parameter("detail_level"))==0 and original==D7.vertices(body,true),"Low quality actual shader parameter; exact geometry unaffected")
 print("MICRO_END side=",side," checks=",checks," errors=",failures)
 app.queue_free();await frames(3);quit(1 if failures else 0)
