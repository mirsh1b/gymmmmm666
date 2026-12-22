extends RefCounted
# Visual physique channels independent of six legacy strength statistics.
# Order shared with athlete_skin.gdshader. No change to rig or body mass.
const Balance=preload("res://training_balance.gd")
const NAMES=["Грудь","Широчайшие","Трапеции","Пресс","Косые","Ягодичные","Квадрицепсы","Задняя поверхность бедра","Икры","Дельты Л","Дельты П","Бицепс Л","Бицепс П","Трицепс Л","Трицепс П","Предплечья"]
# Eight player-facing development scores. Six legacy physics stats and the 16
# authored morphology slots are different units and are not extra trainable groups.
const REGION_KEYS=["chest","back","shoulders","abs","biceps","triceps","forearms","legs"]
const REGION_NAMES=["Грудь","Спина","Плечи","Пресс","Бицепс","Трицепс","Предплечья","Ноги"]
const REGION_CHANNELS=[[0],[1,2],[9,10],[3,4],[11,12],[13,14],[15],[5,6,7,8]]
# The arithmetic mean is the region score. Existing body proportions survive an
# untouched save/packet; the number of shader slots never multiplies adaptation.
static func region_values(p: Dictionary) -> Array:
	var result: Array=[]
	var raw: Variant=p.get("groups",[])
	for slots: Array in REGION_CHANNELS:
		var value:=0.0
		if raw is Array and raw.size()==16:
			for slot: int in slots:
				value+=numeric(raw[slot],0.0,0.0,Balance.MAX_GROWTH)
		result.append(value/slots.size())
	return result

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

# Relative local involvement, indexed by stable workout ID. The same row feeds
# the journal and the actual payout. Zeros are hard exclusions, not tiny gains.
# Columns: chest, back, shoulders, abs, biceps, triceps, forearms, legs.
const REGION_LOADS=[
	[0,1,.22,.20,.82,0,.68,0], # 0 neutral pull-up; other grips below
	[1,0,.35,.24,0,.82,0,0], # 1 push-up
	[.55,1,.50,.40,.88,.90,.79,0], # 2 strict muscle-up: pull + press
	[0,.14,.18,1,0,0,.55,0], # 3 hanging L-sit
	[0,1,.55,.92,.30,0,.70,0], # 4 full front lever
	[.84,0,.43,.15,0,1,0,0], # 5 dip
	[1,0,.48,0,0,.85,0,0], # 6 flat bench press
	[0,1,.72,.74,.65,0,.76,0], # 7 180-degree catch
	[0,1,.75,.86,.70,0,.86,0], # 8 360-degree catch
	[0,.14,.12,0,0,0,1,0], # 9 hang: not a biceps curl
	[0,1,.43,.62,.22,0,.60,0], # 10 tuck lever
	[0,1,.48,.72,.25,0,.63,0], # 11 advanced tuck lever
	[0,1,.50,.80,.27,0,.65,0], # 12 one-leg lever
	[0,1,.54,.87,.28,0,.68,0], # 13 straddle lever
	[.66,0,1,.70,.18,.65,0,0], # 14 tuck planche
	[.77,0,1,.90,.25,.75,0,0], # 15 full planche
	[.24,0,1,.50,0,.85,0,0], # 16 handstand
	[.58,1,.56,.45,.82,.90,.76,0], # 17 staggered muscle-up
	[.53,1,.53,.74,.82,.89,.77,0], # 18 kipping muscle-up
	[.56,1,.77,.81,.98,.85,1,0], # 19 one-arm muscle-up
	[.15,.84,1,1,.43,.73,.77,0], # 20 human flag
	[0,1,.63,.94,.88,0,.80,0], # 21 front-lever pull-up
	[0,.18,0,.22,0,0,0,1], # 22 barbell squat; one lower-body goal
	[0,0,0,0,1,0,.40,0], # 23 preacher curl: elbows supported, biceps isolated
	[1,0,.52,0,0,.78,.26,0], # 24 dumbbell bench press, load per hand
	[0,1,.28,.22,.71,0,.60,0], # 25 two-dumbbell bent-over row
	[0,.16,1,0,0,0,.18,0], # 26 lateral raise
	[0,0,.15,0,0,1,.21,0], # 27 single-dumbbell triceps extension
	[0,1,.36,.33,.84,0,.77,0], # 28 ring pull-up
	[0,1,.36,.33,.84,0,.77,0], # 29 weighted ring pull-up
	[.65,1,.64,.60,.90,.96,.85,0], # 30 strict ring muscle-up: pull + press
	[.60,1,.61,.80,.85,.90,.86,0], # 31 kipping ring muscle-up
	[.86,0,.60,.42,0,1,.32,0], # 32 ring dip
	[.35,0,.79,.60,0,1,.40,0] # 33 ring support, elbows extended
]
const WIDE_PULL=[0,1,.35,.20,.53,0,.76,0]
const SUPINATED_PULL=[0,.74,.17,.18,1,0,.64,0]
# Development is credited on a finished clean rep or paid hold interval.
# Supporting muscles share a small portion of the movement's earned local dose;
# forearms use ONLY actually earned grip exposure, never a biceps proxy.
const REGION_SOURCE=[1,0,2,5,3,4,-1,5]
static func region_loads(ex: int,grip: int=0,variation: int=0) -> Array:
	if ex<0 or ex>=REGION_LOADS.size(): return []
	if variation!=0: return preload("res://exercise_variants.gd").regional_loads(ex,variation,REGION_LOADS[ex])
	if ex==0 and grip==1: return WIDE_PULL
	if ex==0 and grip==2: return SUPINATED_PULL
	return REGION_LOADS[ex]

