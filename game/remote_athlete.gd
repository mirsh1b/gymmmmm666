extends "res://athlete_modules/remote_social_pose.gd"
## Snapshot interpolation and player/NPC presentation. Social poses run on the same actor.
var tag: Label3D
var snapshot: Array = []
var last_style := -1
const Cosmetics = preload("res://cosmetic_catalog.gd")
var current_outfit: Array = [0,0,0,0]
var npc := false
var player_id := ""
var npc_strength_ratio: float=1.65
var visual_height := 0.0
var visual_mount := 0.0
var visual_air := -1.0
var visual_speed := 0.0
var visual_ex := -1
var visual_mounted := false
var visual_ready := false
# Per-view observation only: the simulation still owns failure, bar load and score.
var bench_witness_station:=-1
var bench_witness_rep:=-1
var bench_witness_weight:=-1.
var bench_witness_height:=-1.
var bench_return_height:=-1.
var bench_return_start:=0.
var bench_return_time:=0.
var motion: Dictionary = {}
var pose_interval := 0.0
var pose_elapsed := 0.0
var last_bench_weight := -1.0
const MotionBuffer=preload("res://network_motion_buffer.gd")
var motion_buffer:=MotionBuffer.new()
var remote_stream_epoch: int=-1
var remote_was_direct:=false
var network_frozen:=false
# Weak node linkage is owned only by the view, never serialized or used by the AI.
const PairedEyes=preload("res://athlete_modules/paired_eye_focus.gd")
var eye_partner_ref:WeakRef
var eye_releasing:=false
func set_eye_partner(peer:Node)->void:
	var old:Object=eye_partner_ref.get_ref() if eye_partner_ref!=null else null
	if peer==old and (peer!=null or eye_partner_ref==null):return
	eye_partner_ref=weakref(peer) if is_instance_valid(peer) else null

func eye_model():
	if not is_instance_valid(actor) or not is_instance_valid(actor.anatomical_model) or not actor.anatomical_model.d7_ready():return null
	return actor.anatomical_model.cz_d7_visual

func step_pair_eyes(dt:float)->void:
	var own=eye_model()
	if own==null:return
	var peer=eye_partner_ref.get_ref() if eye_partner_ref!=null else null
	if peer==null and own.paired_eye_focus==null:return
	var target:=Vector3.INF
	if is_instance_valid(peer) and visible and peer.visible and not network_frozen and not peer.network_frozen and not visual_mounted and social_state.get("phase")=="social" and social_state.get("social_kind") in ["chat","chat_wait"] and float(social_state.get("speech_left",0.))<=0. and not peer.visual_mounted and peer.npc_identity==social_state.get("social_target",-1) and npc_identity==peer.social_state.get("social_target",-1):
		var other=peer.eye_model()
		if other!=null:
			if own.paired_eye_focus==null:own.paired_eye_focus=PairedEyes.new()
			if other.paired_eye_focus==null:other.paired_eye_focus=PairedEyes.new()
			if own.paired_eye_focus.calibrate(own) and other.paired_eye_focus.calibrate(other):
				target=other.paired_eye_focus.eye_world(other)
	if own.paired_eye_focus!=null:
		own.paired_eye_focus.advance(own,target,dt)
		eye_releasing=own.paired_eye_focus.offset!=Vector2.ZERO

const NPC_SAMPLE_INTERVAL := 0.35
const PLAYER_SAMPLE_INTERVAL := 0.085

func _ready() -> void:
	actor = Athlete.new()
	add_child(actor)
	tag = Label3D.new()
	tag.font_size = 24
	tag.pixel_size = 0.0020
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color("#ffffff")
	tag.outline_size = 3
	tag.position = Vector3(0, 2.95, 0)
	add_child(tag)
	speech_tag=Label3D.new()
	speech_tag.font_size=23
	speech_tag.pixel_size=0.0019
	speech_tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	speech_tag.outline_size=4
	speech_tag.modulate=Color("#fff4d2")
	speech_tag.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	speech_tag.width=290.0
	speech_tag.position=Vector3(0,2.7,0)
	add_child(speech_tag)
	speech_tag.hide()

