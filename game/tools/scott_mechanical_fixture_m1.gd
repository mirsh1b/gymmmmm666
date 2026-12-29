extends RefCounted
## ISOLATED Scott M1 mechanical rendering fixture. Never referenced by Game.
## This is a geometric prototype, not a load rating, clearance certification,
## fit solver, collision body, player/NPC setup, or score/network change.
const Layout=preload("res://station_layout.gd")
const Frames=preload("res://world/gym_frames.gd")
const H_MIN:=.50
const H_MAX:=.70
const H_PITCH:=.02
const Z_MIN:=.22
const Z_MAX:=.40
const Z_PITCH:=.03
const SEAT_SIZE:=Vector3(.52,.08,.42)
const OUTER_HALF:=.060
const OUTER_BORE:=.050
const INNER_HALF:=.045
const INNER_BORE:=.035
const SLEEVE_BOTTOM:=.135
const SLEEVE_TOP:=.400
const INNER_LENGTH:=.300
const INNER_BOTTOM_FROM_TOP:=.380
const HEIGHT_PIN_Y:=.340
const HEIGHT_THROW:=.122
const RAIL_THROW:=.018
const HOLE_R:=.00625
const PIN_R:=.005
const CAPTIVE_LOW:=.17155
const CAPTIVE_HIGH:=.38845
const CAPTIVE_HALF_W:=.011
const PIN_LUG_Y:=.060
const PIN_LUG_HALF_H:=.008
const FRONT_STOP:=.15955
const REAR_STOP:=.46045
const SUB:=12 # real conforming perimeter subdivisions per side
const SLOT:String="ScottMechanicalM1Scratch"
var root:Node3D
var carriage:Node3D
var inner:Node3D
var height_pin:Node3D
var rail_pin:Node3D
var old_seat:MeshInstance3D
var old_post:MeshInstance3D
var original:Dictionary={}
var parts:Dictionary={}
var new_meshes:Array[MeshInstance3D]=[]
var steel:Material
var polished:Material
var accent:Material
var height_top:=H_MIN
var rail_z:=Z_MIN
var unlocked:=""
var ready:=false

# Godot uses clockwise front winding. Explicitly orient each real triangle.
static func tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,normal:Vector3)->void:
	var order:=[a,b,c] if (c-a).cross(b-a).dot(normal)>=0. else [a,c,b]
	for value in order:
		var p:Vector3=value
		st.set_normal(normal.normalized());st.set_color(Color.WHITE);st.set_uv(Vector2(p.x,p.y));st.add_vertex(p)
static func quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,normal:Vector3)->void:
	tri(st,a,b,c,normal);tri(st,a,c,d,normal)
static func p3(p:Vector2,w:float)->Vector3:return Vector3(p.x,p.y,w)

# Sample each angular arc from one exact rectangle corner to the next.
# Shared horizontal seams use the identical x samples in reverse order,
# including blank end cells. This removes old axis-aligned T-junctions.
static func reference_outline(width:float,pitch:float)->Array[Vector2]:
	var hx:=width*.5;var hy:=pitch*.5
	var xx:Array[float]=[];var yy:Array[float]=[]
	var a:=atan2(-hy,-hx);var b:=atan2(-hy,hx)
	var c:=atan2(-hy,hx);var d:=atan2(hy,hx)
	for i in range(SUB+1):
		var t:=lerpf(a,b,float(i)/float(SUB))
		var u:=lerpf(c,d,float(i)/float(SUB))
		xx.append(clampf((-hy/sin(t))*cos(t)/hx,-1.,1.))
		yy.append(clampf((hx/cos(u))*sin(u)/hy,-1.,1.))
	xx[0]=-1.;xx[-1]=1.;yy[0]=-1.;yy[-1]=1.
	var out:Array[Vector2]=[]
	for i in SUB:out.append(Vector2(xx[i],-1.))
	for i in SUB:out.append(Vector2(1.,yy[i]))
	for i in SUB:out.append(Vector2(xx[SUB-i],1.))
	for i in SUB:out.append(Vector2(-1.,yy[SUB-i]))
	return out
static func outer_ring(ref:Array[Vector2],width:float,low:float,high:float)->Array[Vector2]:
	var out:Array[Vector2]=[]
	for p in ref:
		var v:=low if p.y==-1. else (high if p.y==1. else lerpf(low,high,(p.y+1.)*.5))
		out.append(Vector2(p.x*width*.5,v))
	return out
