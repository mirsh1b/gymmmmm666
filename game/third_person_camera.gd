extends Node3D
## The yard owns a single Camera3D. This base keeps the existing public
## yaw/focus/zoom API for movement, spectators, wardrobe and the HUD.
const WorkoutPark=preload("res://workout_park.gd")
var park: WorkoutPark
var camera: Camera3D
var yaw := 0.62
var target := Vector3(0, 1.65, 0)
var focus := Vector3(0, 1.65, 0)
var zoom := 4.2
var locker_view: bool = false
# Auto follows exercise context; orbit and side are user-selectable.
var camera_mode := 0
var pitch := 0.30
var rendered_yaw := 0.62
var rendered_pitch := 0.30
var rendered_zoom := 4.2
var camera_exercise := -1
var camera_mounted := false
var manual_until := 0.0
var camera_time := 0.0
var previous_locker := false
# A private sparring director owns the same camera while the fight is active.
var combat_camera_active := false
var camera_input_blocked: bool=false
var camera_clearance: float=-1.0
var mouse_sensitivity: float=1.0
var camera_fov: float=52.0
var invert_vertical: bool=false

var preferred_zoom:=4.2
var camera_heading:=0.0
## Only used in a severe squeeze (<24 cm); remember the side rather
## than alternating shoulders at every frame in a narrow corner.
var wall_offset:=0.0
var escape_side:=1.0
var actual_orbit_yaw:=0.62
var shake_enabled:=false
var impact_time:=-1.0
var impact_strength:=0.0

func set_camera_preferences(distance: float, shake: bool) -> void:
	var next:=clampf(distance,2.5,7.0)
	if not is_equal_approx(preferred_zoom,next):
		preferred_zoom=next
		if not locker_view:
			zoom=next
	shake_enabled=shake
	if not shake:
		impact_strength=0.0
		impact_time=-1.0
		if is_instance_valid(camera):
			camera.rotation.z=0.0

func camera_impact(amount: float) -> void:
	if not shake_enabled or locker_view or not is_finite(amount):
		return
	impact_time=camera_time
	impact_strength=clampf(amount,0.0,1.0)

func set_camera_context(mounted: bool, ex: int, heading: float=0.0) -> void:
	camera_heading=heading if is_finite(heading) else 0.0
	if camera_mounted!=mounted or camera_exercise!=ex:
		camera_mounted=mounted
		camera_exercise=ex
		manual_until=camera_time

func cycle_camera() -> String:
	camera_mode=(camera_mode+1)%3
	manual_until=camera_time
	return ["Авто","Свободная","Сбоку"][camera_mode]

func reset_camera() -> void:
	yaw=0.62
	pitch=0.30
	zoom=preferred_zoom
	manual_until=camera_time

## A three-quarter view exposes rings and hanging grips, a broad side view
## shows the bench/bar path. Distances are multipliers of the user's chosen
## orbit distance. Angles are relative to the lifter, not the world axes.
static func training_frame(ex: int) -> Vector3:
	if ex==22: return Vector3(2.45,0.13,1.04) # squat: both feet and bar
	if ex==23: return Vector3(1.48,0.21,0.93) # preacher bench: elbows
	if ex>=24 and ex<=27: return Vector3(1.03,0.22,0.95)
	if ex>=28 and ex<=33: return Vector3(0.83,0.22,1.08)
	if ex in [1,6,14,15,16]: return Vector3(1.25,0.13,1.0)
	if ex in [3,4,10,11,12,13]: return Vector3(1.25,0.20,1.0)
	return Vector3(0.93,0.20,1.0)

func orbit_motion(delta: Vector2) -> void:
	if combat_camera_active or camera_input_blocked or delta.is_zero_approx():
		return
	if camera_mode==2 and not locker_view and not camera_mounted:
		return
	if not locker_view and camera_mode!=1 and camera_time>=manual_until:
		yaw=rendered_yaw
		pitch=rendered_pitch
	yaw=wrapf(yaw-delta.x*0.006*mouse_sensitivity,-PI,PI)
	pitch=clampf(pitch+delta.y*0.005*mouse_sensitivity*(-1.0 if invert_vertical else 1.0),-0.10,0.85)
	# A lifter may keep watching from the chosen angle for the entire set.
	# Changing exercise, C or R hands control back to the automatic framing.
	manual_until=INF if camera_mounted and not locker_view else camera_time+8.0

func camera_control_yaw() -> float:
	# WASD is relative to what the player actually sees, including the small
	# interval while the camera is passing an obstruction.
	return actual_orbit_yaw if absf(wall_offset)>0.0001 else rendered_yaw

func escape_angle(ray: Vector3) -> float:
	for degrees in [48.0,82.0,108.0]:
		for side in [escape_side,-escape_side]:
			var angle:=deg_to_rad(float(degrees))*float(side)
			var probe:=ray.normalized().rotated(Vector3.UP,angle)*1.0
			if park.camera_distance(focus,focus+probe,true)>=0.76:
				escape_side=float(side)
				return angle
	return 0.0

