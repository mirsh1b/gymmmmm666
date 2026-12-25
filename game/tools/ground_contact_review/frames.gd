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
func debug_texture(y:Node,mat:ShaderMaterial,first:Vector3,name:String,coords:Array)->void:
 var court:MeshInstance3D
 for child in y.get_children():
  if child is MeshInstance3D and child.material_override==mat:court=child;break
 if not is_instance_valid(court):push_error("Missing actual court mesh for diagnostic");bad=true;return
 var program:=Shader.new()
 program.code="""shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;
uniform sampler2D occlusion : filter_linear_mipmap,repeat_disable;
uniform vec4 bounds=vec4(0.,0.,1.,1.);
uniform vec2 marker_red=vec2(0.);
uniform vec2 marker_green=vec2(0.);
uniform vec2 marker_blue=vec2(0.);
uniform bool show_calibration=false;
uniform vec2 span=vec2(1.);
varying vec3 world_pos;
varying vec2 original_local;
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
original_local=VERTEX.xz*vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[2].xyz));}
void fragment(){
 vec2 uv=(world_pos.xz-bounds.xy)/bounds.zw;
 vec2 old=original_local/span+.5;
 float m=texture(occlusion,uv).r;
 vec3 c=vec3(m);
 if(length(old-uv)>.003)c=vec3(.8,m,.0);
 if(show_calibration){
  if(distance(world_pos.xz,marker_red)<.023)c=vec3(1.,.0,.0);
  if(distance(world_pos.xz,marker_green)<.023)c=vec3(.0,1.,.0);
  if(distance(world_pos.xz,marker_blue)<.023)c=vec3(.0,.0,1.);
 }
 ALBEDO=c;
}"""
 var debug:=ShaderMaterial.new();debug.shader=program
 debug.set_shader_parameter("occlusion",mat.get_shader_parameter("station_contact_map"))
 debug.set_shader_parameter("bounds",mat.get_shader_parameter("station_contact_world_bounds"))
 debug.set_shader_parameter("span",mat.get_shader_parameter("pavement_size"))
 for j in 3:
  var world:Vector3=coords[[0,3,4][j]]
  debug.set_shader_parameter(["marker_red","marker_green","marker_blue"][j],Vector2(world.x,world.z))
 court.material_override=debug
 await capture(y,name+"_texture_diagnostic",coords)
 debug.set_shader_parameter("show_calibration",true)
 await capture(y,name+"_calibration_diagnostic",coords)
 print("GROUND_NOMINAL_VIEWPORT ",root.get_visible_rect()," actual=",root.get_texture().get_size()," scale=",root.content_scale_factor," 3d=",root.scaling_3d_scale)

 court.material_override=mat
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
   if row[4]:await debug_texture(y,mat,row[3][0],row[0],row[3])
  witness[row[0]]=before
  if y.camera.global_position.distance_to(row[1])>.001:push_error("Camera drifted");bad=true
  if bad:quit(2);return
  print("GROUND_CAMERA ",row[0]," eye=",row[1]," target=",row[2])
 var f:=FileAccess.open(dest.path_join("camera.json"),FileAccess.WRITE);if not f:quit(2);return
 f.store_string(JSON.stringify(witness," "));f.close()
 print("GROUND_NATIVE ",("candidate 10 + six diagnostics" if candidate else "reference 5")," original frames ",RenderingServer.get_video_adapter_name())
 y.free();quit()
