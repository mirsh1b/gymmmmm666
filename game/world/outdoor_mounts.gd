extends RefCounted
## Site-authored fabrication: all steel footings fit the established 0.25 m
## blocked post cylinder; the bar/dip shaft meshes remain literally unchanged.
const Hardware=preload("res://world/bar_hardware.gd")
const Frames=preload("res://world/gym_frames.gd")
const WHITE=Color.WHITE
static var models:Dictionary={}

static func mesh_group(dips:bool)->Array:
	if models.has(dips):return models[dips]
	var size:=Vector3(.24,.036,.24) if dips else Vector3(.32,.08,.32)
	var bottom:=.025 if dips else 0.
	var top:=bottom+size.y
	var radius:=.055 if dips else .075
	var feet:Array[Vector3]=[]
	for x:float in ([-.35,.35] if dips else [-1.22,1.22]):
		for z:float in ([-.8,.9] if dips else [0.]):feet.append(Vector3(x,0,z))
	var base:=SurfaceTool.new();base.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fasteners:=SurfaceTool.new();fasteners.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flange:=Frames.bevel(size,.0035)
	var collar:=SurfaceTool.new();collar.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Collar profile: true annular weld/socket shoulder, never a disc
	# extending into a grip. The inner edge is concealed by the upright.
	Hardware.ring(collar,[Vector2(radius-.0005,0),Vector2(radius+.014,0),Vector2(radius+.014,.008),Vector2(radius+.006,.021),Vector2(radius+.002,.027),Vector2(radius-.0005,.027),Vector2(radius-.0005,0)],[WHITE],32)
	var collar_mesh:=Hardware.mesh(collar,2)
	var washer:=SurfaceTool.new();washer.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w_radius:=.018 if dips else .021
	Hardware.ring(washer,[Vector2(0,0),Vector2(w_radius,0),Vector2(w_radius,.003),Vector2(w_radius-.002,.004),Vector2(0,.004)],[WHITE],24)
	var washer_mesh:=Hardware.mesh(washer,1)
	var head:=SurfaceTool.new();head.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h_radius:=.0125 if dips else .018
	Hardware.ring(head,[Vector2(0,.004),Vector2(h_radius,.004),Vector2(h_radius,.017),Vector2(h_radius*.86,.020),Vector2(0,.020)],[WHITE],6)
	var head_mesh:=Hardware.mesh(head,1)
	var bolt_offset:=.081 if dips else .105
	for foot in feet:
		base.append_from(flange,0,Transform3D(Basis.IDENTITY,foot+Vector3.UP*(bottom+size.y*.5)))
		base.append_from(collar_mesh,0,Transform3D(Basis.IDENTITY,foot+Vector3.UP*top))
		for dx:float in [-bolt_offset,bolt_offset]:
			for dz:float in [-bolt_offset,bolt_offset]:
				var bolt:=foot+Vector3(dx,top,dz)
				fasteners.append_from(washer_mesh,0,Transform3D(Basis.IDENTITY,bolt))
				fasteners.append_from(head_mesh,0,Transform3D(Basis(Vector3.UP,(dx+dz)*3.1),bolt))
	models[dips]=[Hardware.mesh(base,2),Hardware.mesh(fasteners,1)]
	return models[dips]

static func build(y:Node3D,origin:Vector3,dips:bool)->void:
	var group:=mesh_group(dips)
	for i in 2:
		var n:=MeshInstance3D.new();n.name=["OutdoorAnchorPlate","OutdoorAnchorHex"][i]
		n.mesh=group[i]
		n.material_override=y.worn_metal(Color("#41494c") if i==0 else Color("#abb5b8"),false,false)
		n.position=origin;y.add_child(n,true)
		n.set_meta("facility_dip_mount",dips)
