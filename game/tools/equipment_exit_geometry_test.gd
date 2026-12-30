extends SceneTree
## Geometry-only corner cases, kept separate from the real main-scene/keyboard witness.
const ExitSpace=preload("res://core/equipment_exit.gd")
var checks:=0
var bad:=0
func verify(name:String,a:Vector3,b:Vector3,p:Vector3,blocked:bool)->void:
	checks+=1
	if ExitSpace.person_blocks(a,b,p,.76)!=blocked:bad+=1;printerr("EXIT_GEOMETRY_FAIL ",name)
func _initialize()->void:
	verify("midpoint, both endpoints clear",Vector3(-1,0,0),Vector3(1,0,0),Vector3.ZERO,true)
	verify("behind start",Vector3.ZERO,Vector3(1,0,0),Vector3(-.9,0,0),false)
	verify("escape existing overlap",Vector3.ZERO,Vector3(1,0,0),Vector3(-.2,0,0),false)
	verify("overlapping approach not an escape",Vector3.ZERO,Vector3(1.3,0,0),Vector3(.32,0,0),true)
	verify("escape from coincident start",Vector3.ZERO,Vector3(1,0,0),Vector3.ZERO,false)
	verify("coincident end, no movement",Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,true)
	verify("whole path on another level",Vector3(-1,0,0),Vector3(1,0,0),Vector3(0,1.1,0),false)
	verify("vertical boundary only",Vector3(-1,0,0),Vector3(1,0,0),Vector3(0,.75,0),false)
	verify("grazing shell, horizontal clearance",Vector3(-1,0,.761),Vector3(1,0,.761),Vector3.ZERO,false)
	verify("touches shell from outside",Vector3(-1,0,.759),Vector3(1,0,.759),Vector3.ZERO,true)
	# Descending from an airborne exercise. Horizontal closest approach is
	# on a different level, but an earlier slice still intersects the body.
	verify("descending diagonal, partial vertical overlap",Vector3(0,.62,0),Vector3(0,0,1.25),Vector3(0,1.08,1.05),true)
	verify("straight vertical transit through body",Vector3(0,1.6,0),Vector3(0,-1.6,0),Vector3.ZERO,true)
	verify("straight vertical transit away",Vector3(0,.2,0),Vector3(0,1.6,0),Vector3.ZERO,false)
	print("EXIT_GEOMETRY checks=",checks," failures=",bad);quit(1 if bad else 0)
