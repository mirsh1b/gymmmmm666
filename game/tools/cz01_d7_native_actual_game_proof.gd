extends SceneTree
## Proof-only. Real startup, fresh private QA career, actual park, actual HUD
## and actual viewport. This is not a studio or a generated anatomy picture.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
var app;var g;var out:String
func _initialize()->void:call_deferred("go")
func fail(message:String)->void:
 push_error(message);quit(2)
func go()->void:
 var args:=OS.get_cmdline_user_args()
 if args.size()<4:fail("native proof expects OUT cm kg developed/migrated");return
 if DisplayServer.get_name()=="headless":fail("Native viewport required: headless is not visual evidence");return
 if not OS.get_user_data_dir().contains("dvor-d7-native-qa"):fail("Use isolated dvor-d7-native-qa user data");return
 out=args[0];var cm:int=int(args[1]);var kg:int=int(args[2]);var profile:String=args[3]
 if not cm in [167,178,195] or not kg in [50,100,130] or not profile in ["developed","migrated"]:fail("invalid native proof fixture");return
 var candidate:bool=args.has("--cz-d7-candidate")
 root.size=Vector2i(1280,720);DisplayServer.window_set_size(Vector2i(1280,720))
 if DirAccess.make_dir_recursive_absolute(out)!=OK:fail("native proof output directory");return
 seed(42872);app=Start.instantiate();var folder:="user://native_case_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()];app.store=Slots.new(folder,folder+"/unused.json")
 var growth:Array=[];growth.resize(6);growth.fill((kg-50.)/50.)
 var fixture:={"nickname":"D7 QA","height_cm":cm,"growth":growth,"physique":{"fat":12.,"tone":2},"version":11,"yard_population":1,"strength":[160,160,160,160,160,160],"endurance":[120,120,120,120,120,120],"explosive_power":140.,"grip_strength":290.,"grip_endurance":180.}
 if profile=="developed":
  var full:Array=[];full.resize(16);full.fill((kg-50.)/50.);fixture.physique.groups=full
 if app.store.write_slot(0,fixture)!=OK:fail("native slot write failed");return
 root.add_child(app);await process_frame;await app.start_slot(0);g=app.game
 if not is_instance_valid(g) or not g.session_ready:fail("native actual career failed");return
 g.set_process(false);g.set_physics_process(false)
 var body=g.athlete.anatomical_model
 if not body.loaded or g.height_cm!=cm or absf(g.body_mass()-kg)>.001:fail("actual physique differs");return
 var place:=Vector3(4.5,0,5.2)
 if not g.floor_training_safe(place):fail("actual level yard point not safe");return
 g.walk_pos=place;g.athlete.position=place;g.athlete.rotation.y=0.;g.refresh_hud()
 for n in 10:
  g._physics_process(1./60.);g._process(1./60.);body.finish_pose_frame();body.wait_tissue()
 var d7_active:bool=is_instance_valid(body.cz_d7_visual) and body.cz_d7_visual.valid
 if d7_active!=candidate:fail("actual model flag/fallback differs");return
 if candidate:
  var cz=body.cz_d7_visual
  if body.body.layers!=0 or not cz.shape_mesh.is_visible_in_tree() or cz.render_rig.get_bone_count()!=39 or cz.shape_mesh.get_blend_shape_count()!=71:fail("actual D7 visible state mismatch");return
 elif body.body.layers==0:fail("legacy proof is hidden");return
 # Freeze only the QA camera at each matched angle of the real yard, while
 # retaining the actual map, lighting, equipment, player and UI.
 g.yard.set_process(false)
 var camera:Camera3D=g.yard.camera;camera.make_current();camera.fov=32.
 var target:Vector3=g.athlete.global_position+Vector3(0,cm*.005,0)
 var prefix:="D7" if candidate else "legacy";var shots:Array=[]
 for pair in [["front",Vector3(2.4,.28,-3.9)],["side",Vector3(4.6,.24,0)],["back",Vector3(2.4,.28,3.9)]]:
  camera.global_position=target+Vector3(pair[1]);camera.look_at(target,Vector3.UP)
  for n in 6:
   await process_frame;await RenderingServer.frame_post_draw
  var img:=root.get_texture().get_image()
  if img==null or img.is_empty() or img.get_width()<900 or img.get_height()<500:fail("native viewport returned no actual frame");return
  var path:String=out+"/%s_%d_%d_%s_%s.png"%[prefix,cm,kg,profile,pair[0]]
  if img.save_png(path)!=OK:fail("native PNG save failed");return
  shots.append({"path":path,"width":img.get_width(),"height":img.get_height()})
 var file:=FileAccess.open(out+"/%s_%d_%d_%s.json"%[prefix,cm,kg,profile],FileAccess.WRITE)
 file.store_string(JSON.stringify({"cm":cm,"kg":kg,"profile":profile,"d7_active":d7_active,"legacy_layers":body.body.layers,"actual_player":true,"renderer":RenderingServer.get_current_rendering_method(),"display":DisplayServer.get_name(),"shots":shots}));file.close()
 print("D7_NATIVE_ACTUAL_GAME ",prefix," ",cm,"/",kg," shots=",shots.size()," display=",DisplayServer.get_name()," renderer=",RenderingServer.get_current_rendering_method())
 await g.leave_to_menu();await process_frame;app.queue_free();await process_frame;quit(0)
