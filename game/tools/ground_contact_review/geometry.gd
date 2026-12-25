extends SceneTree
# Diagnostic only: the source MeshInstances, movement boundaries and generated
# scalar atlas. A headless image is data, never a gameplay screenshot.
const Yard=preload("res://yard.gd")
const S=preload("res://station_layout.gd")
func _initialize()->void:call_deferred("go")
var bad:=0;var tests:=0
func ck(ok:bool,reason:String):
 tests+=1
 if not ok:
  bad+=1
  if bad<12:push_error(reason)
func sha(s:Variant)->String:return var_to_str(s).sha256_text()
func value(a,p:Vector2)->float:
 var o:Vector2=(p-a.bounds.position)/a.bounds.size*Vector2(a.baked.get_size())
 var i:=Vector2i(clampi(floori(o.x),0,a.baked.get_width()-1),clampi(floori(o.y),0,a.baked.get_height()-1))
 return a.baked.get_pixelv(i).r
func min_dist(a,p:Vector2)->float:
 var d:=INF
 for st:Dictionary in a.footprints:d=minf(d,a.distance(p,st))
 return d
func go():
 var y:=Yard.new();root.add_child(y);y.set_process(false)
 var meshes:=[];var labels:=0
 for n in y.get_children():
  if n is MeshInstance3D and n.mesh!=null:meshes.append([n.mesh.get_class(),n.transform,n.mesh.get_aabb()])
  elif n is Label3D:labels+=1
 var blocked:=PackedByteArray()
 for i in range(-95,66):
  for j in range(-16,61):
   var p:=Vector3(float(i)*.2,0,float(j)*.2)
   blocked.append(int(S.blocked(p) or y.park.blocked(p)))
 var batches:=[]
 for n in y.park.render_batches:batches.append([n.multimesh.mesh.get_class(),n.multimesh.instance_count])
 var h:={"real_mesh_count":meshes.size(),"static_mesh_sha":sha(meshes),"park_obstacle_count":y.park.obstacles.size(),
 "park_obstacles_sha":sha(y.park.obstacles),"camera_solids_sha":sha(y.park.camera_solids),"collision_sample_sha":blocked.hex_encode().sha256_text(),"collision_samples":blocked.size(),"render_batches":batches.size(),"batch_signature":sha(batches),"park_total":y.park.instance_count,"labels":labels}
 var candidate:bool="--candidate" in OS.get_cmdline_user_args()
 if candidate:
  var a=y.get("station_contact_atlas")
  ck(a!=null,"Missing actual fixed-station material atlas")
  if a==null:quit(2);return
  var round:=0;var square:=0;var center_min:=1.;var edge_max:=0.;var dark_area:=0;var outside:=0.;var within:=0
  for s:Dictionary in a.footprints:
   round+=int(s.kind==1);square+=int(s.kind==0)
   var c:Vector2=s.center;center_min=minf(center_min,value(a,c));ck(value(a,c)>.94,"Footprint must cover a real base")
   for k in range(8):
    var direction:=Vector2.from_angle(k*TAU/8.)
    for distance in [.02,.09,.18,.27,.39]:
     var p:Vector2=c+direction*(maxf(s.half.x,s.half.y)+distance)
     var d:=min_dist(a,p);var v:=value(a,p)
     if d>=.34:ck(v==0.,"Mask leaked beyond apron");outside=maxf(outside,v)
     if d>.055 and d<.10:edge_max=maxf(edge_max,v);within+=1
  var data:PackedByteArray=a.baked.get_data()
  for i in a.baked.get_width()*a.baked.get_height():dark_area+=int(data[i]>0)
  ck(round==30 and square==14,"Expected exact five bars/five dips/ring stand render supports")
  ck(within>10 and edge_max>.1 and edge_max<.65,"The close penumbra is present but not an opaque decal")
  ck(dark_area>0 and float(dark_area)/(a.baked.get_width()*a.baked.get_height())<.06,"Contact shade cannot carpet the court")
  var enabled:=0
  for m:ShaderMaterial in y.weather.surfaces:enabled+=int(m.get_shader_parameter("station_contact_enabled")==true)
  ck(enabled==1 and y.weather.surfaces[1].get_shader_parameter("station_contact_map")==a.texture,"Only outdoor rubber gets atlas")
  ck(a.texture.get_width()==1280 and a.baked.has_mipmaps(),"Exact atlas and mip chain")
  h.atlas={"round_bases":round,"rectangular_bases":square,"centers_min":center_min,"outside_max":outside,"apron_mid_max":edge_max,
   "texels":a.baked.get_size().x*a.baked.get_size().y,"nonzero_texels":dark_area,"memory_bytes_including_mips":data.size(),"build_ms":a.elapsed_us/1000.,"raw_sha":data.hex_encode().sha256_text(),"footprints":a.footprints.map(func(x):return {"center":[x.center.x,x.center.y],"half":[x.half.x,x.half.y],"round":x.kind,"geometry":x.shape,"height":x.height})}
 h.bad=bad;h.tests=tests
 print("CONTACT_GEOMETRY ",JSON.stringify(h));y.free();quit(int(bad>0))
