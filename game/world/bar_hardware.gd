extends RefCounted
## Physical representation only. The supported load always comes from PlateLoad.
## The two shoulders are at +/-700 mm, each sleeve ends at 1210 mm, the split
## clamp occupies exactly 30 mm after the last plate, and never occupies the bore.
const Load=preload("res://plate_load.gd")
static var shapes:Dictionary={}
static var mats:Dictionary={}
static func mat(kind:int)->StandardMaterial3D:
	if not mats.has(kind):
		var m:=StandardMaterial3D.new();m.vertex_color_use_as_albedo=true;m.vertex_color_is_srgb=true
		m.metallic=[.83,.77,.71][kind];m.roughness=[.32,.42,.49][kind]
		mats[kind]=m
	return mats[kind]
static func tri(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,tint:Color,normal:Vector3=Vector3.ZERO)->void:
	var cw:Vector3=(c-a).cross(b-a)
	if cw.length_squared()<1e-20:return
	var n:=normal if normal.length_squared()>.1 else cw.normalized()
	if cw.dot(n)<0.:
		var previous:=b;b=c;c=previous
	for p in [a,b,c]:s.set_color(tint);s.set_normal(n);s.add_vertex(p)
static func ring(s:SurfaceTool,profile:Array,colors:Array,segments:int,lo:=0.,hi:=TAU)->void:
	# Positive radial normal for the exterior path of increasing axial latitude.
	for k in range(profile.size()-1):
		var a:Vector2=profile[k];var b:Vector2=profile[k+1]
		var n2:=Vector2(b.y-a.y,a.x-b.x).normalized();var tint:Color=colors[mini(k,colors.size()-1)]
		for j in segments:
			var u:=lerpf(lo,hi,float(j)/segments);var v:=lerpf(lo,hi,float(j+1)/segments)
			var corners:Array=[[a,u],[a,v],[b,u],[a,v],[b,v],[b,u]]
			if a.x<.0000001:corners=[[a,v],[b,v],[b,u]]
			elif b.x<.0000001:corners=[[a,u],[a,v],[b,u]]
			for pair in corners:
				var rr:Vector2=pair[0];var ang:float=pair[1];s.set_color(tint);s.set_normal(Vector3(n2.x*cos(ang),n2.y,n2.x*sin(ang)));s.add_vertex(Vector3(rr.x*cos(ang),rr.y,rr.x*sin(ang)))
static func mesh(s:SurfaceTool,k:int)->ArrayMesh:
	s.index();var m:=s.commit();m.surface_set_material(0,mat(k));return m
static func box(s:SurfaceTool,center:Vector3,sz:Vector3,tint:Color)->void:
	var h:=sz*.5
	var vv:=[Vector3(-h.x,-h.y,-h.z),Vector3(h.x,-h.y,-h.z),Vector3(h.x,h.y,-h.z),Vector3(-h.x,h.y,-h.z),Vector3(-h.x,-h.y,h.z),Vector3(h.x,-h.y,h.z),Vector3(h.x,h.y,h.z),Vector3(-h.x,h.y,h.z)]
	for q in [[0,1,2,3],[5,4,7,6],[4,0,3,7],[1,5,6,2],[3,2,6,7],[4,5,1,0]]:
		tri(s,center+vv[q[0]],center+vv[q[1]],center+vv[q[2]],tint);tri(s,center+vv[q[0]],center+vv[q[2]],center+vv[q[3]],tint)
static func rod_mesh(radius:float)->ArrayMesh:
	var key:="rod"+str(radius);if shapes.has(key):return shapes[key]
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var silver:=Color("#c8ced0");var brushed:=Color("#aeb8bb");var cut:=Color("#74828a")
	# Turned end, sleeve, bronze-coloured bushing, forged shoulder, shaft.
	# All dimensions are metres, not scaled by user stature or loaded mass.
	var half:Array=[Vector2(0,-1.210),Vector2(.020,-1.210),Vector2(.02465,-1.2078),Vector2(.02465,-1.203),Vector2(.0243,-1.2025),Vector2(.02465,-1.202),Vector2(.02465,-.703),Vector2(.0248,-.700),Vector2(.0370,-.700),Vector2(.0390,-.698),Vector2(.0390,-.688),Vector2(.0360,-.685),Vector2(.021,-.684),Vector2(radius,-.682),Vector2(radius,-.475),Vector2(radius*.987,-.4748),Vector2(radius*.987,-.472),Vector2(radius,-.4718),Vector2(radius,-.160),Vector2(radius,0)]
	var cols:Array=[cut,silver,brushed,cut,cut,silver,Color("#a49978"),silver,brushed,silver,silver,brushed,brushed,silver,cut,cut,cut,brushed,silver]
	var profile:=half.duplicate();var final_cols:=cols.duplicate()
	for i in range(half.size()-2,-1,-1):
		var p:Vector2=half[i];profile.append(Vector2(p.x,-p.y));final_cols.append(cols[i])
	ring(s,profile,final_cols,40);shapes[key]=mesh(s,0);return shapes[key]
