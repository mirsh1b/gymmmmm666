extends PrimitiveMesh
## Rebuilt metre-scale geometry, independent of gameplay. Real cut vent bays,
## structural section profiles, and continuous oak grain charts on four slats.
enum Part { DUCT, FLANGE, HANGER, COLUMN, BAFFLE_BACK, BAFFLE_WOOD }
var part:int=Part.DUCT
const DUCT_HALF:=Vector3(.26,.19,6.30)
const VENT_CENTRES=[-4.175,-1.425,1.325,4.075]
const VENT_HALF:=.42
const VENT_X:=.125
const ROOF_CENTRE_X:=2.0
const ROOF_HALF_X:=11.35
const HANGER_X:=-7.24
const HANGER_Y:=4.29
const ROOF_BREAKS=[0.,.14,.22,.46,.54,1.]
const ROOF_DEPTH=[0.,0.,.043,.043,0.,0.]

func _create_mesh_array()->Array:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match part:
		Part.DUCT:_duct(st)
		Part.FLANGE:_flange(st)
		Part.HANGER:_hanger(st)
		Part.COLUMN:_column(st)
		Part.BAFFLE_BACK:_box(st,Vector3(-1.115,.008,-.21),Vector3(1.115,.07,.21),.82)
		Part.BAFFLE_WOOD:_wood(st)
		_:return []
	st.generate_tangents()
	st.index()
	return st.commit_to_arrays()

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,ua:Vector2,ub:Vector2,uc:Vector2,wanted:Vector3,tone:float)->void:
	var cross:Vector3=(c-a).cross(b-a)
	if cross.length_squared()<=1.e-14:return
	var pts:Array[Vector3]=[a,b,c]
	var uv:Array[Vector2]=[ua,ub,uc]
	var normal:=cross.normalized()
	var forward:=normal.dot(wanted)>0.
	if not forward:normal=-normal
	for j in 3:
		var i:=j if forward or j==0 else 3-j
		st.set_normal(normal)
		st.set_color(Color(tone,tone,tone,1.0))
		st.set_uv(uv[i])
		st.add_vertex(pts[i])

static func _quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,wanted:Vector3,tone:=1.,offset:=Vector2.ZERO)->void:
	# Chart U and V are local surface metres, with positive nondegenerate area.
	var u:float=a.distance_to(b);var v:float=a.distance_to(d)
	_tri(st,a,b,c,offset,offset+Vector2(u,0),offset+Vector2(u,v),wanted,tone)
	_tri(st,a,c,d,offset,offset+Vector2(u,v),offset+Vector2(0,v),wanted,tone)

static func _box(st:SurfaceTool,a:Vector3,b:Vector3,tone:=1.)->void:
	var p:=a;var q:=b
	_quad(st,Vector3(p.x,p.y,p.z),Vector3(q.x,p.y,p.z),Vector3(q.x,p.y,q.z),Vector3(p.x,p.y,q.z),Vector3.DOWN,tone)
	_quad(st,Vector3(p.x,q.y,p.z),Vector3(q.x,q.y,p.z),Vector3(q.x,q.y,q.z),Vector3(p.x,q.y,q.z),Vector3.UP,tone)
	_quad(st,Vector3(p.x,p.y,p.z),Vector3(p.x,q.y,p.z),Vector3(p.x,q.y,q.z),Vector3(p.x,p.y,q.z),Vector3.LEFT,tone)
	_quad(st,Vector3(q.x,p.y,p.z),Vector3(q.x,q.y,p.z),Vector3(q.x,q.y,q.z),Vector3(q.x,p.y,q.z),Vector3.RIGHT,tone)
	_quad(st,Vector3(p.x,p.y,p.z),Vector3(q.x,p.y,p.z),Vector3(q.x,q.y,p.z),Vector3(p.x,q.y,p.z),Vector3.FORWARD,tone)
	_quad(st,Vector3(p.x,p.y,q.z),Vector3(q.x,p.y,q.z),Vector3(q.x,q.y,q.z),Vector3(p.x,q.y,q.z),Vector3.BACK,tone)

static func _octagon(x:float,y:float,chamfer:float)->PackedVector2Array:
	return PackedVector2Array([Vector2(-x+chamfer,-y),Vector2(x-chamfer,-y),Vector2(x,-y+chamfer),Vector2(x,y-chamfer),Vector2(x-chamfer,y),Vector2(-x+chamfer,y),Vector2(-x,y-chamfer),Vector2(-x,-y+chamfer)])

static func _p(z:float,xy:Vector2)->Vector3:return Vector3(xy.x,xy.y,z)
static func _z_cap(st:SurfaceTool,profile:PackedVector2Array,z:float,direction:Vector3,tone:float)->void:
	var ids:=Geometry2D.triangulate_polygon(profile)
	for i in range(0,ids.size(),3):
		var a:=profile[ids[i]];var b:=profile[ids[i+1]];var c:=profile[ids[i+2]]
		_tri(st,_p(z,a),_p(z,b),_p(z,c),a,b,c,direction,tone)

