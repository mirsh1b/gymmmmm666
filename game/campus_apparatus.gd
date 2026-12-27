extends RefCounted
const Finish=preload("res://world/lifting_room_art.gd")
const Frames=preload("res://world/gym_frames.gd")
# Map-side fixtures only. Dynamic grips/weights on an occupied apparatus are drawn by its athlete.
const Art=preload("res://stock_iron_mesh.gd")
const Plates=preload("res://plate_load.gd")
const FreeWeights=preload("res://free_weights.gd")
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
		Frames.beam(y,p+Vector3(0,.045,.02),Vector3(.32,.09,1.40))
		for z in [-.54,.48]:
			Frames.beam(y,p+Vector3(0,.055,z),Vector3(.78,.11,.14))
		Frames.beam(y,p+Vector3(0,.245,.39),Vector3(.12,.42,.12))
		Finish.pad(y.box_at(p+Vector3(0,.42,.39),Vector3(.52,.08,.42),PAD))
		Frames.beam(y,p+Vector3(0,.43,-.23),Vector3(.12,.78,.12))
		var pad:MeshInstance3D=Finish.pad(y.box_at(p+Vector3(0,.851,-.215),Vector3(.64,.082,.402),PAD))
		pad.rotation.x=-atan2(.23,.33)
		for x in [-.37,.37]:
			Frames.beam(y,p+Vector3(x,.41,-.54),Vector3(.066,.70,.068))
			Frames.coat_box(y,p+Vector3(x,.729,-.54),Vector3(.09,.06,.17),Frames.Accent)
		rod(idle,Vector3(-1.21,.76,-.54),Vector3(1.21,.76,-.54),.016,chrome,24)
		for i in range(2*FreeWeights.SCOTT_PAIRS):
			var disc:=MeshInstance3D.new();var mesh:=CylinderMesh.new()
			mesh.radial_segments=32;disc.mesh=mesh;disc.rotation.z=PI*.5;disc.material_override=black.duplicate()
			idle.add_child(disc);disc.position=Vector3(0,.76,-.54);scott_discs.append(disc)
		y.station_label("СКАМЬЯ СКОТТА",p+Vector3(0,1.68,-.45))
	elif kind==24:
		for z in [-.48,.75]:
			Frames.beam(y,p+Vector3(0,.22,z),Vector3(.12,.44,.12))
			Frames.beam(y,p+Vector3(0,.045,z),Vector3(.68,.09,.13))
		Finish.pad(y.box_at(p+Vector3(0,.46,.15),Vector3(.36,.12,1.58),PAD))
		# Rack is left of the bench. Standing movements have 1.25 m to its right.
		for z in [-.74,.74]:
			Frames.beam(y,p+Vector3(-1.35,.38,z),Vector3(.12,.76,.14))
			Frames.beam(y,p+Vector3(-1.35,.05,z),Vector3(.52,.10,.14))
		for x in [-1.52,-1.18]:
			for rail_y in [.72,.39]:
				Frames.coat_box(y,p+Vector3(x,rail_y,0),Vector3(.08,.08,1.84))
		for i in range(6):
			# One matched pair per original rack position, not fictitious sizes.
			# Share the existing occupancy parent so neither lifted slot persists.
			var z:float=-.69+.275*i
			var parent:Node3D=idle if i in [2,3] else y
			var o:Vector3=Vector3.ZERO if i in [2,3] else p
			var kg:=float([2,6,12,20,30,40][i])
			for tier in 2:
				var bell:=Node3D.new();bell.name="RackBell%d"%i if tier==0 else "RackMate%d"%i
				parent.add_child(bell);bell.position=o+Vector3(-1.35,(.76 if tier==0 else .43)+Art.bell_radius(kg),z)
				rod(bell,Vector3(-.085,0,0),Vector3(.085,0,0),.014,chrome)
				for side in [-1,1]:
					var head:=MeshInstance3D.new();bell.add_child(head);head.rotation.z=PI*.5;Art.bell_head(head,side,kg)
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
		Plates.layout(scott_discs,scott_pairs)
		previous=scott_pairs.duplicate()
