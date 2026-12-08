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
	motion=value
	if not is_instance_valid(actor):
		return
	if value.has("walk_phase"):
		var phase := float(value.walk_phase)
		actor.walk_phase=fposmod(actor.walk_phase+wrapf(phase-actor.walk_phase,-0.5,0.5)*0.45,1.0)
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
		actor.fall_pose(float(motion.fall),muscles)
		return
	if not npc and float(motion.get("slip",-1.0))>=0.0:
		actor.slip_pose(float(motion.slip),muscles)
		return
	if npc and not mounted and int(snapshot[11])==1 and airborne>=0.0:
		actor.fall_pose(airborne,muscles)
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

func set_npc_snapshot(value: Array, athlete_name: String, specialty: String, direct: bool = false) -> void:
	npc=true
	local_npc=direct
	var weight := float(value[9])
	if not is_equal_approx(last_bench_weight,weight):
		last_bench_weight=weight
		actor.set_bench_stack(null,weight)
	set_snapshot(value,"npc")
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
	if tag.text != title:
		tag.text = title
	if tag.font_size != 34:
		tag.font_size = 34
	var label_y := 2.95 if int(value[4])==1 and int(value[5]) in [0,2,3,4,7,8,9] else 2.1
	tag.position.y = label_y
