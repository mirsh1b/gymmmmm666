extends Node3D
const Athlete = preload("res://athlete.gd")
var actor: Athlete
var tag: Label3D
var speech_tag: Label3D
var speech_distance := true
var snapshot: Array = []
var last_style := -1
const Cosmetics = preload("res://cosmetic_catalog.gd")
var current_outfit: Array = [0,0,0,0]
var npc := false
var npc_strength_ratio: float=1.65
var local_npc := false
var visual_height := 0.0
var visual_mount := 0.0
var visual_air := -1.0
var visual_speed := 0.0
var visual_ex := -1
var visual_mounted := false
var visual_ready := false
var motion: Dictionary = {}
var pose_interval := 0.0
var pose_elapsed := 0.0
var last_bench_weight := -1.0
var remote_sample_ms := -1
var remote_blend_elapsed := 0.0
var remote_blend_duration := 0.085
var remote_blend_from := Vector3.ZERO
var remote_blend_yaw := 0.0
var remote_blend_active := false
const NPC_SAMPLE_INTERVAL := 0.35
const PLAYER_SAMPLE_INTERVAL := 0.085

func _ready() -> void:
	actor = Athlete.new()
	add_child(actor)
	tag = Label3D.new()
	tag.font_size = 32
	tag.pixel_size = 0.004
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.modulate = Color("#ffffff")
	tag.outline_size = 7
	tag.position = Vector3(0, 2.95, 0)
	add_child(tag)
	speech_tag=Label3D.new()
	speech_tag.font_size=35
	speech_tag.pixel_size=0.0045
	speech_tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	speech_tag.outline_size=10
	speech_tag.modulate=Color("#fff4d2")
	speech_tag.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	speech_tag.width=430.0
	speech_tag.position=Vector3(0,2.7,0)
	add_child(speech_tag)
	speech_tag.hide()

func set_outfit(value: Variant) -> void:
	var clean := Cosmetics.clean(value)
	if clean != current_outfit and is_instance_valid(actor):
		current_outfit = clean
		actor.anatomical_model.set_outfit(clean)

func set_snapshot(value: Array, id: String) -> void:
	if value.size()!=19:
		return
	var target:=Vector3(float(value[0]),float(value[1]),float(value[2]))
	var yaw:=float(value[3])
	if snapshot.is_empty():
		position=target
		actor.rotation.y=yaw
		remote_sample_ms=Time.get_ticks_msec()
		remote_blend_duration=NPC_SAMPLE_INTERVAL if npc else PLAYER_SAMPLE_INTERVAL
		remote_blend_active=false
	elif not (npc and local_npc) and value!=snapshot:
		var now:=Time.get_ticks_msec()
		# NPC full checkpoints now arrive every 350ms rather than 170ms.
		# Match the interpolation horizon to the actual network cadence.
		var nominal: float=NPC_SAMPLE_INTERVAL if npc else PLAYER_SAMPLE_INTERVAL
		var interval:=nominal if remote_sample_ms<0 else clampf(float(now-remote_sample_ms)*0.001,nominal*0.6,nominal*1.6)
		remote_blend_duration=lerpf(remote_blend_duration,interval,0.35)
		remote_sample_ms=now
		remote_blend_from=position
		remote_blend_yaw=actor.rotation.y
		remote_blend_elapsed=0.0
		# Mounting, falling and real teleports use the original pose path;
		# locomotion samples are interpolated without speculative extrapolation.
		remote_blend_active=int(value[4])==0 and int(snapshot[4])==0 and int(value[11])==0 and int(snapshot[11])==0 and position.distance_to(target)<=3.0
	elif npc and local_npc:
		remote_sample_ms=-1
		remote_blend_active=false
	snapshot = value
	if npc:
		return
	tag.text = ("Хозяин" if id == "host" else "Друг") + ("  ·  %d повт." % int(value[17]) if int(value[4]) == 1 and int(value[17]) > 0 else "")

func set_motion(value: Dictionary) -> void:
	var prior_phase: Variant = motion.get("walk_phase",null)
	var prior_idle: Variant=motion.get("idle_clock",null)
	motion=value
	if not is_instance_valid(actor):
		return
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

