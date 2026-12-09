extends SceneTree
# Reproducible, real-game renderer benchmark. Run with:
# godot --path . --rendering-method forward_plus --rendering-driver vulkan
#   --script res://tools/engine_benchmark.gd -- --benchmark --output=/tmp/dvor-benchmark
const Game = preload("res://game.gd")
const WARMUP_FRAMES := 60
const SAMPLE_FRAMES := 180
var output_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func average(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())

func percentile(values: Array[float], fraction: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	var index := clampi(int(ceil(float(sorted.size()-1)*clampf(fraction,0.0,1.0))),0,sorted.size()-1)
	return sorted[index]

func has_property(object: Object, property_name: String) -> bool:
	for property in object.get_property_list():
		if str(property.get("name","")) == property_name:
			return true
	return false

func capture(path: String) -> bool:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	return image != null and not image.is_empty() and image.save_png(path) == OK

func sample_scenario(weather: Node, scenario: Dictionary) -> Dictionary:
	weather.call("set_time_mode",int(scenario.time))
	weather.call("set_weather",int(scenario.weather))
	for i in range(WARMUP_FRAMES):
		await process_frame
		await RenderingServer.frame_post_draw
	var image_path := output_dir.path_join(str(scenario.name)+".png")
	var captured: bool=await capture(image_path)
	if not captured:
		push_error("Could not capture "+str(scenario.name))
		return {}
	var frame_ms: Array[float] = []
	var process_ms: Array[float] = []
	var physics_ms: Array[float] = []
	var draw_calls: Array[float] = []
	var primitives: Array[float] = []
	var rendered_objects: Array[float] = []
	var video_memory: Array[float] = []
	var texture_memory: Array[float] = []
	var buffer_memory: Array[float] = []
	var system_memory: Array[float] = []
	for i in range(SAMPLE_FRAMES):
		var started := Time.get_ticks_usec()
		await process_frame
		await RenderingServer.frame_post_draw
		var elapsed := maxf(0.001,float(Time.get_ticks_usec()-started)/1000.0)
		frame_ms.append(elapsed)
		process_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS))*1000.0)
		physics_ms.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))*1000.0)
		draw_calls.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		primitives.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		rendered_objects.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
		video_memory.append(float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))/1048576.0)
		texture_memory.append(float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))/1048576.0)
		buffer_memory.append(float(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))/1048576.0)
		system_memory.append(float(Performance.get_monitor(Performance.MEMORY_STATIC))/1048576.0)
	var mean_frame := average(frame_ms)
	var p50 := percentile(frame_ms,0.50)
	var p95 := percentile(frame_ms,0.95)
	var p99 := percentile(frame_ms,0.99)
	var max_frame := 0.0
	for value in frame_ms:
		max_frame=maxf(max_frame,value)
	return {
		"scenario":str(scenario.name),
		"frames":frame_ms.size(),
		"frame_ms_avg":mean_frame,
		"frame_ms_p50":p50,
		"frame_ms_p95":p95,
		"frame_ms_p99":p99,
		"frame_ms_max":max_frame,
		"fps_avg":1000.0/maxf(mean_frame,0.001),
		"fps_1_percent_low":1000.0/maxf(p99,0.001),
		"cpu_process_ms_avg":average(process_ms),
		"cpu_physics_ms_avg":average(physics_ms),
		"draw_calls_avg":average(draw_calls),
		"primitives_avg":average(primitives),
		"rendered_objects_avg":average(rendered_objects),
		"video_memory_mb_avg":average(video_memory),
		"texture_memory_mb_avg":average(texture_memory),
		"buffer_memory_mb_avg":average(buffer_memory),
		"system_memory_mb_avg":average(system_memory),
		"system_memory_mb_peak":percentile(system_memory,1.0),
		"frame_times_ms":frame_ms
	}

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if str(arg).begins_with("--output="):
			output_dir=str(arg).trim_prefix("--output=")
	if output_dir.is_empty():
		output_dir=ProjectSettings.globalize_path("user://engine-benchmark")
	elif output_dir.begins_with("user://"):
		output_dir=ProjectSettings.globalize_path(output_dir)
	if DirAccess.make_dir_recursive_absolute(output_dir)!=OK:
		push_error("Cannot create benchmark output directory")
		quit(1)
		return
	root.size=Vector2i(1920,1080)
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_size(Vector2i(1920,1080))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	Engine.physics_ticks_per_second=60
	var compare_workers: bool=OS.get_cmdline_user_args().has("--benchmark-workers")
	if compare_workers:
		seed(4722026)
	var game: Node=Game.new()
	root.add_child(game)
	var ready:=false
	var crowd: Node
	var actor_count:=0
	for i in range(600):
		await process_frame
		crowd=game.get("npc_crowd")
		if is_instance_valid(crowd):
			var raw_actors: Variant=crowd.get("actors")
			if raw_actors is Array:
				actor_count=raw_actors.size()
				if actor_count>=(30 if compare_workers else 5):
					ready=true
					break
	if not ready:
		push_error("Game did not initialize a usable resident crowd; actors="+str(actor_count))
		quit(1)
		return
	var yard: Node=game.get("yard")
	if not is_instance_valid(yard):
		push_error("Game yard is unavailable")
		quit(1)
		return
	var weather: Node=yard.get("weather")
	var camera: Camera3D=yard.get("camera")
	if not is_instance_valid(weather) or not is_instance_valid(camera):
		push_error("Game renderer or camera is unavailable")
		quit(1)
		return
	if has_property(yard,"combat_camera_active"):
		yard.set("combat_camera_active",true)
	camera.position=Vector3(6.5,4.2,-8.5)
	camera.look_at(Vector3(0,1.1,0))
	camera.current=true
	weather.call("set_quality",3)
	weather.call("set_time_mode",2)
	weather.call("set_weather",0)
	if weather.has_method("set_graphics_option"):
		weather.call("set_graphics_option","npc_pose",1)
		if compare_workers:
			weather.call("set_graphics_option","physics",1)
	var version_info: Dictionary=Engine.get_version_info()
	var adapter_name: String=str(RenderingServer.call("get_video_adapter_name")) if RenderingServer.has_method("get_video_adapter_name") else "unreported"
	var adapter_vendor: String=str(RenderingServer.call("get_video_adapter_vendor")) if RenderingServer.has_method("get_video_adapter_vendor") else "unreported"
	var report: Dictionary={
		"engine":str(version_info.get("string",version_info)),
		"engine_version":version_info,
		"renderer":str(RenderingServer.call("get_current_rendering_method")) if RenderingServer.has_method("get_current_rendering_method") else "unreported",
		"adapter_name":adapter_name,
		"adapter_vendor":adapter_vendor,
		"os":OS.get_name(),
		"cpu":OS.get_processor_name(),
		"cpu_cores":OS.get_processor_count(),
		"worker_comparison":compare_workers,
		"user_args":OS.get_cmdline_user_args(),
		"benchmark_seed":4722026 if compare_workers else -1,
		"resolution":"1920x1080",
		"physics_hz":Engine.physics_ticks_per_second,
		"quality_preset":3,
		"resident_actors":actor_count,
		"warmup_frames":WARMUP_FRAMES,
		"sample_frames":SAMPLE_FRAMES,
		"scenarios":{}
	}
	var scenarios: Array=[
		{"name":"clear_day","weather":0,"time":2},
		{"name":"rain_day","weather":1,"time":2},
		{"name":"snow_day","weather":2,"time":2},
		{"name":"night","weather":0,"time":4}
	]
	for scenario in scenarios:
		var result: Dictionary=await sample_scenario(weather,scenario)
		if result.is_empty():
			quit(1)
			return
		report.scenarios[str(scenario.name)]=result
		print("BENCHMARK ",scenario.name," avg=",result.fps_avg," 1%low=",result.fps_1_percent_low," p95_ms=",result.frame_ms_p95," draw_calls=",result.draw_calls_avg)
	var file:=FileAccess.open(output_dir.path_join("benchmark.json"),FileAccess.WRITE)
	if file==null:
		push_error("Cannot write benchmark.json")
		quit(1)
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("ENGINE_BENCHMARK_RESULT=",JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0)
