extends SceneTree
# Resource identity excludes external filesystem path/UID; every compiled datum and every name is hashed.
func _initialize():
 var args=OS.get_cmdline_user_args()
 var r=load("res://assets/cz_athlete/tissue_fields_q5_472.res")
 if r==null:quit(3);return
 var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
 for n in r.names:h.update(String(n).to_utf8_buffer());h.update(PackedByteArray([0]))
 h.update(r.base_surface_sha.to_utf8_buffer());h.update(r.canonical)
 for a in [r.word_offset,r.word_index,r.word_value]:h.update(a.to_byte_array())
 var semantic:=h.finish().hex_encode()
 var file:=FileAccess.open(args[0],FileAccess.WRITE);file.store_string(JSON.stringify({"semantic":semantic,"base":r.base_surface_sha,"names":r.names,"engine":Engine.get_version_info().string,"blob":FileAccess.get_sha256("res://assets/cz_athlete/tissue_fields_q5_472.res")}));file.close()
 print("PACKED_SEMANTIC ",semantic," ",r.base_surface_sha);quit(0)