func update_player_tag() -> void:
	if npc or not is_instance_valid(tag):
		return
	var profile: Variant=motion.get("profile",{})
	var display_name: String=""
	if profile is Dictionary:
		display_name=str(profile.get("nickname","")).strip_edges()
	if display_name.is_empty():
		display_name="Хозяин" if player_id=="host" else "Друг"
	var activity: String=""
	var active_set: bool=snapshot.size()==19 and (snapshot[4] is int or snapshot[4] is float) and int(snapshot[4])==1 and (snapshot[17] is int or snapshot[17] is float) and int(snapshot[17])>0
	if active_set:
		activity="  ·  %d повт."%int(snapshot[17])
	tag.text=display_name+activity

func set_outfit(value: Variant) -> void:
	var clean := Cosmetics.clean(value)
	if clean != current_outfit and is_instance_valid(actor):
		current_outfit = clean
		actor.anatomical_model.set_outfit(clean)

func freeze_network_motion() -> void:
	if network_frozen:
		return
	network_frozen=true
	local_npc=false
	motion_buffer.reset()
	if snapshot.size()==19:
		snapshot=snapshot.duplicate()
		snapshot[0]=position.x
		snapshot[1]=position.y
		snapshot[2]=position.z
		snapshot[3]=actor.rotation.y
		snapshot[16]=0.0

func set_snapshot(value: Array, id: String, sample_ms: int=-1, stream_epoch: int=-1, arrival_ms: int=-1) -> void:
	if value.size()!=19:
		return
	if npc:
		var incoming:=Vector3(float(value[0]),float(value[1]),float(value[2]))
		var site=preload("res://district_map.gd")
		if not site.contains_resident(incoming):
			if not snapshot.is_empty():return
			# First pose can come from an older authority. Keep the resident present
			# at its own entrance until a legal sample arrives; never move a player.
			var entry:Vector3=site.resident_spawn(npc_identity)
			value=value.duplicate()
			value[0]=entry.x;value[1]=entry.y;value[2]=entry.z
			value[4]=0;value[16]=0.0
	player_id=id
	var direct:=npc and local_npc
	if network_frozen or remote_stream_epoch!=stream_epoch or remote_was_direct!=direct:
		network_frozen=false
		motion_buffer.reset()
		remote_stream_epoch=stream_epoch
		remote_was_direct=direct
		bench_witness_station=-1;bench_return_height=-1.
	if snapshot.is_empty():
		position=Vector3(float(value[0]),float(value[1]),float(value[2]))
		actor.rotation.y=float(value[3])
	if not direct and (sample_ms>=0 or value!=snapshot or motion_buffer.samples.is_empty()):
		motion_buffer.push(value,sample_ms,arrival_ms if arrival_ms>=0 else Time.get_ticks_msec(),NPC_SAMPLE_INTERVAL if npc else PLAYER_SAMPLE_INTERVAL)
	snapshot = value
	if npc:
		return
	if is_instance_valid(actor) and actor.anatomical_model.skin_quality>=3:
		actor.anatomical_model.set_geometry_level(1)
	update_player_tag()

