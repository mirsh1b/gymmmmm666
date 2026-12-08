extends SceneTree
const Athlete = preload("res://athlete.gd")

func _initialize() -> void:
	print("ATHLETE_PARSE_PROBE_OK: ", Athlete)
	quit(0)
