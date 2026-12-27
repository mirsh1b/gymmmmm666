extends SceneTree
const Yard=preload("res://yard.gd")
const S=preload("res://world/specimen_trees.gd")
var total:=0;var bad:=0
func ck(result:bool,label:String)->void:
	total+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y);var p=y.park;var m:Mesh=p.specimen_lods[0].mesh
	ck(p.specimen_lods.size()==4 and p.specimen_origins.size()==4,"Only four existing entrance trees")
	var area:=m.get_aabb();var tri:=0
	ck(area.size.y>4.5 and area.size.y<4.7 and area.size.z>4.1 and area.size.x>2.8,"Actual asymmetric source canopy")
	ck(m.get_surface_count()==3,"Separate stem, bough and crown")
	for i in m.get_surface_count():
		var a=m.surface_get_arrays(i);var n:int=a[Mesh.ARRAY_INDEX].size()/3;tri+=n
		ck(n==[2899,6100,862][i],"Bounded source triangles by material "+str(n))
		var mat:ShaderMaterial=p.specimen_lods[0].get_surface_override_material(i)
		ck(mat.get_shader_parameter("leaves")==(i==2),"No bark printed on leaf fans")
		ck(y.wildlife.near_wind_materials.has(mat) and y.wet_materials.has(mat),"Weather/wind synch to the same actual world")
		for prop in ["pigment","relief"]:ck(mat.get_shader_parameter(prop).get_image().has_mipmaps(),"Mipmap physical data "+prop)
	ck(tri==9861,"9,861 triangles instead of 2.06M")
	var old:=0
	for entry in p.specimen_fallback:old+=entry[0].multimesh.instance_count
	ck(old==4*(1+4+6+6),"Only the four exact 17-part trees hidden; all other vegetation remains")
	for i in 4:
		var n:MeshInstance3D=p.specimen_lods[i];var pp:Vector3=p.specimen_origins[i][0]
		ck(n.mesh==m and n.get_child_count()==0,"One shared mesh, no per-leaf nodes or collisions")
		ck(Vector2(n.position.x,n.position.z).distance_to(Vector2(pp.x,pp.z))<.0001 and S.selected(pp,0),"Original rooted coordinates unchanged")
		var at:=false
		for ob in p.obstacles:
			if ob is Rect2 and ob.get_center().distance_to(Vector2(pp.x,pp.z))<.001:at=true
		ck(at,"Original obstacle backs up each planted root")
	for q in [0,1,2,3,2,0]:
		p.set_visuals(q,0)
		for n in p.specimen_lods:ck(n.visible==(q>=2),"Specimen high only")
		for e in p.specimen_fallback:ck(e[0].visible==(q<2 and (e[1]!=1 or q>0)),"No doubled crowns; complete fallback on low/medium")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29,"Gameplay geometry registrations unchanged")
	print("SPECIMEN checks=",total," errors=",bad," source_tris=2062487 actual_tris=",tri," separate_tree_positions=",p.specimen_lods.size()," fallback_parts=",old," original_envelope=",area)
	y.free();await process_frame;quit(1 if bad else 0)
