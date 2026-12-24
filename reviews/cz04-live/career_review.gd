extends SceneTree
# Three exercises through actual solo input. Only the starting walking position and
# the review camera are staged; no pose, outcome, mount flag or count is injected.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const L=preload("res://station_layout.gd")
const DT:=1./60.
var app
var g
var dir:=OS.get_environment("CZ_CAPTURE_DIR")
var variant:=OS.get_environment("CZ_VARIANT")
var cap:=not dir.is_empty()
var cam:Camera3D
var logdata:Array=[]
var pictures:=0
func _initialize()->void:call_deferred("go")
func fail(s:String)->void:push_error(s);quit(2)
func key(k:Key,on:bool)->void:
 var ev:=InputEventKey.new();ev.keycode=k;ev.physical_keycode=k;ev.pressed=on;Input.parse_input_event(ev);Input.flush_buffered_events()
func step(n:int)->void:
 for i in n:g._physics_process(DT)
func snap(tag:String)->void:
 if not cap:return
 await process_frame;await RenderingServer.frame_post_draw
 var im:=root.get_texture().get_image()
 if im==null or im.get_size()!=Vector2i(832,560):fail("Bad framebuffer "+tag);return
 im.convert(Image.FORMAT_RGB8);var err:=im.save_png(dir.path_join(tag+".png"));if err!=OK:fail("PNG "+tag);return
 pictures+=1
func close_view(at:Vector3,ex:int,detail:bool)->void:
 var focus:=at+Vector3(0,.65,.0);var d:=Vector3(1.7,.73,-1.85);var size:=2.5
 if ex==6:focus=at+Vector3(0,.80,.10);d=Vector3(2.40,.77,-1.68);size=2.46
 if ex==28:focus=at+Vector3(0,1.58,0);d=Vector3(2.3,.32,-1.68);size=3.10
 if detail: size*=.64
 cam.size=size;cam.global_position=focus+d;cam.look_at(focus);cam.make_current()
func go()->void:
 if cap and (RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="vulkan"):fail("Require native Vulkan for real captures");return
 if cap:DirAccess.make_dir_recursive_absolute(dir)
 seed(823419);app=Start.new();var fresh:="user://cz4-review-"+str(Time.get_ticks_usec());app.store=Slots.new(fresh,fresh+"/unused.json");root.add_child(app)
 for f in 3:await process_frame
 await app.start_slot(0,"Проверка");g=app.game
 for f in 4:await process_frame
 if not g or not g.session_ready:fail("No fresh career");return
 var body=g.athlete.anatomical_model
 var cz=body.get_node_or_null("CZ03Playable")
 if not cz or not cz.ready_for_live or body.rig.get_bone_count()!=44:fail("Real selected athlete missing");return
 var mesh:MeshInstance3D=cz.skin_surface
 var active:Skeleton3D=mesh.get_node(mesh.skeleton)
 var expected:=72 if variant=="r4" else 44
 if mesh.skin.get_bind_count()!=expected or active.get_bone_count()!=expected:fail("Wrong visible skin palette: "+str([expected,active.get_bone_count(),mesh.skin.get_bind_count()]));return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1280,720);root.content_scale_factor=1.;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND;root.size=Vector2i(832,560)
 g.set_process(false);g.set_physics_process(false)
 cam=Camera3D.new();g.add_child(cam);cam.projection=Camera3D.PROJECTION_ORTHOGONAL
 for ex:int in [1,6,28]:
  var sid:int=L.TYPES.find(ex)
  var at:Vector3=L.FLOOR_POINTS[1] if ex==1 else L.center(sid)
  var p:=at if ex==1 else at+Vector3(0,0,.93)
  g.walk_pos=p;g.athlete.position=p;step(5);g.hud_root.show();g.yard.camera.make_current()
  var enter:=KEY_F if ex==1 else KEY_E
  key(enter,true);step(1);key(enter,false)
  for n in 110:
   step(1)
   if n==17:close_view(at,ex,false);await snap("%02d-entry"%ex)
  if not g.mounted or g.exercise!=ex:fail("Real mount failed "+str([ex,g.mounted,g.exercise,g.station_id,g.message]));return
  g.yard.camera.make_current();await snap("%02d-game-camera"%ex)
  g.hud_root.hide();close_view(at,ex,false);await snap("%02d-ready"%ex)
  key(KEY_SPACE,true)
  var high:=false
  for n in 360:
   step(1)
   if n==12:close_view(at,ex,true);await snap("%02d-effort"%ex)
   if g.reached_top or g.failed:high=g.reached_top;break
  close_view(at,ex,false);await snap("%02d-peak"%ex)
  key(KEY_SPACE,false)
  for n in 360:
   step(1)
   if g.reps>0 or g.failed:break
  logdata.append({"exercise":ex,"station":g.station_id,"real_clean_reps":g.reps,"failed":g.failed,"reached_top":high,"message":g.message})
  g.hud_root.show();g.yard.camera.make_current();await snap("%02d-result"%ex)
  print("REAL SOLO VIEW ",ex," mounted=",g.mounted," reps=",g.reps," failed=",g.failed," top=",high," message=",g.message)
  if g.reps!=1 or g.failed:fail("Working rep not achieved through input: "+str(ex));return
  key(KEY_E,true);step(1);key(KEY_E,false);step(145)
  if g.mounted:fail("Real exit failed "+str(ex));return
 if cap:
  var fp:=FileAccess.open(dir.path_join("receipt.json"),FileAccess.WRITE);fp.store_string(JSON.stringify({"revision":OS.get_environment("CZ_SHA"),"rendering":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"images":pictures,"control_bones":44,"skin_palette":expected,"actual_player":str(g.athlete.get_path()),"traces":logdata},"  "));fp.close()
 print("REAL SOLO COMPLETE ",variant," receipts=",logdata.size()," PNG=",pictures," control=44 skin=",expected)
 # Use the same save/leave/menu/quit sequence as the ordinary user's game.
 await app.request_quit()
