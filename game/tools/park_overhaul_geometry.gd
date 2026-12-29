extends SceneTree
## Same script is executed against the accepted staging baseline and candidate.
## Hash actual scene data; never infer collision/contact parity from a screenshot.
const Yard=preload("res://yard.gd")
var checks:=0;var bad:=0;var side:="after"
func ck(ok:bool,message:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",message)
func _initialize()->void:call_deferred("go")
func digest(value:Variant)->String:
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(var_to_bytes(value));return h.finish().hex_encode()
func go()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--side="):side=arg.trim_prefix("--side=")
	var y:=Yard.new();root.add_child(y);var p=y.park;var w=y.weather
	var path_sig:=[];var maps:=[];var physical_paths:=0
	for path in p.paths:
		var m:ShaderMaterial=path.material_override
		ck(int(m.get_shader_parameter("surface_kind"))==2,"Actual walkable path is still concrete")
		var col:Texture2D=m.get_shader_parameter("walk_color");var fin:Texture2D=m.get_shader_parameter("walk_surface")
		var new:=side=="after"
		ck(col!=null and fin!=null and col.resource_path.ends_with("pavers-color.webp" if new else "walk-color.jpg") and fin.resource_path.ends_with("pavers-surface.webp" if new else "walk-surface.jpg"),"Correct actual before/after PBR source")
		ck(col.get_image().has_mipmaps() and fin.get_image().has_mipmaps(),"Real color and surface maps have mipmaps")
		if new:ck(col.get_width()==1024 and fin.get_width()==1024,"Full source pigment and normal/roughness resolution")
		maps.append([col.resource_path,fin.resource_path]);physical_paths+=1
		path_sig.append([path.transform,path.mesh.get_aabb(),path.mesh.surface_get_arrays(0),m.get_shader_parameter("pavement_size"),m.get_shader_parameter("surface_kind")])
	for m in w.surfaces:
		if int(m.get_shader_parameter("surface_kind"))==2:continue
		ck(m.get_shader_parameter("walk_color").resource_path.ends_with("walk-color.jpg"),"Non-path material references unchanged")
	ck(physical_paths==p.paths.size() and w.surfaces.size()==physical_paths+2,"No walk geometry added/removed")
	var original_trees:=[];var mid:=0
	for i in p.specimen_lods.size():
		var n:MeshInstance3D=p.specimen_lods[i]
		if n.get_meta("mid_canopy",false):mid+=1
		else:original_trees.append([p.specimen_origins[i][0],n.transform,n.mesh.surface_get_arrays(0),n.mesh.surface_get_arrays(1),n.mesh.surface_get_arrays(2)])
	ck(original_trees.size()==4 and mid==(14 if side=="after" else 0),"Keep all four exact full source trees; add only fourteen accepted origins")
	var handles:=[]
	for n in y.get_children():
		if n is MeshInstance3D and n.mesh is CylinderMesh:
			var m:CylinderMesh=n.mesh
			if (is_equal_approx(m.top_radius,.034) or is_equal_approx(m.top_radius,.035)) and absf(n.transform.basis.y.y)<.002:handles.append([n.position,n.rotation,m.top_radius,m.bottom_radius,m.height,m.radial_segments,m.get_mesh_arrays()])
	ck(handles.size()==15,"All original contact rails")
	for view in [[Vector3(16.,13.2,17.4),Vector3(-3.1,.45,3.8)],[Vector3(4.6,2.35,5.1),Vector3(-.2,1.15,.1)],[Vector3(-24.4,2.9,14.4),Vector3(-29.8,1.65,5.0)]]:
		ck(p.camera_distance(view[1],view[0])>=Vector3(view[1]).distance_to(view[0])-.001,"All three matching camera rays clear of opaque walls")
	var nav_sha:=digest([p.obstacles,p.camera_solids,p.lamp_positions,p.path_bounds,p.path_local,p.path_half,p.paving_bounds,p.road_bounds])
	for q in range(4):
		w.set_quality(q)
		for mode in [0,1,2]:
			w.set_weather(mode);p.set_visuals(q,mode)
			for m in w.surfaces:
				ck(is_equal_approx(float(m.get_shader_parameter("detail")),(0. if q==0 else (.45 if q==1 else 1.))),"Surface preset still controls detail")
				ck(int(m.get_shader_parameter("weather"))==mode,"Actual weather still controls every surface")
			for n in p.specimen_lods:ck(n.visible==(q>=2),"No source trees on low/medium")
	w.set_quality(2);w.set_weather(1);w.set_time_mode(2);w.advance_time(96.)
	ck(w.climate.wetness>.9,"Actual authoritative rain accumulation")
	for m in w.surfaces:ck(float(m.get_shader_parameter("wetness"))>.9,"Rain wetness updates all existing physical paths")
	w.set_weather(0);w.advance_time(600.);w.set_time_mode(4)
	ck(w.daylight<.01 and w.climate.wetness<.01,"Night and drying retain authoritative climate")
	for m in w.surfaces:ck(float(m.get_shader_parameter("wetness"))<.01,"Night dry paths retain weather control")
	print("PARK_OVERHAUL side=",side," checks=",checks," errors=",bad," paths=",physical_paths," middle=",mid," path_sha=",digest(path_sig)," nav_sha=",nav_sha," original_trees_sha=",digest(original_trees)," rail_sha=",digest(handles)," batches=",p.render_batches.size())
	y.free();await process_frame;quit(1 if bad else 0)
