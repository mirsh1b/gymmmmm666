extends RefCounted
## Genuine licensed MakeHuman hair-card meshes/UVs fitted to D7. Lazy cache:
## no external groom resource is built for neutral hair or default residents.
const BASE="res://assets/cz_d7/groom/"
const HAIR_IDS={11:"short02",12:"short03",13:"bob01",14:"bob_long",15:"bob_side"}
const DERIVATIVES={"bob_long":"bob01","bob_side":"bob01"}
static var meshes:Dictionary={}
static var mats:Dictionary={}
static var face_meshes:Dictionary={}
const Face=preload("res://athlete_modules/d7_face_variants.gd")
const Faces=preload("res://npc_faces.gd")
static func find_mesh(n:Node)->MeshInstance3D:
 if n is MeshInstance3D:return n
 for c in n.get_children():
  var m:=find_mesh(c)
  if m!=null:return m
 return null
# Retain the CC0 root attachment and UVs; only vary the freely hanging
# ends for short, thick, jawline and extended beards.
static func hairstyle_position(p:Vector3,id:String)->Vector3:
 if not DERIVATIVES.has(id):return p
 # Tangible longer and asymmetrical styles made from the licensed bob
 # hair-card mesh. Move only free side/back tips, never scalp roots.
 var side:=smoothstep(.070,.103,absf(p.x))
 var back:=1.-smoothstep(-.075,-.035,p.z)
 var tip:float=maxf(side,back)*(1.-smoothstep(1.590,1.665,p.y))
 var bias:float=1.0 if id=="bob_long" else (.95 if p.x<0. else .22)
 return p+Vector3(signf(p.x)*.008*side*tip*bias,-.035*tip*bias,-.012*back*tip*bias)
static func fitted_position(p:Vector3,id:String,face:int,resident_id:int)->Vector3:
 var styled:=hairstyle_position(p,id)
 if resident_id<0:return Face.resident_position(styled,Face.player_row(face)) if face>=4 else (Face.position(styled,face-1) if face>0 else styled)
 var row:Array=Faces.profile(resident_id)
 var q:=Face.resident_position(styled,row)
 if id=="viking_beard":
  var length:float={4:.65,5:.90,6:.78,9:1.13}.get(int(row[7]),1.)
  var tip:=1.-smoothstep(1.515,1.553,p.y)
  var shortening:float=(1.553-p.y)*(1.-length)*tip
  q.y+=shortening
  # Move trimmed hanging tips out from the neck as they rise.
  q.z+=maxf(0.,shortening)*.95
 return q

static func mesh_for(id:String,face:int=0,resident_id:int=-1)->ArrayMesh:
 var asset:String=DERIVATIVES.get(id,id)
 if not meshes.has(asset):
  var source:=load(BASE+asset+".glb") as PackedScene
  if source==null:return null
  var root:=source.instantiate();var m:=find_mesh(root)
  if m!=null:meshes[asset]=m.mesh
  root.free()
 if not meshes.has(asset):return null
 var original:=meshes[asset] as ArrayMesh
 if not DERIVATIVES.has(id) and resident_id<0 and (face<=0 or (face<4 and not id.begins_with("viking"))):return original
 var key:=id+":"+str(face)+":"+str(resident_id)
 if face_meshes.has(key):return face_meshes[key]
 var fitted:=ArrayMesh.new()
 for s in original.get_surface_count():
  var a:Array=original.surface_get_arrays(s);var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var tangents:PackedFloat32Array=a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT]!=null else PackedFloat32Array()
  for i in vertices.size():
   var p:=vertices[i];var q:=fitted_position(p,id,face,resident_id)
   if p==q:continue
   vertices[i]=q
   var h:=.00005;var jac:=Basis((fitted_position(p+Vector3(h,0,0),id,face,resident_id)-q)/h,(fitted_position(p+Vector3(0,h,0),id,face,resident_id)-q)/h,(fitted_position(p+Vector3(0,0,h),id,face,resident_id)-q)/h)
   if absf(jac.determinant())>.2:
    normals[i]=(jac.inverse().transposed()*normals[i]).normalized()
    if tangents.size()==vertices.size()*4:
     var t:=jac*Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2]);t=(t-normals[i]*t.dot(normals[i])).normalized()
     tangents[i*4]=t.x;tangents[i*4+1]=t.y;tangents[i*4+2]=t.z
  a[Mesh.ARRAY_VERTEX]=vertices;a[Mesh.ARRAY_NORMAL]=normals;a[Mesh.ARRAY_TANGENT]=tangents if not tangents.is_empty() else null
  fitted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
 face_meshes[key]=fitted
 return fitted
static func material_for(id:String,resident_id:int=-1)->StandardMaterial3D:
 var color_id:int=int(Faces.profile(resident_id)[8]) if resident_id>=0 else -1
 var key:=id+":"+str(color_id)
 if mats.has(key):return mats[key]
 var m:=StandardMaterial3D.new();m.albedo_texture=load(BASE+str(DERIVATIVES.get(id,id))+".webp") as Texture2D
 m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
 m.alpha_scissor_threshold=.23 if id.begins_with("viking") else .33
 m.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
 m.cull_mode=BaseMaterial3D.CULL_DISABLED
 m.roughness=.66;m.metallic=0.;m.metallic_specular=.28
 m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 if color_id>=0:m.albedo_color=Color.WHITE.lerp(Faces.HAIR_COLORS[color_id],.24)
 mats[key]=m;return m
