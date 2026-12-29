extends SceneTree
## Matched real career idle; no image generation or replacement actor.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
var checks:=0;var bad:=0;var side:=OS.get_environment("IDLE_SIDE");var output:=OS.get_environment("IDLE_OUT");var native:=OS.get_environment("IDLE_NATIVE")=="1";var imgs:Array=[];var states:Array=[]
func _initialize():call_deferred("go")
func ck(ok:bool,msg:String):
 checks+=1;if not ok:bad+=1;printerr("FAIL ",msg)
func frames(n:int=4):
 for i in n:await process_frame
func take(page:String):
 if not native:return
 await frames(6);root.grab_focus();await frames();RenderingServer.force_draw(true,1./60.);await frames(3);RenderingServer.force_draw(true,1./60.)
 var client:=Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size());var screen:=Rect2i(DisplayServer.screen_get_position(DisplayServer.window_get_current_screen()),DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()))
 ck(screen.encloses(client) and DisplayServer.window_is_focused(),"actual focused Windows client")
 var im:=root.get_texture().get_image();var source:="root framebuffer"
 if im==null or im.is_empty() or im.get_size()!=client.size:im=DisplayServer.screen_get_image_rect(client);source="actual Windows client pixels"
 if im==null or im.is_empty() or im.get_size()!=client.size:ck(false,"actual raster unavailable");return
 var low:=1.;var high:=0.
 for x in range(3,im.get_width(),23):for y in range(3,im.get_height(),23):var l:=im.get_pixel(x,y).get_luminance();low=minf(low,l);high=maxf(high,l)
 ck(high-low>.25,"nonblank native raster")
 var n:="%s-%s-%dx%d.png"%[side,page,client.size.x,client.size.y];var file:=output.path_join(n);ck(im.save_png(file)==OK,"original capture "+n)
 imgs.append({"page":page,"file":n,"source":source,"width":im.get_width(),"height":im.get_height(),"window":[client.size.x,client.size.y],"sha256":FileAccess.get_sha256(file),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"os":OS.get_name()})
