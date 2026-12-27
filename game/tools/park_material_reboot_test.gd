extends SceneTree
# Confirm actual environment resources and toggles. Headless checks cannot certify appearance or hardware performance.
const Yard=preload("res://yard.gd")
var checks:=0;var bad:=0
func ck(result:bool,label:String)->void:
	checks+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y)
	var p=y.park;var w=y.weather;var material_count:=0;var crowns:=0
	for lod in p.crown_lods:
		crowns+=lod[0].instance_count
		var m=lod[2].material
		ck(m.shader==p.resource_pool.Foliage,"Photographic leaf shader")
		ck(m.get_shader_parameter("spray").get_image().has_mipmaps(),"Leaf edge mip chain")
		ck(y.wildlife.near_wind_materials.has(m),"Same actual wind field as the park")
	for value in [0,1,2,3,2]:
		p.set_visuals(value,0)
		for lod in p.crown_lods:ck(lod[0].mesh==(lod[2] if value>=2 else lod[1]),"Quality restores correct geometry")
	for m in p.scenery_materials:
		if m.shader==p.resource_pool.Bark:
			for n in ["pigment","micro"]:ck(m.get_shader_parameter(n).get_image().has_mipmaps(),"Trunk color+normal/roughness texture")
			material_count+=1
		elif m.shader==p.Scenery and m.get_shader_parameter("kind")==7:
			for n in ["road_color","road_surface"]:ck(m.get_shader_parameter(n).get_image().has_mipmaps(),"Real street material")
			material_count+=1
	var preserved_fruit:=0;var preserved_blooms:=0
	for batch in p.render_batches:
		if str(batch.name).begins_with("Park_garden_ovoid_"):
			ck(batch.multimesh.mesh is SphereMesh,"Fruit/blooms retain a solid rounded mesh")
			ck(batch.multimesh.mesh.material.shader==p.Scenery,"Fruit/blooms retain their own visible tint")
			if str(batch.name).begins_with("Park_garden_ovoid_0_"):preserved_fruit+=batch.multimesh.instance_count
			else:preserved_blooms+=batch.multimesh.instance_count
	ck(preserved_fruit==18 and preserved_blooms>0,"All grocery fruit and existing park blooms kept intact")
	ck(material_count==2 and crowns+preserved_fruit+preserved_blooms==961,"Only actual crown silhouettes acquire sprays")
	print("ART_PARK_PRIMARY fruit_preserved=",preserved_fruit," bloom_heads_preserved=",preserved_blooms," foliage=",crowns)
	for m in w.surfaces:
		for n in ["grass_color","grass_surface","walk_color","walk_surface"]:ck(m.get_shader_parameter(n).get_image().has_mipmaps(),"Solid photoscan/normal/roughness bindings")
	w.set_time_mode(2)
	for mode in 7:
		w.set_weather(mode)
		if mode==0:ck(w.environment.fog_density<.003 and w.environment.fog_sky_affect<=.201,"Clear noon distant horizon")
		if mode==1:ck(w.environment.fog_density>.02 and w.environment.fog_sky_affect>.99,"Rain atmosphere preserved")
	y.free();await process_frame
	print("ART_PARK_MATERIALS checks=",checks," errors=",bad," instances=",crowns," physical_mat_types=",material_count)
	quit(1 if bad else 0)