static func round_ring(ref:Array[Vector2],width:float,pitch:float,center:Vector2,radius:float)->Array[Vector2]:
	var out:Array[Vector2]=[]
	for p in ref:out.append(center+Vector2(p.x*width*.5,p.y*pitch*.5).normalized()*radius)
	return out
static func rectangular_ring(ref:Array[Vector2],size:Vector2,center:Vector2)->Array[Vector2]:
	var out:Array[Vector2]=[]
	for p in ref:out.append(center+Vector2(p.x*size.x*.5,p.y*size.y*.5))
	return out
static func shell_cell(st:SurfaceTool,outer:Array[Vector2],hole:Array[Vector2],center:Vector2,thickness:float,first:bool,last:bool)->void:
	var half:=thickness*.5
	for i in outer.size():
		var j:=(i+1)%outer.size()
		for sign_value in [-1.,1.]:
			var w:float=sign_value*half;var n:=Vector3(0,0,sign_value)
			if hole.is_empty():
				tri(st,p3(outer[i],w),p3(outer[j],w),p3(center,w),n)
			else:
				quad(st,p3(outer[i],w),p3(outer[j],w),p3(hole[j],w),p3(hole[i],w),n)
		if not hole.is_empty():
			var tangent:Vector2=hole[j]-hole[i]
			var inward:=Vector3(-tangent.y,tangent.x,0).normalized()
			# Hole ring is CCW; its left normal points into the void.
			quad(st,p3(hole[i],-half),p3(hole[j],-half),p3(hole[j],half),p3(hole[i],half),inward)
		var edge:=floori(float(i)/float(SUB))
		if edge==1 or edge==3 or (edge==0 and first) or (edge==2 and last):
			var normals:=[Vector3.DOWN,Vector3.RIGHT,Vector3.UP,Vector3.LEFT]
			var n:Vector3=normals[edge]
			quad(st,p3(outer[i],-half),p3(outer[j],-half),p3(outer[j],half),p3(outer[i],half),n)
static func panel(width:float,low:float,high:float,thickness:float,centers:Array,pitch:float,shift_u:=0.)->ArrayMesh:
	# Local XY plate, thickness along Z, real through-bores.
	var refs:=reference_outline(width,pitch)
	var sorted:Array=centers.duplicate();sorted.sort()
	var cells:Array=[]
	var cursor:=low
	for value in sorted:
		var y:=float(value);var lo:=y-pitch*.5;var hi:=y+pitch*.5
		if absf(lo-cursor)<.0000005:lo=cursor
		if lo<cursor-.0000005 or hi>high+.0000005:return null
		if lo>cursor+.0000005:cells.append({"lo":cursor,"hi":lo,"hole":false,"y":0.})
		cells.append({"lo":lo,"hi":hi,"hole":true,"y":y});cursor=hi
	if cursor<high-.0000005:cells.append({"lo":cursor,"hi":high,"hole":false,"y":0.})
	if cells.is_empty():return null
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in cells.size():
		var cell:Dictionary=cells[i]
		var outer:=outer_ring(refs,width,float(cell.lo),float(cell.hi))
		var ring:Array[Vector2]=[]
		var center:=Vector2(0.,(float(cell.lo)+float(cell.hi))*.5)
		if bool(cell.hole):
			center=Vector2(shift_u,float(cell.y));ring=round_ring(refs,width,pitch,center,HOLE_R)
		shell_cell(st,outer,ring,center,thickness,i==0,i==cells.size()-1)
	return st.commit()
static func rectangular_slot(width:float,low:float,high:float,thickness:float,hole_low:float,hole_high:float,hole_width:float)->ArrayMesh:
	var ref:=reference_outline(width,high-low)
	var outer:=outer_ring(ref,width,low,high)
	var center:=Vector2(0.,(hole_low+hole_high)*.5)
	var hole:=rectangular_ring(ref,Vector2(hole_width,hole_high-hole_low),center)
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	shell_cell(st,outer,hole,center,thickness,true,true)
	return st.commit()


static func block_mesh(size:Vector3)->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half:=size*.5
	for fixed in 3:
		var u:=(fixed+1)%3;var v:=(fixed+2)%3
		for sign_value in [-1.,1.]:
			var normal:=Vector3.ZERO;normal[fixed]=sign_value
			var points:Array[Vector3]=[]
			for corner in [[-1.,-1.],[1.,-1.],[1.,1.],[-1.,1.]]:
				var p:=Vector3.ZERO
				p[fixed]=half[fixed]*sign_value;p[u]=half[u]*float(corner[0]);p[v]=half[v]*float(corner[1]);points.append(p)
			quad(st,points[0],points[1],points[2],points[3],normal)
	return st.commit()