func set_motion(value: Dictionary) -> void:
	var prior_phase: Variant = motion.get("walk_phase",null)
	var prior_idle: Variant=motion.get("idle_clock",null)
	motion=value
	update_player_tag()
	if not is_instance_valid(actor):
		return
	if not npc:
		var profile: Variant=value.get("profile",{})
		if profile is Dictionary and profile.has("power"):
			actor.set_muscle_power(profile.power)
	if not npc and value.has("height_cm"):
		actor.set_height_cm(value.height_cm)
	if not npc and value.has("physique") and snapshot.size()==19:
		actor.anatomical_model.set_physique_packet(value.physique,snapshot[13])
	if value.has("walk_phase"):
		var phase := float(value.walk_phase)
		if prior_phase==null or not is_equal_approx(float(prior_phase),phase):
			actor.synchronize_gait_phase(phase,not visual_ready)
	if value.has("idle_clock") and (prior_idle==null or not is_equal_approx(float(prior_idle),float(value.idle_clock))):
		# The game feeds the cached packet repeatedly between new samples.
		# Do not reset the idle clock on every render/network polling tick.
		var target_idle: float=fposmod(float(value.idle_clock),60.0)
		if not visual_ready or prior_idle==null:
			actor.idle_clock=target_idle
		else:
			actor.idle_clock=fposmod(actor.idle_clock+clampf(wrapf(target_idle-actor.idle_clock,-30.0,30.0),-0.18,0.18)*0.4,60.0)
	if not npc and value.has("gait_fatigue"):
		actor.set_gait_fatigue(float(value.gait_fatigue))
	if not npc and value.has("walk_style"):
		actor.set_walk_style(Athlete.WalkStyle.clean(value.walk_style))
	if not npc and value.has("run_style"):
		actor.set_run_style(Athlete.RunStyle.clean(value.run_style))
	if not npc and value.has("gait_direction"):
		var direction_value: Variant=value.gait_direction
		if direction_value is Array and direction_value.size()>=2:
			actor.set_gait_direction(Vector2(float(direction_value[0]),float(direction_value[1])))
	# The host selects an entry path once per mount; remote players replay that
	# exact style instead of silently falling back to variant zero.
	if not npc and value.has("equipment_entry_style"):
		actor.equipment_entry_style=posmod(int(value.equipment_entry_style),4)
	if not npc and value.has("bench_entry_style"):
		actor.bench_entry_style=posmod(int(value.bench_entry_style),4)

# Only an interrupted approach ends between the entry mark and the actual
# station. Completed mounts originate at the station and retain the original
# release animation. Both local vectors and saved/network triples are valid.
static func mount_point(raw:Variant)->Vector3:
	if raw is Vector3:return raw if raw.is_finite() else Vector3.INF
	if not raw is Array or raw.size()!=3:return Vector3.INF
	for v in raw:
		if not (v is int or v is float) or not is_finite(float(v)):return Vector3.INF
	return Vector3(float(raw[0]),float(raw[1]),float(raw[2]))

static func interrupted_mount_cap(data:Dictionary,rendered:Vector3)->float:
	if data.get("phase","")!="exit" or not rendered.is_finite():return -1.
	var sid:Variant=data.get("station")
	if not (sid is int or sid is float) or not is_finite(float(sid)) or float(sid)!=floorf(float(sid)):return -1.
	if float(sid)<0. or float(sid)>=preload("res://station_layout.gd").CENTERS.size():return -1.
	var center:Vector3=preload("res://station_layout.gd").center(int(sid))
	var from:=mount_point(data.get("exit_from"))
	var gate:=mount_point(data.get("exit_to"))
	if not from.is_finite() or not gate.is_finite() or from.distance_squared_to(center)<.000001:return -1.
	var axis:=center-gate
	# All apparatus approaches use the surveyed entry in front of this station.
	if (gate-center).distance_squared_to(Vector3.BACK*1.25)>.0004:return -1.
	var reached:float=(from-gate).dot(axis)/axis.length_squared()
	if reached<-.00001 or reached>=1. or from.distance_squared_to(gate+axis*reached)>.0004:return -1.
	return clampf((rendered-gate).dot(axis)/axis.length_squared(),0.,maxf(0.,reached))

