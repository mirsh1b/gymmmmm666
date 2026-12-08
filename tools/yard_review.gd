extends SceneTree
const Yard = preload("res://yard.gd")
const Athlete = preload("res://athlete.gd")
var output: String
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	output=ProjectSettings.globalize_path("user://yard-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(1280,720)
	var yard:=Yard.new()
	root.add_child(yard)
	yard.set_process(false)
	var athlete:=Athlete.new()
	root.add_child(athlete)
	athlete.position=Vector3(0,0,1.5)
	athlete.walk(0.0,0.0,[0.35,0.35,0.35,0.35,0.35,0.35])
	var cameras: Array=[[Vector3(5,2.8,6),Vector3(0,1.3,0)],[Vector3(-19,3.2,29),Vector3(-25,1.6,22)],[Vector3(28,3.8,31),Vector3(22,1.3,25)],[Vector3(4,3.0,-10),Vector3(-2,1.2,-8)]]
	for mode in range(3):
		yard.weather.set_quality(2)
		yard.weather.set_weather(mode)
		yard.park.set_visuals(2,mode)
		for index in range(cameras.size()):
			var view: Array=cameras[index]
			yard.camera.position=view[0]
			yard.camera.look_at(view[1])
			yard.weather.follow(view[1])
			for frame in range(4):
				await process_frame
				await RenderingServer.frame_post_draw
			var img: Image=root.get_texture().get_image()
			if img==null or img.is_empty() or img.save_png(output.path_join("yard_%d_%d.png" % [mode,index]))!=OK:
				push_error("Cannot capture yard")
				quit(1)
				return
	yard.weather.set_weather(0)
	yard.camera.position=Vector3(5,2.8,6)
	yard.camera.look_at(Vector3(0,1.3,0))
	for time in range(1,5):
		yard.weather.set_time_mode(time)
		yard.park.set_night(1.0-yard.weather.daylight)
		yard.weather.follow(Vector3(0,1.3,0))
		for frame in range(4):
			await process_frame
			await RenderingServer.frame_post_draw
		var img: Image=root.get_texture().get_image()
		if img==null or img.is_empty() or img.save_png(output.path_join("time_%d.png"%time))!=OK:
			quit(1)
			return
	print("Yard review complete")
	quit(0)
