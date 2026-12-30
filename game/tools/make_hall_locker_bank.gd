extends SceneTree
## Five fixed doors for the existing west-wall locker carcasses. Original folded-sheet
## geometry; metres, +X towards the room. No nodes per fitting, texture files,
## extra lights, clocks, interactions or physics. One indexed bank: enamel, zinc and existing CC0 oak.
const EDGE:=Color("#42524c")
const SHADOW:=Color("#25332f")
const WELL:=Color("#24302e")
const CARD:=Color("#c6c1a8")
const INK:=Color("#33443b")
const ZINC:=Color("#a7ada9")
const FACE:=0.024
const HALF:=0.247
const Y0:=0.207
const Y1:=1.914
const SLOT:=0.137
# Offline only. Do not generate tangents / LODs in a live career.
func _initialize()->void:
	var source:=_build();var opt:=ImporterMesh.new()
	for i in source.get_surface_count():opt.add_surface(Mesh.PRIMITIVE_TRIANGLES,source.surface_get_arrays(i),[],{},source.surface_get_material(i),["Powder coat","Satin zinc","Oiled oak"][i])
	opt.generate_lods(60.,25.,[])
	for i in source.get_surface_count():
		var tiers:=[]
		for j in opt.get_surface_lod_count(i):tiers.append([opt.get_surface_lod_size(i,j),opt.get_surface_lod_indices(i,j).size()/3])
		print("LOCKER_LOD surface=",i," near=",source.surface_get_array_index_len(i)/3," tiers=",tiers)
	var out:=opt.get_mesh();out.resource_name="West wall | five retained lockers";var path:="res://assets/hall/locker_bank.res"
	if not OS.get_cmdline_user_args().is_empty():path=OS.get_cmdline_user_args()[0]
	var e:=ResourceSaver.save(out,path,ResourceSaver.FLAG_COMPRESS);print("LOCKER_BAKE error=",e," file=",path);quit(0 if e==OK else 1)

static func _tri(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,n:Vector3,tone:Color)->void:
	if (b-a).cross(c-a).length_squared()<1e-16:return
	var pts:=[a,c,b] if (b-a).cross(c-a).dot(n)>0. else [a,b,c]
	for pt:Vector3 in pts:
		var unit:=n.normalized();var an:=unit.abs()
		# True metre chart on each stamp: no floating grain or camera-dependent UVs.
		var uv:=Vector2(pt.z,pt.y) if an.x>=an.y and an.x>=an.z else (Vector2(pt.z,pt.x) if an.y>=an.z else Vector2(pt.x,pt.y))
		s.set_uv(uv);s.set_normal(unit);s.set_color(tone);s.add_vertex(pt)

static func _quad(s:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,tone:Color)->void:
	_tri(s,a,b,c,n,tone);_tri(s,a,c,d,n,tone)

static func _face(s:SurfaceTool,x:float,z0:float,z1:float,y0:float,y1:float,col:Color)->void:
	_quad(s,Vector3(x,y0,z0),Vector3(x,y0,z1),Vector3(x,y1,z1),Vector3(x,y1,z0),Vector3.RIGHT,col)

static func _loop(x:float,z:float,w:float,low:float,high:float,r:float)->PackedVector3Array:
	return PackedVector3Array([Vector3(x,low,z-w+r),Vector3(x,low,z+w-r),Vector3(x,low+r,z+w),Vector3(x,high-r,z+w),Vector3(x,high,z+w-r),Vector3(x,high,z-w+r),Vector3(x,high-r,z-w),Vector3(x,low+r,z-w)])

static func _band(s:SurfaceTool,outer:PackedVector3Array,inner:PackedVector3Array,col:Color)->void:
	for i in outer.size():
		var j:=(i+1)%outer.size();var a:=outer[i];var b:=outer[j];var c:=inner[j];var d:=inner[i]
		# Clockwise loops on the face; cross the circumferential and inward tangents.
		var n:=(c-a).cross(b-a).normalized()
		_quad(s,a,b,c,d,n,col)

