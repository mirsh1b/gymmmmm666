extends RefCounted
# Presentation-only fictional ground sequences. All 30 use the same five
# collision windows, action duration, resource cost and damage cap.
# The arm sequence is shared by animation, aiming and swept contacts.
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

static func clean(id: int) -> int:
	return posmod(id,COUNT)

static func family(id: int) -> Array:
	return FAMILIES[floori(float(clean(id))/5.0)]

static func arm(id: int,index: int) -> int:
	return int(PATTERNS[clean(id)%5][clampi(index,0,4)])

static func title(id: int) -> String:
	return str(NAMES[clean(id)])

static func choose(attacks: int,hits: int,downs: int,serial: int) -> int:
	# Stable for the action lifetime; no random calls or per-frame selection.
	# 17 is coprime to 30, so an unchanged fight state cycles every variant.
	return posmod(attacks*7+hits*11+downs*13+serial*17,COUNT)