# Only an uninterrupted, witnessed press may supply an origin. A guest loading
# a failed set cannot infer a missed lift from the timer or the bar's current
# position. Form faults at the bottom, grip falls and remote players bypass it.
func failed_bench_height(h:float,ex:int,mounted:bool,dt:float)->float:
	var phase:String=str(social_state.get("phase","")) if npc and mounted and ex==6 else ""
	var raw:Variant=social_state.get("station",-1)
	var sid:int=int(raw) if (raw is int or raw is float) and is_finite(float(raw)) and float(raw)==floorf(float(raw)) else -1
	var kg:=float(snapshot[9]);var rep:=int(snapshot[17])
	var valid_station:bool=phase in ["train","failed"] and social_state.get("ex",-1)==6 and sid>=0 and preload("res://station_layout.gd").station_type(sid)==6 and preload("res://plate_load.gd").representable(kg)
	if phase=="train" and valid_station and actor.motion_mode==6 and actor.bar.visible and actor.plate_exercise==6 and is_equal_approx(actor.plate_signature,kg) and visual_mount>=.999 and not bool(social_state.get("down",true)) and int(snapshot[11])==0:
		bench_witness_station=sid;bench_witness_rep=rep;bench_witness_weight=kg;bench_witness_height=h
		bench_return_height=-1.;bench_return_time=0.
		return h
	if phase=="failed" and valid_station and bool(social_state.get("failed",false)) and int(snapshot[11])==1 and not bool(social_state.get("down",true)) and npc_strength_ratio<.97 and sid==bench_witness_station and rep==bench_witness_rep and is_equal_approx(kg,bench_witness_weight):
		var raw_clock:Variant=social_state.get("timer")
		if (raw_clock is float or raw_clock is int) and is_finite(float(raw_clock)) and float(raw_clock)>=0. and float(raw_clock)<=.8:
			var elapsed:=float(raw_clock)
			if bench_return_height<0. and bench_witness_height>.025 and elapsed<=.36:
				# This is the last seen bar height, never a manufactured upward push.
				bench_return_height=clampf(bench_witness_height,0.,1.)
				# Coarse remote pose LOD may draw the packet a frame later.
				# Keep its last actually drawn height while budgeting that
				# elapsed frame inside the existing failure window.
				bench_return_start=minf(.50,elapsed+dt) if not local_npc and dt>.05 else elapsed
				bench_return_time=bench_return_start
			elif bench_return_height>=0.:
				bench_return_time+=clampf(dt,0.,.20)
				if local_npc:bench_return_time=maxf(elapsed,bench_return_time)
			if bench_return_height>=0.:
				# Allow the upward effort to arrest, then lower to the real bottom
				# before the unchanged .80 s authority/occupancy transition.
				var stall:=minf(.09,(.72-bench_return_start)*.18)
				var descent:=smoothstep(bench_return_start+stall,.72,bench_return_time)
				return bench_return_height*(1.-descent)
	bench_witness_station=-1;bench_witness_height=-1.
	bench_return_height=-1.;bench_return_time=0.
	return h

static func settle_channel(current: float, goal: float, factor: float, epsilon: float=0.001) -> float:
	var next:=lerpf(current,goal,factor)
	return goal if absf(next-goal)<=epsilon else next

# Actual rendered displacement is the correct travel direction when the
# body is still turning toward a route corner or moving around traffic.
static func local_travel_direction(delta: Vector3,yaw: float) -> Vector2:
	var local: Vector3=Vector3(delta.x,0.0,delta.z).rotated(Vector3.UP,-yaw)
	return Vector2(local.x,local.z).normalized()

# Bound apparent text height using the actual projection (also works
# with orthographic cameras). Do not enlarge distant labels.
func fit_label(label: Label3D,camera: Camera3D,base_size: float,max_px: float) -> void:
	if not label.visible or camera.is_position_behind(label.global_position):
		return
	var point: Vector3=label.global_position
	var projected: Vector2=camera.unproject_position(point)
	var upper: Vector2=camera.unproject_position(point+camera.global_basis.y*0.1)
	var pixels_per_meter: float=projected.distance_to(upper)*10.0
	var desired: float=minf(base_size,max_px/maxf(1.0,pixels_per_meter*float(label.font_size)))
	# Limit total line width too: long names or speech must not blanket the view.
	var longest: int=1
	for line in label.text.split("\n"):
		longest=maxi(longest,line.length())
	var line_width: float=float(mini(longest,28) if label==speech_tag else longest)*float(label.font_size)*0.62
	var width_cap: float=240.0 if label==speech_tag else 190.0
	desired=minf(desired,width_cap/maxf(1.0,pixels_per_meter*line_width))
	if absf(label.pixel_size-desired)>0.00002:
		label.pixel_size=desired

