extends RefCounted
# Presentation-only fictional ground sequences. All 30 use the same five
# collision windows, action duration, resource cost and damage cap.
# Each family changes the mount while each pattern changes the hand path,
# elbow plane, chamber timing and recovery. Contact uses the same arm lookup.
const COUNT=30
const PATTERNS=[
	[1,0,1,0,1],
	[0,1,0,1,0],
	[1,1,0,1,0],
	[0,0,1,0,1],
	[1,0,0,1,0]
]
const NAMES=["Классика","Зеркало","Двойной ритм","Обратный ритм","Переменный ритм",
	"Низкая стойка","Низкое зеркало","Низкий двойной","Низкий обратный","Низкий переменный",
	"Широкая стойка","Широкое зеркало","Широкий двойной","Широкий обратный","Широкий переменный",
	"Смещение влево","Левое зеркало","Левый двойной","Левый обратный","Левый переменный",
	"Смещение вправо","Правое зеркало","Правый двойной","Правый обратный","Правый переменный",
	"Высокая стойка","Высокое зеркало","Высокий двойной","Высокий обратный","Высокий переменный"]
# Family channels: hip offset, shoulder offset, knee width delta,
# knee fore/aft delta, chamber arc delta, and entry / exit variation.
const FAMILIES=[
	[Vector3.ZERO,Vector3.ZERO,0.0,0.0,Vector3.ZERO,0.0,0.0],
	[Vector3(0,-0.055,0.035),Vector3(0,-0.065,-0.035),0.015,0.025,Vector3(-0.035,-0.08,-0.04),-0.025,-0.018],
	[Vector3(0,0.025,0.018),Vector3(0,0.015,0.015),0.075,-0.020,Vector3(0.055,0.025,0.03),0.012,0.018],
	[Vector3(-0.075,-0.02,0.02),Vector3(-0.09,-0.025,-0.015),0.025,0.0,Vector3(0.025,-0.025,0.065),-0.015,0.01],
	[Vector3(0.075,-0.02,0.02),Vector3(0.09,-0.025,-0.015),0.025,0.0,Vector3(0.025,-0.025,0.065),0.018,-0.01],
	[Vector3(0,0.045,-0.035),Vector3(0,0.055,0.035),-0.025,-0.018,Vector3(-0.015,0.06,0.045),0.024,0.023]
]
# Per-pattern offsets are mirrored by the striking side at runtime.
const SUPPORT_OFFSETS=[
	Vector3.ZERO,
	Vector3(0.020,-0.015,-0.025),
	Vector3(-0.015,0.018,0.025),
	Vector3(0.032,-0.020,0.015),
	Vector3(-0.025,0.010,-0.032)
]
const CHAMBER_OFFSETS=[
	Vector3.ZERO,
	Vector3(0.035,0.035,-0.025),
	Vector3(-0.025,-0.025,0.045),
	Vector3(0.020,0.065,-0.040),
	Vector3(-0.040,0.020,0.035)
]
const IMPACT_OFFSETS=[
	Vector3.ZERO,
	Vector3(0.030,-0.015,-0.025),
	Vector3(-0.025,0.012,0.035),
	Vector3(0.040,-0.020,0.015),
	Vector3(-0.035,0.018,-0.030)
]
const ELBOW_BIASES=[
	Vector3.ZERO,
	Vector3(0.075,-0.015,-0.025),
	Vector3(-0.055,0.025,0.060),
	Vector3(0.045,-0.045,0.035),
	Vector3(-0.070,0.020,-0.035)
]
const CHAMBER_LEADS=[0.085,0.078,0.092,0.080,0.088]
const RECOVERY_TIMES=[0.045,0.048,0.040,0.052,0.043]

static func clean(id: int) -> int:
	return posmod(id,COUNT)

static func pattern(id: int) -> int:
	return clean(id)%5

static func family(id: int) -> Array:
	return FAMILIES[floori(float(clean(id))/5.0)]

static func support_offset(id: int) -> Vector3:
	return SUPPORT_OFFSETS[pattern(id)]

static func chamber_offset(id: int) -> Vector3:
	return CHAMBER_OFFSETS[pattern(id)]+Vector3(family(id)[4])

static func impact_offset(id: int) -> Vector3:
	return IMPACT_OFFSETS[pattern(id)]

static func elbow_bias(id: int) -> Vector3:
	return ELBOW_BIASES[pattern(id)]

static func chamber_lead(id: int) -> float:
	return float(CHAMBER_LEADS[pattern(id)])

static func recovery_time(id: int) -> float:
	return float(RECOVERY_TIMES[pattern(id)])

static func arm(id: int,index: int) -> int:
	return int(PATTERNS[pattern(id)][clampi(index,0,4)])

static func title(id: int) -> String:
	return str(NAMES[clean(id)])

static func choose(attacks: int,hits: int,downs: int,serial: int) -> int:
	# Stable for the action lifetime; no random calls or per-frame selection.
	# 17 is coprime to 30, so an unchanged fight state cycles every variant.
	return posmod(attacks*7+hits*11+downs*13+serial*17,COUNT)
