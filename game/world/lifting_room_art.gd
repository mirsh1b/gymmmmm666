extends RefCounted
## Existing equipment and fixed interior finishes only. No actions, price,
## stock simulation, station IDs, new colliders or changes to athlete load.
const Pad=preload("res://environment/hall_pad.gd")
const Fx=preload("res://environment/hall_finish.gdshader")
static var mats:Dictionary={}
static func material(kind:int,tone:=Color.WHITE)->ShaderMaterial:
	var key:=[kind,tone]
	if not mats.has(key):
		var m:=ShaderMaterial.new();m.shader=Fx;m.set_shader_parameter("surface_kind",kind);m.set_shader_parameter("finish_color",tone)
		m.set_shader_parameter("pigment",preload("res://assets/hall_finishes/upholstery-pigment.jpg") if kind==0 else preload("res://assets/hall_finishes/oak-pigment.jpg"))
		m.set_shader_parameter("surface_map",preload("res://assets/hall_finishes/upholstery-surface.jpg") if kind==0 else preload("res://assets/hall_finishes/oak-surface.jpg"))
		mats[key]=m
	return mats[key]
static func pad(node:MeshInstance3D)->MeshInstance3D:
	var original:BoxMesh=node.mesh;var size:=original.size
	node.mesh=Pad.mesh_for(size);node.material_override=material(0)
	node.set_meta("support_envelope_metres",size)
	return node
static func panel(p,at:Vector3,size:Vector3,kind:int,tint:=Color.WHITE)->void:
	var node:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=size;node.mesh=box
	node.material_override=material(kind,tint);node.name="LiftingRoomFinish";node.position=at;p.add_child(node)
static func side_walls(p)->void:
	# Two plinths stop under the existing brick/course, clear all window portals,
	# and stay just 11 mm inside the static sidewall faces. Existing lockers,
	# signs and steel columns remain proud. No extra movement solids.
	for x in [-8.839,12.839]:
		panel(p,Vector3(x,1.145,-12.5),Vector3(.022,2.25,14.68),3,Color("#43483f"))
