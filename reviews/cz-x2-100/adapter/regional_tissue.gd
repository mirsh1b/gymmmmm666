extends RefCounted
## Opt-in, engine-version-specific 4.7.2/4.8.0 review adapter. Persistent 0..8 stay untouched. Each actor has its
## own weights; a single immutable geometry resource is shared by enabled actors.
const PACK_480="res://assets/cz_athlete/tissue_fields_q5_480.res"
const PACK_472="res://assets/cz_athlete/tissue_fields_q5_472.res"
static func native_pack_for(version:Dictionary)->String:
 if int(version.get("major",-1))!=4:return ""
 var minor:int=int(version.get("minor",-1));var patch:int=int(version.get("patch",-1))
 if minor==7 and patch==2:return PACK_472
 if minor==8 and patch==0:return PACK_480
 return ""
const PUMP_SOURCE=[1,0,2,5,3,4,3,5]
const PERSISTENT=["Chest","Back","Shoulders","Abdomen","Biceps","Triceps","Forearms","Legs","Adipose"]
# Ref-held records prevent instance-ID reuse. Validate each new immutable source
# exactly once; a different RID must never inherit the first source's approval.
static var by_original_id:Dictionary={}
static var by_signature:Dictionary={}
static var validations:=0
var enabled:=false
var last:=PackedFloat32Array()

static func validated_mesh(original:ArrayMesh)->ArrayMesh:
 var key:=original.get_instance_id()
 if by_original_id.has(key):return by_original_id[key][1]
 by_original_id[key]=[original,null]
 if original.get_blend_shape_count()!=9 or original.get_surface_count()!=1 or original.blend_shape_mode!=Mesh.BLEND_SHAPE_MODE_NORMALIZED:return null
 for i in 9:
  if String(original.get_blend_shape_name(i))!=PERSISTENT[i]:return null
 var path:=native_pack_for(Engine.get_version_info())
 if path.is_empty():
  push_warning("No CZ transient tissue compiled for this Godot version; leaving original mesh intact.");return null
 var pack:=load(path)
 if not pack:return null
 var data:Array=original.get("_surfaces")
 var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256)
 for k in ["vertex_data","attribute_data","skin_data","index_data","blend_shapes"]:hash.update(data[0][k])
 var signature:=hash.finish().hex_encode();validations+=1
 if signature!=pack.base_surface_sha or pack.names.size()!=32:
  push_warning("CZ transient fields do not match this imported skin; leaving original mesh intact.");return null
 # If an equivalent skin was imported twice, share only when the rest of the
 # render surface (including material/LODs/format) and shadow resource agree.
 var peers:Array=by_signature.get(signature,[])
 for peer in peers:
  var other:ArrayMesh=peer[0]
  if original.shadow_mesh==other.shadow_mesh and original.lightmap_size_hint==other.lightmap_size_hint and data==other.get("_surfaces"):
   by_original_id[key][1]=peer[1];return peer[1]
 var mesh:=ArrayMesh.new();mesh.blend_shape_mode=original.blend_shape_mode
 for i in 9:mesh.add_blend_shape(original.get_blend_shape_name(i))
 for nm in pack.names:mesh.add_blend_shape(nm)
 var bytes:PackedByteArray=data[0].blend_shapes
 var template:PackedInt32Array=pack.canonical.to_int32_array()
 var offsets:PackedInt32Array=pack.word_offset;var indices:PackedInt32Array=pack.word_index;var values:PackedInt32Array=pack.word_value
 if offsets.size()!=33 or indices.size()!=values.size() or pack.canonical.size()*9!=bytes.size():return null
 for j in 32:
  var words:=template.duplicate()
  for k in range(offsets[j],offsets[j+1]):words[indices[k]]=values[k]
  bytes.append_array(words.to_byte_array())
 data[0].blend_shapes=bytes
 mesh.set("_surfaces",data);mesh.shadow_mesh=original.shadow_mesh;mesh.lightmap_size_hint=original.lightmap_size_hint
 if mesh.get_surface_count()!=1 or mesh.get_blend_shape_count()!=41:return null
 by_original_id[key][1]=mesh;peers.append([original,mesh]);by_signature[signature]=peers
 return mesh

func attach(surface:MeshInstance3D)->bool:
 enabled=false
 if not OS.get_cmdline_user_args().has("--cz-region-tissue"):return false
 var original:=surface.mesh as ArrayMesh
 if not original:return false
 var mesh:=validated_mesh(original)
 if not mesh:return false
 surface.mesh=mesh
 enabled=true;last.resize(32);last.fill(-1.)
 return true

static func activation_for(f:PackedFloat32Array,region:int,side:int)->float:
 match region:
  0:return f[0]
  1:return maxf(f[1],f[2])
  2:return f[9+side]
  3:return maxf(f[3],f[4])
  4:return f[11+side]
  5:return f[13+side]
  6:return f[15]
  _:return maxf(maxf(f[5],f[6]),maxf(f[7],f[8]))

func transmit(surface:MeshInstance3D,activation:PackedFloat32Array,pump:Array,kg:float)->void:
 if not enabled or activation.size()!=16 or pump.size()!=6:return
 var size:=.40+.60*smoothstep(50.,155.,kg)
 for r in 8:
  for side in 2:
   var i:=2*r+side
   var flex:=clampf(activation_for(activation,r,side),0.,1.)
   update_weight(surface,i,flex*size)
   # These are six real physiological inputs, not invented independent regional gains.
   update_weight(surface,16+i,clampf(float(pump[PUMP_SOURCE[r]]),0.,1.)*(.5+.5*flex)*size)
func update_weight(surface:MeshInstance3D,i:int,value:float)->void:
 if not is_equal_approx(last[i],value):
  surface.set_blend_shape_value(9+i,value);last[i]=value