# A freshly created resident must not expose the authored D7 rest pose.
# Call only after the actual snapshot, identity, outfit and LOD are ready.
# The clock is not advanced; an already mounted resident is initialized from
# its current mount blend, not from an invented approach animation.
func prime_npc_pose() -> void:
	if not npc or snapshot.size()!=19 or not actor.last_pose.is_empty():
		return
	visual_mount=clampf(float(snapshot[12]),0.0,1.0)
	_process(0.0)
	actor.anatomical_model.finish_pose_frame()
	actor.anatomical_model.finish_tissue_frame()

var stage_motion=preload("res://athlete_modules/posing_motion.gd").new()
var stage_costume:=false

func _process(dt: float) -> void:
	if tag.visible or speech_tag.visible:
		var camera: Camera3D=get_viewport().get_camera_3d()
		if is_instance_valid(camera):
			fit_label(tag,camera,0.0020,21.0)
			fit_label(speech_tag,camera,0.0019,20.0)
	if snapshot.size() != 19:
		return
	var prior_position: Vector3=position
	var k := 1.0 - exp(-dt * 14.0)
	var buffered_speed: float=float(snapshot[16])
	var desired := Vector3(float(snapshot[0]), float(snapshot[1]), float(snapshot[2]))
	if npc and local_npc:
		var phase:=str(social_state.get("phase",""))
		if visual_ready and phase in ["mount","exit"]:
			position=position.move_toward(desired,maxf(0.0,minf(dt,0.10))*8.0)
		else:
			position=desired
		actor.rotation.y = float(snapshot[3])
	else:
		var pose: Dictionary=motion_buffer.sample_pose(dt,Time.get_ticks_msec())
		if not pose.is_empty():
			desired=pose.p
			buffered_speed=float(pose.get("speed",buffered_speed))
		var yaw: float=float(pose.get("yaw",snapshot[3]))
		# Keep catch-up corrections bounded even after a long interruption.
		# A true respawn may need a longer correction; never snap on packet loss.
		position=position.move_toward(desired,maxf(0.0,minf(dt,0.10))*12.0)
		actor.rotation.y=lerp_angle(actor.rotation.y,yaw,k)
	if npc:
		# Network interpolation may extrapolate a good last sample at a gate.
		position=preload("res://district_map.gd").constrain_to_site(position)
	var muscles: Array = snapshot[13]
	var stage_pose:=npc and local_npc and str(social_state.get("phase",""))=="social" and str(social_state.get("social_kind",""))=="pose_stage"
	if stage_pose!=stage_costume:
		stage_costume=stage_pose
		actor.anatomical_model.set_posing_attire(stage_pose)
	var style := int(snapshot[14])
	if style != last_style:
		last_style = style
		actor.anatomical_model.set_hairstyle(style)
	var ex := int(snapshot[5])
	var mounted := int(snapshot[4]) == 1
	var height_value := float(snapshot[6])
	var blend_value := float(snapshot[12])
	var airborne := float(snapshot[15])
	var speed_value := buffered_speed
	if npc and visual_ready and not mounted and dt>0.0 and dt<=0.20:
		var phase: String=str(social_state.get("phase",""))
		var displacement: Vector3=position-prior_position
		var distance: float=Vector2(displacement.x,displacement.z).length()
		var plausible: bool=distance<=(maxf(0.0,buffered_speed)+1.2)*dt+0.08
		if phase in ["walk","social_walk"] and plausible:
			if distance>0.0001:
				actor.set_gait_direction(local_travel_direction(displacement,actor.rotation.y))
			# The authoritative actor already moved. Avoid walking in place
			# against a blocked route when the AI still requests speed.
			if local_npc:
				speed_value=clampf(distance/dt,0.0,Athlete.RUN_SPEED)
		elif phase not in ["walk","social_walk"]:
			actor.set_gait_direction(Vector2(0.0,-1.0))
	if npc or not snapshot.is_empty():
		# Smooth continuous pose channels between network samples. Reset only
		# on real exercise/mount transitions; never interpolate the -1 sentinel.
		var changed := not visual_ready or ex != visual_ex or mounted != visual_mounted
		var factor := 1.0 if local_npc or changed else 1.0-exp(-dt*18.0)
		visual_height = lerpf(visual_height,height_value,factor)
		# Mount/release is presentation state, so even authoritative local NPCs
		# ease it every rendered frame instead of jumping between AI snapshots.
		# Same exponential coefficient as the yaw smoothing above.
		var withdrawal:float=interrupted_mount_cap(social_state,position) if npc and mounted and social_state.get("phase","")=="exit" else -1.
		if withdrawal>=0.:
			blend_value=minf(blend_value,withdrawal)
			if not visual_ready or not visual_mounted or visual_ex!=ex:
				visual_mount=blend_value # first frame after a load/reconnect has no previous pose
			blend_value=minf(visual_mount,blend_value)
		visual_mount = settle_channel(visual_mount,blend_value,k)
		if withdrawal>=0.:visual_mount=minf(visual_mount,withdrawal)
		visual_speed = settle_channel(visual_speed,speed_value,1.0 if local_npc or not visual_ready else 1.0-exp(-dt*16.0))
		# Never smooth backwards through a new flight or through a sentinel.
		visual_air = airborne if airborne<0.0 or visual_air<0.0 or changed or airborne+0.15<visual_air else settle_channel(visual_air,airborne,factor)
		visual_ex=ex
		visual_mounted=mounted
		visual_ready=true
		height_value=visual_height
		blend_value=visual_mount
		airborne=visual_air
		speed_value=visual_speed
	# Presentation only; simulation and positions never pause.
	if npc and not local_npc and social_collision_fall>=0.0:
		social_collision_fall+=dt
	if npc and (eye_partner_ref!=null or eye_releasing):step_pair_eyes(dt)
	pose_elapsed+=dt
	if pose_interval>0.0 and pose_elapsed<pose_interval and (not npc or not actor.last_pose.is_empty()):
		return
	dt=pose_elapsed
	pose_elapsed=0.0
	# Use only the pose that this view actually draws (not skipped LOD frames).
	if npc:height_value=failed_bench_height(height_value,ex,mounted,dt)
	if not npc and float(motion.get("fall",-1.0))>=0.0:
		actor.physical_fall_pose(float(motion.fall),muscles,dt)
		return
	if not npc and float(motion.get("slip",-1.0))>=0.0:
		actor.slip_pose(float(motion.slip),muscles)
		return
	if not npc and float(motion.get("collision_fall",-1.0))>=0.0:
		var elapsed:=float(motion.collision_fall)
		var direction_data: Variant=motion.get("collision_direction",[0.0,0.0])
		var direction:=Vector3.ZERO
		if direction_data is Array and direction_data.size()>=2:
			direction=Vector3(float(direction_data[0]),0.0,float(direction_data[1])).normalized()
		if elapsed<1.20:
			actor.physical_fall_pose(minf(1.0,elapsed/0.75),muscles,dt,direction,bool(motion.get("collision_heavy",false)))
		else:
			actor.physical_getup_pose((elapsed-1.20)/0.70,muscles)
		return
	if npc and not mounted and social_collision_fall>=0.0:
		if social_collision_fall<1.20:
			actor.physical_fall_pose(minf(1.0,social_collision_fall/0.75),muscles,dt,social_collision_direction,social_collision_heavy)
		else:
			actor.physical_getup_pose((social_collision_fall-1.20)/0.70,muscles)
		return
	if npc and not mounted and int(snapshot[11])==1 and airborne>=0.0:
		actor.physical_fall_pose(airborne,muscles,dt)
		return
	if stage_pose and not mounted:
		if is_instance_valid(social_prop):social_prop.hide()
		var id:=posmod(floori(float(social_state.get("social_time",0.0))/5.0)+npc_identity,12)
		stage_motion.render(actor,id,dt,muscles,PI)
		return
	if mounted:
		if is_instance_valid(social_prop):
			social_prop.hide()
		if airborne >= 0.0:
			actor.airborne_pose(airborne, muscles,ex==8)
		else:
			var pose_ex := 0 if ex in [7,8,9] else ex
			var h := height_value * 0.4 if ex in [7,8] else (0.0 if ex == 9 else height_value)
			actor.pose(pose_ex, h, float(snapshot[7]), float(snapshot[8]), float(snapshot[9]), muscles, int(snapshot[10]), bool(int(snapshot[11])), blend_value, dt,ex,npc_strength_ratio if npc else float(motion.get("strength_ratio",1.65)))
	else:
		if not npc or not apply_social_pose(dt,muscles,speed_value):
			actor.walk(dt,speed_value,muscles)

