extends RefCounted
# Map-side fixtures only. Dynamic grips/weights on an occupied apparatus are drawn by its athlete.
const HandGear=preload("res://athlete_hand_equipment.gd")
var scott_idle:HandGear
const Bells=preload("res://dumbbell_cast.gd")
const Plates=preload("res://plate_load.gd")
const Layout=preload("res://station_layout.gd")
const STEEL=Color("#415153")
const PAD=Color("#395453")
const TRIM=Color("#cba981")
var free_bars:Dictionary={}
var scott_discs:Array=[]
var previous:Array=[-1]
func rod(parent:Node3D,a:Vector3,b:Vector3,r:float,mat:Material,faces:int=16)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=r;mesh.bottom_radius=r;mesh.height=a.distance_to(b);mesh.radial_segments=faces
	var node:=MeshInstance3D.new();node.mesh=mesh;node.material_override=mat
	parent.add_child(node);node.position=(a+b)*0.5;node.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	return node

func build(y:Node3D,id:int,p:Vector3,kind:int)->void:
	var chrome:Material=y.material(Color("#cbd2d5"),0.72,0.30)
	var black:Material=y.material(Color("#303b40"),0.35)
	var idle:=Node3D.new()
	idle.name="EquipmentIdle_%d"%id
	y.add_child(idle);idle.position=p;free_bars[id]=idle
	if kind==23:
		y.box_at(p+Vector3(0,.045,.02),Vector3(.32,.09,1.40),STEEL)
		for z in [-.54,.48]:
			y.box_at(p+Vector3(0,.055,z),Vector3(.78,.11,.14),STEEL)
		y.box_at(p+Vector3(0,.245,.39),Vector3(.12,.42,.12),STEEL)
		y.box_at(p+Vector3(0,.42,.39),Vector3(.52,.08,.42),PAD)
		y.box_at(p+Vector3(0,.43,-.23),Vector3(.12,.78,.12),STEEL)
		var pad:MeshInstance3D=y.box_at(p+Vector3(0,.851,-.215),Vector3(.64,.082,.402),PAD)
		pad.rotation.x=-atan2(.23,.33)
		for x in [-.37,.37]:
			y.box_at(p+Vector3(x,.41,-.54),Vector3(.066,.70,.068),STEEL)
			y.box_at(p+Vector3(x,.729,-.54),Vector3(.09,.06,.17),TRIM)
		scott_idle=HandGear.new();idle.add_child(scott_idle);scott_idle.position=Vector3(0,.76,-.54)
		scott_idle.make_scott();scott_discs=scott_idle.discs
		y.station_label("СКАМЬЯ СКОТТА",p+Vector3(0,1.68,-.45))
	elif kind==24:
		for z in [-.48,.75]:
			y.box_at(p+Vector3(0,.22,z),Vector3(.12,.44,.12),STEEL)
			y.box_at(p+Vector3(0,.045,z),Vector3(.68,.09,.13),STEEL)
		y.box_at(p+Vector3(0,.46,.15),Vector3(.36,.12,1.58),PAD)
		# Rack is left of the bench. Standing movements have 1.25 m to its right.
		for z in [-.74,.74]:
			y.box_at(p+Vector3(-1.35,.38,z),Vector3(.12,.76,.14),STEEL)
			y.box_at(p+Vector3(-1.35,.05,z),Vector3(.52,.10,.14),STEEL)
		for x in [-1.52,-1.18]:y.box_at(p+Vector3(x,.72,0),Vector3(.08,.08,1.84),STEEL)
		for i in 6:
			var kg:=float([2,8,16,30,50,100][i])
			var parent:Node3D=idle if i in [2,3] else y
			var origin:=Vector3.ZERO if i in [2,3] else p
			var fixture:=Node3D.new();fixture.name="RackBell%dKg"%int(kg);parent.add_child(fixture)
			fixture.position=origin+Vector3(-1.35,.76+Bells.dims(kg).x*.92,-.76+.30*i)
			Bells.build(fixture);Bells.set_mass(fixture,kg)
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

func occupancy(occupied:Array,scott_pairs:Array)->void:
	for id in free_bars:
		var idle:Node3D=free_bars[id]
		idle.visible=not occupied.has(id)
	if not scott_discs.is_empty() and Plates.valid(scott_pairs) and previous!=scott_pairs:
		scott_idle.set_scott_stack(scott_pairs)
		scott_idle.draw(23,{"hands":[Vector3.ZERO,Vector3.ZERO]},0.,0.,1.,preload("res://free_weights.gd").scott_total(scott_pairs),1.)
		previous=scott_pairs.duplicate()
