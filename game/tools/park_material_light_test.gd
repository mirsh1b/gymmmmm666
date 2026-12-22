extends SceneTree
# Geometry, material binding, time continuity and native effect settings (not a pixel/FPS test).
const Cycle=preload("res://world/lighting_cycle.gd")
const Yard=preload("res://yard.gd")
const Surface=preload("res://weather_surface.gdshader")
const Scenery=preload("res://yard_scenery.gdshader")
const Metal=preload("res://yard_metal.gdshader")
const SkyProgram=preload("res://yard_sky.gdshader")
var failures:=0
var checks:=0
func _initialize()->void:call_deferred("_run")
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=15:push_error(msg)
func uniforms(shader:Shader)->PackedStringArray:
	var names:=PackedStringArray()
	for prop in shader.get_shader_uniform_list():names.append(str(prop.name))
	return names
func _run()->void:
	for probe:Array in [[Surface,["dry_color","surface_kind","pavement_size"]],[Scenery,["kind","night","wetness"]],[Metal,["grip_surface","paint","wetness","under_roof"]],[SkyProgram,["night","top_color","horizon_color"]]]:
		var names:=uniforms(probe[0])
		for n in probe[1]:check(n in names,"Godot shader compiler did not expose "+str(n))
	var last:Dictionary=Cycle.sample(-1./60.)
	for minute in range(1441):
		var now:=Cycle.sample(float(minute)/60.)
		check(absf(float(now.daylight)-float(last.daylight))<.035,"Sky brightness jumped")
		check(absf(float(now.altitude)-float(last.altitude))<.40,"Shadow-source altitude jumped")
		check(absf(wrapf(float(now.heading)-float(last.heading),-180.,180.))<=.26,"Direction jumped across midnight")
		check(float(now.altitude)>=0.0 and float(now.altitude)<=60.0,"Invalid directional key")
		last=now
	var dawn:=Cycle.sample(6.25);var dusk:=Cycle.sample(17.75)
	check(dawn.morning>.99 and dusk.morning<.01 and Color(dawn.edge_light).b>Color(dusk.edge_light).b,"Morning and sunset remain visibly distinct")
	check(Cycle.sample(12.).daylight==1. and Cycle.sample(0.).daylight==0.,"Day/night endpoints")
	check(float(Cycle.sample(8.).morning_warmth)>.4 and Cycle.sample(12.).morning_warmth==0.,"Morning has a distinct shoulder between dawn and neutral noon")
	var yard:=Yard.new();root.add_child(yard)
	var w=yard.weather
	var roofed:=0;var open_air:=0
	for material in yard.metal_materials.values():
		if bool(material.get_shader_parameter("under_roof")):roofed+=1
		else:open_air+=1
	check(roofed>0 and open_air>0,"Real indoor and outdoor frames do not share rain eligibility")
	var roads:=0;var plastics:=0;var bricks:=0;var wood:=0;var glazing:=0;var lamps:=0
	for batch in yard.park.render_batches:
		var mat:ShaderMaterial=batch.multimesh.mesh.material
		if mat.shader==Scenery:
			match int(mat.get_shader_parameter("kind")):
				7:roads+=1
				10:plastics+=batch.multimesh.instance_count
				9:bricks+=1
				6:wood+=1
				8:lamps+=1
		elif mat.shader==preload("res://campus_glazing.gdshader"):glazing+=1
	check(roads>0 and bricks>0 and wood>0 and glazing>0 and lamps>0,"Existing road, brick, wood, glass and lamp batches remain bound")
	check(plastics==3,"All three real bin bodies use dielectric polymer")
	for path in yard.park.paths:
		var width:Vector2=path.material_override.get_shader_parameter("pavement_size")
		check(width.x>0.0 and width.y>width.x*.5,"Walkway edge grime uses actual dimensions")
	w.set_time_mode(2)
	check(w.daylight>.99 and w.sun.light_energy>.5,"Real noon light")
	w.set_time_mode(4)
	check(w.daylight<.01 and w.sun.light_energy<.30,"Real night directional key")
	var visible_lamps:=0
	for lamp in w.night_lights:
		if lamp.visible:visible_lamps+=1
	check(visible_lamps>0 and visible_lamps<=w.LIGHT_BUDGET,"Night fixtures respect the compatibility budget")
	# Test the native budget logically even when the actual renderer is headless.
	for i in range(24):w.register_lamp(Vector3(float(i)*.45,3.,0.))
	w.native_advanced=true;w.quality=3;w.shadow_quality=3;w.effects_quality=3;w.refresh_lamps()
	check(w.selected_lamps.size()==16 and w.shadowed_lamps.size()==6,"Ultra leaves distant fixtures emissive without unbounded shadow casters")
	w.native_advanced=false
	w.effects_quality=3;w.mode=1;w.apply_desktop_effects(true)
	check(w.environment.ssil_enabled and w.environment.ssao_enabled and w.environment.ssr_enabled and w.environment.volumetric_fog_enabled,"Forward+ quality opts into indirect light, reflections, AO and fog")
	check(w.environment.glow_bloom==0. and w.environment.glow_intensity<=.30 and w.environment.adjustment_saturation==1.0,"No whole-image bloom or over-saturation")
	w.apply_desktop_effects(false)
	check(not w.environment.ssil_enabled and not w.environment.ssr_enabled and not w.environment.volumetric_fog_enabled,"Compatibility does not retain expensive passes")
	yard.queue_free();await process_frame
	print("Park materials and day cycle: ",checks," checks, failures=",failures)
	quit(0 if failures==0 else 1)
