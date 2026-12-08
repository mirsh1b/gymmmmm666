extends RefCounted
# Variations of the existing CMU subject 09 trial 02 captured run.
# Visual only: no competitive speed bonuses for the selected style.
const NAMES=["Естественный","Спринтерский","Лёгкий","Силовой","Экономичный"]
const DESCRIPTIONS=["Сбалансированный бег с естественной работой рук.","Активный наклон и мощный мах рук.","Частый лёгкий шаг, компактная работа рук.","Устойчивая широкая опора и выраженная работа плеч.","Меньше лишних движений корпуса, спокойные руки."]
# cadence, lift, arm swing, elbow bias, lean bias, width, body motion, flare
const PROFILES=[
	[1.0,1.0,1.0,0.0,0.0,0.0,1.0,0.0],
	[0.95,1.05,1.13,0.04,0.045,-0.005,1.05,0.005],
	[0.91,0.92,0.87,0.06,-0.025,-0.006,0.88,-0.008],
	[1.03,0.94,1.06,-0.035,0.015,0.020,1.10,0.035],
	[1.01,0.91,0.83,-0.025,-0.018,0.006,0.86,0.0]]
static func clean(value: Variant) -> int:
	if not (value is int or value is float) or not is_finite(float(value)):
		return 0
	return clampi(int(value),0,NAMES.size()-1)

static func npc_style(identity: int) -> int:
	return posmod(identity*3+1,NAMES.size())

static func profile(style: int,identity: int=-1) -> Array:
	var result: Array=PROFILES[clean(style)].duplicate()
	if identity>=0:
		var v: float=float(posmod(identity,30))/29.0-0.5
		result[0]=float(result[0])*(1.0+v*0.055)
		result[1]=float(result[1])*(1.0+v*0.06)
		result[2]=float(result[2])*(1.0+v*0.15)
		result[3]=float(result[3])+v*0.055
		result[4]=float(result[4])+v*0.025
		result[5]=float(result[5])+v*0.012
		result[6]=float(result[6])*(1.0+v*0.09)
		result[7]=float(result[7])+v*0.015
	return result