static func _vent(s:SurfaceTool,z:float,y:float,tone:Color)->void:
	# A cut aperture, not painted parallel bars. A dark inner back, two cheeks
	# and a sheet-metal hood; its underside stands 12 mm clear of the face.
	var a:=Vector3(FACE,y+.011,z-SLOT);var b:=Vector3(FACE,y+.011,z+SLOT)
	var c:=Vector3(.037,y+.001,z+SLOT-.009);var d:=Vector3(.037,y+.001,z-SLOT+.009)
	var e:=Vector3(FACE,y-.011,z+SLOT);var f:=Vector3(FACE,y-.011,z-SLOT)
	_face(s,.0008,z-SLOT,z+SLOT,y-.011,y+.011,WELL)
	_quad(s,a,b,c,d,(b-a).cross(c-a).normalized(),tone)
	_tri(s,a,d,f,Vector3(0,0,-1),EDGE);_tri(s,b,e,c,Vector3(0,0,1),EDGE)
	_quad(s,d,c,c+Vector3.DOWN*.002,d+Vector3.DOWN*.002,Vector3.RIGHT,EDGE)

static func _box(s:SurfaceTool,center:Vector3,dims:Vector3,col:Color)->void:
	var h:=dims*.5
	for axis in 3:
		var u:=(axis+1)%3;var v:=(axis+2)%3
		for k in [-1,1]:
			var n:=Vector3.ZERO;n[axis]=k;var p:=center+n*h[axis]
			var a:=Vector3.ZERO;a[u]=h[u];var b:=Vector3.ZERO;b[v]=h[v]
			_quad(s,p-a-b,p+a-b,p+a+b,p-a+b,n,col)

static func _door(s:SurfaceTool,m:SurfaceTool,z:float,i:int)->void:
	# Slight real-world batch variation in enamel, held close in brightness.
	var tone:Color=[Color("#4d665e"),Color("#536d63"),Color("#4a635c"),Color("#50695f"),Color("#536a60")][i];var rim:=_loop(-.001,z,.285,.165,1.955,.009)
	var fold:=_loop(.017,z,.284,.166,1.954,.010);var lip:=_loop(.029,z,.278,.172,1.948,.010)
	var bevel:=_loop(.029,z,.255,.197,1.924,.008);var field:=_loop(FACE,z,HALF,Y0,Y1,0.)
	_band(s,rim,fold,EDGE);_band(s,fold,lip,tone);_band(s,lip,bevel,tone);_band(s,bevel,field,tone)
	# The three-column cap never covers its five real vent apertures.
	_face(s,FACE,z-HALF,z-SLOT,Y0,Y1,tone);_face(s,FACE,z+SLOT,z+HALF,Y0,Y1,tone)
	var prev:=Y0
	for cy:float in [.338,.391,1.623,1.676,1.729]:
		_face(s,FACE,z-SLOT,z+SLOT,prev,cy-.011,tone);_vent(s,z,cy,tone);prev=cy+.011
	_face(s,FACE,z-SLOT,z+SLOT,prev,Y1,tone)
	# A folded keeper with an inserted paper card, not a floating label node.
	var badge:=z-.142;_box(m,Vector3(.0295,1.822,badge),Vector3(.011,.072,.126),ZINC)
	_face(s,.0354,badge-.053,badge+.053,1.795,1.849,CARD)
	# Neutral exchangeable name strip: the stencil below already gives the ID.
	_face(s,.0359,badge-.044,badge+.031,1.807,1.8088,Color("#998e79"))
	_face(s,.0359,badge+.036,badge+.044,1.808,1.835,Color("#75867b"))
	# Readable enamel bay numbers catch the eye on approach; the smaller
	# zinc card is the up-close detail. Both lie on the actual metal face.
	_digit(s,0,z-.056,1.412,3.12,FACE+.00075,Color("#d9d4b8"))
	_digit(s,5-i,z-.164,1.412,3.12,FACE+.00075,Color("#d9d4b8"))
	# Satin hanging pull: two attached folded feet and bridge, with a real
	# finger gap. Offsets cannot extend past the old 70.5-mm handle envelope.
	var latch:=z+.19
	for y in [.985,1.115]:
		_box(s,Vector3(.028,y,latch),Vector3(.008,.038,.040),SHADOW)
	_pull(m,latch)
	# Nickel key cylinder and painted strike, not a floating dark rectangle.
	var cy:=1.202;var base:=_loop(.0243,latch,.019,cy-.021,cy+.021,.010)
	var bevel2:=_loop(.029,latch,.017,cy-.019,cy+.019,.009)
	_band(m,base,bevel2,ZINC)
	for k in 8:_tri(m,Vector3(.029,cy,latch),bevel2[k],bevel2[(k+1)%8],Vector3.RIGHT,ZINC)
	_face(s,.0298,latch-.002,latch+.002,cy-.008,cy+.007,WELL)

