extends SceneTree
# Contact and weather must remain unchanged when replacing an opaque material.
const Yard=preload("res://yard.gd")
const FloorMat=preload("res://environment/hall_rubber.tres")
const District=preload("res://district_map.gd")
var checks:=0;var fails:=0
func ck(value:bool,msg:String)->void:
	checks+=1
	if not value:fails+=1;push_error(msg)
func _initialize()->void:call_deferred("run")
func run()->void:
	var y:=Yard.new();root.add_child(y)
	var surfaces:Array[MeshInstance3D]=[]
	for child in y.get_children():
		if child is MeshInstance3D and child.material_override==FloorMat:surfaces.append(child)
	ck(surfaces.size()==1,"Exactly one real slab owns the new material")
	if surfaces.size()!=1:quit(1);return
	var slab:=surfaces[0];var box:=slab.mesh as BoxMesh
	ck(box!=null and box.size.is_equal_approx(Vector3(22,.04,15)),"Same sole 22 x 15 m slab")
	ck(slab.global_position.is_equal_approx(Vector3(2,.009,-12.5)),"Old equipment contact height")
	ck(is_equal_approx(slab.position.y+box.size.y*.5,.029),"No floating or lifting the y=29 mm floor")
	var texture:Texture2D=FloorMat.get_shader_parameter("compound_pack")
	ck(texture!=null and texture.get_size()==Vector2(512,512),"The actual compressed PBR pack is bound")
	var pixels:=texture.get_image()
	ck(pixels!=null and not pixels.is_empty() and pixels.has_mipmaps() and pixels.get_mipmap_count()==9,"Complete 512..1 pyramid")
	var props:PackedStringArray=[]
	for u in FloorMat.shader.get_shader_uniform_list():props.append(str(u.name))
	for n in ["compound_pack","rubber_base","fleck_color"]:ck(n in props,"Compiled material exposes "+n)
	for n in ["wetness","weather","night"]:ck(n not in props,"Indoor sheet is not precipitation-driven: "+n)
	for mode in 3:
		for q in 4:
			y.weather.set_quality(q);y.weather.set_weather(mode)
			ck(slab.material_override==FloorMat and not FloorMat in y.wet_materials,"Outdoor weather/presets cannot swap or wet the floor")
	for x in range(-9,13):
		for z in range(-20,-5):
			var p:=Vector3(x+.5,0,z+.5)
			ck(District.sheltered_at(p) and y.park.surface_at(p)=="rubber","Semantic surface remains sheltered rubber")
	print("HALL_RUBBER native slab area=",box.size.x*box.size.z," triangles=",box.get_mesh_arrays()[Mesh.ARRAY_INDEX].size()/3," mips=",pixels.get_mipmap_count()," checked=",checks," failures=",fails)
	y.free();quit(1 if fails else 0)
