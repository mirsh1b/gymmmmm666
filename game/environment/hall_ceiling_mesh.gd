extends PrimitiveMesh
## One unscaled, single-surface primitive per hall component. Positions are metres.
## The roof deck is pressed inward from its original underside; its exterior remains.
enum Part {ROOF, HOUSING, DIFFUSER}
var part: int = Part.ROOF
const STEEL = Color("#304344")
const CEILING = Color("#626b69")
const HALF = Vector3(11.35,0.11,7.85)
const HOUSING_HALF_X = 1.375
const LENS_HALF_X = 1.30

func _create_mesh_array() -> Array:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match part:
		Part.ROOF: _roof(st)
		Part.HOUSING: _housing(st)
		Part.DIFFUSER: _lens(st)
		_: return []
	st.index()
	return st.commit_to_arrays()

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,na:Vector3,nb:Vector3,nc:Vector3,tint:Color) -> void:
	var clockwise:Vector3=(c-a).cross(b-a)
	if clockwise.length_squared()<=1.e-14:
		return
	var points:Array[Vector3]=[a,b,c]
	var normals:Array[Vector3]=[na,nb,nc]
	var forward:bool=clockwise.dot(na+nb+nc)>0.
	for j in range(3):
		var i:int=j if forward or j==0 else 3-j
		st.set_normal(normals[i])
		st.set_color(tint)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(points[i])

static func _flat(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,wanted:Vector3,tint:Color) -> void:
	var normal:Vector3=(c-a).cross(b-a)
	if normal.length_squared()<=1.e-14:
		return
	normal=normal.normalized()
	if normal.dot(wanted)<0.:
		normal=-normal
	_tri(st,a,b,c,normal,normal,normal,tint)

static func _quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,wanted:Vector3,tint:Color) -> void:
	_flat(st,a,b,c,wanted,tint)
	_flat(st,a,c,d,wanted,tint)

static func _roof(st:SurfaceTool) -> void:
	var x:float=HALF.x
	var y:float=HALF.y
	var z:float=HALF.z
	# These five exterior faces occupy exactly the old box planes and tint.
	_quad(st,Vector3(-x,y,-z),Vector3(x,y,-z),Vector3(x,y,z),Vector3(-x,y,z),Vector3.UP,STEEL)
	_quad(st,Vector3(-x,-y,-z),Vector3(-x,y,-z),Vector3(-x,y,z),Vector3(-x,-y,z),Vector3.LEFT,STEEL)
	_quad(st,Vector3(x,-y,-z),Vector3(x,y,-z),Vector3(x,y,z),Vector3(x,-y,z),Vector3.RIGHT,STEEL)
	_quad(st,Vector3(-x,-y,-z),Vector3(-x,y,-z),Vector3(x,y,-z),Vector3(x,-y,-z),Vector3.FORWARD,STEEL)
	_quad(st,Vector3(-x,-y,z),Vector3(-x,y,z),Vector3(x,y,z),Vector3(x,-y,z),Vector3.BACK,STEEL)
	# Rib direction follows the spans between existing transverse roof beams.
	# Each end returns to the original bottom plane, closing the rim without
	# a second coplanar plate. Real folds, not a displacement or gloss mask.
	const BREAKS=[0.,.14,.22,.46,.54,1.]
	const DEPTH=[0.,0.,.043,.043,0.,0.]
	var spans:Array[float]=[-z,-z+.035,z-.035,z]
	const BLEND=[0.,1.,1.,0.]
	var pitch:float=2.*x/38.
	for cell in range(38):
		for strip in range(5):
			var x0:float=-x+(cell+float(BREAKS[strip]))*pitch
			var x1:float=-x+(cell+float(BREAKS[strip+1]))*pitch
			for zone in range(3):
				var z0:float=spans[zone]
				var z1:float=spans[zone+1]
				var a:=Vector3(x0,-y+float(DEPTH[strip])*float(BLEND[zone]),z0)
				var b:=Vector3(x1,-y+float(DEPTH[strip+1])*float(BLEND[zone]),z0)
				var c:=Vector3(x1,-y+float(DEPTH[strip+1])*float(BLEND[zone+1]),z1)
				var d:=Vector3(x0,-y+float(DEPTH[strip])*float(BLEND[zone+1]),z1)
				_quad(st,a,b,c,d,Vector3.DOWN,CEILING)

