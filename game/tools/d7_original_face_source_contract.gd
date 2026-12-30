extends RefCounted
## No copied or modified body source: players and residents retain the exact
## original D7 indexed vertices, UV, binds and 71 blend morph vertices.
## ArrayMesh round-trip octahedral compression has measured normal/tangent
## deltas <=0.000171; bound these separately, never relax positions/weights.
const Face=preload("res://athlete_modules/d7_face_variants.gd")
const EPS:=0.0002

static func arrays_preserved(a:Array,b:Array)->bool:
 if a.size()!=b.size():return false
 for k in a.size():
  if k==Mesh.ARRAY_NORMAL:
   if a[k].size()!=b[k].size():return false
   for i in a[k].size():
    if a[k][i].distance_to(b[k][i])>EPS:return false
  elif k==Mesh.ARRAY_TANGENT:
   if a[k].size()!=b[k].size():return false
   for i in a[k].size():
    if absf(a[k][i]-b[k][i])>EPS:return false
  elif a[k]!=b[k]:return false
 return true

static func matches(a,b)->bool:
 var av=a.cz_d7_visual;var bv=b.cz_d7_visual
 var source:ArrayMesh=av.neutral_face_source
 if source==null or source!=bv.neutral_face_source or source.get_blend_shape_count()!=71 or av.shape_mesh.skin!=bv.shape_mesh.skin:return false
 for model in [a,b]:
  var mesh:ArrayMesh=model.cz_d7_visual.shape_mesh.mesh
  if mesh==source:continue
  # Only the actual shared resident palette produced by intentional identity
  # is accepted; no private per-actor body duplicate, no alternate body skin.
  if mesh!=Face.cached_resident or mesh.get_blend_shape_count()!=79 or mesh.get_surface_count()!=1 or mesh.surface_get_material(0)!=source.surface_get_material(0):return false
  var base:Array=source.surface_get_arrays(0)
  if not arrays_preserved(base,mesh.surface_get_arrays(0)):return false
  var previous:Array=source.surface_get_blend_shape_arrays(0)
  var current:Array=mesh.surface_get_blend_shape_arrays(0)
  for i in 71:
   if source.get_blend_shape_name(i)!=mesh.get_blend_shape_name(i) or not arrays_preserved(previous[i],current[i]):return false
  var verts:PackedVector3Array=base[Mesh.ARRAY_VERTEX]
  for i in range(71,79):
   var points:PackedVector3Array=current[i][Mesh.ARRAY_VERTEX]
   if points.size()!=verts.size():return false
   var moved:=0
   for k in verts.size():
    var v:Vector3=verts[k]
    if points[k]==v:continue
    moved+=1
    if v.y<1.55 or v.y>1.647 or v.z<=.03 or absf(v.x)>=.091 or v.distance_to(points[k])>.020:return false
   if moved<40:return false
 return true
