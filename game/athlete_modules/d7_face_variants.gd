extends RefCounted
## Only the lower face changes. Cached once on first selected player face;
## never replace the default body or the NPC source, and keep all 71 originals.
static var cached:ArrayMesh
const BASE_COUNT:=71
const NAMES:=["Face_WideJaw","Face_Oval","Face_SquareChin"]
static func position(p:Vector3,style:int)->Vector3:
 var ax:=absf(p.x)
 var f:=smoothstep(.028,.075,p.z)*smoothstep(1.550,1.571,p.y)*(1.-smoothstep(1.618,1.634,p.y))
 var outer:=smoothstep(.025,.045,ax)*(1.-smoothstep(.078,.091,ax))
 var jaw:=f*outer*exp(-pow((p.y-1.588)/.023,2.))
 var chin:=smoothstep(.071,.100,p.z)*smoothstep(1.555,1.565,p.y)*(1.-smoothstep(1.578,1.590,p.y))*(1.-smoothstep(.022,.038,ax))
 var cheek:=f*outer*exp(-pow((p.y-1.615)/.011,2.))
 var d:=Vector3.ZERO
 match style:
  0:d=Vector3(signf(p.x)*(.010*jaw+.003*cheek),-.0015*chin,.002*jaw+.002*chin)
  1:d=Vector3(signf(p.x)*(-.008*jaw-.0025*cheek),-.003*chin,.003*chin)
  2:d=Vector3(signf(p.x)*(.005*jaw-.0015*cheek),-.0035*chin,.0055*chin+.001*jaw)
 return p+d
static func build(source:ArrayMesh)->ArrayMesh:
 if cached!=null:return cached
 if source.get_surface_count()!=1 or source.get_blend_shape_count()!=BASE_COUNT or source.get_blend_shape_mode()!=Mesh.BLEND_SHAPE_MODE_NORMALIZED:return null
 var base:Array=source.surface_get_arrays(0)
 var morphs:Array=source.surface_get_blend_shape_arrays(0)
 var result:=ArrayMesh.new();result.set_blend_shape_mode(source.get_blend_shape_mode())
 for i in BASE_COUNT:result.add_blend_shape(source.get_blend_shape_name(i))
 for label in NAMES:result.add_blend_shape(label)
 for style in NAMES.size():
  var vertices:PackedVector3Array=base[Mesh.ARRAY_VERTEX].duplicate()
  var normals:PackedVector3Array=base[Mesh.ARRAY_NORMAL].duplicate()
  var tangents:PackedFloat32Array=base[Mesh.ARRAY_TANGENT].duplicate()
  for i in vertices.size():
   var p:=vertices[i];var q:=position(p,style)
   if p==q:continue
   vertices[i]=q
   var h:=.00005;var jac:=Basis((position(p+Vector3(h,0,0),style)-q)/h,(position(p+Vector3(0,h,0),style)-q)/h,(position(p+Vector3(0,0,h),style)-q)/h)
   if absf(jac.determinant())<.2:continue
   normals[i]=(jac.inverse().transposed()*normals[i]).normalized()
   if tangents.size()==vertices.size()*4:
    var t:=jac*Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2]);t=(t-normals[i]*t.dot(normals[i])).normalized()
    tangents[i*4]=t.x;tangents[i*4+1]=t.y;tangents[i*4+2]=t.z
  var a:Array=[];a.resize(Mesh.ARRAY_MAX)
  a[Mesh.ARRAY_VERTEX]=vertices;a[Mesh.ARRAY_NORMAL]=normals;a[Mesh.ARRAY_TANGENT]=tangents;morphs.append(a)
 result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base,morphs,{},source.surface_get_format(0)&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
 result.surface_set_material(0,source.surface_get_material(0))
 if result.get_blend_shape_count()!=BASE_COUNT+NAMES.size() or result.get_surface_count()!=1:return null
 cached=result;return cached
