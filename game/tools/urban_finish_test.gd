extends SceneTree
const Yard=preload("res://yard.gd")
const Fac=preload("res://world/residential_facade.gd")
var checks:=0;var bad:=0
func ck(b:bool,m:String)->void:
	checks+=1
	if not b:bad+=1;printerr("FAIL "+m)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y);var p=y.park;var pool=p.resource_pool;var lots:Array=pool.urban_lods
	var counts:={};var expected:=0
	for row in Fac.CITY_BLOCKS:expected+=int(row[3])*maxi(3,floori(row[4]/2.5))
	for b in p.render_batches:
		for kind in ["rendered_wall","apartment_core","apartment_glass"]:
			if str(b.name).begins_with("Park_"+kind+"_2_"):counts[kind]=int(counts.get(kind,0))+b.multimesh.instance_count
	ck(counts.get("apartment_core",0)==9 and counts.get("apartment_glass",0)==expected,"Every actual residential window, exactly nine coated cores")
	ck(counts.get("rendered_wall",0)>100 and lots.size()>=3,"All visible render strips and piers adopt the same finish")
	for entry in lots:
		var m:MultiMesh=entry[0];var low:PrimitiveMesh=entry[1];var high:PrimitiveMesh=entry[2];var original:ShaderMaterial=low.material;var fresh:ShaderMaterial=high.material
		ck(high.get_aabb().is_equal_approx(low.get_aabb()) and high.get_surface_count()==low.get_surface_count(),"No moved glass, openings or displaced scenery")
		ck(fresh.get_shader_parameter("kind") in [17,18] and original.get_shader_parameter("kind") in [0,3,4],"New material only belongs to the exterior finish")
		if fresh.get_shader_parameter("kind")==17:
			for n in ["finish","slope_roughness"]:
				var t:Texture2D=fresh.get_shader_parameter(n);ck(t.get_size()==Vector2(1024,1024) and t.get_image().has_mipmaps(),"Genuine explicit material binding "+n)
	for q in [0,1,2,3,2,1,0]:
		for mode in 7:
			p.set_visuals(q,mode)
			for e in lots:ck(e[0].mesh==(e[2] if q>=2 else e[1]),"Exact previous Low/Medium, new High/Ultra")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29,"No layout, action or visibility boundary edits")
	print("URBAN_FINISH checks=",checks," errors=",bad," city_blocks=",counts.get("apartment_core")," windows=",expected," strips=",counts.get("rendered_wall")," lots=",lots.size())
	y.free();await process_frame;quit(1 if bad else 0)
