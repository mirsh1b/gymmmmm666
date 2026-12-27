extends RefCounted
## Numeric witness for the *active* D7 render source. CPU LBS of actual
## imported indexed vertices, real blend values and inverse skin binds.
## Never substitute the retired mesh or infer graphics from controller bones.
static func skin(model)->MeshInstance3D:return model.cz_d7_visual.shape_mesh
static func names(mesh:MeshInstance3D)->Dictionary:
 var map:Dictionary={}
 for i in mesh.get_blend_shape_count():map[String(mesh.mesh.get_blend_shape_name(i))]=i
 return map
static func value(model,key:String)->float:
 var mesh:MeshInstance3D=skin(model);var map:=names(mesh)
 return mesh.get_blend_shape_value(int(map[key])) if map.has(key) else -INF
static func vertices(model,posed:bool=false)->PackedVector3Array:
 var mesh:MeshInstance3D=skin(model);var a:Array=mesh.mesh.surface_get_arrays(0);var base:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var out:PackedVector3Array=base.duplicate();var morphs:Array=mesh.mesh.surface_get_blend_shape_arrays(0)
 for k in mesh.get_blend_shape_count():
  var q:float=mesh.get_blend_shape_value(k)
  if absf(q)<.000001:continue
  var target:PackedVector3Array=morphs[k][Mesh.ARRAY_VERTEX]
  for i in out.size():out[i]+=(target[i]-base[i])*q
 if not posed:return out
 var rig:Skeleton3D=model.cz_d7_visual.render_rig;rig.force_update_all_bone_transforms();var transforms:Array[Transform3D]=[]
 for b in mesh.skin.get_bind_count():
  var n:int=mesh.skin.get_bind_bone(b)
  if n<0:n=rig.find_bone(mesh.skin.get_bind_name(b))
  transforms.append(model.global_transform.affine_inverse()*mesh.global_transform*rig.get_bone_global_pose(n)*mesh.skin.get_bind_pose(b))
 var ids:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS];var stride:int=ids.size()/out.size()
 for i in out.size():
  var q:=Vector3.ZERO
  for n in stride:
   var k:=i*stride+n
   if w[k]>0.:q+=(transforms[ids[k]]*out[i])*w[k]
  out[i]=q
 return out
static func bind_names(model)->Array[String]:
 var m:MeshInstance3D=skin(model);var rig:Skeleton3D=model.cz_d7_visual.render_rig;var out:Array[String]=[]
 for b in m.skin.get_bind_count():
  var i:int=m.skin.get_bind_bone(b)
  if i<0:i=rig.find_bone(m.skin.get_bind_name(b))
  out.append(rig.get_bone_name(i) if i>=0 else "INVALID")
 return out
static func owners(model)->Array[String]:
 var m:MeshInstance3D=skin(model);var a:Array=m.mesh.surface_get_arrays(0);var b:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS];var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var stride:int=b.size()/v.size();var bn:=bind_names(model);var out:Array[String]=[]
 for i in v.size():
  var k:int=i*stride;var best:=k
  for n in stride:
   if w[k+n]>w[best]:best=k+n
  out.append(bn[b[best]])
 return out
static func section(model,v:PackedVector3Array,lo_y:float,hi_y:float,prefixes:Array,half:bool=false)->Vector2:
 var neutral:PackedVector3Array=skin(model).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX];var bn:=owners(model);var lo:=Vector2(INF,INF);var hi:=Vector2(-INF,-INF)
 for i in neutral.size():
  var p:Vector3=neutral[i]
  if p.y<lo_y or p.y>hi_y or (half and p.x<.015):continue
  var found:=false
  for prefix in prefixes:
   if bn[i].begins_with(prefix):found=true;break
  if not found:continue
  var q:=Vector2(v[i].x,v[i].z);lo=lo.min(q);hi=hi.max(q)
 return hi-lo
static func actual_tone(model)->Color:
 var material:Material=skin(model).get_surface_override_material(0)
 if material is StandardMaterial3D:return material.albedo_color
 if material is ShaderMaterial:
  var t:Variant=material.get_shader_parameter("skin_filter")
  if t is Vector3:return Color(t.x,t.y,t.z,1.)
  if t is Color:return t
 return Color.BLACK
static func weight_error(model)->Vector2:
 var mesh:MeshInstance3D=skin(model);var a:Array=mesh.mesh.surface_get_arrays(0);var b:PackedInt32Array=a[Mesh.ARRAY_BONES];var w:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS];var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var stride:int=b.size()/v.size();var max_error:=0.;var bad:=0
 for i in v.size():
  var total:=0.
  for n in stride:
   var k:=i*stride+n
   if not is_finite(w[k]) or w[k]<0. or b[k]<0 or b[k]>=mesh.skin.get_bind_count():bad+=1
   total+=w[k]
  max_error=maxf(max_error,absf(total-1.))
 return Vector2(max_error,bad)
