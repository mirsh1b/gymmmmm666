extends SceneTree
# The physical scene is identical: a targeted anti-impact lining on two pre-existing mesh faces.
const Yard=preload("res://yard.gd")
const Room=preload("res://world/lifting_room_art.gd")
const Pigment=preload("res://assets/hall_finishes/oak-pigment.jpg")
const Surface=preload("res://assets/hall_finishes/oak-surface.jpg")
var checks:=0
var bad:=0
func ck(value:bool,label:String)->void:
	checks+=1
	if not value:bad+=1;push_error(label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y);await process_frame
	var p=y.park;var seen:={};var material=Room.material(3,Color("#43483f"))
	for n:MeshInstance3D in y.find_children("*","MeshInstance3D",true,false):
		if n.material_override!=material:continue
		ck(n.mesh is BoxMesh and n.mesh.get_aabb().size.is_equal_approx(Vector3(.022,2.25,14.68)),"Original exact 22 mm wall lining mesh retained")
		ck(is_equal_approx(absf(n.position.x-2.),10.839) and is_equal_approx(n.position.y,1.145) and n.position.z==-12.5,"Original two isolated physical wall locations")
		seen[signf(n.position.x)]=true
	ck(seen.size()==2,"Exactly east and west impact surfaces")
	ck(material.get_shader_parameter("pigment")==Pigment and material.get_shader_parameter("surface_map")==Surface,"Existing licensed photo pigment and actual packed surface data")
	ck(Pigment.get_image().has_mipmaps() and Surface.get_image().has_mipmaps(),"Real mipmapped pigment and normal/roughness")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29,"No layout, collision or lighting registry changes")
	ck(not p.blocked(Vector3(0,0,-20)) and p.clerestory_keys.size()==2,"Training route and two daylight keys retained")
	print("LIFTING_LINER checks=",checks," errors=",bad," existing_panels=",seen.size());y.free();await process_frame;quit(1 if bad else 0)