static func region_doses(dose: Array,grip_dose: float,ex: int,grip: int=0,variation: int=0) -> Array:
	var result: Array=[0.,0.,0.,0.,0.,0.,0.,0.]
	var loads:=region_loads(ex,grip,variation)
	if dose.size()!=6 or loads.is_empty(): return result
	var peak:=0.0
	for v in dose: peak=maxf(peak,float(v))
	for region in range(REGION_NAMES.size()):
		if float(loads[region])<=0.0: continue
		var amount:=maxf(grip_dose,0.0)
		if REGION_SOURCE[region]>=0:
			amount=lerpf(maxf(0.0,float(dose[REGION_SOURCE[region]])),peak,0.25)
		result[region]=amount*float(loads[region])
	return result

static func growth_step(p: Dictionary,dose: Array,ex: int,grip: int,_transitioned: bool,identity: int=-1,grip_dose: float=0.0,variation: int=0) -> void:
	var amounts:=region_doses(dose,grip_dose,ex,grip,variation)
	var groups: Array=p.groups
	var old:=region_values(p)
	for region in range(REGION_NAMES.size()):
		if float(amounts[region])<=0.0: continue
		var slots: Array=REGION_CHANNELS[region]
		# Single game-level adaptation, distributed to mesh slots. Their
		# arithmetic mean rises by exactly this gain, even near saturation.
		var remaining:=minf(Balance.MAX_GROWTH-float(old[region]),Balance.muscle_gain(float(old[region]),float(amounts[region])))*slots.size()
		var shape: Array=[]
		for slot: int in slots:
			var bias:=1.0
			match slot:
				1: bias=1.15
				2: bias=0.78
				5,6,7,8: bias=[1.20,1.45,0.90,0.40][slot-5]
				9,10,11,12,13,14:
					var dominant:=(slot%2==0)==(identity<0 or identity%3!=0)
					bias=1.025 if dominant else 0.975
					if ex==19 and slot>=11: bias*=1.40 if slot%2==0 else 0.48
			shape.append(bias)
		for _pass in range(slots.size()):
			if remaining<=0.0: break
			var weight:=0.0
			for i in range(slots.size()):
				if float(groups[slots[i]])<Balance.MAX_GROWTH: weight+=float(shape[i])
			if weight<=0.0: break
			var budget:=remaining
			var paid:=0.0
			for i in range(slots.size()):
				var slot: int=slots[i]
				var delta:=minf(Balance.MAX_GROWTH-float(groups[slot]),budget*float(shape[i])/weight)
				groups[slot]=minf(Balance.MAX_GROWTH,float(groups[slot])+delta)
				paid+=delta
			remaining=maxf(0.0,remaining-paid)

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

# Display the same author-defined groups as the earned adaptation, in plain language.
static func training_focus(ex: int,grip: int=0,variation: int=0) -> String:
	var loads:=region_loads(ex,grip,variation)
	if loads.is_empty(): return ""
	var primary:=PackedStringArray()
	var support:=PackedStringArray()
	for i in range(REGION_NAMES.size()):
		if float(loads[i])>=0.60: primary.append(REGION_NAMES[i])
		elif float(loads[i])>0.0: support.append(REGION_NAMES[i])
	return "Основные: "+", ".join(primary)+(". Дополнительно: "+", ".join(support) if not support.is_empty() else "")
