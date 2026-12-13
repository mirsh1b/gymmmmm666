extends Node
# Camera owns the existing Camera3D only during a private match. No global
# time scale changes, no effect on simulation, no camera roll.
const District = preload("res://district_map.gd")
const AUTO = 0
const ORBIT = 1
var yard: Node
var game: Node
var active := false
var mode := AUTO
var shake_enabled := true
var orbit_yaw := 0.0
var orbit_pitch := 0.21
var user_zoom := 0.0
var manual_left := 0.0
var side := 1.0
var camera_yaw := 0.0
var camera_pitch := 0.21
var camera_zoom := 4.8
var focus := Vector3.ZERO
var clock := 0.0
var shake := 0.0
var kick := Vector3.ZERO
var punch_zoom := 0.0
var last_fov := 49.0
var premium := OS.has_feature("pc_premium") or (not OS.has_feature("web") and DisplayServer.get_name()!="headless")
var impact_velocity := Vector3.ZERO
var cinematic_side := 0.0
var saved: Dictionary = {}

func setup(owner_game: Node) -> void:
	game = owner_game
	yard = game.yard

func begin(p: Vector3, e: Vector3) -> void:
	saved = {"mode":yard.camera_mode,"yaw":yard.yaw,"pitch":yard.pitch,"zoom":yard.zoom,"manual":yard.manual_until,"fov":yard.camera.fov,"rendered_yaw":yard.rendered_yaw,"rendered_pitch":yard.rendered_pitch,"rendered_zoom":yard.rendered_zoom}
	# The personal HUD already shows the matchup. Suppress floating signs
	# only in this camera, never on another viewport or for spectators.
	saved.guide_layer = yard.camera.cull_mask & District.GUIDE_LAYER
	yard.camera.cull_mask &= ~District.GUIDE_LAYER
	yard.combat_camera_active = true
	active = true
	mode = AUTO
	manual_left = 0.0
	user_zoom = 0.0
	clock = 0.0
	shake = 0.0
	kick = Vector3.ZERO
	punch_zoom = 0.0
	impact_velocity=Vector3.ZERO
	cinematic_side=0.0
	focus = (p+e)*0.5+Vector3.UP*0.94
	var line := (p-e).normalized()
	var back := atan2(line.x,line.z)
	# Choose the same side of the line for the entire bout.
	var a := back+0.96
	var b := back-0.96
	side = 1.0 if clearance(focus,a,0.20,5.0)>=clearance(focus,b,0.20,5.0) else -1.0
	camera_yaw = wrapf(back+side*0.96,-PI,PI)
	orbit_yaw = camera_yaw
	camera_pitch = 0.21
	orbit_pitch = camera_pitch
	camera_zoom = 4.8
	last_fov = 49.0
	update_view(p,e,Vector3.ZERO,false,0.0,1.0,true)

func end() -> void:
	if not active:
		return
	active = false
	yard.camera.cull_mask = (yard.camera.cull_mask & ~District.GUIDE_LAYER) | int(saved.guide_layer)
	yard.combat_camera_active = false
	yard.camera_mode = int(saved.mode)
	yard.yaw = float(saved.yaw)
	yard.pitch = float(saved.pitch)
	yard.zoom = float(saved.zoom)
	yard.manual_until = float(saved.manual)
	yard.rendered_yaw = float(saved.rendered_yaw)
	yard.rendered_pitch = float(saved.rendered_pitch)
	yard.rendered_zoom = float(saved.rendered_zoom)
	yard.camera.fov = float(saved.fov)
	shake = 0.0
	kick = Vector3.ZERO
	punch_zoom = 0.0

func cycle() -> String:
	mode = ORBIT if mode==AUTO else AUTO
	orbit_yaw = camera_yaw
	orbit_pitch = camera_pitch
	manual_left = 0.0
	return "Свободная" if mode==ORBIT else "Авто"

func reset() -> void:
	mode = AUTO
	manual_left = 0.0
	user_zoom = 0.0
	orbit_pitch = 0.21

func set_shake(value: bool) -> void:
	shake_enabled = value
	if not value:
		shake = 0.0
		kick = Vector3.ZERO
		punch_zoom = 0.0
		impact_velocity=Vector3.ZERO

func input_event(event: InputEvent) -> bool:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		if manual_left<=0.0 and mode==AUTO:
			orbit_yaw = camera_yaw
			orbit_pitch = camera_pitch
		orbit_yaw = wrapf(orbit_yaw-event.relative.x*0.006,-PI,PI)
		orbit_pitch = clampf(orbit_pitch+event.relative.y*0.0045,0.04,0.70)
		manual_left = 5.0
		return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP or event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
			user_zoom = clampf(user_zoom+(-0.30 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 0.30),-0.65,1.6)
			return true
	return false

func impact(strength: float, direction: Vector3, yours: bool) -> void:
	if not shake_enabled:
		return
	shake = maxf(shake,clampf(strength,0.0,1.0))
	kick = (kick+direction.normalized()*strength*(0.11 if yours else 0.15)).limit_length(0.20)
	punch_zoom = maxf(punch_zoom,strength*0.31)
	if premium:
		impact_velocity=(impact_velocity+direction.normalized()*strength*0.72).limit_length(1.0)