static func settle_channel(current: float, goal: float, factor: float, epsilon: float=0.001) -> float:
	var next:=lerpf(current,goal,factor)
	return goal if absf(next-goal)<=epsilon else next

func _process(dt: float) -> void:
	if snapshot.size() != 19:
		return
	var k := 1.0 - exp(-dt * 14.0)
	var desired := Vector3(float(snapshot[0]), float(snapshot[1]), float(snapshot[2]))
	if npc and local_npc:
		position = desired
		actor.rotation.y = float(snapshot[3])
	elif remote_blend_active:
		remote_blend_elapsed+=dt
		var weight:=clampf(remote_blend_elapsed/maxf(0.01,remote_blend_duration),0.0,1.0)
		position=remote_blend_from.lerp(desired,weight)
		actor.rotation.y=lerp_angle(remote_blend_yaw,float(snapshot[3]),weight)
	else:
		position = desired if position.distance_to(desired) > 3.0 else position.lerp(desired, k)
		actor.rotation.y = lerp_angle(actor.rotation.y, float(snapshot[3]), k)
	var muscles: Array = snapshot[13]
	var style := int(snapshot[14])
	if style != last_style:
		last_style = style
		actor.anatomical_model.set_hairstyle(style)
	var ex := int(snapshot[5])
	var mounted := int(snapshot[4]) == 1
	var height_value := float(snapshot[6])
	var blend_value := float(snapshot[12])
	var airborne := float(snapshot[15])
	var speed_value := float(snapshot[16])
	if npc or not snapshot.is_empty():
		# Smooth continuous pose channels between network samples. Reset only
		# on real exercise/mount transitions; never interpolate the -1 sentinel.
		var changed := not visual_ready or ex != visual_ex or mounted != visual_mounted
		var factor := 1.0 if local_npc or changed else 1.0-exp(-dt*18.0)
		visual_height = lerpf(visual_height,height_value,factor)
		# Exact mount endpoints prevent a permanent near-mounted state.
		visual_mount = settle_channel(visual_mount,blend_value,factor)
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
	pose_elapsed+=dt
	if pose_interval>0.0 and pose_elapsed<pose_interval:
		return
	dt=pose_elapsed
	pose_elapsed=0.0
	if not npc and float(motion.get("fall",-1.0))>=0.0:
		actor.physical_fall_pose(float(motion.fall),muscles,dt)
		return
	if not npc and float(motion.get("slip",-1.0))>=0.0:
		actor.slip_pose(float(motion.slip),muscles)
		return
	if npc and not mounted and int(snapshot[11])==1 and airborne>=0.0:
		actor.physical_fall_pose(airborne,muscles,dt)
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

var social_state: Dictionary = {}
var social_prop: MeshInstance3D
var social_pose_blend := 0.0
var social_key := ""
var social_clock := 0.0
var social_gesture_clock:=0.0
var social_speech_blend:=0.0
var social_source: Dictionary = {}
var social_visual_kind := ""
var social_prop_kind := ""
var npc_identity := 0


func set_social(data: Dictionary,show_actor: bool=true) -> void:
	var key:=str(data.get("phase",""))+":"+str(data.get("social_kind",""))
	var time:=float(data.get("social_time",0.0))
	if key!=social_key or absf(time-social_clock)>0.40:
		social_clock=time
	elif local_npc:
		social_clock=time
	else:
		social_clock=lerpf(social_clock,time,0.24)
	social_key=key
	social_state=data
	var next_visible: bool=show_actor and not bool(data.get("away",false))
	if visible!=next_visible:
		visible=next_visible
	if is_instance_valid(speech_tag):
		var line:=str(data.get("speech","")).left(180) if float(data.get("speech_left",0.0))>0.0 else ""
		if speech_tag.text!=line:
			speech_tag.text=line
		var show_speech: bool=speech_distance and not line.is_empty()
		if speech_tag.visible!=show_speech:
			speech_tag.visible=show_speech
		var phase:=str(data.get("phase",""))
		var speech_y: float=3.45 if phase in ["mount","train","failed"] else (2.05 if str(data.get("social_kind",""))=="sit" else 2.67)
		if speech_tag.position.y!=speech_y:
			speech_tag.position.y=speech_y
	if is_instance_valid(social_prop) and (not visible or str(data.get("phase",""))!="social"):
		social_prop.hide()