static func _pull(m:SurfaceTool,z:float)->void:
	# Bent 13-mm steel rod, with both ends seated in the two real feet. A
	# shared normal per angle rolls the specular highlight across the grip.
	var path:=[Vector2(.029,.985),Vector2(.047,.985),Vector2(.054,.987),Vector2(.060,.992),Vector2(.063,1.000),Vector2(.063,1.100),Vector2(.060,1.108),Vector2(.054,1.113),Vector2(.047,1.115),Vector2(.029,1.115)]
	var rings:Array=[];var norms:Array=[]
	for i in path.size():
		var p:Vector2=path[i];var tangent:Vector2=(path[min(i+1,path.size()-1)]-path[max(0,i-1)]).normalized();var side:=Vector3(-tangent.y,tangent.x,0.)
		var ring:=PackedVector3Array();var ns:=PackedVector3Array()
		for k in 8:
			var t:=float(k)*TAU/8.;var n:=side*cos(t)+Vector3.BACK*sin(t);ns.append(n);ring.append(Vector3(p.x,p.y,z)+n*.0065)
		rings.append(ring);norms.append(ns)
	for i in range(path.size()-1):
		for k in 8:
			var j:=(k+1)%8;var pts:=[rings[i][k],rings[i][j],rings[i+1][j],rings[i+1][k]];var ns:=[norms[i][k],norms[i][j],norms[i+1][j],norms[i+1][k]]
			var aa:Vector3=pts[0];var bb:Vector3=pts[1];var cc:Vector3=pts[2];var order:=[0,2,1,0,3,2] if (bb-aa).cross(cc-aa).dot(ns[0]+ns[1]+ns[2])>0. else [0,1,2,0,2,3]
			for q:int in order:
				var v:Vector3=pts[q];m.set_normal(ns[q]);m.set_uv(Vector2(v.y,v.z));m.set_color(ZINC);m.add_vertex(v)

static func _digit(s:SurfaceTool,k:int,z:float,y:float,mag:=1.,x:=.0359,ink:=INK)->void:
	# Original 3.4-cm stencil numerals. Positives below are strokes on the
	# card, positioned away from the back wall; the card never needs a font.
	var strokes:=[[[.73,.86],[.48,1.],[.17,.92],[0.,.66],[0.,.23],[.17,.03],[.50,0.],[.74,.19],[.77,.57],[.73,.86]],[[.05,.74],[.45,1.],[.45,0.]],[[.0,.76],[.18,.97],[.54,1.],[.75,.84],[.75,.62],[.03,.04],[.77,.04]],[[.02,.92],[.32,1.],[.68,.94],[.70,.69],[.40,.53],[.68,.43],[.75,.19],[.57,.02],[.22,0.],[.02,.10]],[[.59,0.],[.59,.98],[.0,.32],[.80,.32]],[[.77,.98],[.10,.98],[.04,.57],[.50,.59],[.73,.45],[.76,.20],[.59,.03],[.24,.0],[.01,.12]]]
	var points:Array=strokes[k];var ep:=PackedVector2Array()
	for q:Array in points:ep.append(Vector2(z-(float(q[0])-.39)*.033*mag,y+(float(q[1])-.5)*.035*mag))
	var closed:=ep[0].is_equal_approx(ep[-1]);if closed:ep.resize(ep.size()-1)
	var lo:=PackedVector2Array();var hi:=PackedVector2Array()
	for i in ep.size():
		var prev:Vector2=ep[posmod(i-1,ep.size())] if closed or i>0 else ep[0]-(ep[1]-ep[0]);var nex:Vector2=ep[(i+1)%ep.size()] if closed or i+1<ep.size() else ep[-1]+(ep[-1]-ep[-2])
		var a:=(ep[i]-prev).normalized();var b:=(nex-ep[i]).normalized();var na:=Vector2(-a.y,a.x);var nb:=Vector2(-b.y,b.x)
		var mid:=(na+nb).normalized();var off:=mid*(.00215*mag/maxf(.25,mid.dot(na)));lo.append(ep[i]-off);hi.append(ep[i]+off)
	for i in (ep.size() if closed else ep.size()-1):
		var j:=(i+1)%ep.size();_quad(s,Vector3(x,lo[i].y,lo[i].x),Vector3(x,lo[j].y,lo[j].x),Vector3(x,hi[j].y,hi[j].x),Vector3(x,hi[i].y,hi[i].x),Vector3.RIGHT,ink)

