extends RefCounted
# Visual physique channels independent of six legacy strength statistics.
# Order shared with athlete_skin.gdshader. No change to rig or body mass.
const Balance=preload("res://training_balance.gd")
const NAMES=["Грудь","Широчайшие","Трапеции","Пресс","Косые","Ягодичные","Квадрицепсы","Задняя поверхность бедра","Икры","Дельты Л","Дельты П","Бицепс Л","Бицепс П","Трицепс Л","Трицепс П","Предплечья"]
const TONE_NAMES=["Очень светлый","Светлый нейтральный","Светлый тёплый","Средний","Оливковый","Смуглый","Глубокий тёплый","Глубокий нейтральный"]
const TONES=[Vector3(1.24,1.48,1.62),Vector3(1.13,1.24,1.31),Vector3(1.13,1.13,1.02),Vector3.ONE,Vector3(0.86,0.94,0.77),Vector3(0.72,0.65,0.55),Vector3(0.48,0.40,0.33),Vector3(0.31,0.27,0.25)]
const SOURCE=[1,0,0,5,5,5,5,5,5,2,2,3,3,4,4,3]
static func zero6() -> Array:
	return [0.0,0.0,0.0,0.0,0.0,0.0]
static func numeric(v: Variant, fallback: float, lo: float, hi: float) -> float:
	return clampf(float(v),lo,hi) if (v is float or v is int) and is_finite(float(v)) else fallback
static func channels(g: Array) -> Array:
	var result: Array=[]
	for i in range(16):
		var value:=numeric(g[SOURCE[i]],0.0,0.0,Balance.MAX_GROWTH) if g.size()==6 else 0.0
		result.append(value*(0.62 if i in [5,6,7,8] else 1.0))
	return result
static func clean(raw: Variant,g: Array,identity: int=-1) -> Dictionary:
	var source: Dictionary=raw if raw is Dictionary else {}
	var base:=channels(g)
	var tone:=3 if identity<0 else posmod(identity*5+2,8)
	var fat:=14.0 if identity<0 else 11.0+float(posmod(identity*7,13))
	var saved: Variant=source.get("groups",[])
	if saved is Array and saved.size()==16:
		for i in range(16):
			base[i]=numeric(saved[i],float(base[i]),0.0,Balance.MAX_GROWTH)
	elif identity>=0:
		for i in [9,11,13]:
			base[i]=clampf(float(base[i])*(0.96 if identity%2==0 else 1.04),0.0,Balance.MAX_GROWTH)
			base[i+1]=clampf(float(base[i+1])*(1.04 if identity%2==0 else 0.96),0.0,Balance.MAX_GROWTH)
	return {"tone":int(numeric(source.get("tone",tone),tone,0,7)),"fat":numeric(source.get("fat",fat),fat,9,28),"groups":base}
# Surface definition is independent of total mass. Low fat, temporary pump or
# a trained chest alone cannot carve six rigid blocks into a novice abdomen.
static func core_definition(p: Dictionary) -> Vector2:
	var cover:=1.0-smoothstep(12.0,27.0,float(p.fat))
	return Vector2(smoothstep(0.20,0.93,float(p.groups[3])),smoothstep(0.18,0.90,float(p.groups[4])))*cover

static func growth_step(p: Dictionary,dose: Array,ex: int,grip: int,transitioned: bool,identity: int=-1) -> void:
	var groups: Array=p.groups
	var dominant:=1 if identity<0 or identity%3!=0 else -1
	for i in range(16):
		var d:=float(dose[SOURCE[i]])
		var scale:=1.0
		match i:
			0: scale=1.15 if ex in [1,5,6,14,15] else 0.72
			1: scale=1.15 if ex in [0,4,10,11,12,13,17,18,19,21] else 0.72
			2: scale=0.78 if ex in [0,9,17,18,19] else 0.40
			3: scale=0.24 if ex==Balance.SQUAT else (1.0 if ex in [3,4,10,11,12,13,14,15,16,20,21] else 0.64)
			4: scale=0.22 if ex==Balance.SQUAT else (1.0 if ex in [7,8,19,20,21] else 0.58)
			5: scale=1.20 if ex==Balance.SQUAT else 0.0
			6: scale=1.45 if ex==Balance.SQUAT else 0.0
			7: scale=0.90 if ex==Balance.SQUAT else 0.0
			8: scale=0.40 if ex==Balance.SQUAT else 0.0
			11,12: scale=1.12 if grip==2 and ex==0 else 1.0
			15: scale=1.12 if ex in [0,9,17,18,19,20,21] else 0.50
		if i in [9,10,11,12,13,14]:
			var side: int=-1 if i%2==1 else 1
			scale*=1.025 if side==dominant else 0.975
			if ex==19 and i in [11,12,13,14]:
				scale*=1.40 if side==1 else 0.48
		groups[i]=minf(Balance.MAX_GROWTH,float(groups[i])+Balance.muscle_gain(float(groups[i]),d*scale))
static func charge(pump: Array,w: Array,amount: float) -> void:
	for i in range(6):
		var a:=maxf(0.0,float(w[i])*amount)
		pump[i]=minf(1.0,float(pump[i])+a*(1.0-float(pump[i]))*0.16)
static func decay(pump: Array,dt: float) -> void:
	var factor: float=exp(-maxf(dt,0.0)/65.0)
	for i in range(6):
		pump[i]=float(pump[i])*factor
static func clean_pump(raw: Variant) -> Array:
	var result:=zero6()
	if raw is Array and raw.size()==6:
		for i in range(6):
			result[i]=numeric(raw[i],0,0,1)
	return result
static func packet(p: Dictionary,pump: Array,sweat: float) -> Array:
	return [int(p.tone),float(p.fat)]+p.groups.duplicate()+clean_pump(pump)+[clampf(sweat,0.0,1.0)]
static func unpack(raw: Variant,g: Array,identity: int=-1) -> Dictionary:
	if raw is Array and raw.size()==25:
		return clean({"tone":raw[0],"fat":raw[1],"groups":raw.slice(2,18)},g,identity)
	return clean({},g,identity)

# Describe primary and supporting loads from the existing exercise table.
static func training_focus(ex: int,grip: int=0) -> String:
	if ex==Balance.SQUAT:
		return "Основные: квадрицепсы, ягодицы, задняя поверхность бедра. Дополнительно: икры и кор."
	if ex==9:
		return "Основные: хват и выносливость хвата. Дополнительно: стабилизация плеч и спины."
	var weights: Array=Balance.exercise_weights(ex,grip,false)
	if ex in Balance.MUSCLE_UPS:
		var press: Array=Balance.exercise_weights(ex,grip,true)
		for i in range(6):
			weights[i]=maxf(float(weights[i]),float(press[i]))
	var names: Array=["Спина","Грудь","Плечи","Сгибатели рук","Трицепсы","Кор (пресс, косые)"]
	var main:=PackedStringArray()
	var support:=PackedStringArray()
	for i in range(6):
		if float(weights[i])>=0.48:
			main.append(names[i])
		elif float(weights[i])>=0.12:
			support.append(names[i])
	return "Основные: "+", ".join(main)+(". Дополнительно: "+", ".join(support) if not support.is_empty() else "")
