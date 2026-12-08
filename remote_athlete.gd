extends Node3D
const Athlete = preload("res://athlete.gd")
var actor: Athlete
var tag: Label3D
var snapshot: Array = []
var last_style := -1
const Cosmetics = preload("res://cosmetic_catalog.gd")
var current_outfit: Array = [0,0,0,0]
var npc := false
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

func set_outfit(value: Variant) -> void:
	var clean := Cosmetics.clean(value)
	if clean != current_outfit and is_instance_valid(actor):
		current_outfit = clean
		actor.anatomical_model.set_outfit(clean)

func set_snapshot(value: Array, id: String) -> void:
	if snapshot.is_empty():
		position = Vector3(float(value[0]), float(value[1]), float(value[2]))
		actor.rotation.y = float(value[3])
	snapshot = value
	if npc:
		return
	tag.text = ("Хозяин" if id == "host" else "Друг") + ("  ·  %d повт." % int(value[17]) if int(value[4]) == 1 and int(value[17]) > 0 else "")

func set_motion(value: Dictionary) -> void:
	var prior_phase: Variant = motion.get("walk_phase",null)
	motion=value
	if not is_instance_valid(actor):
		return
	if value.has("walk_phase"):
		var phase := float(value.walk_phase)
		if prior_phase==null or not is_equal_approx(float(prior_phase),phase):
			actor.synchronize_gait_phase(phase,not visual_ready)
	if value.has("idle_clock"):
		actor.idle_clock=float(value.idle_clock)

func _process(dt: float) -> void:
	if snapshot.size() != 19:
		return
	var k := 1.0 - exp(-dt * 14.0)
	var desired := Vector3(float(snapshot[0]), float(snapshot[1]), float(snapshot[2]))
	if npc and local_npc:
		position = desired
		actor.rotation.y = float(snapshot[3])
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
		visual_mount = lerpf(visual_mount,blend_value,factor)
		visual_speed = lerpf(visual_speed,speed_value,1.0 if local_npc or not visual_ready else 1.0-exp(-dt*16.0))
		visual_air = airborne if airborne<0.0 or visual_air<0.0 or changed else lerpf(visual_air,airborne,factor)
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
		if airborne >= 0.0:
			actor.airborne_pose(airborne, muscles,ex==8)
		else:
			var pose_ex := 0 if ex in [7,8,9] else ex
			var h := height_value * 0.4 if ex in [7,8] else (0.0 if ex == 9 else height_value)
			actor.pose(pose_ex, h, float(snapshot[7]), float(snapshot[8]), float(snapshot[9]), muscles, int(snapshot[10]), bool(int(snapshot[11])), blend_value, dt)
	else:
		actor.walk(dt, speed_value, muscles)
		if npc:
			apply_social_pose(dt,muscles)

var social_state: Dictionary = {}
var social_prop: MeshInstance3D
var social_pose_blend := 0.0

func set_social(data: Dictionary) -> void:
	social_state=data
	visible=not bool(data.get("away",false))
	if is_instance_valid(social_prop) and (not visible or str(data.get("phase",""))!="social"):
		social_prop.hide()

func set_npc_snapshot(value: Array, athlete_name: String, specialty: String, direct: bool = false, refresh_metadata: bool = true) -> void:
	npc=true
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
		title=athlete_name+"\n"+str(social_state.get("speech","")).substr(0,64)
	if tag.text != title:
		tag.text = title
	if tag.font_size != 34:
		tag.font_size = 34
	var label_y := 2.95 if int(value[4])==1 and int(value[5]) in [0,2,3,4,7,8,9] else 2.1
	tag.position.y = 1.55 if kind=="sit" and str(social_state.get("phase",""))=="social" else label_y

func apply_social_pose(dt: float,muscles: Array) -> void:
	var kind: String=str(social_state.get("social_kind",""))
	var active: bool=str(social_state.get("phase",""))=="social" and kind in ["warmup","water","phone","sit","chat","watch","invite"]
	social_pose_blend=move_toward(social_pose_blend,1.0 if active else 0.0,dt*4.0)
	if not active:
		if is_instance_valid(social_prop):
			social_prop.hide()
		return
	var target: Dictionary=actor.standing_targets()
	var elapsed: float=float(social_state.get("social_time",0.0))
	var wave: float=sin(elapsed*3.0)
	match kind:
		"warmup":
			target.hands=[Vector3(-0.49,1.28+0.28*wave,-0.05),Vector3(0.49,1.28+0.28*wave,-0.05)]
		"phone":
			target.hands=[Vector3(-0.15,1.20,-0.35),Vector3(0.10,1.18,-0.35)]
			target.head=Vector3(0,1.64,-0.10)
		"water":
			target.hands[1]=Vector3(0.13,lerpf(1.0,1.62,smoothstep(0.0,0.7,elapsed)*(1.0-smoothstep(2.6,3.8,elapsed))),-0.18)
		"sit":
			target.hip=Vector3(0,0.49,0)
			target.shoulder=Vector3(0,0.965,0)
			target.head=Vector3(0,1.24,0)
			target.knees=[Vector3(-0.13,0.48,-0.41),Vector3(0.13,0.48,-0.41)]
			target.ankles=[Vector3(-0.13,0.08,-0.44),Vector3(0.13,0.08,-0.44)]
			target.hands=[Vector3(-0.18,0.53,-0.29),Vector3(0.18,0.53,-0.29)]
		"chat","invite":
			target.hands[1]=Vector3(0.34,1.08+0.09*wave,-0.27)
		"watch":
			target.hands=[Vector3(-0.13,1.14,-0.18),Vector3(0.13,1.12,-0.18)]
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
	var pose: Dictionary=actor.blend_targets(actor.last_pose,target,social_pose_blend)
	actor.draw_targets(pose,muscles,-1,0,0.0)
	if not is_instance_valid(social_prop):
		social_prop=MeshInstance3D.new()
		actor.add_child(social_prop)
		social_prop.mesh=BoxMesh.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_color=Color("#34404b")
		social_prop.material_override=mat
	social_prop.visible=kind in ["phone","water"]
	if social_prop.visible:
		social_prop.position=Vector3(pose.hands[1])
		social_prop.scale=Vector3(0.07,0.14,0.025) if kind=="phone" else Vector3(0.07,0.19,0.07)
