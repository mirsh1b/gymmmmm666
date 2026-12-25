extends SceneTree
# Offline Godot 4.8 builder. Produces independent packed auxiliary target bytes only.
const Payload=preload("res://assets/cz_athlete/tissue_payload.gd")
func _initialize():
 var args=OS.get_cmdline_user_args()
 var f:=FileAccess.open(args[0],FileAccess.READ)
 assert(f.get_buffer(4).get_string_from_ascii()=="CZTF" and f.get_32()==1)
 var vertex_count:=f.get_32();var count:=f.get_32()
 var src:=preload("res://assets/cz_athlete/cz03_live.glb").instantiate()
 var original:ArrayMesh=src.find_child("CZSkin",true,false).mesh
 var arrays:=original.surface_get_arrays(0);var names:=PackedStringArray();var targets:Array[Array]=[]
 var vs:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL];var ts:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
 var built:=ArrayMesh.new();built.blend_shape_mode=original.blend_shape_mode
 assert(vs.size()==vertex_count and count==32 and original.get_blend_shape_count()==9)
 var identity=[];identity.resize(Mesh.ARRAY_MAX)
 identity[Mesh.ARRAY_VERTEX]=vs;identity[Mesh.ARRAY_NORMAL]=ns;identity[Mesh.ARRAY_TANGENT]=ts
 built.add_blend_shape("Identity_C");targets.append(identity)
 for j in count:
  var nm:=f.get_buffer(f.get_8()).get_string_from_ascii();names.append(nm);built.add_blend_shape(nm)
  var pos:=vs.duplicate();var norm:=ns.duplicate();var tan:=ts.duplicate()
  for k in f.get_32():
   var i:=f.get_16();var bytes:=f.get_buffer(12)
   var dp:=Vector3(bytes.decode_s16(0),bytes.decode_s16(2),bytes.decode_s16(4))*.00001
   var dn:=Vector3(bytes.decode_s16(6),bytes.decode_s16(8),bytes.decode_s16(10))/32767.
   pos[i]+=dp
   if dn.length_squared()>0.:
    var n:Vector3=(ns[i]+dn).normalized();norm[i]=n
    var t:=Vector3(ts[4*i],ts[4*i+1],ts[4*i+2]);t=(t-n*n.dot(t)).normalized()
    tan[4*i]=t.x;tan[4*i+1]=t.y;tan[4*i+2]=t.z
  var coords=[];coords.resize(Mesh.ARRAY_MAX)
  coords[Mesh.ARRAY_VERTEX]=pos;coords[Mesh.ARRAY_NORMAL]=norm;coords[Mesh.ARRAY_TANGENT]=tan;targets.append(coords)
 assert(f.get_position()==f.get_length());f.close()
 built.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,targets,{},original.surface_get_format(0)&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
 var sb:Array=built.get("_surfaces");var ob:Array=original.get("_surfaces")
 var packed:PackedByteArray=sb[0].blend_shapes;var prior:PackedByteArray=ob[0].blend_shapes
 assert(packed.size()*9==prior.size()*33)
 var data:=Payload.new();data.names=names
 var span:=packed.size()/33;data.canonical=packed.slice(0,span)
 var identity_words:=data.canonical.to_int32_array();var offsets:=PackedInt32Array();var word_index:=PackedInt32Array();var values:=PackedInt32Array()
 for j in 32:
  offsets.append(word_index.size())
  var words:=packed.slice((j+1)*span,(j+2)*span).to_int32_array()
  for i in words.size():
   if words[i]!=identity_words[i]:word_index.append(i);values.append(words[i])
 offsets.append(word_index.size());data.word_offset=offsets;data.word_index=word_index;data.word_value=values
 var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);
 for key in ["vertex_data","attribute_data","skin_data","index_data","blend_shapes"]:hash.update(ob[0][key])
 data.base_surface_sha=hash.finish().hex_encode()
 assert(ResourceSaver.save(data,args[1],ResourceSaver.FLAG_COMPRESS)==OK);print("PACKED_G_FIELDS ",names.size()," bytes=",packed.size()," hash=",data.base_surface_sha);src.free();quit()
