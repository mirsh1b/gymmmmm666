extends SceneTree
# Direct materials, physical collar mesh, all fifteen unchanged handle geometries.
const Yard=preload("res://yard.gd")
const Layout=preload("res://station_layout.gd")
var checks:=0;var bad:=0
func ck(result:bool,label:String)->void:
	checks+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y)
	var p=y.park;var w=y.weather;var collars:=0;var groups:=0
	var station_groups:={}
	for n in y.get_children():
		if not n is MeshInstance3D or not str(n.name).begins_with("OutdoorPostCollar"):continue
		groups+=1
		var dips:bool=n.get_meta("facility_dip_mount")
		var at:=Layout.nearest(n.position,5 if dips else 0)
		ck(at>=0 and Layout.center(at).is_equal_approx(n.position) and not station_groups.has(at),"One collar group on each real station")
		station_groups[at]=true
		ck(n.material_override.get_shader_parameter("accent_paint") and y.wet_materials.has(n.material_override),"Real red coated collar uses existing wetness clock")
		var arr:Array=n.mesh.surface_get_arrays(0);var vs:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var y_low:=1.083 if dips else 2.522;var y_high:=y_low+.042
		var shaft_bottom:=1.165 if dips else 2.616
		for v in vs:
			ck(Layout.blocked(n.transform*v) and v.y>=y_low-.00001 and v.y<=y_high+.00001 and shaft_bottom-v.y>=.039,"Physical collar vertex inside existing blocker and below shaft contact envelope")
		for x:float in ([-.35,.35] if dips else [-1.22,1.22]):
			for z:float in ([-.8,.9] if dips else [0.]):
				var center:=Vector3(x,y_low+.004,z)
				var matches:=0
				var radius:=.062 if dips else .082
				for v in vs:
					if absf(v.y-center.y)<.00001 and absf(Vector2(v.x-center.x,v.z-center.z).length()-radius)<.00001:matches+=1
				ck(matches>=32,"One real full circumference of the collar lip")
				if matches>=32:collars+=1
	var brick:=0;var oak:=0;var rubber:=0
	for m in p.scenery_materials:
		if m.shader==p.Scenery and int(m.get_shader_parameter("kind")) in [6,9]:
			var is_brick:=int(m.get_shader_parameter("kind"))==9
			for uniform in (["brick_color","brick_surface"] if is_brick else ["oak_color","oak_surface"]):
				var t:Texture2D=m.get_shader_parameter(uniform)
				ck(t!=null and t.get_width()==1024 and t.get_image().has_mipmaps(),"Actual approved PBR binding/mip chain: "+uniform)
			if is_brick:brick+=1
			else:oak+=1
	for m in w.surfaces:
		if int(m.get_shader_parameter("surface_kind"))==1:
			var t:Texture2D=m.get_shader_parameter("track_pigment")
			ck(t!=null and t.resource_path.ends_with("/park_real/rubber-color.webp") and t.get_image().has_mipmaps(),"Real seamless Rubber004 rather than the old red scan")
			rubber+=1
	ck(brick==1 and oak==1 and rubber==1,"Exactly one shared material family for each unchanged mesh type")
	ck(collars==30 and groups==10 and station_groups.size()==10,"All 30 real red clamp collars on the same station posts")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29,"Original obstacles, camera barriers and light count")
	print("PARK_REAL checks=",checks," errors=",bad," collars=",collars," groups=",groups," brick=",brick," oak=",oak," rubber=",rubber)
	y.free();await process_frame
	quit(1 if bad else 0)
