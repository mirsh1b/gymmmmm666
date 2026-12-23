extends RefCounted
## The same hand-sized grip and weighted heads are used on the rack and in motion.
const Cast=preload("res://iron_casting.gd")
static var heads:Dictionary={}
static func dims(kg:float)->Vector2:
	var n:=clampf(kg/100.,0.,1.)
	return Vector2(.034+.122*sqrt(n),.020+.13*sqrt(n))
static func cyl(r:float,w:float,segments:int,metal:Material)->MeshInstance3D:
	var m:=CylinderMesh.new();m.top_radius=r;m.bottom_radius=r;m.height=w;m.radial_segments=segments;m.rings=0
	var node:=MeshInstance3D.new();node.mesh=m;node.material_override=metal;node.rotation.z=PI*.5;return node
static func build(root:Node3D)->void:
	var chrome:=Cast.finish(Color("#a9b5b4"),.77,.34)
	root.add_child(cyl(.014,.177,20,chrome))
	for i in 2:
		var s:=2*i-1
		var head:=MeshInstance3D.new();head.name="BellHead%d"%i;head.rotation.z=PI*.5;root.add_child(head)
		var collar:=cyl(.024,.022,18,chrome);root.add_child(collar);collar.position.x=s*.081
static func set_mass(root:Node3D,kg:float)->void:
	if is_equal_approx(float(root.get_meta("kg",-1.)),kg):return
	var d:=dims(kg)
	if not heads.has(kg):
		var m:=CylinderMesh.new();m.top_radius=d.x;m.bottom_radius=d.x;m.height=d.y;m.rings=0
		m.radial_segments=6 if kg<25 else (8 if kg<55 else 12)
		heads[kg]=m
	for i in 2:
		var s:=2*i-1;var head:=root.get_node("BellHead%d"%i) as MeshInstance3D
		head.mesh=heads[kg];head.position.x=s*(.090+d.y*.5)
		var tone:=Color("#536467") if kg<15. else (Color("#35434a") if kg<45. else Color("#242e32"))
		head.material_override=Cast.finish(tone,.23,.62)
		Cast.stamp(head,-s,Vector3.RIGHT,d.x,d.y*.5+.0006,kg,Color("#f4e4b7"),.05)
	root.set_meta("kg",kg)
