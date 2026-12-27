extends RefCounted
const Bars=preload("res://world/bar_hardware.gd")
static var bracket_mesh:ArrayMesh
static func attach(yard:Node3D,center:Vector3)->void:
	# Stay behind the radial rim while bridging from each original rear post;
	# approach the shaft well INSIDE its first casting. No collision/pose change.
	if not bracket_mesh:
		var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1,1]:
			var x:float=float(side)*.610
			Bars.box(s,Vector3(float(side)*.86,-.070,-.463),Vector3(.080,.070,.206),Color("#465052"))
			Bars.box(s,Vector3(float(side)*.735,-.070,-.371),Vector3(.330,.070,.070),Color("#535e61"))
			Bars.box(s,Vector3(x,-.070,-.219),Vector3(.074,.070,.310),Color("#465052"))
		bracket_mesh=Bars.mesh(s,2)
	var bridge:=MeshInstance3D.new();bridge.name="SquatCupBridges";bridge.mesh=bracket_mesh;bridge.position=center;yard.add_child(bridge,true)
	for side in [-1,1]:
		var cup:=MeshInstance3D.new();cup.name="SquatShaftCradle";cup.mesh=Bars.cradle_mesh()
		cup.position=center+Vector3(float(side)*.610,.002,0);yard.add_child(cup,true)