static func _finish(metal:bool)->StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.vertex_color_use_as_albedo=true;m.vertex_color_is_srgb=true
	m.metallic=.67 if metal else .0;m.metallic_specular=.44
	# The same lossless mipmapped 128² tile costs one roughness fetch. Its small
	# slopes also break the enamel highlight up close; zinc stays brushed.
	var pack:=preload("res://assets/hall/locker_finish.png")
	m.roughness_texture=pack;m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_ALPHA if metal else BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.roughness=.45 if metal else .67;m.uv1_scale=Vector3(19.2,19.2,1.);m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not metal:m.normal_enabled=true;m.normal_texture=pack;m.normal_scale=.18
	return m

static func _oak_bounds(s:SurfaceTool,center:Vector3,dims:Vector3,long_axis:int)->void:
	# A box with explicit six physical charts. Grain follows each member rather
	# than changing direction at a world-space projection singularity.
	var h:=dims*.5
	for axis in 3:
		var u:=(axis+1)%3;var v:=(axis+2)%3
		for k in [-1,1]:
			var n:=Vector3.ZERO;n[axis]=k;var c:=center+n*h[axis]
			var a:=Vector3.ZERO;a[u]=h[u];var b:=Vector3.ZERO;b[v]=h[v]
			var corners:=[c-a-b,c+a-b,c+a+b,c-a+b]
			var indices:=[0,2,1,0,3,2] if k>0 else [0,1,2,0,2,3]
			for at:int in indices:
				var pt:Vector3=corners[at];var chart_u:=long_axis if axis!=long_axis else u;var chart_v:=3-axis-chart_u
				s.set_uv(Vector2(pt[chart_u],pt[chart_v]));s.set_color(Color.WHITE);s.set_normal(n);s.add_vertex(pt)

static func _case(s:SurfaceTool,m:SurfaceTool,wood:SurfaceTool)->void:
	# Ground-to-ceiling assembly, limited to the five old physical cabinets.
	# A recessed foot-space and lift-off base create an honest shadow line.
	_box(s,Vector3(-.294,.096,0),Vector3(.474,.122,3.160),Color("#2f3936"))
	_box(s,Vector3(-.269,.161,0),Vector3(.533,.044,3.198),Color("#35443e"))
	_box(s,Vector3(-.273,1.080,0),Vector3(.545,1.800,3.180),Color("#33473e"))
	# Vertical separators between bays, carried on (not floating before) the case.
	for z:float in [-1.300,-.650,0.,.650,1.300]:
		for edge:float in [-.301,.301]:
			_box(s,Vector3(.002,1.058,z+edge),Vector3(.009,1.802,.022),Color("#52645a"))
	# Oiled timber cheek pieces are 24 mm thick; end finish and shelf reference
	# the real CC0 oak already used on training-hall wall panels and ceiling.
	for sig:int in [-1,1]:
		_oak_bounds(wood,Vector3(-.259,1.079,1.601*sig),Vector3(.574,1.842,.024),1)
	# A cabinetmaker's solid lipping and eased, separately shadowed crown.
	_box(s,Vector3(-.248,1.982,0),Vector3(.586,.051,3.213),Color("#2e3b36"))
	_oak_bounds(wood,Vector3(-.249,2.035,0),Vector3(.593,.058,3.240),2)
	_box(m,Vector3(.038,1.990,0),Vector3(.009,.009,3.192),Color("#7f8882"))

static func _build()->ArrayMesh:
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m:=SurfaceTool.new();m.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w:=SurfaceTool.new();w.begin(Mesh.PRIMITIVE_TRIANGLES)
	_case(s,m,w)
	for i in 5:_door(s,m,(i-2)*.65,i)
	s.index();s.generate_tangents();m.index();s.set_material(_finish(false));m.set_material(_finish(true))
	w.index();w.generate_tangents();w.set_material(preload("res://world/lifting_room_art.gd").material(4,Color("#c4aa85")))
	var mesh:=s.commit();m.commit(mesh);w.commit(mesh);mesh.resource_name="Folded steel lockers 01-05";return mesh