func measure(a:Node,profile:Array):
 var m=a.anatomical_model;var c=m.cz_d7_visual;var r:Skeleton3D=c.render_rig;r.force_update_all_bone_transforms();var hh:Transform3D=r.get_bone_global_pose(c.source_id("Head"));var nn:Transform3D=r.get_bone_global_pose(c.source_id("Neck"));var u:Array=[];var knees:Array=[];var shoe_alignment:=0.;var sole:=0.
 for i in 2:
  var label:String=["L","R"][i];var arm:Vector3=r.get_bone_global_pose(c.source_id("UpperArm."+label)).origin;var elbow:Vector3=r.get_bone_global_pose(c.source_id("Forearm."+label)).origin;u.append(rad_to_deg((elbow-arm).normalized().angle_to(Vector3.DOWN)))
  var hi:Vector3=r.get_bone_global_pose(c.source_id("Thigh."+label)).origin;var knee:Vector3=r.get_bone_global_pose(c.source_id("Shin."+label)).origin;var foot:Vector3=r.get_bone_global_pose(c.source_id("Foot."+label)).origin;knees.append(rad_to_deg((knee-hi).normalized().angle_to((foot-knee).normalized())))
  var sr:Skeleton3D=m.shoes.get_node(m.shoes.skeleton) as Skeleton3D;var actual:Transform3D=sr.global_transform*sr.get_bone_global_pose(i);var t:Transform3D=r.global_transform*r.get_bone_global_pose(c.source_id("Foot."+label));shoe_alignment=maxf(shoe_alignment,actual.origin.distance_to(t.origin))
  var bone:int=[7,13][i];var pose:Transform3D=m.rig.get_bone_pose(bone)*m.rig.get_bone_rest(bone).affine_inverse();for point in a.SOLE_PROFILE:var v:Vector3=a.to_global(pose*(m.rest_a[bone]+Vector3(0,point.y,point.x)));sole=maxf(sole,-v.y)
 ck(c.held_frames==0 and maxf(float(u[0]),float(u[1]))<36.,"visible pose solved, no A pose")
 ck(shoe_alignment<.004 and sole<.012,"actual feet grounded and shoes aligned")
 var row:={"profile":profile,"head_up_deg":rad_to_deg(hh.basis.y.normalized().angle_to(Vector3.UP)),"cervical_deg":rad_to_deg((hh.origin-nn.origin).normalized().angle_to(Vector3.UP)),"cervical_sagittal_mm":absf(hh.origin.z-nn.origin.z)*1000.,"upper_arm_deg":u,"knee_flex_deg":knees,"sole_penetration_m":sole,"shoe_alignment_m":shoe_alignment,"idle_clock":a.idle_clock}
 states.append(row);print("NATIVE IDLE ",row)
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-idle-posture-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1024,600)
 if native:root.mode=Window.MODE_WINDOWED;root.borderless=true;await frames();root.size=Vector2i(1024,600);root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await frames()
 for profile in [[167,50.,9.],[178,100.,14.],[190,130.,9.],[195,130.,26.]]:
  seed(23129);var app=Start.instantiate();var folder:="user://idle-posture-%d"%Time.get_ticks_usec();app.store=Slots.new(folder,folder.path_join("unused.json"));root.add_child(app);await frames(2)
  if int(profile[0])==167:await app.start_slot(0,"Спортсмен")
  else:
   var growth:Array=[];growth.resize(6);growth.fill((float(profile[1])-50.)/50.);var groups:Array=[];groups.resize(16);groups.fill(growth[0]);var mastery:Array=[];mastery.resize(34);mastery.fill(5400.0)
   var packet:={"nickname":"Спортсмен","height_cm":profile[0],"growth":growth,"physique":{"fat":profile[2],"tone":2,"groups":groups},"yard_population":1,"version":11,"strength":[240,240,240,240,240,240],"endurance":[180,180,180,180,180,180],"explosive_power":180.,"grip_strength":450.,"grip_endurance":240.,"mastery_work_seconds":mastery};ck(app.store.write_slot(0,packet)==OK,"private saved test physique");await app.start_slot(0)
  var g=app.game;ck(is_instance_valid(g) and g.session_ready and app.store.occupied(0),"actual career ready");if not is_instance_valid(g):quit(1);return
  g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);g.yard.set_process(false);g.yard.weather.set_weather(0);g.yard.weather.set_time_mode(2);g.yard.sync_time_visuals()
  var a=g.athlete;ck(a.anatomical_model.cz_d7_visual.valid,"actual D7 active on entry, not static proxy")
  a.position=Vector3(0,0,31);g.walk_pos=a.position;a.rotation.y=0.;a.idle_clock=0.;a.walk(0.,0.,g.growth);for i in 3:a.walk(1./60.,0.,g.growth);a.anatomical_model.finish_pose_frame();a.anatomical_model.wait_tissue()
  measure(a,[g.height_cm,g.body_mass(),float(g.physique.get("fat",-1.))]);g.hud_root.hide();var camera:Camera3D=g.yard.camera;camera.fov=40.;var focal:Vector3=a.position+Vector3.UP*(float(profile[0])*.0055);camera.global_position=focal+Vector3(.32,.20,-3.3);camera.look_at(focal);camera.current=true
  await take(str(profile[0])+"-"+str(int(profile[1]))+"-full-front")
  var close:Vector3=a.position+Vector3.UP*(float(profile[0])*.00865);camera.fov=34.;camera.global_position=close+Vector3(1.65,.03,-.28);camera.look_at(close);camera.current=true
  await take(str(profile[0])+"-"+str(int(profile[1]))+"-side-neck")
  app.queue_free();await frames(3)
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"images":imgs,"states":states},"\t"));f.close();print("IDLE POSTURE NATIVE ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
