extends RefCounted
## The same physical 8 kg EZ bar is shown in its cradle and in the athlete’s hands.
## All coordinates below are implement-local metres, independent of athlete height.
const Art = preload("res://stock_iron_mesh.gd")
const Iron = preload("res://free_weights.gd")
const POINTS := [Vector3(-.61,0,.010),Vector3(-.33,0,.010),Vector3(-.23,0,0),Vector3(-.115,0,0),Vector3(-.072,0,.018),Vector3(.072,0,.018),Vector3(.115,0,0),Vector3(.23,0,0),Vector3(.33,0,.010),Vector3(.61,0,.010)]
const PIGMENT := ["#a6afb1","#454951","#dddcd5","#438a69","#d4b142"]
# 10/15 kg IWF-style rubber training bumpers use the authentic full 450 mm
# silhouette. Keep established 36/44 mm sleeve widths and all 50 mm bores;
# resilient rubber and machined steel core, not a fictional solid iron disc.
# Small cast change plates remain the same for a genuine light/heavy hierarchy.
const RADII := [.060,.076,.095,.225,.225]
const FACE_DEPTH := [.76,.76,.76,.88,.88]
const FIRST_FACE := float(Iron.SCOTT_FIRST_MM)/1000.
const PARK := Vector3(0,.773,-.54)
static var steel: StandardMaterial3D
static var stop_finish: StandardMaterial3D

static func tube(parent:Node3D, radius:float, length_m:float, segments:int, material:Material)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=radius;mesh.bottom_radius=radius;mesh.height=length_m;mesh.radial_segments=segments;mesh.rings=1
	var node:=MeshInstance3D.new();node.mesh=mesh;node.material_override=material;parent.add_child(node)
	return node

static func build(root:Node3D, plates:Array)->void:
	if not steel:
		steel=Art.finish(Color("#b6bfc2"),.62,.38)
		stop_finish=Art.finish(Color("#6e787a"),.62,.38)
	for i in POINTS.size()-1:
		var a:Vector3=POINTS[i];var b:Vector3=POINTS[i+1]
		var shaft:=tube(root,.020 if i in [0,8] else .014,a.distance_to(b),16,steel)
		shaft.name="Shaft%d"%i;shaft.position=(a+b)*.5;shaft.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	for side in [-1,1]:
		var stop:=tube(root,.039,.020,24,stop_finish);stop.rotation.z=PI*.5;stop.position=Vector3(side*.345,0,.010)
		var clamp_node:=tube(root,.030,float(Iron.SCOTT_CLAMP_MM)/1000.,24,stop_finish)
		clamp_node.name="EndClamp%d"%side;clamp_node.rotation.z=PI*.5;clamp_node.position=Vector3(side*(FIRST_FACE+float(Iron.SCOTT_CLAMP_GAP_MM+Iron.SCOTT_CLAMP_MM/2)/1000.),0,.010)
		for j in Iron.SCOTT_INITIAL_PAIRS:
			var disc:=MeshInstance3D.new();root.add_child(disc);disc.rotation.z=PI*.5;disc.hide();plates.append(disc)

static func layout(plates:Array, stack:Array)->void:
	var used:=Iron.scott_used_mm(stack)
	if plates.is_empty() or used>Iron.SCOTT_SLEEVE_MM:return
	var root:Node3D=plates[0].get_parent()
	var pairs:=floori(plates.size()/2.)
	# Grow both sides together; inactive athletes retain only the old pool.
	while pairs<stack.size():
		for side in 2:
			var disc:=MeshInstance3D.new();root.add_child(disc);disc.rotation.z=PI*.5
			if side==0:plates.insert(pairs,disc)
			else:plates.append(disc)
		pairs+=1
	for side in 2:
		var x:=FIRST_FACE;var sign_side:=-1 if side==0 else 1
		for j in pairs:
			var plate:MeshInstance3D=plates[side*pairs+j]
			plate.visible=j<stack.size()
			if not plate.visible:continue
			var kg:=float(stack[j]);var k:=Iron.SCOTT_VALUES.find(kg);var width:=float(Iron.SCOTT_WIDTH_MM[k])/1000.
			Art.plate(plate,RADII[k],width,kg,Color(PIGMENT[k]),false,FACE_DEPTH[k],kg>=10.)
			plate.position=Vector3(sign_side*(x+width*.5),0,.010);x+=width+float(Iron.SCOTT_GAP_MM)/1000.
		var clamp_node:=root.get_node("EndClamp%d"%sign_side) as MeshInstance3D
		clamp_node.position.x=sign_side*(FIRST_FACE+(used+Iron.SCOTT_CLAMP_GAP_MM+Iron.SCOTT_CLAMP_MM*.5)/1000.)
static func cradles(yard:Node3D,at:Vector3,bar:Node3D,metal:Color,liner:Color)->void:
	# Under the gently bent shaft at |x|=.280, away from the hands, integral
	# stops and plate sleeves. Each lifted handle clears both front and rear lips.
	for side in [-1,1]:
		var center:=at+Vector3(side*.280,0,PARK.z+.005)
		# The underside of this 16-sided slanted tube is not an ideal circle.
		var shaft:MeshInstance3D=bar.get_node("Shaft%d"%(1 if side<0 else 7))
		var bed_y:=INF
		for vertex:Vector3 in shaft.mesh.get_mesh_arrays()[Mesh.ARRAY_VERTEX]:
			bed_y=minf(bed_y,PARK.y+(shaft.transform*vertex).y)
		var base:=.06;var stem_top:=bed_y-.025
		var stem:MeshInstance3D=yard.box_at(center+Vector3.UP*((base+stem_top)*.5),Vector3(.056,stem_top-base,.066),metal);stem.name="ScottCradleStem%d"%side
		var bed:MeshInstance3D=yard.box_at(center+Vector3.UP*(bed_y-.0125),Vector3(.068,.025,.080),liner);bed.name="ScottCradleBed%d"%side
		for z in [-.034,.034]:
			var lip:MeshInstance3D=yard.box_at(center+Vector3(0,bed_y+.009,z),Vector3(.068,.018,.012),liner);lip.name="ScottCradleLip"
