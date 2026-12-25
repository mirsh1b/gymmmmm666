extends SceneTree
# Original real yard, real metal cylinders, authored fixed close/medium cameras, no substitutions.
const Yard=preload("res://yard.gd")
func _initialize():call_deferred("go")
func go():
 if not OS.has_feature("windows") or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus":push_error("Native Forward+ required");quit(2);return
 var dest:=OS.get_environment("METAL_REVIEW_OUT").replace("\\","/");DirAccess.make_dir_recursive_absolute(dest)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.borderless=true;root.min_size=Vector2i.ZERO;root.size=Vector2i(850,500)
 var y:=Yard.new();root.add_child(y);y.set_process(false);y.camera.near=.01
 var cases=[
  ["01-warm-pull-grip",Vector3(.32,2.88,.18),Vector3(.30,2.65,0),0,3],
  ["02-noon-bar",Vector3(.64,3.09,.93),Vector3(.28,2.65,0),0,2],
  ["03-rain-dip",Vector3(2.17,1.31,-.02),Vector3(2.4,1.2,.03),1,2],
  ["04-silver-dip",Vector3(-10.48,1.46,-.57),Vector3(-10.05,1.2,-.12),0,2]]
 y.weather.set_quality(2)
 for c in cases:
  y.weather.set_weather(c[3]);y.weather.set_time_mode(c[4]);y.park.set_visuals(2,c[3]);y.sync_time_visuals();y.weather.follow(c[2])
  y.camera.position=c[1];y.camera.look_at(c[2]);y.camera.make_current()
  for k in 5:await process_frame;await RenderingServer.frame_post_draw
  var img:=root.get_texture().get_image()
  if img==null or img.get_width()<800 or img.get_height()<450 or img.save_png(dest.path_join(c[0]+".png"))!=OK:push_error("Missing native frame "+c[0]);quit(2);return
  print("METAL_VIEW ",c[0]," ",img.get_size()," camera=",c[1]," aim=",c[2])
 print("METAL_NATIVE 4 original yard views | ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name());quit()
