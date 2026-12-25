extends SceneTree
# Original renderer on the actual yard. Diagnostic shadow-isolated cameras
# are separate from regular Ultra sunlight and weather examples.
const Yard=preload("res://yard.gd")
var dest:=""
var bad:=false
func _initialize()->void:call_deferred("go")
func capture(y:Node,p:String,coords:Array)->Dictionary:
 for k in 6:
  await process_frame;await RenderingServer.frame_post_draw
 var img:=root.get_texture().get_image()
 if img==null or img.get_width()!=900 or img.get_height()!=540 or img.save_png(dest.path_join(p+".png"))!=OK:
  push_error("Missing native frame "+p);bad=true;return {}
 var measured:=[]
 for world:Vector3 in coords:
  var uv:Vector2=y.camera.unproject_position(world)
  if uv.x<7 or uv.x>893 or uv.y<7 or uv.y>533 or y.camera.is_position_behind(world):
   push_error("Ground witness is outside the actual camera "+str([p,world,uv]));bad=true
  measured.append([uv.x,uv.y])
 return {"pixels":measured,"resolution":[img.get_width(),img.get_height()]}
func go():
 if not OS.has_feature("windows") or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus":
  push_error("Native Forward+ required");quit(2);return
 dest=OS.get_environment("CONTACT_OUT").replace("\\","/")
 if dest.is_empty():push_error("Missing output");quit(2);return
 DirAccess.make_dir_recursive_absolute(dest)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.borderless=true;root.min_size=Vector2i.ZERO;root.size=Vector2i(900,540)
 var y:=Yard.new();root.add_child(y);y.set_process(false);y.camera.near=.025
 var candidate:bool=OS.get_environment("CONTACT_SIDE")=="candidate"
 var mat:ShaderMaterial=y.weather.surfaces[1]
 y.weather.set_quality(3);y.weather.set_graphics_option("scale",2);root.use_taa=false
 var cases=[
  ["01-bar-anchor-isolated",Vector3(-1.22,.85,1.52),Vector3(-1.22,.025,.38),[Vector3(-1.27,.026,.214),Vector3(-1.22,.026,.214),Vector3(-1.17,.026,.214),Vector3(-.9,.026,.64),Vector3(-1.5,.026,.64)],true,0],
  ["02-dip-foot-isolated",Vector3(2.40,.73,2.50),Vector3(2.40,.025,1.24),[Vector3(2.38,.026,1.015),Vector3(2.40,.026,1.025),Vector3(2.43,.026,1.015),Vector3(2.55,.026,1.50),Vector3(2.15,.026,1.48)],true,0],
  ["03-ring-anchor-isolated",Vector3(-17.45,.84,5.08),Vector3(-17.45,.025,3.98),[Vector3(-17.49,.026,3.747),Vector3(-17.45,.026,3.747),Vector3(-17.41,.026,3.747),Vector3(-17.72,.026,4.27),Vector3(-17.10,.026,4.27)],true,0],
  ["04-yard-normal-ultra",Vector3(5.,2.8,7.2),Vector3(0.,1.15,0.),[],false,0],
  ["05-wet-court-normal-ultra",Vector3(0.60,1.95,2.30),Vector3(-1.22,.43,0.),[],false,1]
 ]
 var witness:Dictionary={}
 for row:Array in cases:
  y.weather.set_world_environment(row[5],2,12.,.9 if row[5]==1 else 0.,0.)
  y.park.set_visuals(3,row[5]);y.sync_time_visuals()
  # Isolate diffuse grounding by disabling the direction cast shadow only
  # for the first 3 comparison scenes. Last 2 use actual Ultra graphics.
  y.weather.sun.shadow_enabled=not row[4]
  y.camera.position=row[1];y.camera.look_at(row[2]);y.camera.make_current();y.weather.follow(row[2])
  if candidate:mat.set_shader_parameter("station_contact_enabled",false)
  var before:=await capture(y,row[0]+("_off" if candidate else "_reference"),row[3])
  if candidate:
   mat.set_shader_parameter("station_contact_enabled",true)
   var after:=await capture(y,row[0]+"_on",row[3])
   if before!=after:push_error("Camera moved during the paired native exposure");bad=true
  witness[row[0]]=before
  if y.camera.global_position.distance_to(row[1])>.001:push_error("Camera drifted");bad=true
  if bad:quit(2);return
  print("GROUND_CAMERA ",row[0]," eye=",row[1]," target=",row[2])
 var f:=FileAccess.open(dest.path_join("camera.json"),FileAccess.WRITE);if not f:quit(2);return
 f.store_string(JSON.stringify(witness," "));f.close()
 print("GROUND_NATIVE ",("candidate 10" if candidate else "reference 5")," original frames ",RenderingServer.get_video_adapter_name())
 y.free();quit()
