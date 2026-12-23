extends RefCounted
## Low steel cradle against the west hall wall: one labelled pair of each
## denomination. It leaves the path to the benches and the exit free.
const Plates=preload("res://plate_load.gd")
static func build(y:Node3D)->void:
	var stand:=Node3D.new();stand.name="HallPlateCradle";y.add_child(stand)
	var x:=-8.08;var first:=-13.6;var z:=first
	for i in Plates.VALUES.size():
		var r:=float(Plates.RADII[i]);var w:=float(Plates.WIDTHS[i]);var kg:=float(Plates.VALUES[i])
		z+=r+.035
		for side in [-1,1]:
			var plate:=MeshInstance3D.new();stand.add_child(plate);plate.rotation.z=PI*.5
			plate.position=Vector3(x+float(side)*(w*.5+.003),.059+r,z)
			Plates.Casting.plate(plate,r,w,kg,Color(Plates.COLORS[i]))
		# Two small chocks retain each vertical pair without blocking the markings.
		for s in [-1,1]:
			y.box_at(Vector3(x,.074,z+float(s)*r*.41),Vector3(maxf(.18,w*2.+.035),.08,.044),Color("#495351"))
		z+=r+.035
	var middle:=(z+first)*.5
	y.box_at(Vector3(x,.032,middle),Vector3(.68,.064,z-first+.06),Color("#424c4c"))
	y.park.obstacle(Vector3(x,0.,middle),Vector2(.68,z-first+.06))