static func _point(x:float,q:Vector2) -> Vector3:
	# Cross-section coordinates are (z,y).
	return Vector3(x,q.y,q.x)

static func _cap(st:SurfaceTool,profile:PackedVector2Array,x:float,direction:Vector3) -> void:
	var indices:=Geometry2D.triangulate_polygon(profile)
	for i in range(0,indices.size(),3):
		_flat(st,_point(x,profile[indices[i]]),_point(x,profile[indices[i+1]]),_point(x,profile[indices[i+2]]),direction,Color.WHITE)

static func _housing(st:SurfaceTool) -> void:
	var profile:=PackedVector2Array([
		Vector2(-.12,.16),Vector2(.12,.16),Vector2(.12,.045),Vector2(.10,.015),
		Vector2(.08,.015),Vector2(.08,.035),Vector2(-.08,.035),Vector2(-.08,.015),
		Vector2(-.10,.015),Vector2(-.12,.045)])
	var half:=HOUSING_HALF_X
	for i in profile.size():
		var a:Vector2=profile[i]
		var b:Vector2=profile[(i+1)%profile.size()]
		var outward:=Vector3(0,b.x-a.x,-(b.y-a.y))
		_quad(st,_point(-half,a),_point(half,a),_point(half,b),_point(-half,b),outward,Color.WHITE)
	# The opaque end blanks stop exactly where the old 2.60 m lens ended.
	# No opaque plate runs across the actual light opening.
	for side:float in [-1.,1.]:
		var edge:float=side*half
		var inside:float=side*LENS_HALF_X
		_cap(st,profile,edge,Vector3(side,0,0))
		_quad(st,Vector3(edge,.015,-.08),Vector3(edge,.015,.08),Vector3(inside,.015,.08),Vector3(inside,.015,-.08),Vector3.DOWN,Color.WHITE)
		for plane:float in [edge,inside]:
			var outward:=Vector3(side if plane==edge else -side,0,0)
			_quad(st,Vector3(plane,.015,-.08),Vector3(plane,.015,.08),Vector3(plane,.035,.08),Vector3(plane,.035,-.08),outward,Color.WHITE)

static func _lens(st:SurfaceTool) -> void:
	var lower:=PackedVector2Array([Vector2(-.08,.008),Vector2(-.06,-.012),Vector2(0,-.0175),Vector2(.06,-.012),Vector2(.08,.008)])
	var face_normals:Array[Vector3]=[]
	var smooth_normals:Array[Vector3]=[]
	for i in range(lower.size()-1):
		var d:Vector2=lower[i+1]-lower[i]
		face_normals.append(Vector3(0,-d.x,d.y).normalized())
	for i in lower.size():
		if i==0:
			smooth_normals.append(face_normals[0])
		elif i==lower.size()-1:
			smooth_normals.append(face_normals[-1])
		else:
			smooth_normals.append((face_normals[i-1]+face_normals[i]).normalized())
	var half:=LENS_HALF_X
	for i in range(lower.size()-1):
		var a:=_point(-half,lower[i])
		var b:=_point(half,lower[i])
		var c:=_point(half,lower[i+1])
		var d:=_point(-half,lower[i+1])
		var na:Vector3=smooth_normals[i]
		var nb:Vector3=smooth_normals[i+1]
		_tri(st,a,b,c,na,na,nb,Color.WHITE)
		_tri(st,a,c,d,na,nb,nb,Color.WHITE)
	# A solid opal diffuser seats against the two housing lips at y=.015.
	_quad(st,Vector3(-half,.008,-.08),Vector3(half,.008,-.08),Vector3(half,.015,-.08),Vector3(-half,.015,-.08),Vector3.FORWARD,Color.WHITE)
	_quad(st,Vector3(-half,.008,.08),Vector3(half,.008,.08),Vector3(half,.015,.08),Vector3(-half,.015,.08),Vector3.BACK,Color.WHITE)
	_quad(st,Vector3(-half,.015,-.08),Vector3(half,.015,-.08),Vector3(half,.015,.08),Vector3(-half,.015,.08),Vector3.UP,Color.WHITE)
	var full:=lower.duplicate()
	full.append(Vector2(.08,.015))
	full.append(Vector2(-.08,.015))
	_cap(st,full,-half,Vector3.LEFT)
	_cap(st,full,half,Vector3.RIGHT)
