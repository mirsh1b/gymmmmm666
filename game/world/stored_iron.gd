extends RefCounted
## Home peg storage only. These models never enter a carried stack or change
## training mass. Use the actual castings, dimensions and two face stamps.
const Plates=preload("res://plate_load.gd")
const Iron=preload("res://stock_iron_mesh.gd")
const Layout=preload("res://station_layout.gd")
static func layout()->Array:
	var entries:Array=[]
	for id in Layout.CENTERS.size():
		var kind:=Layout.station_type(id)
		if kind not in [6,22]:continue
		var squat:=kind==22;var origin:Vector3=Layout.center(id)
		for side in [-1,1]:
			var sx:float=side*(.86 if squat else .76);var rear:float=.82 if squat else -.42
			for tier in 2:
				var h:float=(.40 if tier==0 else .90) if squat else (.29 if tier==0 else .70)
				var weights:Array=([10.,10.] if tier==0 else [15.]) if squat else ([5.,5.] if tier==0 else [20.])
				var post:=origin+Vector3(sx,h,rear);var offset:=.048;var basis:=Basis(Vector3.BACK,PI*.5)
				entries.append([0.,Transform3D(basis,post+Vector3.RIGHT*.091*side),post,squat])
				for kg:float in weights:
					var wi:=Plates.VALUES.find(kg);var w:float=Plates.WIDTHS[wi]
					entries.append([kg,Transform3D(basis,post+Vector3.RIGHT*(offset+.5*w)*side),post,squat])
					offset+=w+.004
	return entries
static func build(y)->void:
	var groups:Dictionary={};var geometry:Dictionary={};var mats:Dictionary={};var prototypes:Dictionary={}
	for entry in layout():
		var kg:float=entry[0];var t:Transform3D=entry[1]
		if not groups.has(kg):
			groups[kg]=[]
			if kg==0.:
				var rod:=CylinderMesh.new();rod.top_radius=.0225;rod.bottom_radius=.0225;rod.height=.130;rod.radial_segments=24;rod.rings=0;geometry[kg]=rod
				mats[kg]=y.material(Color("#aeb6b7"),.82,.33)
			else:
				var i:=Plates.VALUES.find(kg);var d:=MeshInstance3D.new();Iron.plate(d,Plates.RADII[i],Plates.WIDTHS[i],kg,Color(Plates.COLORS[i]))
				prototypes[kg]=d;geometry[kg]=d.mesh;groups[-kg]=[]
				var stamp:MeshInstance3D=d.get_child(0);geometry[-kg]=stamp.mesh;mats[-kg]=stamp.material_override
		groups[kg].append(t)
		if kg>0.:
			for mark in prototypes[kg].get_children():groups[-kg].append(t*mark.transform)
	for key:float in groups:
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=geometry[key];mm.instance_count=groups[key].size()
		for i in groups[key].size():mm.set_instance_transform(i,groups[key][i])
		var node:=MultiMeshInstance3D.new();node.name="StoredIron_%d"%roundi(key);node.multimesh=mm
		if mats.has(key):node.material_override=mats[key]
		if key<0.:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		y.add_child(node)
	for proto in prototypes.values():proto.free()
