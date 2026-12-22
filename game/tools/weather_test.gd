extends SceneTree
const Yard = preload("res://yard.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
func _run() -> void:
	var yard := Yard.new()
	root.add_child(yard)
	var w := yard.weather
	check(w.mode == 0 and not w.rain.emitting and not w.snow.emitting, "Clear weather must have no precipitation")
	check(int(w.surfaces[0].get_shader_parameter("surface_kind"))==0 and int(w.surfaces[1].get_shader_parameter("surface_kind"))==1,"Grass and rubber use different materials")
	check(int(w.surfaces[3].get_shader_parameter("surface_kind"))==2,"Walkways use pavers")
	var clear_cloud: float=float(w.sky_material.get_shader_parameter("cloud_cover"))
	w.set_weather(1)
	check(w.rain.emitting and w.rain.visible and not w.snow.emitting, "Rain only")
	check(float(w.sky_material.get_shader_parameter("cloud_cover"))>clear_cloud,"Rain increases cloud cover")
	check(float(w.surfaces[1].get_shader_parameter("weather")) == 1.0, "Rain must change court")
	w.set_quality(2)
	check(w.rain.amount == 900 and w.sun.shadow_enabled, "High quality")
	w.set_quality(3)
	check(w.skin_detail==3 and w.shadow_quality==3 and w.show_veins and w.rain.amount==1200,"Ultra preset")
	w.set_graphics_option("veins",0)
	check(w.custom_quality and not w.show_veins,"Custom vein toggle")
	w.set_graphics_option("scale",0)
	check(w.scale_index==0 and w.custom_quality,"Desktop accepts 75% render scale")
	w.set_quality(2)
	check(not w.custom_quality and w.show_veins,"Preset resets overrides")
	w.set_weather(2)
	check(w.snow.emitting and w.snow.visible and not w.rain.emitting and not w.rain.visible, "Snow only")
	check(float(w.surfaces[0].get_shader_parameter("weather")) == 2.0, "Snow must change ground")
	w.set_quality(3)
	w.set_weather(1)
	# Headless tests inspect the resource settings, not GPU pixels.
	w.apply_desktop_effects(true)
	check(w.environment.ssao_enabled and w.environment.ssil_enabled and w.environment.ssr_enabled and w.environment.glow_enabled,"Native ultra rain enables advanced passes")
	w.mode=0
	w.apply_desktop_effects(true)
	check(not w.environment.ssr_enabled,"Dry weather does not pay SSR cost")
	w.apply_desktop_effects(false)
	check(not w.environment.ssao_enabled and not w.environment.ssil_enabled and not w.environment.ssr_enabled and not w.environment.glow_enabled,"Compatibility disables advanced passes")
	w.set_graphics_option("effects",0)
	w.apply_desktop_effects(true)
	check(not w.environment.ssao_enabled and not w.environment.glow_enabled,"Custom effects off")
	w.set_weather(2)
	w.set_quality(0)
	check(w.snow.amount == 160 and not w.sun.shadow_enabled, "Low quality")
	check(not w.bounce.visible and float(w.sky_material.get_shader_parameter("detail"))==0.0,"Low quality disables extra fill and clouds")
	w.set_weather(0)
	check(not w.snow.visible and not w.rain.visible, "Return to clear")
	# The district now renders the street in a dedicated spatial batch, not in
	# the ordered array of paths. Check the real road mesh and weather shader together.
	var road_pos:=Vector3(0,0,41)
	var found_road:=false
	for batch in yard.park.render_batches:
		if not batch.name.begins_with("Park_asphalt"):continue
		var shader_mat:ShaderMaterial=batch.multimesh.mesh.material
		# The dummy renderer does not retain per-instance transforms. road_bounds
		# come from the same world transform passed to shape("asphalt",...) in road().
		var street:Rect2=yard.park.road_bounds[0] if not yard.park.road_bounds.is_empty() else Rect2()
		found_road=int(shader_mat.get_shader_parameter("kind"))==7 and batch.multimesh.instance_count==1 and street.has_point(Vector2(road_pos.x,road_pos.z)) and street.size.y>5.0
		yard.park.set_visuals(2,1)
		check(float(shader_mat.get_shader_parameter("weather"))==1.0,"Actual street receives rain material state")
		yard.park.set_visuals(2,0)
	check(found_road,"Asphalt material on the district street mesh")
	w.set_time_mode(2)
	var day_energy: float=w.sun.light_energy
	var day_angle: Vector3=w.sun.rotation_degrees
	w.set_time_mode(4)
	check(w.daylight<0.05 and w.sun.light_energy<day_energy and w.night_lights.size()>0,"Night dims sun and activates lamps")
	var active_count: int=0
	for lamp in w.night_lights:
		if lamp.visible:
			active_count+=1
			check(lamp.light_energy>0.5,"Night light")
	check(active_count>0 and active_count<=w.LIGHT_BUDGET,"Bounded local lights")
	w.follow(Vector3(23,1.0,25))
	check(w.lamp_focus.x>20.0,"Light budget follows player")
	check(yard.park.surface_at(Vector3(0,0,0))=="rubber","Court footstep surface")
	check(yard.park.surface_at(road_pos)=="asphalt","Street surface")
	check(yard.park.surface_at(Vector3(-25,0,29))=="grass","Park surface")
	yard.park.set_night(1.0)
	for mat in yard.park.scenery_materials:
		check(float(mat.get_shader_parameter("night"))==1.0,"Night emission propagates")
	w.set_time_mode(3)
	check(w.sun.rotation_degrees!=day_angle,"Sun direction changes")
	check(w.sun.light_color.r>w.sun.light_color.b and w.sun.light_energy>0.35,"Warm readable sunset")
	var walk_point:=Vector3(-4.25,0,19) # Main promenade to grocery doorway.
	var paver_found:=false
	for path in yard.park.paths:
		if path.position.distance_to(walk_point)<.05:
			paver_found=int(path.material_override.get_shader_parameter("surface_kind"))==2
	check(paver_found and yard.park.surface_at(walk_point)=="concrete","Real grocery walkway material and footstep agree")
	check(yard.park.surface_at(Vector3(-4.25,0,21))=="grass","Walkway edge returns to grass")
	w.set_time_mode(0)
	var previous: float=w.hour
	w.advance_time(60.0)
	check(absf(fposmod(w.hour-previous,24.0)-1.0)<0.001,"Automatic 24-minute cycle")
	w.set_world_environment(1,4,23.0)
	check(w.world_clock and w.mode==1 and w.hour==23.0 and w.daylight<0.05,"Shared rain and night reach the renderer")
	w.set_world_environment(2,0,23.99)
	w.world_clock_ms=Time.get_ticks_msec()-1200
	w.advance_time(60.0)
	check(w.hour<0.03 and w.mode==2 and w.snow.emitting,"Shared snow and monotonic clock wrap independently of frame delta")
	w.set_time_mode(2)
	check(not w.world_clock and w.hour==12.0,"Offline time selection releases shared clock")
	yard.queue_free()
	await process_frame
	if failures == 0:
		print("Weather tests OK")
	quit(0 if failures == 0 else 1)
