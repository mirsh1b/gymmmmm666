extends RefCounted
const Frames=preload("res://world/gym_frames.gd")
const Finish=preload("res://world/lifting_room_art.gd")
# Map-side fixtures only. Dynamic grips/weights on an occupied apparatus are drawn by its athlete.
const Scott=preload("res://world/scott_implement.gd")
const FreeWeights=preload("res://free_weights.gd")
const Layout=preload("res://station_layout.gd")
const STEEL=Color("#415153")
const PAD=Color("#395453")
const TRIM=Color("#cba981")
var free_bars:Dictionary={}
var dumbbells=preload("res://world/dumbbell_stock.gd").new()
var scott_discs:Array=[]
var previous:Array=[-1]
func rod(parent:Node3D,a:Vector3,b:Vector3,r:float,mat:Material,faces:int=16)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=r;mesh.bottom_radius=r;mesh.height=a.distance_to(b);mesh.radial_segments=faces
	var node:=MeshInstance3D.new();node.mesh=mesh;node.material_override=mat
	parent.add_child(node);node.position=(a+b)*0.5;node.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	return node

func build(y:Node3D,id:int,p:Vector3,kind:int)->void:
	var black:Material=y.material(Color("#303b40"),0.35)
	var idle:Node3D
	if kind!=24:
		idle=Node3D.new();idle.name="EquipmentIdle_%d"%id
		y.add_child(idle);idle.position=p;free_bars[id]=idle
	if kind==23:
		Frames.beam(y,p+Vector3(0,.045,.02),Vector3(.32,.09,1.40))
		for z in [-.54,.48]:
			Frames.beam(y,p+Vector3(0,.055,z),Vector3(.78,.11,.14))
		Frames.beam(y,p+Vector3(0,.245,.39),Vector3(.12,.42,.12))
		Finish.pad(y.box_at(p+Vector3(0,.42,.39),Vector3(.52,.08,.42),PAD))
		Frames.beam(y,p+Vector3(0,.43,-.23),Vector3(.12,.78,.12))
		var pad:MeshInstance3D=Finish.pad(y.box_at(p+Vector3(0,.851,-.215),Vector3(.64,.082,.402),PAD))
		pad.rotation.x=-atan2(.23,.33)
		var ez:=Node3D.new();ez.name="ParkedEZ";idle.add_child(ez);ez.position=Scott.PARK
		Scott.build(ez,scott_discs)
		Scott.cradles(y,p,ez,STEEL,TRIM)
		y.station_label("СКАМЬЯ СКОТТА",p+Vector3(0,1.68,-.45))
	elif kind==24:
		for z in [-.48,.75]:
			Frames.beam(y,p+Vector3(0,.22,z),Vector3(.12,.44,.12))
			Frames.beam(y,p+Vector3(0,.045,z),Vector3(.68,.09,.13))
		Finish.pad(y.box_at(p+Vector3(0,.46,.15),Vector3(.36,.12,1.58),PAD))
		dumbbells.build(y,p,STEEL)
		y.station_label("ГАНТЕЛИ",p+Vector3(-.78,1.83,-.5))
	elif kind==28:
		for dir in [-1.0,1.0]:
			var x:float=dir*1.65
			y.box_at(p+Vector3(x,1.95,0),Vector3(.14,3.90,.14),STEEL)
			y.box_at(p+Vector3(x,.055,0),Vector3(.39,.11,.40),TRIM)
			y.tube(p+Vector3(x,3.34,0),p+Vector3(dir*1.14,3.91,0),.052,STEEL)
		y.box_at(p+Vector3(0,3.93,0),Vector3(3.47,.14,.15),STEEL)
		for dir in [-1.0,1.0]:
			var ax:float=dir*.39;var rx:float=dir*.265
			y.tube(p+Vector3(ax,3.90,0),p+Vector3(ax,3.54,0),.024,TRIM)
			rod(idle,Vector3(ax,3.54,0),Vector3(rx,2.619,0),.016,black)
			var torus:=TorusMesh.new();torus.inner_radius=.09;torus.outer_radius=.125;torus.rings=32;torus.ring_segments=12
			var ring:=MeshInstance3D.new();ring.mesh=torus;ring.material_override=y.material(Color("#c29767"))
			idle.add_child(ring);ring.position=Vector3(rx,2.50,0);ring.rotation.x=PI*.5
		y.station_label("ГИМНАСТИЧЕСКИЕ КОЛЬЦА",p+Vector3(0,4.24,0))
	occupancy([],[])

func occupancy(occupied:Array,scott_pairs:Array,bell_gear=null,bench_props_observed:bool=false)->void:
	dumbbells.reconcile(bell_gear)
	for id in free_bars:
		# The measured EZ contact witness owns canonical Scott station 16 in
		# gameplay. The generic occupancy pass still serves standalone previews.
		if bench_props_observed and int(id)==Layout.TYPES.find(23):continue
		var idle:Node3D=free_bars[id]
		var wanted:bool=not occupied.has(id)
		if idle.visible!=wanted:idle.visible=wanted
	if not scott_discs.is_empty() and previous!=scott_pairs and FreeWeights.clean_stack(scott_pairs)==scott_pairs:
		Scott.layout(scott_discs,scott_pairs)
		previous=scott_pairs.duplicate()
