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
const SCOTT_MAX=68.0
const SCOTT_PAIRS=5
const SCOTT_VALUES=[1.25,2.5,5.0,10.0,15.0]
const DB_LOADS=[2.0,4.0,6.0,8.0,10.0,12.0,14.0,16.0,18.0,20.0,22.0,24.0,26.0,28.0,30.0,32.0,34.0,36.0,38.0,40.0,42.0,44.0,46.0,48.0,50.0,55.0,60.0,65.0,70.0,75.0,80.0,85.0,90.0,95.0,100.0]
const DB_DEFAULT=[8.0,8.0,2.0,6.0]
static func is_scott(ex:int)->bool:return ex==SCOTT
static func is_dumbbell(ex:int)->bool:return ex>=DB_PRESS and ex<=DB_TRICEPS
static func is_iron(ex:int)->bool:return ex>=SCOTT and ex<=DB_TRICEPS
static func scott_total(stack:Array)->float:
	var mass:=SCOTT_BAR
	for v in stack:mass+=2.0*float(v)
	return mass
static func can_add_scott(stack:Array,v:float)->bool:return SCOTT_VALUES.has(v) and stack.size()<SCOTT_PAIRS and scott_total(stack)+2*v<=SCOTT_MAX
static func clean_stack(raw:Variant)->Array:
	var stack:=[]
	if not raw is Array or raw.size()>SCOTT_PAIRS:return []
	for v in raw:
		if not (v is float or v is int) or not can_add_scott(stack,float(v)):return []
		stack.append(float(v))
	return stack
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