func set_npc_snapshot(value: Array, athlete_name: String, specialty: String, direct: bool = false, refresh_metadata: bool = true, strength_ratio: float = 1.65, sample_ms: int=-1, stream_epoch: int=-1) -> void:
	if not npc:
		actor.anatomical_model.parallel_pose=preload("res://body_pose_solver.gd").enabled()
		actor.anatomical_model.parallel_tissue=OS.get_cmdline_user_args().has("--experimental-workers") and not OS.has_feature("web") and DisplayServer.get_name()!="headless" and OS.get_processor_count()>=4 and not OS.get_cmdline_user_args().has("--single-thread-tissue")
	npc=true
	npc_strength_ratio=Athlete.ExerciseMotion.clean_ratio(strength_ratio)
	local_npc=direct
	var weight := float(value[9])
	if not is_equal_approx(last_bench_weight,weight):
		last_bench_weight=weight
		actor.set_bench_stack(null,weight)
	set_snapshot(value,"npc",sample_ms,stream_epoch)
	if not refresh_metadata and not tag.text.is_empty():
		return
	var activity := ""
	if int(value[11])==1:
		activity = " · срыв" if int(value[4])==0 else " · отказ"
	elif int(value[4])==1:
		activity = " · %d повт." % int(value[17]) if int(value[17])>0 else (" · %.0f с" % float(value[18]) if float(value[18])>0.0 else " · подход")
		if float(value[9])>0.0:
			activity += " · %.1f кг" % float(value[9])
	else:
		activity = " · отдых" if float(value[16])<0.1 else ""
	var title := athlete_name + "\n" + specialty + activity
	var kind: String=str(social_state.get("social_kind",""))
	if not kind.is_empty() and str(social_state.get("phase","")) in ["social","social_walk"]:
		title=athlete_name+"\n"+preload("res://npc_social.gd").activity_label(kind)
	if int(social_state.get("arena_ring",-1))>=0:
		title=athlete_name+"\n"+("Идёт на арену" if str(social_state.get("phase"))=="social_walk" else "Болеет · ринг %d" % (int(social_state.arena_ring)+1))
	if float(social_state.get("speech_left",0.0))>0.0:
		title=athlete_name
	if tag.text != title:
		tag.text = title
	if tag.font_size != 24:
		tag.font_size = 24
	var label_y := 2.95 if int(value[4])==1 and int(value[5]) in [0,2,3,4,7,8,9] else 2.1*actor.stature_scale
	tag.position.y = 1.55*actor.stature_scale if kind=="sit" and str(social_state.get("phase",""))=="social" else label_y