static func offset(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))

# Most scenery is batched visual meshes, not PhysicsBody3D. Use the existing
# padded obstacle rectangles and park boundary to keep the eye in clear space.
func clearance(point: Vector3, yaw: float, pitch: float, distance: float) -> float:
	var dir := offset(yaw,pitch)
	var usable := distance
	for i in range(1,17):
		var d := distance*float(i)/16.0
		if d<0.65:
			continue
		var at := point+dir*d
		var ground := Vector3(at.x,0,at.z)
		var bounded: Vector3 = yard.park.constrain(ground)
		if bounded.distance_to(ground)>0.03 or (at.y<2.8 and game.walk_blocked(ground)):
			usable = maxf(1.25,d-0.24)
			break
	return usable

func update_view(p: Vector3, e: Vector3, down: Vector3, knockout: bool, result_time: float, dt: float, snap: bool = false) -> void:
	if not active:
		return
	clock += dt
	manual_left = maxf(0.0,manual_left-dt)
	shake = move_toward(shake,0.0,dt*3.5)
	if premium:
		# Critically damped camera translation; no time dilation or view roll.
		impact_velocity+=(-kick*145.0-impact_velocity*24.0)*minf(dt,0.05)
		kick=(kick+impact_velocity*minf(dt,0.05)).limit_length(0.20)
	else:
		kick = kick.lerp(Vector3.ZERO,1.0-exp(-dt*12.0))
	punch_zoom = move_toward(punch_zoom,0.0,dt*1.4)
	var gap := p.distance_to(e)
	var ko_blend := smoothstep(0.12,1.18,result_time) if knockout else 0.0
	var wanted_focus := (p+e)*0.5+Vector3.UP*lerpf(0.96,0.76,ko_blend)
	if knockout:
		wanted_focus = wanted_focus.lerp(down+Vector3.UP*0.56,ko_blend*0.48)
	var line := p-e
	var back := atan2(line.x,line.z)
	var wanted_yaw := wrapf(back+side*0.96,-PI,PI)
	var wanted_pitch := lerpf(0.21,0.34,ko_blend)
	var wanted_zoom := clampf(3.75+gap*0.48+user_zoom,3.55,7.15)
	wanted_zoom = lerpf(wanted_zoom,maxf(3.5,wanted_zoom-0.52),ko_blend)
	var wanted_fov := lerpf(49.0,46.0,ko_blend)
	if premium:
		# A measured arc toward a fallen fighter, not a cut or teleport.
		cinematic_side=lerpf(cinematic_side,ko_blend*side*0.23,1.0-exp(-dt*3.0))
		wanted_yaw+=cinematic_side
		wanted_pitch+=ko_blend*0.07
		wanted_fov-=ko_blend*1.5
	var manual := mode==ORBIT or manual_left>0.0
	if manual:
		wanted_yaw = orbit_yaw
		wanted_pitch = orbit_pitch
	else:
		# Avoid clipping into a wall: bias upward and toward an adjacent
		# angle only when the preferred view is genuinely obstructed.
		var best := clearance(wanted_focus,wanted_yaw,wanted_pitch,wanted_zoom)
		if best<wanted_zoom*0.85:
			for delta in [-0.40,0.40,-0.78,0.78]:
				var alternative := wanted_yaw+float(delta)
				var free := clearance(wanted_focus,alternative,wanted_pitch,wanted_zoom)-absf(float(delta))*0.16
				if free>best+0.08:
					best = free
					wanted_yaw = alternative
			if best<wanted_zoom*0.75:
				wanted_pitch = maxf(wanted_pitch,0.40)
	var k := 1.0 if snap else 1.0-exp(-dt*7.5)
	focus = focus.lerp(wanted_focus,k)
	# A stable, damped yaw avoids sudden changes to camera-relative WASD.
	var turn := angle_difference(camera_yaw,wanted_yaw)
	camera_yaw = wrapf(camera_yaw+(turn if snap else clampf(turn*k,-dt*1.8,dt*1.8)),-PI,PI)
	camera_pitch = lerpf(camera_pitch,wanted_pitch,k)
	camera_zoom = lerpf(camera_zoom,wanted_zoom,k)
	var allowed := clearance(focus,camera_yaw,camera_pitch,camera_zoom)
	var distance := minf(camera_zoom,allowed)
	var final_fov := clampf(wanted_fov+maxf(0.0,camera_zoom-distance)*7.0,44.0,72.0)
	last_fov = lerpf(last_fov,final_fov,k)
	var dir := offset(camera_yaw,camera_pitch)
	var lateral := Vector3(cos(camera_yaw),0,-sin(camera_yaw))
	var jitter := (lateral*sin(clock*71.0)+Vector3.UP*cos(clock*53.0)*0.43)*shake*0.045 if shake_enabled else Vector3.ZERO
	var eye := focus+dir*maxf(1.20,distance-punch_zoom)+jitter+kick
	eye.y = maxf(0.30,eye.y)
	yard.camera.position = eye
	yard.camera.fov = last_fov
	yard.camera.look_at(focus+kick*0.30,Vector3.UP)
	yard.rendered_yaw = camera_yaw
	yard.rendered_pitch = camera_pitch
	yard.rendered_zoom = distance
	yard.target = focus
