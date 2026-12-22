extends RefCounted
## View-only inputs. Actual local pump comes from earned load/decay, actual fatigue
## from the player, authoritative NPC profile or remote motion packet. Never
## reconstruct training state here and never send these derived values over LAN.
var fatigue := 0.0
var has_regional_sample := false
var previous_regional := false
var previous_upper := Vector4(-1, -1, -1, -1)
var previous_lower := Vector4(-1, -1, -1, -1)
var material_id: int = 0

static func channel(value: float) -> float:
	# Uniforms are perceptual. Full precision is retained in simulation/geometry.
	return roundf(clampf(value, 0.0, 1.0) * 255.0) / 255.0 if is_finite(value) else 0.0

func set_fatigue(value: float) -> bool:
	var next := channel(value)
	if fatigue == next:
		return false
	fatigue = next
	return true

func upload(mat: ShaderMaterial, local: Array, identity: int) -> void:
	if not is_instance_valid(mat) or local.size() != 6:
		return
	# Keep the six existing load channels: back, chest, shoulder, arm flexors,
	# arm extensors, legs/core. No anatomical group is inferred from appearance.
	var phase := fposmod(float(maxi(identity, 0) + 1) * 2.39996323, TAU)
	var upper := Vector4(channel(local[0]), channel(local[1]), channel(local[2]), phase)
	var lower := Vector4(channel(local[3]), channel(local[4]), channel(local[5]), fatigue)
	var changed_material := mat.get_instance_id() != material_id
	if changed_material or previous_regional != has_regional_sample:
		mat.set_shader_parameter("workout_regional", has_regional_sample)
		previous_regional = has_regional_sample
	if changed_material or upper != previous_upper:
		mat.set_shader_parameter("workout_upper", upper)
		previous_upper = upper
	if changed_material or lower != previous_lower:
		mat.set_shader_parameter("workout_lower", lower)
		previous_lower = lower
	material_id = mat.get_instance_id()