static func shaft_mesh(radius:float,length:float)->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half:=length*.5
	var ring:Array[Vector2]=[]
	for i in 32:
		var t:=TAU*float(i)/32.;ring.append(Vector2(cos(t),sin(t))*radius)
	for i in 32:
		var j:=(i+1)%32
		var a:Vector2=ring[i];var b:Vector2=ring[j]
		var lo_a:=Vector3(a.x,-half,a.y);var lo_b:=Vector3(b.x,-half,b.y)
		var up_a:=Vector3(a.x,half,a.y);var up_b:=Vector3(b.x,half,b.y)
		var n:=Vector3(a.x+b.x,0,a.y+b.y).normalized()
		quad(st,lo_a,lo_b,up_b,up_a,n)
		tri(st,Vector3.DOWN*half,lo_a,lo_b,Vector3.DOWN)
		tri(st,Vector3.UP*half,up_a,up_b,Vector3.UP)
	return st.commit()

func mesh_part(parent:Node3D,name_value:String,mesh:Mesh,at:Vector3,mat:Material,basis:=Basis.IDENTITY)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=name_value;node.mesh=mesh;node.material_override=mat
	parent.add_child(node);node.transform=Transform3D(basis,at)
	parts[name_value]=node;new_meshes.append(node);return node
func box(parent:Node3D,name_value:String,at:Vector3,size:Vector3,mat:Material)->MeshInstance3D:
	return mesh_part(parent,name_value,block_mesh(size),at,mat)
func cylinder(parent:Node3D,name_value:String,at:Vector3,radius:float,length:float,x_axis:bool,mat:Material)->MeshInstance3D:
	var basis:=Basis(Vector3(0,0,1),-PI*.5) if x_axis else Basis.IDENTITY
	return mesh_part(parent,name_value,shaft_mesh(radius,length),at,mat,basis)
func group(parent:Node3D,name_value:String,at:=Vector3.ZERO)->Node3D:
	var n:=Node3D.new();n.name=name_value;parent.add_child(n);n.position=at;return n
static func side_basis()->Basis:return Basis(Vector3(0,0,-1),Vector3.UP,Vector3.RIGHT)
static func flat_basis()->Basis:return Basis(Vector3.RIGHT,Vector3(0,0,-1),Vector3.UP)
func capture_original(yard:Node3D)->bool:
	var p:=Layout.center(16)
	var expected:={
		"seat":{"pos":Vector3(0,.42,.39),"size":SEAT_SIZE,"meta":"support_envelope_metres"},
		"post":{"pos":Vector3(0,.245,.39),"size":Vector3(.12,.42,.12),"meta":"original_frame_envelope"},
		"beam":{"pos":Vector3(0,.045,.02),"size":Vector3(.32,.09,1.40),"meta":"original_frame_envelope"},
		"front_foot":{"pos":Vector3(0,.055,-.54),"size":Vector3(.78,.11,.14),"meta":"original_frame_envelope"},
		"rear_foot":{"pos":Vector3(0,.055,.48),"size":Vector3(.78,.11,.14),"meta":"original_frame_envelope"},
		"pad_post":{"pos":Vector3(0,.43,-.23),"size":Vector3(.12,.78,.12),"meta":"original_frame_envelope"},
		"pad":{"pos":Vector3(0,.851,-.215),"size":Vector3(.64,.082,.402),"meta":"support_envelope_metres"}
	}
	for child in yard.get_children():
		if not child is MeshInstance3D:continue
		for k in expected:
			var item:Dictionary=expected[k]
			if child.position.distance_to(p+Vector3(item.pos))<.00001 and child.has_meta(item.meta) and Vector3(child.get_meta(item.meta)).is_equal_approx(Vector3(item.size)):
				if original.has(k):return false
				original[k]=child
	var idle:Node=yard.get_node_or_null("EquipmentIdle_16")
	if not is_instance_valid(idle):return false
	var parked:Node=idle.get_node_or_null("ParkedEZ")
	if not is_instance_valid(parked):return false
	original.parked=parked
	var cradles:Array[MeshInstance3D]=[]
	for child in yard.get_children():
		if not child is MeshInstance3D or not child.mesh is BoxMesh:continue
		var point:Vector3=child.position-p
		var size:Vector3=child.mesh.size
		if absf(absf(point.x)-.280)>.00001:continue
		var on_axis:=absf(point.z+.535)<.00001
		var lip_axis:=absf(absf(point.z+.535)-.034)<.00001
		var stem:=on_axis and absf(size.x-.056)<.00001 and absf(size.z-.066)<.00001
		var bed:=on_axis and size.is_equal_approx(Vector3(.068,.025,.080))
		var lip:=lip_axis and size.is_equal_approx(Vector3(.068,.018,.012))
		if stem or bed or lip:cradles.append(child)
	original.cradles=cradles
	for k in expected:
		if not original.has(k):return false
	if cradles.size()!=8:return false
	old_seat=original.seat;old_post=original.post
	return true

