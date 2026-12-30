extends RefCounted
## QA only. Export the *actual* skinned arm and true two support cylinders
## from a mounted game. Neutral-colour offline raster is not a game screenshot.
const D=preload("res://tools/d7_render_contract.gd")
const Layout=preload("res://station_layout.gd")
static func xyz(v:Vector3)->Array:return [v.x,v.y,v.z]
static func geometry(game,root_path:String,phase:String,source:String)->bool:
 if game.exercise!=5 or not game.mounted or game.station_id<0:return false
 var center:Vector3=Layout.center(game.station_id);var m=game.athlete.anatomical_model
 var body:=D.skin(m);var verts:=D.vertices(m,true);var owners:=D.owners(m)
 var a:Array=body.mesh.surface_get_arrays(0);var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
 var points:Array=[];var tris:Array=[];var use:Dictionary={}
 for t in range(0,idx.size(),3):
  var hits:=0
  for k in 3:
   var name:String=owners[idx[t+k]]
   if name.ends_with(".L") and name.get_slice(".",0).get_slice("_",0) in ["UpperArm","Forearm","Hand","Thumb","Index","Middle","Ring","Little"]:hits+=1
  if hits!=3:continue
  var face:Array=[]
  for k in 3:
   var id:=int(idx[t+k])
   if not use.has(id):use[id]=points.size();points.append(xyz(m.to_global(verts[id])-center))
   face.append(use[id])
  tris.append(face)
 var rails:Array=[]
 for n in game.yard.get_children():
  if not (n is MeshInstance3D and n.mesh is CylinderMesh):continue
  var rail:MeshInstance3D=n
  if rail.global_position.distance_to(center)>=2.8 or absf(rail.global_basis.y.y)>.01 or rail.mesh.height<1.6 or absf(rail.mesh.top_radius-.035)>.0001:continue
  var ra:Array=rail.mesh.surface_get_arrays(0);var rv:PackedVector3Array=ra[Mesh.ARRAY_VERTEX];var ri:PackedInt32Array=ra[Mesh.ARRAY_INDEX]
  var q:Array=[];for v in rv:q.append(xyz(rail.to_global(v)-center))
  var tri:Array=[];for ti in range(0,ri.size(),3):tri.append([ri[ti],ri[ti+1],ri[ti+2]])
  rails.append({"center":xyz(rail.global_position-center),"vertices":q,"triangles":tri,"radius":rail.mesh.top_radius,"length":rail.mesh.height})
 if rails.size()!=2 or points.size()<1400 or tris.size()<1500:return false
 var name:="D7-parallel-"+phase+".json";var f:=FileAccess.open(root_path.path_join(name),FileAccess.WRITE)
 if f==null:return false
 f.store_string(JSON.stringify({"format":"Actual Godot indexed skinned left upper limb + both actual station rails; centre-relative metres, y up","skeleton":m.cz_d7_visual.render_rig.get_bone_count(),"source":source,"mass":game.mass,"reps":game.reps,"station":game.station_id,"height":game.height,"player_height_cm":game.athlete.stature_scale*178.,"phase":phase,"arm":{"vertices":points,"triangles":tris},"rails":rails}));f.close();return true
