extends SceneTree
# Diagnostic camera review; the first segment uses a real brand new solo career
# and keyboard F/Space. Remaining pose sweeps are labeled scripted and unscored.
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Athlete=preload("res://athlete.gd")
const Yard=preload("res://yard.gd")
const Layout=preload("res://station_layout.gd")
var dest:=OS.get_environment("CZ_CAPTURE_DIR")
var capture:=not dest.is_empty()
var pictures:=0
var rows:Array=[]
var cam:Camera3D
var label:Label
var game
var app
func _initialize()->void:call_deferred("go")
func fail(why:String)->void:push_error(why);quit(2)
func key(k:Key,on:bool)->void:
 var ev:=InputEventKey.new();ev.keycode=k;ev.physical_keycode=k;ev.pressed=on;Input.parse_input_event(ev);Input.flush_buffered_events()
func waitf(n:=3)->void:
 for i in n:await process_frame
func snap(name:String,as_jpg:=false)->void:
 if not capture:return
 await process_frame;await RenderingServer.frame_post_draw
 var im:=root.get_texture().get_image();if im==null or im.is_empty():fail("Missing viewport picture");return
 if im.get_size()!=Vector2i(832,560):fail("Unexpected framebuffer "+str(im.get_size()));return
 im.convert(Image.FORMAT_RGB8)
 var path:=dest.path_join(name)
 var rc:=im.save_jpg(path,.90) if as_jpg else im.save_png(path)
 if rc!=OK:fail("Cannot save "+name);return
 pictures+=1
func setup_text()->void:
 var layer:=CanvasLayer.new();root.add_child(layer);var panel:=ColorRect.new();panel.color=Color(0,0,0,.70);panel.size=Vector2(832,27);layer.add_child(panel);label=Label.new();label.position=Vector2(10,2);label.add_theme_font_size_override("font_size",16);panel.add_child(label)
func place_cam(at:Vector3,target:Vector3,extent:float)->void:
 cam.size=extent;cam.position=at;cam.look_at(target);cam.make_current()
