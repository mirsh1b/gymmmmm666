extends SceneTree
# Confirm actual loaded lawn source, artist-approved measured green colour,
# normal/roughness maps/mips and unchanged terrain settings on the real yard.
const Yard=preload("res://yard.gd")
var checks:=0;var bad:=0
func ck(result:bool,label:String)->void:
	checks+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y)
	var p=y.park;var w=y.weather;var terrain:=0
	for m in w.surfaces:
		if int(m.get_shader_parameter("surface_kind"))!=0:continue
		terrain+=1
		var c:Texture2D=m.get_shader_parameter("grass_color");var n:Texture2D=m.get_shader_parameter("grass_surface")
		ck(c!=null and n!=null and c.resource_path.ends_with("/park_real/lawn-color.webp") and n.resource_path.ends_with("/park_real/lawn-surface.webp"),"Actual Grass004 loaded for the ground, not old muddy scan")
		ck(c.get_image().has_mipmaps() and n.get_image().has_mipmaps() and c.get_width()==1024 and n.get_width()==1024,"Native texture sources and both mip chains")
		var im:=c.get_image();var packed:=n.get_image();var mean:=Vector3.ZERO;var slopes:=Vector2.ZERO;var nn:=0
		for i in range(13,1024,44):
			for j in range(7,1024,43):
				var color:=im.get_pixel(i,j);var data:=packed.get_pixel(i,j)
				mean+=Vector3(color.r,color.g,color.b);slopes+=Vector2(absf(data.r-.5),absf(data.g-.5));nn+=1
		mean/=nn;slopes/=nn
		ck(mean.y>mean.x+.025 and mean.y>mean.z+.18 and mean.y<.55 and slopes.x>.04 and slopes.y>.04,"Real naturally green pigment and measured directional blade relief")
		print("LAWN_MAP mean=",mean," slope=",slopes)
	ck(terrain==1,"Exactly one physical ground plane")
	# Preserve the exact 219 original lawn/district batches. The intentional
	# far residential ring is a separately enumerated drawable-only change.
	const SKY_COUNTS=[[46,10,78],[48,10,86],[47,10,86],[48,10,83]]
	var expected:Dictionary={}
	for sector in 4:
		for kind in 3:expected["FarSkyline_%d_%d"%[sector,kind]]=SKY_COUNTS[sector][kind]
	var original_batches:=0
	var actual:Dictionary={}
	for b in p.render_batches:
		var name:=String(b.name)
		if not name.begins_with("FarSkyline_"):
			original_batches+=1
			continue
		ck(expected.has(name) and not actual.has(name),"Only exact unique physical far skyline groups")
		if expected.has(name):
			ck(b.multimesh.instance_count==int(expected[name]) and b.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Exact separate skyline instances; no shadow processors")
		actual[name]=true
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29 and original_batches==219 and p.specimen_lods.size()==18,"Original moving/camera/lighting bounds and 219 district batches unchanged; exact 14 added source canopy LOD chunks retained")
	ck(actual.size()==12 and p.render_batches.size()==231,"Twelve intentional independent skyline batches; no other drawable additions")
	print("LAWN_TEST checks=",checks," errors=",bad," terrain=",terrain)
	y.free();await process_frame
	quit(1 if bad else 0)