static func _bottom(st:SurfaceTool,x0:float,x1:float,z0:float,z1:float)->void:
	_quad(st,Vector3(x0,-.19,z0),Vector3(x1,-.19,z0),Vector3(x1,-.19,z1),Vector3(x0,-.19,z1),Vector3.DOWN,.96)

static func _vent(st:SurfaceTool,z:float)->void:
	var z0:=z-VENT_HALF;var z1:=z+VENT_HALF
	_bottom(st,-.235,-VENT_X,z0,z1)
	_bottom(st,VENT_X,.235,z0,z1)
	# Opening has no solid bottom underneath it. Dark rear plane is 26 mm
	# recessed in the duct; reveal sides and physically separated louvre blades.
	_quad(st,Vector3(-VENT_X,-.164,z0),Vector3(VENT_X,-.164,z0),Vector3(VENT_X,-.164,z1),Vector3(-VENT_X,-.164,z1),Vector3.DOWN,.22)
	for x:float in [-VENT_X,VENT_X]:
		_quad(st,Vector3(x,-.19,z0),Vector3(x,-.164,z0),Vector3(x,-.164,z1),Vector3(x,-.19,z1),Vector3(-signf(x),0,0),.48)
	for zz:float in [z0,z1]:
		_quad(st,Vector3(-VENT_X,-.19,zz),Vector3(VENT_X,-.19,zz),Vector3(VENT_X,-.164,zz),Vector3(-VENT_X,-.164,zz),Vector3(0,0,signf(z-zz)),.48)
	for i in 12:
		var blade:float=z+(float(i)-5.5)*.064
		_box(st,Vector3(-.121,-.188,blade-.013),Vector3(.121,-.177,blade+.013),.72)

static func _duct(st:SurfaceTool)->void:
	var xy:=_octagon(.26,.19,.025)
	# The bottom edge (0) is emitted separately around true cut openings.
	for i in range(1,xy.size()):
		var a:=xy[i];var b:=xy[(i+1)%xy.size()];var d:=b-a
		_quad(st,_p(-6.3,a),_p(6.3,a),_p(6.3,b),_p(-6.3,b),Vector3(d.y,-d.x,0),.93 if i%2 else 1.)
	_z_cap(st,xy,-6.3,Vector3.FORWARD,.92)
	_z_cap(st,xy,6.3,Vector3.BACK,.92)
	var cursor:float=-6.3
	for z:float in VENT_CENTRES:
		_bottom(st,-.235,.235,cursor,z-VENT_HALF)
		_vent(st,z)
		cursor=z+VENT_HALF
	_bottom(st,-.235,.235,cursor,6.3)

static func _flange(st:SurfaceTool)->void:
	var outer:=_octagon(.28,.205,.035)
	var inner:=_octagon(.259,.189,.025)
	for i in outer.size():
		var j:int=(i+1)%outer.size();var a:=outer[i];var b:=outer[j];var d:=b-a
		_quad(st,_p(-.0375,a),_p(.0375,a),_p(.0375,b),_p(-.0375,b),Vector3(d.y,-d.x,0),.91)
		for z:float in [-.0375,.0375]:
			_quad(st,_p(z,a),_p(z,b),_p(z,inner[j]),_p(z,inner[i]),Vector3(0,0,signf(z)),.84)
	# Interior overlap with duct is intentional; no exposed coplanar plate.

static func roof_y(world_x:float)->float:
	var x:float=world_x-ROOF_CENTRE_X
	var u:float=fposmod((x+ROOF_HALF_X)/(2.*ROOF_HALF_X/38.),1.)
	for i in range(ROOF_BREAKS.size()-1):
		if u<=float(ROOF_BREAKS[i+1]):
			var f:float=(u-float(ROOF_BREAKS[i]))/(float(ROOF_BREAKS[i+1])-float(ROOF_BREAKS[i]))
			return 5.54-.11+lerpf(float(ROOF_DEPTH[i]),float(ROOF_DEPTH[i+1]),f)
	return 5.43

static func _saddle_level(local_x:float)->float:return roof_y(HANGER_X+local_x)-HANGER_Y+.003