func build(yard:Node3D)->bool:
	if ready or not is_instance_valid(yard) or Layout.station_type(16)!=23 or not capture_original(yard):return false
	steel=Frames.finish(Frames.Graphite);polished=Frames.finish(Frames.Bare,1.);accent=Frames.finish(Frames.Accent,.3)
	root=group(yard,SLOT,Layout.center(16))
	carriage=group(root,"ZCarriage",Vector3(0,0,Z_MIN))
	inner=group(carriage,"HeightMember",Vector3(0,H_MIN-INNER_BOTTOM_FROM_TOP,0))
	height_pin=group(carriage,"HeightLock")
	rail_pin=group(carriage,"RailLock")
	# Fixed bearing tracks and retaining guide crown. All lower fixed
	# feet finish before the real rear cross-foot's z=.410 front edge.
	for dir in [-1.,1.]:
		var suffix:="L" if dir<0. else "R"
		for z in [.185,.397]:
			box(root,"TrackStandoff"+suffix+str(z),Vector3(dir*.070,.1035,z),Vector3(.024,.027,.022),steel)
		box(root,"TrackBearing"+suffix,Vector3(dir*.070,.121,.310),Vector3(.024,.008,.320),steel)
		box(root,"GuideWall"+suffix,Vector3(dir*.0815,.1325,.310),Vector3(.015,.015,.320),steel)
		box(root,"GuideCrown"+suffix,Vector3(dir*.0765,.144,.310),Vector3(.025,.008,.320),steel)
		for edge in [FRONT_STOP,REAR_STOP]:
			var z:float=float(edge)+(-.005 if edge==FRONT_STOP else .005)
			box(root,"RailStop"+suffix+str(edge),Vector3(dir*.064,.1315,z),Vector3(.012,.013,.010),accent)
	# Real seven-position fixed plate, horizontal through-bores.
	# Supports are between bores, never beneath a shaft tip. The old
	# .397 rear stand would intersect the fully inserted pin at z=.400.
	for z in [.195,.295,.385]:
		var length:=.022 if z==.195 else .010
		box(root,"DetentStand"+str(z),Vector3(.105,.106,z),Vector3(.024,.032,length),steel)
	var detents:Array=[]
	for i in 7:detents.append(.310-(Z_MIN+Z_PITCH*float(i)))
	mesh_part(root,"RailDetentPlate",panel(.030,-.120,.120,.008,detents,Z_PITCH),Vector3(.105,.126,.310),steel,flat_basis())
	# Moving flange with actual central 100mm square hole, a permanent
	# weld frame around the outer sleeve; never a solid filled post base.
	for dir in [-1.,1.]:
		var suffix:="L" if dir<0. else "R"
		box(carriage,"FlangeWing"+suffix,Vector3(dir*.060,.130,0),Vector3(.020,.010,.120),steel)
		box(carriage,"FlangeEnd"+suffix,Vector3(0,.130,dir*.055),Vector3(.100,.010,.010),steel)
	# Four hollow sleeve walls. Side walls have exact fixed height bores;
	# front/rear butt to the side walls without overlapping metal volumes.
	var outer_side:=panel(.120,SLEEVE_BOTTOM,SLEEVE_TOP,.010,[HEIGHT_PIN_Y],H_PITCH)
	for dir in [-1.,1.]:
		mesh_part(carriage,"OuterSide"+("L" if dir<0. else "R"),outer_side,Vector3(dir*.055,0,0),steel,side_basis())
	mesh_part(carriage,"OuterFront",panel(.100,SLEEVE_BOTTOM,SLEEVE_TOP,.010,[],H_PITCH),Vector3(0,0,-.055),steel)
	mesh_part(carriage,"OuterRearSlot",rectangular_slot(.100,SLEEVE_BOTTOM,SLEEVE_TOP,.010,CAPTIVE_LOW,CAPTIVE_HIGH,CAPTIVE_HALF_W*2.),Vector3(0,0,.055),steel)
	# The inner hollow post's 11 true height lock holes; fixed sleeve
	# overlaps at least .08m at maximum elevation.
	var holes:Array=[]
	for i in 11:holes.append(.020+H_PITCH*float(i))
	var inner_side:=panel(.090,0.,INNER_LENGTH,.010,holes,H_PITCH)
	for dir in [-1.,1.]:
		mesh_part(inner,"InnerSide"+("L" if dir<0. else "R"),inner_side,Vector3(dir*.040,0,0),polished,side_basis())
		mesh_part(inner,"InnerEnd"+("F" if dir<0. else "B"),panel(.070,0.,INNER_LENGTH,.010,[],H_PITCH),Vector3(0,0,dir*.040),polished)
	# The through-slot lug and external captive head physically stop
	# height movement at 0.45mm beyond the legal endpoints.
	box(inner,"CaptiveLug",Vector3(0,PIN_LUG_Y,.058),Vector3(.016,.016,.026),polished)
	box(inner,"CaptiveHead",Vector3(0,PIN_LUG_Y,.0745),Vector3(.034,.024,.007),accent)
	# Saddle flange welded around (not penetrating) the tube top,
	# original padded seat mesh and material with its original extents.
	for dir in [-1.,1.]:
		var suffix:="L" if dir<0. else "R"
		box(inner,"SeatSaddleSide"+suffix,Vector3(dir*.0975,.295,0),Vector3(.105,.010,.280),steel)
		box(inner,"SeatSaddleEnd"+suffix,Vector3(0,.295,dir*.0925),Vector3(.090,.010,.095),steel)
	mesh_part(inner,"OriginalHallPadSeat",old_seat.mesh,Vector3(0,.340,0),old_seat.material_override)
	# Height lock actually withdraws far enough to clear the moving
	# inner tube while staying captive in the fixed outer right bore.
	cylinder(height_pin,"HeightPinShaft",Vector3(.0025,HEIGHT_PIN_Y,0),PIN_R,.155,true,polished)
	cylinder(height_pin,"HeightPinHandle",Vector3(.085,HEIGHT_PIN_Y,0),.013,.010,true,accent)
	# Rail guide above the crown, held by a real crossing arm; the
	# guide hole moves with the seat, its fixed plate stays on the rail.
	box(carriage,"RailGuideBridge",Vector3(.075,.161,0),Vector3(.030,.012,.030),steel)
	mesh_part(carriage,"RailMovingGuide",panel(.030,-.015,.015,.012,[0.],Z_PITCH),Vector3(.105,.161,0),steel,flat_basis())
	cylinder(rail_pin,"RailPinShaft",Vector3(.105,.1535,0),PIN_R,.075,false,polished)
	cylinder(rail_pin,"RailPinHandle",Vector3(.105,.196,0),.013,.010,false,accent)
	for node in new_meshes:
		if not is_instance_valid(node.mesh) or node.mesh.get_faces().is_empty():root.queue_free();return false
	# Only the two obsolete test-scene visuals are hidden, never removed.
	old_seat.hide();old_post.hide();ready=true;return true