static func collar_mesh()->ArrayMesh:
	if shapes.has("lock"):return shapes.lock
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark:=Color("#5a6162");var bright:=Color("#a1a8a6")
	# Split machined lock, 50.3 mm clearance bore, not a closed cylinder.
	var profile:Array=[Vector2(.02515,-.015),Vector2(.0345,-.015),Vector2(.0375,-.012),Vector2(.0375,.012),Vector2(.035,.015),Vector2(.02515,.015),Vector2(.02515,-.015)]
	var colors:Array=[bright,bright,dark,bright,bright,Color("#343a3b")];ring(s,profile,colors,32,.16,TAU-.16)
	for ang:float in [.16,TAU-.16]:
		var inner:=Vector3(.02515*cos(ang),0,.02515*sin(ang));var outer:=Vector3(.035*cos(ang),0,.035*sin(ang))
		var e:=Vector3.UP*.0147
		if ang<1.:tri(s,inner-e,outer-e,outer+e,bright);tri(s,inner-e,outer+e,inner+e,bright)
		else:tri(s,inner+e,outer+e,outer-e,bright);tri(s,inner+e,outer-e,inner-e,bright)
	box(s,Vector3(.039,0,0),Vector3(.012,.017,.024),dark)
	box(s,Vector3(.046,0,.0095),Vector3(.008,.010,.034),Color("#42494c"))
	shapes.lock=mesh(s,1);return shapes.lock
static func dress(rod:MeshInstance3D,radius:float)->void:
	rod.mesh=rod_mesh(radius);rod.material_override=null;rod.set_meta("stock_span_mm",2420)
static func locks(bar:Node3D,used_mm:int)->void:
	# Not allocated on every resident during startup; shared geometry is reused.
	if used_mm<0 or used_mm>Load.SLEEVE_MM:return
	var pair:=bar.get_node_or_null("WorkingRetainers") as Node3D
	if used_mm==0:
		if pair:pair.visible=false
		return
	if not pair:
		pair=Node3D.new();pair.name="WorkingRetainers";bar.add_child(pair)
		for side in [-1,1]:
			var n:=MeshInstance3D.new();n.name="Left" if side<0 else "Right";n.mesh=collar_mesh();n.rotation.z=PI*.5;pair.add_child(n)
	pair.visible=true
	var center:float=float(Load.SLEEVE_START_MM+used_mm)+float(Load.COLLAR_MM)*.5
	pair.get_child(0).position.x=-center*.001;pair.get_child(1).position.x=center*.001
static func cradle_mesh()->ArrayMesh:
	if shapes.has("cradle"):return shapes.cradle
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coat:=Color("#4b575a");var recess:=Color("#333c40");var wear:=Color("#9ba7a8")
	# Each J cradle is a folded 74 mm wide assembly. Open upward for real
	# lift-off; the inner arc touches the bare shaft, never its first plate.
	box(s,Vector3(0,-.052,-.066),Vector3(.074,.17,.025),coat)
	box(s,Vector3(0,-.037,-.016),Vector3(.074,.022,.104),coat)
	box(s,Vector3(0,-.012,.0305),Vector3(.074,.041,.013),recess)
	var w:=.037;var inner:=.016;var outer:=.028
	for j in 17:
		var a:=lerpf(-1.32,1.32,float(j)/17.);var b:=lerpf(-1.32,1.32,float(j+1)/17.)
		var na:=Vector3(0,-cos(a),sin(a));var nb:=Vector3(0,-cos(b),sin(b))
		var ia:=na*inner;var ib:=nb*inner;var oa:=na*outer;var ob:=nb*outer;var x:=Vector3.RIGHT*w
		tri(s,ia-x,ib-x,ib+x,wear,-na);tri(s,ia-x,ib+x,ia+x,wear,-nb)
		tri(s,oa+x,ob+x,ob-x,coat,na);tri(s,oa+x,ob-x,oa-x,coat,nb)
		tri(s,ia+x,ib+x,ob+x,coat,Vector3.RIGHT);tri(s,ia+x,ob+x,oa+x,coat,Vector3.RIGHT)
		tri(s,ia-x,oa-x,ob-x,coat,Vector3.LEFT);tri(s,ia-x,ob-x,ib-x,coat,Vector3.LEFT)
		if j==0 or j==16:
			var v:=ia if j==0 else ib;var e:=oa if j==0 else ob
			tri(s,v+x,v-x,e-x,recess);tri(s,v+x,e-x,e+x,recess)
	shapes.cradle=mesh(s,2);return shapes.cradle
static func bench_support(yard,point:Vector3,side:float)->void:
	var x:=side*.610
	# Maintain station/contact root and existing movement geometry. These
	# pieces, like their replacements, are render meshes only.
	yard.tube(point+Vector3(x,0,-.430),point+Vector3(x,1.281,-.430),.045,Color("#343e46"))
	yard.box_at(point+Vector3(x,.027,-.430),Vector3(.130,.054,.205),Color("#414a4d"))
	var base:=MeshInstance3D.new();base.mesh=cradle_mesh();base.name="BenchShaftCradle";base.position=point+Vector3(x,1.29,-.36);yard.add_child(base)