static func _hanger(st:SurfaceTool)->void:
	# A physical upper saddle follows every crossed roof fold exactly and
	# enters the real underside by just 3 mm; the rod meets the duct top.
	var cuts:Array[float]=[-.055,.055]
	var pitch:float=2.*ROOF_HALF_X/38.
	for i in range(38):
		for q:float in ROOF_BREAKS:
			var x:float=ROOF_CENTRE_X-ROOF_HALF_X+(float(i)+q)*pitch-HANGER_X
			if x>-.055 and x<.055 and not cuts.any(func(v:float)->bool:return absf(v-x)<.00001):cuts.append(x)
	cuts.sort()
	# Rod's upper edge follows the same fold breakpoints. It penetrates
	# the saddle by 3 mm rather than floating beneath the sloped side.
	var rod_cuts:Array[float]=[-.0225,.0225]
	for x:float in cuts:
		if absf(x)<.0225:rod_cuts.append(x)
	rod_cuts.sort()
	for i in range(rod_cuts.size()-1):
		var a:float=rod_cuts[i];var b:float=rod_cuts[i+1];var ya:=_saddle_level(a)-.022;var yb:=_saddle_level(b)-.022
		_quad(st,Vector3(a,ya,-.025),Vector3(b,yb,-.025),Vector3(b,yb,.025),Vector3(a,ya,.025),Vector3.UP,.92)
		_quad(st,Vector3(a,0,-.025),Vector3(b,0,-.025),Vector3(b,0,.025),Vector3(a,0,.025),Vector3.DOWN,.92)
		for zz:float in [-.025,.025]:
			_quad(st,Vector3(a,0,zz),Vector3(b,0,zz),Vector3(b,yb,zz),Vector3(a,ya,zz),Vector3(0,0,signf(zz)),.92)
	for x:float in [-.0225,.0225]:
		var y:=_saddle_level(x)-.022
		_quad(st,Vector3(x,0,-.025),Vector3(x,y,-.025),Vector3(x,y,.025),Vector3(x,0,.025),Vector3(signf(x),0,0),.92)
	for i in range(cuts.size()-1):
		var a:float=cuts[i];var b:float=cuts[i+1];var ya:=_saddle_level(a);var yb:=_saddle_level(b)
		_quad(st,Vector3(a,ya,-.07),Vector3(b,yb,-.07),Vector3(b,yb,.07),Vector3(a,ya,.07),Vector3.UP,.76)
		_quad(st,Vector3(a,ya-.025,-.07),Vector3(b,yb-.025,-.07),Vector3(b,yb-.025,.07),Vector3(a,ya-.025,.07),Vector3.DOWN,.76)
		for zz:float in [-.07,.07]:
			_quad(st,Vector3(a,ya-.025,zz),Vector3(b,yb-.025,zz),Vector3(b,yb,zz),Vector3(a,ya,zz),Vector3(0,0,signf(zz)),.76)
	for x:float in [-.055,.055]:
		var y:=_saddle_level(x)
		_quad(st,Vector3(x,y-.025,-.07),Vector3(x,y,-.07),Vector3(x,y,.07),Vector3(x,y-.025,.07),Vector3(signf(x),0,0),.76)

static func _column(st:SurfaceTool)->void:
	# Hot-rolled I-section, grounded to old physical rubber at y=.029.
	var xy:=PackedVector2Array([Vector2(-.08,-.10),Vector2(.08,-.10),Vector2(.08,-.063),Vector2(.023,-.063),Vector2(.023,.063),Vector2(.08,.063),Vector2(.08,.10),Vector2(-.08,.10),Vector2(-.08,.063),Vector2(-.023,.063),Vector2(-.023,-.063),Vector2(-.08,-.063)])
	for i in xy.size():
		var a:=xy[i];var b:=xy[(i+1)%xy.size()];var d:=b-a
		_quad(st,Vector3(a.x,-2.623,a.y),Vector3(a.x,2.623,a.y),Vector3(b.x,2.623,b.y),Vector3(b.x,-2.623,b.y),Vector3(d.y,0,-d.x),.94 if i in [3,9] else 1.)
	var ids:=Geometry2D.triangulate_polygon(xy)
	for y:float in [-2.623,2.623]:
		for i in range(0,ids.size(),3):
			var a:=xy[ids[i]];var b:=xy[ids[i+1]];var c:=xy[ids[i+2]]
			_tri(st,Vector3(a.x,y,a.y),Vector3(b.x,y,b.y),Vector3(c.x,y,c.y),a,b,c,Vector3(0,signf(y),0),.9)

static func _wood(st:SurfaceTool)->void:
	# Four separate deeply beveled longitudinal slats: grain U is along
	# the actual 2.23 m timber; V is continuous along the section perimeter.
	# Start the sole UV chart seam on the hidden top, embedded in backing.
	var profile:=PackedVector2Array([Vector2(.029,.012),Vector2(-.029,.012),Vector2(-.037,.004),Vector2(-.037,-.062),Vector2(-.029,-.070),Vector2(.029,-.070),Vector2(.037,-.062),Vector2(.037,.004)])
	var ids:=Geometry2D.triangulate_polygon(profile)
	for z:float in [-.1575,-.0525,.0525,.1575]:
		var seam:float=0.
		for i in profile.size():
			var a:=profile[i];var b:=profile[(i+1)%profile.size()];var d:=b-a
			_quad(st,Vector3(-1.115,a.y,z+a.x),Vector3(1.115,a.y,z+a.x),Vector3(1.115,b.y,z+b.x),Vector3(-1.115,b.y,z+b.x),Vector3(0,-d.x,d.y),1.,Vector2(0,seam))
			seam+=d.length()
		for x:float in [-1.115,1.115]:
			for i in range(0,ids.size(),3):
				var a:=profile[ids[i]];var b:=profile[ids[i+1]];var c:=profile[ids[i+2]]
				_tri(st,Vector3(x,a.y,z+a.x),Vector3(x,b.y,z+b.x),Vector3(x,c.y,z+c.x),a,b,c,Vector3(signf(x),0,0),1.)