func set_npc_snapshot(value: Array, athlete_name: String, specialty: String, direct: bool = false, refresh_metadata: bool = true, strength_ratio: float = 1.65) -> void:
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
	set_snapshot(value,"npc")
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
	if tag.font_size != 34:
		tag.font_size = 34
	var label_y := 2.95 if int(value[4])==1 and int(value[5]) in [0,2,3,4,7,8,9] else 2.1*actor.stature_scale
	tag.position.y = 1.55*actor.stature_scale if kind=="sit" and str(social_state.get("phase",""))=="social" else label_y

# One rig draw per frame; a real pose is blended in and the normal walk
# controller handles the exit. Animation clocks interpolate between packets.
const SocialMocap=preload("res://social_mocap.gd")

func apply_social_pose(dt: float,muscles: Array,speed: float=0.0) -> bool:
	var kind:=str(social_state.get("social_kind",""))
	var phase:=str(social_state.get("phase",""))
	var speaking:=float(social_state.get("speech_left",0.0))>0.0
	if phase in ["rest","walk","social_walk"] and speaking:
		kind="greet"
	var active:=speed<0.18 and ((phase=="social" and kind in ["warmup","stretch","water","phone","sit","chat","chat_wait","player_chat","watch","invite","shadowbox","coach","spectate","arena_watch","lookaround","breathe","stroll","patrol","argument"]) or (phase in ["rest","walk","social_walk"] and speaking))
	if not active:
		if is_instance_valid(social_prop):
			social_prop.hide()
		social_visual_kind=""
		social_pose_blend=0.0
		social_gesture_clock=0.0
		social_speech_blend=0.0
		return false
	if social_visual_kind!=kind or actor.motion_mode!=-9:
		social_source=actor.last_pose.duplicate(true)
		social_visual_kind=kind
		social_pose_blend=0.0
		social_gesture_clock=0.0
		social_speech_blend=0.0
	var speech_goal:=1.0 if speaking else 0.0
	social_speech_blend=lerpf(social_speech_blend,speech_goal,1.0-exp(-maxf(dt,0.0)*9.0))
	if speaking or social_speech_blend>0.01:
		social_gesture_clock+=maxf(dt,0.0)
	else:
		social_gesture_clock=0.0
	social_clock+=dt
	social_pose_blend=minf(1.0,social_pose_blend+dt/0.32)
	var elapsed:=social_clock
	var mood:=float(npc_identity)*1.71
	var wave:=sin(elapsed*2.7+mood)
	var breathing:=sin(elapsed*2.1+mood)*0.009
	var shift:=sin(elapsed*1.12+mood)*0.016
	var target: Dictionary=actor.standing_targets()
	target.hip+=Vector3(shift,breathing,0)
	target.shoulder+=Vector3(shift*0.65,breathing*1.2,-0.009)
	target.head+=Vector3(shift*0.30,breathing,0)
	target.hands[0]=Vector3(target.hands[0])+Vector3(shift*0.3,breathing,0)
	target.hands[1]=Vector3(target.hands[1])+Vector3(shift*0.3,breathing,0)
	target.twist=0.035*wave
	var head_turn:=0.035*wave
	match kind:
		"warmup","stretch":
			# Captured movement returns to this quiet recovery stance; do not
			# restart a procedural arm swing after the actual take finishes.
			target.head.x+=0.012*wave
		"phone":
			var thumb:=sin(elapsed*5.0)*0.012
			target.hands=[Vector3(-0.10,1.20,-0.28+thumb),Vector3(0.10,1.18,-0.31)]
			target.head=Vector3(shift,1.64,-0.10)
		"water":
			var drink:=smoothstep(0.15,0.9,elapsed)*(1.0-smoothstep(2.6,4.0,elapsed))
			target.hands[1]=Vector3(0.13,lerpf(1.0,1.56,drink),lerpf(-0.12,-0.23,drink))
			target.head.z+=0.025*drink
		"sit":
			var end:=maxf(0.9,float(social_state.get("social_duration",8.0)))
			var seated:=smoothstep(0.0,0.9,elapsed)*(1.0-smoothstep(end-0.9,end,elapsed))
			var chair: Dictionary=target.duplicate(true)
			chair.hip=Vector3(0,0.49,0)
			chair.shoulder=Vector3(shift*0.7,0.965+breathing,0)
			chair.head=Vector3(shift,1.24+breathing,-0.025)
			chair.knees=[Vector3(-0.13,0.48,-0.41),Vector3(0.13,0.48,-0.41)]
			chair.ankles=[Vector3(-0.13,0.08,-0.44),Vector3(0.13,0.08,-0.44)]
			chair.hands=[Vector3(-0.18,0.53,-0.29),Vector3(0.18,0.53,-0.29)]
			target=actor.blend_targets(target,chair,seated)
		"argument":
			target.shoulder.z-=0.025
			target.head.z-=0.020
			target.hands=[Vector3(-0.25,1.02,-0.10),Vector3(0.25,1.02,-0.10)]
		"chat","player_chat","invite","greet","coach":
			target.head.y+=0.010*wave*(1.0-social_speech_blend)
		"watch","spectate","arena_watch":
			target.hands=[Vector3(-0.15,1.08,-0.13),Vector3(0.15,1.06,-0.13)]
			head_turn=0.08*wave
			if int(social_state.get("arena_ring",-1))>=0 and float(social_state.get("arena_emote_left",0.0))>0.0:
				var t: float=2.2-float(social_state.arena_emote_left)
				match str(social_state.get("arena_emote","")):
					"clap":
						var spread:=0.045+0.12*absf(sin(t*11.0))
						target.hands=[Vector3(-spread,1.39,-0.33),Vector3(spread,1.39,-0.33)]
					"cheer":
						target.hands=[Vector3(-0.34,1.73+0.10*sin(t*8.0),-0.18),Vector3(0.34,1.75+0.09*cos(t*8.0),-0.18)]
					"raise":
						target.hands[1]=Vector3(0.34,1.83+0.07*sin(t*9.0),-0.10)
					"surprise":
						target.hands=[Vector3(-0.17,1.65,-0.17),Vector3(0.17,1.65,-0.17)]
					"tense":
						target.hands=[Vector3(-0.20,1.27,-0.31),Vector3(0.19,1.30,-0.30)]
		"shadowbox":
			var tempo:=fposmod(elapsed*(0.72+float(npc_identity%3)*0.07),1.0)
			var strike:=sin(PI*clampf((tempo-0.08)/0.70,0.0,1.0))
			var arm:=int(floor(elapsed*(0.72+float(npc_identity%3)*0.07)))%2
			var side:=1.0 if arm==1 else -1.0
			target.hip.y-=0.055
			target.shoulder.y-=0.045
			target.head.y-=0.05
			target.ankles=[Vector3(-0.16,0.085,-0.15),Vector3(0.16,0.085,0.12)]
			target.knees=[Vector3(-0.15,0.48,-0.16),Vector3(0.15,0.48,0.03)]
			target.hands=[Vector3(-0.16,1.45,-0.23),Vector3(0.16,1.45,-0.23)]
			target.hands[arm]=Vector3(side*0.11,1.44,-0.23-0.26*strike)
			target.twist=side*0.27*strike
		"breathe":
			var deep:=sin(elapsed*2.35)*0.012
			target.hip.y-=0.025
			target.shoulder+=Vector3(0,-0.02+deep,-0.085)
			target.head+=Vector3(0,-0.045,-0.09)
			target.hands=[Vector3(-0.18,0.91,-0.04),Vector3(0.18,0.91,-0.04)]
		"lookaround","stroll","patrol","chat_wait":
			head_turn=sin(elapsed*0.95+mood)*0.20
			target.head.x+=sin(elapsed*0.95+mood)*0.015
	var speech_clip:=SocialMocap.speech_clip(kind,npc_identity)
	var capture: Dictionary={}
	if not speech_clip.is_empty():
		capture=SocialMocap.apply(target,actor,speech_clip,social_gesture_clock,4.0,social_speech_blend)
	else:
		capture=SocialMocap.apply(target,actor,kind,elapsed,maxf(0.9,float(social_state.get("social_duration",6.0))))
	var weight:=smoothstep(0.0,1.0,social_pose_blend)
	var pose: Dictionary=actor.blend_targets(social_source,target,weight)
	pose.gait={"pelvis_yaw":0.0,"pelvis_roll":0.0,"foot_yaws":[0.0,0.0],"arm_poles":[Vector3(-0.4,-0.8,0.25),Vector3(0.4,-0.8,0.25)],"hand_axes":[Vector3.DOWN,Vector3.DOWN],"curl":0.95 if kind=="shadowbox" else (0.65 if kind in ["phone","water"] else 0.15),"head_yaw":head_turn*weight}
	if kind=="shadowbox":
		pose.gait.hand_axes=[Vector3(0,0.85,-0.52),Vector3(0,0.85,-0.52)]
	elif kind in ["phone","water"]:
		pose.gait.hand_axes=[Vector3(0,0.65,-0.76),Vector3(0,0.65,-0.76)]
	SocialMocap.apply_gait(pose.gait,capture,weight)
	actor.motion_mode=-9
	actor.draw_targets(pose,muscles,-1,0,0.0)
	actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
	if kind in ["phone","water"]:
		# The original dialing recording holds the phone in the left hand.
		var prop_side: int=0 if kind=="phone" else 1
		update_social_prop(kind,Vector3(pose.hands[prop_side]),Vector3(pose.head),Vector3(pose.gait.hand_axes[prop_side]))
	elif is_instance_valid(social_prop):
		social_prop.hide()
	return true