func _update_camera(blend: float) -> void:
	if not is_instance_valid(camera):
		return
	var desired_yaw:=yaw
	var desired_pitch:=pitch
	var desired_zoom:=zoom
	var desired_fov:=camera_fov
	if locker_view:
		desired_pitch=0.08
		desired_fov=46.0
	elif camera_mode!=1 and camera_time>=manual_until and (camera_mode==2 or camera_mounted):
		var shot:=training_frame(camera_exercise)
		# The free-roaming side mode stays world-aligned. Feeding the
		# walking actor's yaw back into camera-relative WASD creates a turn loop.
		var reference_heading:=camera_heading if camera_mounted else 0.0
		desired_yaw=reference_heading+(PI*0.5 if camera_mode==2 else shot.x)
		desired_pitch=shot.y
		desired_zoom=clampf(zoom*shot.z,2.5,7.2)
		desired_fov=clampf(camera_fov-3.0,46.0,72.0)
	var switched:=locker_view!=previous_locker
	previous_locker=locker_view
	var factor:=1.0 if switched else clampf(blend,0.0,1.0)
	# Frame-rate independent follow, with a shorter angular settling time.
	# A teleport must not drag the observer through buildings.
	var turn:=1.0-pow(1.0-factor,1.35)
	var next_focus:=target if target.distance_squared_to(focus)>36.0 else focus.lerp(target,factor)
	if not locker_view and is_instance_valid(park) and target.distance_squared_to(next_focus)>0.0225:
		var lag_distance:=target.distance_to(next_focus)
		var clear:=park.camera_distance(target,next_focus,true)
		if clear<lag_distance:
			next_focus=target.lerp(next_focus,clear/lag_distance)
	focus=next_focus
	rendered_yaw=lerp_angle(rendered_yaw,desired_yaw,turn)
	rendered_pitch=lerpf(rendered_pitch,desired_pitch,turn)
	rendered_zoom=lerpf(rendered_zoom,desired_zoom,factor)
	camera.fov=lerpf(camera.fov,desired_fov,factor)
	var ray:=Vector3(sin(rendered_yaw)*cos(rendered_pitch),sin(rendered_pitch),cos(rendered_yaw)*cos(rendered_pitch))*rendered_zoom
	var eye:=focus+ray
	if not locker_view:
		eye.y=maxf(0.23,eye.y)
		ray=eye-focus
		if is_instance_valid(park):
			var allowed:=park.camera_distance(focus,eye,true)
			var desired_offset:=0.0
			# Below a comfortable near distance, use a short clear shoulder
			# view rather than burying the eye in the athlete or piercing the
			# wall. A hysteresis band avoids swapping at the doorway edge.
			if allowed<(0.39 if absf(wall_offset)>0.035 else 0.24):
				desired_offset=escape_angle(ray)
			wall_offset=lerpf(wall_offset,desired_offset,turn)
			if absf(wall_offset)<0.001: wall_offset=0.0
			if wall_offset!=0.0:
				ray=ray.rotated(Vector3.UP,wall_offset)
				var shoulder_blend:=smoothstep(0.0,0.7,absf(wall_offset))
				ray=ray.limit_length(lerpf(ray.length(),1.15,shoulder_blend))
				allowed=park.camera_distance(focus,focus+ray,true)
			if camera_clearance<0.0 or switched or allowed<camera_clearance:
				camera_clearance=allowed
			else:
				# Snap inward before a wall; ease out after a doorway.
				camera_clearance=lerpf(camera_clearance,allowed,1.0-pow(1.0-minf(factor,0.999),0.70))
			if ray.length_squared()>0.000001:
				eye=focus+ray.normalized()*minf(ray.length(),camera_clearance)
	else:
		camera_clearance=-1.0
		wall_offset=0.0
	actual_orbit_yaw=wrapf(rendered_yaw+wall_offset,-PI,PI)
	camera.position=eye
	if eye.distance_squared_to(focus)>0.000001:
		camera.look_at(focus,Vector3.UP)
	# A damped optical roll, not a displacement that could push the near
	# plane through a wall. Disabled means no roll even during an impulse.
	if shake_enabled and not locker_view and impact_time>=0.0:
		var age:=camera_time-impact_time
		if age>=0.42:
			impact_strength=0.0
			impact_time=-1.0
		else:
			camera.rotate_object_local(Vector3.BACK,0.010*impact_strength*sin(age*45.0)*exp(-age*12.0))

func _unhandled_input(event: InputEvent) -> void:
	if combat_camera_active or camera_input_blocked:
		return
	if event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_RIGHT)!=0:
		orbit_motion(event.screen_relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:
			zoom=maxf(0.55 if locker_view else 2.5,zoom-(0.10 if locker_view else 0.35))
		elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
			zoom=minf(3.8 if locker_view else 7.0,zoom+(0.10 if locker_view else 0.35))
