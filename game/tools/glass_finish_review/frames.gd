extends SceneTree
# Diagnostic, full existing Yard and its six facade slabs; true native color.
const Yard=preload("res://yard.gd")
func _initialize()->void:call_deferred("go")
func go():
 if not OS.has_feature("windows") or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus":
  push_error("Native Forward+ required");quit(2);return
 var folder:=OS.get_environment("GLASS_OUT").replace("\\","/");DirAccess.make_dir_recursive_absolute(folder)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.content_scale_factor=1.0;root.borderless=true;root.min_size=Vector2i.ZERO;root.size=Vector2i(850,510)
 var yard:=Yard.new();root.add_child(yard);yard.set_process(false);yard.camera.near=.04
 var panes:Array[Transform3D]=[]
 for batch in yard.park.render_batches:
  var multimesh:MultiMesh=batch.multimesh
  if multimesh.mesh.material is ShaderMaterial and multimesh.mesh.material.shader.resource_path=="res://campus_glazing.gdshader":
   for i in multimesh.instance_count:panes.append(batch.global_transform*multimesh.get_instance_transform(i))
 if panes.size()!=6:push_error("Expected precisely the six existing panes");quit(2);return
 for pane:Transform3D in panes:
  if absf(pane.basis.z.length()-.028)>.0001 or pane.basis.x.length()<2.8:
   push_error("Existing real solid slab dimensions were altered");quit(2);return
 var cases=[
  ["01-hall-front",Vector3(-5.3,1.92,-1.7),Vector3(-5.3,1.92,-9.),Vector3(-5.3,2.4,-5.),0],
  ["02-hall-oblique",Vector3(-.72,1.92,-3.3),Vector3(-5.3,1.92,-5.),Vector3(-5.3,2.4,-5.),0],
  ["03-hall-inside",Vector3(-5.3,1.92,-8.7),Vector3(-5.3,1.92,-3.),Vector3(-5.3,2.4,-5.),0],
  ["04-grocery-front",Vector3(-4.9,1.9,16.45),Vector3(-10.,1.9,16.45),Vector3(-8.5,1.9,16.45),0],
  ["05-sports-wet",Vector3(4.9,2.05,21.55),Vector3(10.,1.95,21.55),Vector3(8.5,1.9,21.55),1],
  ["06-sport-oblique-wet",Vector3(6.7,1.95,18.75),Vector3(8.5,1.9,21.55),Vector3(8.5,1.9,21.55),1]
 ]
 yard.weather.set_quality(3);yard.weather.set_graphics_option("scale",2);root.use_taa=false
 var witness:Dictionary={}
 for row:Array in cases:
  yard.weather.set_world_environment(row[4],2,12.,.9 if row[4]==1 else 0.,0.)
  yard.park.set_visuals(3,row[4]);yard.sync_time_visuals()
  yard.camera.position=row[1];yard.camera.look_at(row[2]);yard.camera.make_current();yard.weather.follow(row[2])
  var actual:Transform3D=Transform3D.IDENTITY;var found:=false
  for pane:Transform3D in panes:
   if pane.origin.distance_to(row[3])<.12:actual=pane;found=true;break
  if not found:push_error("Named real pane missing "+str(row[3]));quit(2);return
  # The optical fixture lies on the actual cube pane, not a mock object.
  var local:Vector3=actual.affine_inverse()*Vector3(row[1]);var facing:=signf(local.z)
  var frame_normal:Vector3=actual.basis.z.normalized()*facing
  var probes:=[]
  for dx in [-.12,.0,.12]:
   var point:Vector3=actual*Vector3(dx,-.07,.5*facing)
   var uv:Vector2=yard.camera.unproject_position(point)
   if uv.x>14 and uv.x<836 and uv.y>14 and uv.y<496:probes.append([uv.x,uv.y])
  if probes.is_empty():push_error("The real glass was not in camera");quit(2);return
  var cos_view:float=frame_normal.dot((Vector3(row[1])-actual.origin).normalized())
  for i in 6:await process_frame;await RenderingServer.frame_post_draw
  var frame:=root.get_texture().get_image()
  if frame==null or frame.get_size()!=Vector2i(850,510) or frame.save_png(folder.path_join(row[0]+".png"))!=OK:
   push_error("Missing native frame");quit(2);return
  if root.get_visible_rect().size.distance_to(Vector2(frame.get_size()))>.01 or not is_equal_approx(root.content_scale_factor,1.):
   push_error("Logical viewport differs from captured native image; rejected raw projected samples");quit(2);return
  if yard.camera.global_position.distance_to(row[1])>.001:push_error("Camera drifted");quit(2);return
  witness[row[0]]={"cos_to_pane":cos_view,"pixel_probes":probes,"actual_pane_center":[actual.origin.x,actual.origin.y,actual.origin.z],"physical_span":[actual.basis.x.length(),actual.basis.y.length(),actual.basis.z.length()],"viewport_scale":root.content_scale_factor,"logical_size":[root.get_visible_rect().size.x,root.get_visible_rect().size.y],"raw_size":[frame.get_width(),frame.get_height()]}
  print("SLAB_CAMERA ",row[0]," cos=",cos_view," physical size=",witness[row[0]].physical_span)
 var f:=FileAccess.open(folder.path_join("witness.json"),FileAccess.WRITE);if not f:quit(2);return
 f.store_string(JSON.stringify(witness," "));f.close()
 print("SLAB_NATIVE 6 actual panes ",RenderingServer.get_video_adapter_name());yard.free();quit()
