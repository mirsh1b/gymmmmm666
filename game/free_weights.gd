extends RefCounted
# Append-only catalogue: 0..22 are already shipped. Dumbbell mass always means kg per bell.
const SCOTT=23
const DB_PRESS=24
const DB_ROW=25
const DB_RAISE=26
const DB_TRICEPS=27
const NAMES=["Сгибание на скамье Скотта","Жим гантелей лёжа","Тяга гантелей в наклоне","Разведение гантелей стоя","Разгибание рук с гантелью","Подтягивания на кольцах","Подтягивания на кольцах с весом","Строгий выход на кольцах","Выход на кольцах с раскачкой","Отжимания на кольцах","Упор на кольцах"]
const HINTS=["Выбери пары блинов на EZ-гриф. Пробел — согни руки, отпусти до нижней точки. Плечи остаются на опоре.","Вес указан за одну гантель. Пробел — выжми обе гантели, отпусти до груди.","Пробел — подтяни обе гантели к поясу; отпусти до полного выпрямления рук. Shift — удержи корпус.","Пробел — подними гантели в стороны, отпускание — плавно вниз. Раскачка не считается.","Одна гантель в двух руках. Пробел — разогни руки над головой, отпусти в нижнюю точку.","Пробел — подтянись и вернись в вис. Shift стабилизирует кольца.","Выбери дополнительный груз. Полный цикл, без раскачки.","Высокая тяга, затем Shift в окне перехода и дожим. Вернись в вис.","Удерживай пробел для маха и тяги; Shift — переход над кольцами, затем дожим.","Из упора опустись, отпустив пробел. Пробел — выжми себя вверх, сохраняя кольца под контролем.","Удерживай пробел, чтобы выйти в упор. Секунды идут только при устойчивой форме; Shift — баланс."]
const SCOTT_BAR=8.0
# First plate face at 364 mm, shaft end at 610 mm; reserve 2 mm air then
# the actual 16 mm end clamp rendered by ScottImplement. Per-side mm.
const SCOTT_FIRST_MM=364
const SCOTT_END_MM=610
const SCOTT_CLAMP_MM=16
const SCOTT_CLAMP_GAP_MM=2
const SCOTT_SLEEVE_MM=SCOTT_END_MM-SCOTT_FIRST_MM-SCOTT_CLAMP_MM-SCOTT_CLAMP_GAP_MM
const SCOTT_GAP_MM=3
const SCOTT_WIDTH_MM=[22,24,28,36,44]
const SCOTT_MAX=148.0 # 4 x 15 + 10 on each side, 224 mm.
const SCOTT_PAIRS=9 # Maximum count of thinnest discs, not a nominal slot budget.
const SCOTT_INITIAL_PAIRS=4
const SCOTT_HOLES=[125.5,135.5,140.5,143.0,145.5]
const SCOTT_VALUES=[1.25,2.5,5.0,10.0,15.0]
const DB_LOADS=[2.0,4.0,6.0,8.0,10.0,12.0,14.0,16.0,18.0,20.0,22.0,24.0,26.0,28.0,30.0,32.0,36.0,40.0]
const DB_DEFAULT=[8.0,8.0,2.0,6.0]
static func is_scott(ex:int)->bool:return ex==SCOTT
static func is_dumbbell(ex:int)->bool:return ex>=DB_PRESS and ex<=DB_TRICEPS
static func is_iron(ex:int)->bool:return ex>=SCOTT and ex<=DB_TRICEPS
static func scott_total(stack:Array)->float:
	var mass:=SCOTT_BAR
	for v in stack:mass+=2.0*float(v)
	return mass
static func scott_used_mm(stack:Variant)->int:
	if not stack is Array or stack.size()>SCOTT_PAIRS:return SCOTT_SLEEVE_MM+1
	var mm:=0
	for v in stack:
		if not (v is float or v is int) or not is_finite(float(v)):return SCOTT_SLEEVE_MM+1
		var idx:=SCOTT_VALUES.find(float(v))
		if idx<0:return SCOTT_SLEEVE_MM+1
		mm+=int(SCOTT_WIDTH_MM[idx])+(SCOTT_GAP_MM if mm>0 else 0)
	return mm
static func can_add_scott(stack:Array,v:float)->bool:
	var idx:=SCOTT_VALUES.find(v)
	return idx>=0 and scott_used_mm(stack)+int(SCOTT_WIDTH_MM[idx])+(SCOTT_GAP_MM if not stack.is_empty() else 0)<=SCOTT_SLEEVE_MM
static func clean_stack(raw:Variant)->Array:
	return raw.duplicate() if scott_used_mm(raw)<=SCOTT_SLEEVE_MM else []
static func scott_representable(kg:float)->bool:
	return is_finite(kg) and kg>=SCOTT_BAR and kg<=SCOTT_MAX and fmod(kg-SCOTT_BAR,2.5)==0.0 and not SCOTT_HOLES.has(kg)
# A resident/legacy packet may carry only mass. Show an exact fitting
# decomposition, never a partial/falsely labelled one; pure local table.
static func scott_for_weight(kg:float)->Array:
	if not scott_representable(kg):return []
	var target:=roundi((kg-SCOTT_BAR)/2.5)
	var lengths:Array[int]=[0];var prev:Array[int]=[-1]
	for n in range(1,target+1):
		var shortest:=SCOTT_SLEEVE_MM+1;var choice:=-1
		for i in range(SCOTT_VALUES.size()-1,-1,-1):
			var k:=roundi(float(SCOTT_VALUES[i])/1.25)
			if k>n:continue
			var width:=lengths[n-k]+int(SCOTT_WIDTH_MM[i])+(SCOTT_GAP_MM if n>k else 0)
			if width<shortest:shortest=width;choice=i
		lengths.append(shortest);prev.append(choice)
	var result:Array=[]
	while target>0:
		var i:=prev[target]
		if i<0:return []
		result.append(SCOTT_VALUES[i]);target-=roundi(float(SCOTT_VALUES[i])/1.25)
	return result
static func clean_bells(raw:Variant)->Array:
	var out:=DB_DEFAULT.duplicate()
	if raw is Array:
		for i in range(mini(out.size(),raw.size())):
			if (raw[i] is int or raw[i] is float) and DB_LOADS.has(float(raw[i])):out[i]=float(raw[i])
	return out
static func weights(ex:int)->Array:
	# Back, chest, shoulders, elbow flexors, triceps, core (game's force axes).
	match ex:
		SCOTT:return [0.05,0.02,0.13,1.0,0.03,0.10]
		DB_PRESS:return [0.10,1.0,0.46,0.05,0.75,0.22]
		DB_ROW:return [1.0,0.04,0.42,0.71,0.04,0.58]
		DB_RAISE:return [0.15,0.05,1.0,0.11,0.02,0.32]
		_:return [0.05,0.03,0.32,0.04,1.0,0.23]
static func demand(ex:int,mass:float)->float:
	# Hand leverage and independent loading matter; bar weight is combined,
	# while the displayed dumbbell mass never silently doubles.
	match ex:
		SCOTT:return 8.0+mass*1.14
		DB_PRESS:return 7.0+mass*1.65
		DB_ROW:return 7.0+mass*1.36
		DB_RAISE:return 7.0+mass*3.2
		_:return 7.0+mass*1.75
static func grip_load(ex:int,mass:float,velocity:float)->float:
	var combined:float=mass*2.0 if ex in [DB_PRESS,DB_ROW,DB_RAISE] else mass
	return combined*(1.0+0.07*maxf(0.0,velocity))
