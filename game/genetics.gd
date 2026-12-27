extends RefCounted
# Height is set at career creation and only changed by the explicit in-game service. Not a trainable statistic.
const MIN_HEIGHT = 167
const MAX_HEIGHT = 195
const REFERENCE_HEIGHT = 178
# Stable resident slots. Thirty residents, 29 integer centimetres.
const NPC_HEIGHTS = [167,174,183,181,178,190,176,195,172,188,186,184,179,177,170,182,169,168,173,171,180,193,187,175,192,185,173,189,191,194]

static func valid(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)) and float(value)>=MIN_HEIGHT and float(value)<=MAX_HEIGHT

static func clean(value: Variant, fallback: int = REFERENCE_HEIGHT) -> int:
	return int(value) if valid(value) else clampi(fallback,MIN_HEIGHT,MAX_HEIGHT)

static func roll() -> int:
	return randi_range(MIN_HEIGHT,MAX_HEIGHT)

static func npc_height(slot: int) -> int:
	return NPC_HEIGHTS[slot] if slot>=0 and slot<NPC_HEIGHTS.size() else REFERENCE_HEIGHT

static func body_scale(value: Variant) -> float:
	return float(clean(value))/float(REFERENCE_HEIGHT)

# Taller frames have modestly greater shoulder breadth relative to height.
# This is skeletal breadth, not earned muscle mass. The reference stays intact.
static func frame_breadth(value: Variant) -> float:
	var cm: float=float(clean(value))
	return (cm-178.0)*(0.13/17.0 if cm>=178.0 else 0.045/11.0)
