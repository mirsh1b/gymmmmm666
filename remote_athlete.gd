extends Node3D
const Athlete = preload("res://athlete.gd")
var actor: Athlete
var tag: Label3D
var snapshot: Array = []
var last_style := -1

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

func set_snapshot(value: Array, id: String) -> void:
	if snapshot.is_empty():
		position = Vector3(float(value[0]), float(value[1]), float(value[2]))
		actor.rotation.y = float(value[3])
	snapshot = value
	tag.text = ("Хозяин" if id == "host" else "Друг") + ("  ·  %d повт." % int(value[17]) if int(value[4]) == 1 and int(value[17]) > 0 else "")

func _process(dt: float) -> void:
	if snapshot.size() != 19:
		return
	var k := 1.0 - exp(-dt * 14.0)
	var desired := Vector3(float(snapshot[0]), float(snapshot[1]), float(snapshot[2]))
	position = desired if position.distance_to(desired) > 3.0 else position.lerp(desired, k)
	actor.rotation.y = lerp_angle(actor.rotation.y, float(snapshot[3]), k)
	var muscles: Array = snapshot[13]
	var style := int(snapshot[14])
	if style != last_style:
		last_style = style
		actor.anatomical_model.set_hairstyle(style)
	if int(snapshot[4]) == 1:
		var ex := int(snapshot[5])
		var airborne := float(snapshot[15])
		if airborne >= 0.0:
			actor.airborne_pose(airborne, muscles,ex==8)
		else:
			var pose_ex := 0 if ex >= 7 else ex
			var h := float(snapshot[6]) if ex < 7 else (float(snapshot[6]) * 0.4 if ex != 9 else 0.0)
			actor.pose(pose_ex, h, float(snapshot[7]), float(snapshot[8]), float(snapshot[9]), muscles, int(snapshot[10]), bool(int(snapshot[11])), float(snapshot[12]))
	else:
		actor.walk(dt, float(snapshot[16]), muscles)

func set_npc_snapshot(value: Array, athlete_name: String, specialty: String) -> void:
	set_snapshot(value,"npc")
	var activity := ""
	if int(value[4])==1:
		activity = " · %d повт." % int(value[17]) if int(value[17])>0 else (" · %.0f с" % float(value[18]) if float(value[18])>0.0 else " · подход")
	else:
		activity = " · отдых" if float(value[16])<0.1 else ""
	tag.text = athlete_name + "\n" + specialty + activity
	tag.font_size = 34
	tag.position.y = 2.95 if int(value[4])==1 and int(value[5]) in [0,2,3,4,7,8,9] else 2.1
