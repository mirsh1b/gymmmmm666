extends RefCounted
const Capture=preload("res://walk_capture_data.gd")
const NAMES=["Естественная","Расслабленная","Уверенная","Деловая","Спортивная","Осторожная","Асимметричная · левая","Асимметричная · правая"]
const DESCRIPTION=["Живая нейтральная походка, записанная с человека.","Свободные плечи, спокойный ритм.","Ровная осанка, выразительное движение рук.","Собранный, более частый шаг.","Чуть шире опора и свободнее руки.","Мягкие, короткие и осторожные движения.","Вариант асимметричной записи с отличающейся работой ног.","Вариант асимметричной записи с другой опорной ногой."]
# Two recorded cycles, blend, cadence, arm amplitude, flare, lean bias,
# step width, toe-out, clearance and rotation. Eight adapted variants.
const PROFILES=[
	[0,1,0.22,1.00,1.08,0.025,-0.015,0.000,0.085,1.35,1.00],
	[1,2,0.48,1.07,0.86,0.020,0.015,0.005,0.100,1.20,0.90],
	[2,0,0.25,1.03,1.22,0.035,-0.065,0.012,0.115,1.35,0.82],
	[1,2,0.60,0.91,1.13,0.020,-0.010,-0.008,0.065,1.45,0.95],
	[2,0,0.12,1.02,1.10,0.080,-0.025,0.031,0.140,1.40,1.08],
	[0,3,0.32,0.91,0.78,0.035,0.010,0.006,0.105,1.15,0.78],
	[0,4,0.65,0.96,1.02,0.032,0.000,0.010,0.095,1.25,0.92],
	[0,5,0.65,0.96,1.02,0.032,-0.015,0.010,0.095,1.25,0.92]]
static func clean(value: Variant) -> int:
	if not (value is int or value is float) or not is_finite(float(value)):
		return 0
	return clampi(int(value),0,NAMES.size()-1)

static func npc_style(identity: int) -> int:
	return posmod(identity*5+2,6)

# Healthy residents keep a stable personal style, adapted to their sport
# and temperament rather than assigning the same archetype to every NPC.
static func resident_style(identity: int,home: String,temperament: int) -> int:
	var choices: Array
	match home:
		"mobility_walk": choices=[4,3,4,0]
		"gym": choices=[2,4,2,1]
		"workout": choices=[0,1,4,3]
		"west_walk","east_walk": choices=[2,0,3,1]
		_: choices=[0,1,3,5]
	return int(choices[posmod(identity*7+temperament,choices.size())])

static func mix_array(a: Array,b: Array,w: float) -> Array:
	var result: Array=[]
	for i in range(a.size()):
		result.append(lerpf(float(a[i]),float(b[i]),w))
	return result

static func profile(style: int,identity: int=-1) -> Dictionary:
	var p: Array=PROFILES[clean(style)]
	var a: Dictionary=Capture.TRACKS[int(p[0])]
	var b: Dictionary=Capture.TRACKS[int(p[1])]
	# Stable roster ID, not randomness or frame time. Every one of the
	# thirty residents has a different combination on both network peers.
	var v: float=0.0 if identity<0 else float(posmod(identity,30))/29.0-0.5
	var w: float=clampf(float(p[2])+v*0.24,0.0,1.0)
	var body: Array=[]
	var arms: Array=[]
	for i in range(a.body.size()):
		body.append(mix_array(a.body[i],b.body[i],w))
		arms.append(mix_array(a.arms[i],b.arms[i],w))
	var feet: Array=[]
	var stance: float=0.0
	for i in range(2):
		var x: Dictionary=a.feet[i]
		var y: Dictionary=b.feet[i]
		var f: Dictionary={}
		for key in ["support","swing","lift"]:
			f[key]=mix_array(x[key],y[key],w)
		f.width=lerpf(float(x.width),float(y.width),w)
		stance+=lerpf(float(x.stance),float(y.stance),w)*0.5
		feet.append(f)
	return {"body":body,"arms":arms,"feet":feet,"stance":clampf(stance,0.55,0.65),
		"cadence":float(p[3])*(1.0+v*0.12),"arm_amp":float(p[4])*(1.0+v*0.19),
		"flare":float(p[5])+v*0.018,"lean":float(p[6])+v*0.028,"width":float(p[7])+v*0.016,
		"toe":float(p[8])+v*0.035,"lift":float(p[9])*(1.0+v*0.12),"rotation":float(p[10])*(1.0+v*0.13)}

# Periodic cubic interpolation, bounded between adjacent keys.
static func channel(rows: Array,phase: float,index: int) -> float:
	var x: float=fposmod(phase,1.0)*float(rows.size())
	var i: int=floori(x)
	var n: int=rows.size()
	var u: float=x-float(i)
	var a: float=float(rows[posmod(i-1,n)][index])
	var b: float=float(rows[i][index])
	var c: float=float(rows[(i+1)%n][index])
	var d: float=float(rows[(i+2)%n][index])
	var result: float=0.5*((2.0*b)+(-a+c)*u+(2.0*a-5.0*b+4.0*c-d)*u*u+(-a+3.0*b-3.0*c+d)*u*u*u)
	return clampf(result,minf(b,c),maxf(b,c))