static func h_detent(value:float)->float:return H_MIN+H_PITCH*float(roundi((value-H_MIN)/H_PITCH))
static func z_detent(value:float)->float:return Z_MIN+Z_PITCH*float(roundi((value-Z_MIN)/Z_PITCH))
func unlock_axis(axis:String)->bool:
	if not ready or not unlocked.is_empty() or axis not in ["height","rail"]:return false
	if absf(height_top-h_detent(height_top))>.00005 or absf(rail_z-z_detent(rail_z))>.00005:return false
	unlocked=axis
	if axis=="height":height_pin.position.x=HEIGHT_THROW
	else:rail_pin.position.y=RAIL_THROW
	return true
func move_height(value:float)->bool:
	if not ready or unlocked!="height" or not is_finite(value) or value<H_MIN-.0000001 or value>H_MAX+.0000001:return false
	height_top=clampf(value,H_MIN,H_MAX);inner.position.y=height_top-INNER_BOTTOM_FROM_TOP;return true
func move_rail(value:float)->bool:
	if not ready or unlocked!="rail" or not is_finite(value) or value<Z_MIN-.0000001 or value>Z_MAX+.0000001:return false
	rail_z=clampf(value,Z_MIN,Z_MAX);carriage.position.z=rail_z;return true
func lock_axis(axis:String)->bool:
	if not ready or unlocked!=axis:return false
	if axis=="height":
		var h:=h_detent(height_top)
		if absf(height_top-h)>.00005 or not move_height(h):return false
		height_pin.position.x=0.
	elif axis=="rail":
		var z:=z_detent(rail_z)
		if absf(rail_z-z)>.00005 or not move_rail(z):return false
		rail_pin.position.y=0.
	else:return false
	unlocked="";return true