func update_social_prop(kind: String,hand: Vector3,head: Vector3,hand_axis: Vector3) -> void:
	if not is_instance_valid(social_prop):
		social_prop=MeshInstance3D.new()
		actor.add_child(social_prop)
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("#34404b")
		social_prop.material_override=mat
	if social_prop_kind!=kind:
		social_prop_kind=kind
		if kind=="phone":
			var mesh:=BoxMesh.new()
			mesh.size=Vector3(0.07,0.14,0.016)
			social_prop.mesh=mesh
		else:
			var mesh:=CylinderMesh.new()
			mesh.top_radius=0.027
			mesh.bottom_radius=0.035
			mesh.height=0.19
			mesh.radial_segments=10
			social_prop.mesh=mesh
	social_prop.position=hand
	if kind=="water":
		var mouth:=head+Vector3(0,-0.08,-0.08)
		var to_mouth:=mouth-hand
		var raised:=1.0-smoothstep(0.18,0.43,to_mouth.length())
		var axis:=Vector3.UP.lerp(to_mouth.normalized(),raised*0.85).normalized()
		if axis.length_squared()<0.001:
			axis=Vector3.UP
		social_prop.quaternion=Quaternion(Vector3.UP,axis)
	else:
		# Keep the screen turned toward the face while the recorded wrist
		# changes pitch. Project the palm axis onto the screen plane.
		var normal: Vector3=(head-hand).normalized()
		if normal.length_squared()<0.001:
			normal=Vector3.BACK
		var up: Vector3=hand_axis-normal*hand_axis.dot(normal)
		if up.length_squared()<0.001:
			up=Vector3.UP-normal*Vector3.UP.dot(normal)
		if up.length_squared()<0.001:
			up=Vector3.RIGHT
		up=up.normalized()
		if up.dot(Vector3.UP)<0.0:
			up=-up
		var right:=up.cross(normal).normalized()
		if right.length_squared()>0.001:
			social_prop.basis=Basis(right,normal.cross(right).normalized(),normal)
	social_prop.visible=true
