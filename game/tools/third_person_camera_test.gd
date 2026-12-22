extends SceneTree
const Orbit=preload("res://third_person_camera.gd")
const Park=preload("res://workout_park.gd")
const Desktop=preload("res://pc_desktop.gd")
var failures:=0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)
func follow_at_rate(fps: int) -> Vector3:
	var runner:=Orbit.new()
	root.add_child(runner)
	runner.camera=Camera3D.new(); runner.add_child(runner.camera)
	runner.target=Vector3(0,1.4,0); runner.focus=runner.target
	runner.camera_mode=1
	runner._update_camera(1.0)
	var dt:=1.0/float(fps)
	for i in fps:
		runner.target.x+=2.0*dt
		runner.camera_time+=dt
		runner._update_camera(1.0-exp(-7.0*dt))
	var result:=runner.camera.position
	runner.free()
	return result

func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	check(follow_at_rate(30).distance_to(follow_at_rate(144))<0.035,"Follow lag stays consistent at 30 and 144 Hz")
	var rig:=Orbit.new()
	root.add_child(rig)
	rig.camera=Camera3D.new()
	rig.add_child(rig.camera)
	rig.park=Park.new()
	rig.target=Vector3(0,1.4,0)
	rig.focus=rig.target
	rig.camera_mode=2
	rig.set_camera_context(false,0,1.2)
	rig._update_camera(1.0)
	check(is_equal_approx(rig.rendered_yaw,PI/2),"Walking side mode is independent of actor steering")
	rig.camera_mode=0
	rig.set_camera_context(true,22,0.6)
	rig._update_camera(1.0)
	check(absf(angle_difference(rig.rendered_yaw,3.05))<0.0001,"Shot relative to lifter")
	var previous:=rig.rendered_yaw
	var drag:=InputEventMouseMotion.new()
	drag.button_mask=MOUSE_BUTTON_MASK_RIGHT
	drag.screen_relative=Vector2(45,-25)
	rig._unhandled_input(drag)
	rig.camera_time+=60.0
	rig._update_camera(1.0)
	check(absf(angle_difference(rig.rendered_yaw,previous-0.27))<0.001,"Orbit stays free for entire set")
	var pitch_before:=rig.pitch
	rig.invert_vertical=true
	rig.mouse_sensitivity=2.0
	rig._unhandled_input(drag)
	check(is_equal_approx(rig.pitch,pitch_before+0.25),"Sensitivity and vertical inversion preserved")
	rig.set_camera_context(true,28,0.3)
	rig._update_camera(1.0)
	check(is_equal_approx(rig.rendered_yaw,1.13),"Changing apparatus reacquires correct frame")
	rig.set_camera_preferences(6.3,true)
	rig.reset_camera()
	check(is_equal_approx(rig.zoom,6.3),"Reset uses preferred distance")
	rig.camera_impact(1.0)
	rig.camera_time+=0.03
	rig._update_camera(1.0)
	var shaken_up:=rig.camera.basis.y
	rig.set_camera_preferences(6.3,false)
	rig._update_camera(1.0)
	check(rig.impact_strength==0.0 and shaken_up.distance_to(rig.camera.basis.y)>0.001,"Disable clears live impact roll")
	rig.camera_input_blocked=true
	var zoom_before:=rig.zoom
	var wheel:=InputEventMouseButton.new()
	wheel.button_index=MOUSE_BUTTON_WHEEL_UP;wheel.pressed=true
	rig._unhandled_input(wheel)
	check(rig.zoom==zoom_before,"Menu scroll does not zoom")
	rig.camera_input_blocked=false
	rig._unhandled_input(wheel)
	check(rig.zoom<zoom_before,"Wheel still zooms")
	rig.park.camera_solid(Vector3(0,1.3,1),Vector3(6,3,0.2))
	var origin:=Vector3(0,1.4,0.84)
	var eye:=origin+Vector3.BACK*4.0
	check(rig.park.camera_distance(origin,eye)>3.9,"Original broadphase API contract stays intact")
	check(rig.park.camera_distance(origin,eye,true)<0.06,"Close facade cannot be crossed from inside the padding")
	check(rig.park.camera_distance(origin,eye)>3.9,"Cache key separates optical and legacy queries")
	rig.camera_mode=1;rig.yaw=0.0;rig.pitch=0.0;rig.focus=origin;rig.target=origin
	rig._update_camera(1.0)
	check(rig.camera.position.z<0.90,"Actual camera centre stays on near side")
	for i in 45:
		rig._update_camera(0.09)
		check(rig.camera.position.z<0.90,"No wall crossing while recovering to a shoulder view")
	check(rig.camera.position.distance_to(rig.focus)>0.75,"Severe squeeze keeps enough shoulder distance to see")
	var view_ray:=rig.camera.position-rig.focus
	check(absf(angle_difference(rig.camera_control_yaw(),atan2(view_ray.x,view_ray.z)))<0.001,"Movement uses delivered camera yaw")
	rig.target=Vector3(15,1.4,0)
	rig._update_camera(0.06)
	check(rig.focus==rig.target,"Teleport never drags viewpoint through a wall")
	var old:=Desktop.clean({"sensitivity":3,"fov":2,"invert":1})
	check(old.sensitivity==3 and old.orbit_distance==2 and old.camera_shake==0,"Old settings migrate without changing controls")
	var path:="user://camera_regression_%d.cfg"%Time.get_ticks_usec()
	check(Desktop.save_values({"orbit_distance":5,"camera_shake":1,"sensitivity":4},path)==OK,"Save test preferences")
	var restored:=Desktop.load_values(path)
	check(restored.orbit_distance==5 and restored.camera_shake==1 and restored.sensitivity==4,"Round-trip local camera settings")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	rig.park.free()
	rig.free()
	print("Third-person camera: input, framing, wall, smooth follow, roll and preference persistence; failures=",failures)
	quit(0 if failures==0 else 1)
