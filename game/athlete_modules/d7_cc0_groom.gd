extends RefCounted
## Genuine licensed MakeHuman hair-card meshes/UVs fitted to D7. Lazy cache:
## no external groom resource is built for neutral hair or default residents.
const BASE="res://assets/cz_d7/groom/"
const HAIR_IDS={11:"short02",12:"short03",13:"bob01"}
static var meshes:Dictionary={}
static var mats:Dictionary={}
static var face_meshes:Dictionary={}
const Face=preload("res://athlete_modules/d7_face_variants.gd")
static func find_mesh(n:Node)->MeshInstance3D:
 if n is MeshInstance3D:return n
 for c in n.get_children():
  var m:=find_mesh(c)
  if m!=null:return m
 return null
static func mesh_for(id:String,face:int=0)->ArrayMesh:
 if not meshes.has(id):
  var source:=load(BASE+id+".glb") as PackedScene
  if source==null:return null
  var root:=source.instantiate();var m:=find_mesh(root)
  if m!=null:meshes[id]=m.mesh
  root.free()
 if not meshes.has(id):return null
 var original:=meshes[id] as ArrayMesh
 if face<=0 or not id.begins_with("viking"):return original
 var key:=id+":"+str(face)
 if face_meshes.has(key):return face_meshes[key]
 var fitted:=ArrayMesh.new()
 for s in original.get_surface_count():
  var a:Array=original.surface_get_arrays(s);var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
  for i in vertices.size():
   var p:=vertices[i];var q:=Face.position(p,face-1)
   if p==q:continue
   vertices[i]=q
   var h:=.00005;var jac:=Basis((Face.position(p+Vector3(h,0,0),face-1)-q)/h,(Face.position(p+Vector3(0,h,0),face-1)-q)/h,(Face.position(p+Vector3(0,0,h),face-1)-q)/h)
   if absf(jac.determinant())>.2:normals[i]=(jac.inverse().transposed()*normals[i]).normalized()
  a[Mesh.ARRAY_VERTEX]=vertices;a[Mesh.ARRAY_NORMAL]=normals
  fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
 face_meshes[key]=fitted
 return fitted
static func material_for(id:String)->StandardMaterial3D:
 if mats.has(id):return mats[id]
 var m:=StandardMaterial3D.new();m.albedo_texture=load(BASE+id+".webp") as Texture2D
 m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
 m.alpha_scissor_threshold=.23 if id.begins_with("viking") else .33
 m.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
 m.cull_mode=BaseMaterial3D.CULL_DISABLED
 m.roughness=.66;m.metallic=0.;m.metallic_specular=.28
 m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 mats[id]=m;return m
