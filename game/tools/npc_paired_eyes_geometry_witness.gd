extends "res://tools/npc_paired_eyes_test.gd"
## Export actual displayed skin inputs to independent triangle/neck evaluator.
## Identical indexed mesh, normalized morph targets/weights and original binds.
var files:Dictionary={}
var bones:Dictionary={}
func sample_pair(c:Crowd,who:Array,frame:int,dt:float)->void:
	super.sample_pair(c,who,frame,dt)
	for id:int in who:
		var r=c.actors[id];var d=r.actor.anatomical_model.cz_d7_visual;var skin:MeshInstance3D=d.shape_mesh
		var bdata:Array=bones.get(id,[])
		if not files.has(id):
			var f:=FileAccess.open("user://contact-%d.bin"%id,FileAccess.WRITE)
			ck(f!=null,"write only isolated contact evidence")
			if f==null:return
			files[id]=f
			var ar:Array=skin.mesh.surface_get_arrays(0);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
			var ids:PackedInt32Array=ar[Mesh.ARRAY_BONES];var w:PackedFloat32Array=ar[Mesh.ARRAY_WEIGHTS];var morph:Array=skin.mesh.surface_get_blend_shape_arrays(0)
			f.store_32(300730);f.store_32(v.size());f.store_32(ix.size());f.store_32(skin.skin.get_bind_count());f.store_32(skin.get_blend_shape_count());f.store_32(ids.size()/v.size())
			f.store_buffer(v.to_byte_array());f.store_buffer(ix.to_byte_array());f.store_buffer(ids.to_byte_array());f.store_buffer(w.to_byte_array())
			var hmap:=PackedInt32Array()
			for j in skin.skin.get_bind_count():
				var n:=skin.skin.get_bind_bone(j)
				if n<0:n=d.render_rig.find_bone(skin.skin.get_bind_name(j))
				bdata.append(n);hmap.append(1 if d.render_rig.get_bone_name(n)=="Head" else (2 if d.render_rig.get_bone_name(n)=="Neck" else 0))
			bones[id]=bdata;f.store_buffer(hmap.to_byte_array())
			for k in skin.get_blend_shape_count():
				var coords:PackedVector3Array=morph[k][Mesh.ARRAY_VERTEX]
				ck(coords.size()==v.size(),"normalized morph count")
				f.store_buffer(coords.to_byte_array())
		var f:FileAccess=files[id]
		f.store_32(frame)
		var values:=PackedFloat32Array()
		for k in skin.get_blend_shape_count():values.append(skin.get_blend_shape_value(k))
		for j in bdata.size():
			# One surface/mesh; common rigid scene transform cancels for contact.
			var x:Transform3D=d.render_rig.get_bone_global_pose(bdata[j])*skin.skin.get_bind_pose(j)
			values.append_array(PackedFloat32Array([x.basis.x.x,x.basis.y.x,x.basis.z.x,x.origin.x,x.basis.x.y,x.basis.y.y,x.basis.z.y,x.origin.y,x.basis.x.z,x.basis.y.z,x.basis.z.z,x.origin.z]))
		f.store_buffer(values.to_byte_array())
		if frame%120==0:f.flush()

func go()->void:
	await super.go()
	for f:FileAccess in files.values():f.close()
	files.clear()
