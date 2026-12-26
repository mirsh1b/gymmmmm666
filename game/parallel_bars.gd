extends RefCounted
## Append-only parallel bars catalogue (station type 5).
## ID 5 (classic dips) stays at its original index for save and network parity.
## New exercises append at 34..36 so old saves and multiplayer IDs never shift.
const DIPS := 5
const L_SIT := 34
const KNEE_RAISE := 35
const RUSSIAN_DIP := 36
const FIRST := 34
const LAST := 36
const ALL := [DIPS, L_SIT, KNEE_RAISE, RUSSIAN_DIP]
const DIP_START := [DIPS, RUSSIAN_DIP]
const NAMES := [
	"Уголок на брусьях",
	"Подъём коленей на брусьях",
	"Русские отжимания на брусьях",
]
const SHORT_NAMES := {
	L_SIT: "Уголок",
	KNEE_RAISE: "Подъём коленей",
	RUSSIAN_DIP: "Русские отжимания",
}
const HINTS := [
	"Удерживай пробел, чтобы выйти в уголок на прямых руках. Shift — выровняй корпус и ноги.",
	"Пробел — подтяни колени к груди, удерживая прямые руки. Shift — гаси раскачку. Отпусти для плавного опускания.",
	"Из упора отпусти пробел: опустись и перекатись на предплечья. Пробел — рывок вперёд и дожим. Можно добавить пояс.",
]
const DIP_HINT := "Из верхнего упора отпусти пробел, плавно опустись вниз, затем пробел — дожим. Shift — стабилизируй корпус. Можно добавить пояс."
const RUSSIAN_MAX_WEIGHT := 40.0

static func is_parallel_bar(ex: int) -> bool:
	return ex >= FIRST and ex <= LAST

static func is_any_parallel_bar(ex: int) -> bool:
	return ex == DIPS or is_parallel_bar(ex)

static func is_dip_start(ex: int) -> bool:
	return ex in DIP_START

static func is_weighted(ex: int) -> bool:
	return ex == DIPS or ex == RUSSIAN_DIP

static func max_weight(ex: int) -> float:
	return RUSSIAN_MAX_WEIGHT if ex == RUSSIAN_DIP else 0.0

# Legacy mechanical effort: [back, chest, shoulders, elbow_flexors, triceps, core].
static func weights(ex: int) -> Array:
	match ex:
		L_SIT: return [0.15, 0.22, 0.64, 0.03, 0.58, 1.0]
		KNEE_RAISE: return [0.12, 0.14, 0.40, 0.04, 0.36, 1.0]
		RUSSIAN_DIP: return [0.10, 0.78, 0.68, 0.08, 1.0, 0.38]
		_: return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

static func demand(ex: int, mass: float, body: float) -> float:
	var base := 0.0
	match ex:
		L_SIT: base = 22.0
		KNEE_RAISE: base = 19.0
		RUSSIAN_DIP: base = 35.0
		_: return 0.0
	var extra := maxf(0.0, mass) if ex == RUSSIAN_DIP else 0.0
	return base * (1.0 + (body - 50.0) / 105.0 + extra / 50.0)

static func power_transfer(ex: int) -> float:
	match ex:
		KNEE_RAISE: return 0.12
		RUSSIAN_DIP: return 0.62
		_: return 0.0

static func descent_speed(ex: int) -> float:
	return 0.64 if ex == RUSSIAN_DIP else 0.72
