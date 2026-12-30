extends RefCounted
## Shared source preserving all 71 authored body morphs. Separate cached
## player and resident palettes keep legacy player selection unchanged.
static var cached:ArrayMesh
static var cached_resident:ArrayMesh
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
# Signed directional morphs use nonnegative Godot weights. NPC identity data
# is stable and independent of body composition or network interpolation.
const RESIDENT_NAMES:=["Resident_JawWide","Resident_JawNarrow","Resident_ChinLong","Resident_ChinShort","Resident_NoseWide","Resident_NoseNarrow","Resident_CheeksFull","Resident_CheeksLean"]
# New player choices share the resident basis, so another giant mesh
# is not allocated. IDs 0–3 retain the original legacy face mesh exactly.
const PLAYER_ROWS:=[[-.70,.30,-.60,0.,-.30], [.30,-.55,.65,0.,.70], [.80,.65,.25,0.,-.40], [-.35,-.35,.80,0.,.20]]
static func player_row(face:int)->Array:
 return PLAYER_ROWS[clampi(face-4,0,PLAYER_ROWS.size()-1)]
static func resident_weights(row:Array)->PackedFloat32Array:
 var values:=[float(row[0]),float(row[1]),float(row[2]),float(row[4])]
 var out:=PackedFloat32Array()
 for value:float in values:
  out.append(maxf(0.,value));out.append(maxf(0.,-value))
 return out

static func resident_delta(p:Vector3,style:int)->Vector3:
 # D7 rest coordinates have positive Z facing forward. Protect neck, ears,
 # brows, scalp and the separate (unmodified) eye meshes.
 var ax:=absf(p.x)
 var f:=smoothstep(.030,.074,p.z)*smoothstep(1.550,1.570,p.y)*(1.-smoothstep(1.631,1.642,p.y))
 var outer:=smoothstep(.020,.042,ax)*(1.-smoothstep(.074,.091,ax))
 var jaw:=f*outer*exp(-pow((p.y-1.588)/.023,2.))
 var chin:=smoothstep(.065,.100,p.z)*smoothstep(1.553,1.566,p.y)*(1.-smoothstep(1.579,1.596,p.y))*(1.-smoothstep(.020,.039,ax))
 # The nose is forward and medial. Never move the eye socket.
 var nose:=smoothstep(.100,.124,p.z)*smoothstep(1.595,1.605,p.y)*(1.-smoothstep(1.635,1.647,p.y))*(1.-smoothstep(.013,.029,ax))
 var cheek:=f*outer*exp(-pow((p.y-1.615)/.014,2.))
 var d:=Vector3.ZERO
 match style >> 1:
  0:d=Vector3(signf(p.x)*.012*jaw,0.,.002*jaw)
  1:d=Vector3(0.,-.006*chin,.004*chin)
  2:d=Vector3(p.x*.22*nose,0.,.005*nose)
  3:d=Vector3(signf(p.x)*.004*cheek,.001*cheek,.004*cheek)
 return d if style%2==0 else -d

static func resident_position(p:Vector3,row:Array)->Vector3:
 if p.y<1.55 or p.y>1.647 or p.z<=.03 or absf(p.x)>=.091:return p
 return p+resident_delta(p,0)*float(row[0])+resident_delta(p,2)*float(row[1])+resident_delta(p,4)*float(row[2])+resident_delta(p,6)*float(row[4])

static func styled_position(p:Vector3,style:int,resident:bool)->Vector3:
 return p+resident_delta(p,style) if resident else position(p,style)

static func build(source:ArrayMesh,resident:bool=false)->ArrayMesh:
 if resident and cached_resident!=null:return cached_resident
 if not resident and cached!=null:return cached
 var labels:Array=RESIDENT_NAMES if resident else NAMES
 if source.get_surface_count()!=1 or source.get_blend_shape_count()!=BASE_COUNT or source.get_blend_shape_mode()!=Mesh.BLEND_SHAPE_MODE_NORMALIZED:return null
 var base:Array=source.surface_get_arrays(0)
 var morphs:Array=source.surface_get_blend_shape_arrays(0)
 var result:=ArrayMesh.new();result.set_blend_shape_mode(source.get_blend_shape_mode())
 for i in BASE_COUNT:result.add_blend_shape(source.get_blend_shape_name(i))
 for label in labels:result.add_blend_shape(label)
 for style in labels.size():
  var vertices:PackedVector3Array=base[Mesh.ARRAY_VERTEX].duplicate()
  var normals:PackedVector3Array=base[Mesh.ARRAY_NORMAL].duplicate()
  var tangents:PackedFloat32Array=base[Mesh.ARRAY_TANGENT].duplicate()
  for i in vertices.size():
   var p:=vertices[i];var q:=styled_position(p,style,resident)
   if p==q:continue
   vertices[i]=q
   var h:=.00005;var jac:=Basis((styled_position(p+Vector3(h,0,0),style,resident)-q)/h,(styled_position(p+Vector3(0,h,0),style,resident)-q)/h,(styled_position(p+Vector3(0,0,h),style,resident)-q)/h)
   if absf(jac.determinant())<.2:continue
   normals[i]=(jac.inverse().transposed()*normals[i]).normalized()
   if tangents.size()==vertices.size()*4:
    var t:=jac*Vector3(tangents[i*4],tangents[i*4+1],tangents[i*4+2]);t=(t-normals[i]*t.dot(normals[i])).normalized()
    tangents[i*4]=t.x;tangents[i*4+1]=t.y;tangents[i*4+2]=t.z
  var a:Array=[];a.resize(Mesh.ARRAY_MAX)
  a[Mesh.ARRAY_VERTEX]=vertices;a[Mesh.ARRAY_NORMAL]=normals;a[Mesh.ARRAY_TANGENT]=tangents;morphs.append(a)
 result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,base,morphs,{},source.surface_get_format(0)&Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
 result.surface_set_material(0,source.surface_get_material(0))
 if result.get_blend_shape_count()!=BASE_COUNT+labels.size() or result.get_surface_count()!=1:return null
 if resident:cached_resident=result
 else:cached=result
 return result