func go()->void:
 if capture:
  if RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="vulkan":fail("Real native Vulkan required for PNG");return
  for sub in ["career","poses","gallery","film"]:DirAccess.make_dir_recursive_absolute(dest.path_join(sub))
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(832,560);root.scaling_3d_scale=1.;root.msaa_3d=Viewport.MSAA_DISABLED
 seed(823419);app=Start.new();var d:="user://czcheck-%s"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await waitf()
 await app.start_slot(0,"Тест CZ");game=app.game
 if not game or not game.session_ready or not game.athlete.anatomical_model.cz_playable.ready_for_live:fail("Missing CZ in actual fresh solo career");return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1280,720);root.content_scale_factor=1.;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND;root.size=Vector2i(832,560);await waitf(4)
 game.set_process(false);game.set_physics_process(false)
 game.walk_pos=Layout.FLOOR_POINTS[1];game.athlete.position=game.walk_pos;game.refresh_hud();await waitf()
 key(KEY_F,true);game._physics_process(1./60.);key(KEY_F,false)
 for k in 120:game._physics_process(1./60.)
 if not game.mounted or game.active or game.exercise!=1:fail("F did not mount real mat");return
 await snap("career/01-floor-F.png");key(KEY_SPACE,true)
 for k in 300:
  game._physics_process(1./60.)
  if game.reached_top or game.failed:break
 await snap("career/02-floor-Space-top.png");key(KEY_SPACE,false)
 for k in 300:
  game._physics_process(1./60.)
  if game.reps>0 or game.failed:break
 if not game.active or game.reps!=1:fail("Actual clean floor repetition failed");return
 await snap("career/03-floor-clean-rep.png")
 var names:Array=game.NAMES.duplicate()
 print("FRESH CAREER actual CZ ",game.athlete.anatomical_model.cz_playable.parts.size()," parts; F/Space, ID",game.exercise,", reps=",game.reps)
 app.queue_free();await waitf(4)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(832,560);await waitf(4)
 var yard=Yard.new();root.add_child(yard);yard.set_process(false);yard.set_process_unhandled_input(false)
 var a=Athlete.new();root.add_child(a)
 cam=Camera3D.new();root.add_child(cam);cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.current=true
 setup_text()
 var cz=a.anatomical_model.cz_playable
 for kg in [50,100,130]:
  var frac:float=(float(kg)-50.)/50.;var g:Array=[frac,frac,frac,frac,frac,frac];var reg:Array=[];reg.resize(16);reg.fill(frac)
  a.set_height_cm(178);a.anatomical_model.set_physique({"fat":12.,"tone":3,"groups":reg},g);a.position=Layout.FLOOR_POINTS[4]
  for k in 30:a.walk(1./60.,0.,g)
  var focus:Vector3=a.position+Vector3(0,.94,0)
  for angle in [0,35,180]:
   place_cam(focus+Vector3(0,.05,-4).rotated(Vector3.UP,deg_to_rad(angle)),focus,2.13)
   label.text="CZ-03 · реальный игровой меш · %d кг / 12%% · %d°"%( [kg,angle] )
   await snap("gallery/%d-%03d.png"%[kg,angle])
 var g:Array=[1.,1.,1.,1.,1.,1.];var reg:Array=[];reg.resize(16);reg.fill(1.);a.anatomical_model.set_physique({"fat":12.,"tone":3,"groups":reg},g)
 var film_id:=0
 for ex in 34:
  var family:=Layout.family(ex);var at:Vector3=Layout.FLOOR_POINTS[1] if family<0 else Layout.center(Layout.TYPES.find(family))
  a.position=at
  var focus:Vector3=at+Vector3(0,1.51 if family in [0,28] else (.70 if family in [-1,6] else 1.15),0)
  var eye:=Vector3(2.85,.46,-2.62);var extent:=3.50 if family in [0,28] else 2.90
  if family==6:eye=Vector3(2.1,1.55,2.4)
  place_cam(focus+eye,focus,extent);var full:bool=ex in [0,5,6,16,24,28]
  var indices:=30 if full else 3;var mass:float=40. if ex==6 or ex==22 else (10. if ex>=23 and ex<=27 else 0.)
  for q in indices:
   var t:=float(q)/maxf(1,indices-1);var phase:=.5-.5*cos(TAU*t)
   if not full:phase=[.0,.62,1.][q]
   for sub in 4:a.pose(ex,phase,0.,.97,mass,g,1 if ex==0 else 0,false,1.,1./60.,ex,1.65)
   for joint in 44:
    if not a.anatomical_model.rig.get_bone_global_pose(joint).is_finite():fail("Nonfinite actual rig");return
   label.text="Диагностика, без счёта · %02d %s · 100 кг / 12%% · %d%% движения"%[ex,str(names[ex]),roundi(100.*phase)]
   if full:
    await snap("film/%04d.jpg"%film_id,true);film_id+=1
   if q==0 or q==(roundi((indices-1)*.5) if full else 2):await snap("poses/%02d-%02d.png"%[ex,q])
  rows.append({"exercise":ex,"name":str(names[ex]),"station_family":family,"swept_phases":indices,"skinned_meshes":cz.parts.size(),"authoritative_bones":a.anatomical_model.rig.get_bone_count()})
 if capture:
  var fp:=FileAccess.open(dest.path_join("receipt.json"),FileAccess.WRITE);fp.store_string(JSON.stringify({"revision":OS.get_environment("CZ_SHA"),"rendering":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"images":pictures,"actual_career_reps":1,"exercises":rows}, "  "));fp.close()
 print("CZ NATIVE REVIEW CASES ",rows.size()," MOVIE ",film_id," SAVED ",pictures,"; no claims about biomechanical acceptance")
 quit(0 if rows.size()==34 and film_id==180 and (not capture or pictures==260) else 7)
