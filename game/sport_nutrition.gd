extends RefCounted
# In-game progression only. No passive hunger, real-time clock or stats for simply buying an item.
const MAX_KCAL:=6000.0
const START_KCAL:=2400.0
const ITEMS:={
	"stew":{"name":"Дворовая бурда","shop":"grocery","price":0,"description":"Одна бесплатная порция на карьеру. +600 игровых ккал. При тренировках немного больше из этой энергии уходит в жир, чем из платной еды.","kcal":600},
	"snack":{"name":"Перекус","shop":"grocery","price":12,"description":"+500 игровых ккал. Недорогой вход в сушку; запас до 1800 ккал при чистых повторах расходует жир.","kcal":500},
	"meal":{"name":"Обед","shop":"grocery","price":18,"description":"+1000 игровых ккал, восстановление и до +10% к оплаченному росту мышц. Качественная еда также немного ускоряет сушку при низком запасе.","kcal":1000},
	"protein":{"name":"Протеин","shop":"sports","price":45,"description":"16 чистых повторов или удержаний по 2 с: +15% силы. +15% к росту мышц только при полностью покрытой калориями единице. Усилитель расходуется и без ккал.","units":16,"strength":1.15,"growth":1.15,"power":1.0},
	"spark":{"name":"Игровая инъекция «Искра»","shop":"sports","price":160,"description":"Вымышленный эффект на 24 чистые единицы: +40% силы и взрыва. +40% к росту мышц только при полной оплате единицы ккал. Расходуется и без ккал; не складывается.","units":24,"strength":1.4,"growth":1.4,"power":1.4}
}
var kcal:float=START_KCAL
var stew_kcal:=0.0
var quality_kcal:=0.0
var boost_id:=""
var remaining:=0
func status() -> Dictionary:
	return {"kcal":kcal,"max_kcal":MAX_KCAL,"stew_kcal":stew_kcal,"quality_kcal":quality_kcal,"boost_id":boost_id,"remaining":remaining}
func restore(raw:Variant) -> void:
	kcal=START_KCAL
	stew_kcal=0.0
	quality_kcal=0.0
	boost_id=""
	remaining=0
	if not raw is Dictionary:return
	var value:Variant=raw.get("kcal",null)
	if (value is int or value is float) and is_finite(float(value)):kcal=clampf(float(value),0.0,MAX_KCAL)
	var starter:Variant=raw.get("stew_kcal",0)
	if (starter is int or starter is float) and is_finite(float(starter)):stew_kcal=clampf(float(starter),0.0,minf(kcal,600.0))
	var quality:Variant=raw.get("quality_kcal",0.)
	if (quality is int or quality is float) and is_finite(float(quality)):quality_kcal=clampf(float(quality),0.,maxf(0.,kcal-stew_kcal))
	var id:String=str(raw.get("boost_id",""))
	var count:Variant=raw.get("remaining",null)
	if id in ["protein","spark"] and (count is int or (count is float and is_finite(float(count)))) and float(count)==floorf(float(count)):
		remaining=clampi(int(count),0,int(ITEMS[id].units))
		if remaining>0:boost_id=id
func can_use(id:String) -> bool:
	if not ITEMS.has(id):return false
	return kcal<MAX_KCAL if ITEMS[id].has("kcal") else remaining==0
func consume(id:String) -> bool:
	if not can_use(id):return false
	if ITEMS[id].has("kcal"):
		var added:=minf(MAX_KCAL-kcal,float(ITEMS[id].kcal))
		kcal+=added
		if id=="stew":stew_kcal+=added
		if id=="meal":quality_kcal+=added
	else:
		boost_id=id
		remaining=int(ITEMS[id].units)
	return true
# Authored GAME balance, not a medical caloric conversion. The reserve is
# a continuous player-controlled dial, only credited units alter the body.
static func fat_mode(fuel:float)->String:
	if fuel<1.5:return "Пауза"
	if fuel<3.:return "Мало ккал"
	if fuel<2400.:return "Сушка"
	if fuel<=3600.:return "Баланс"
	return "Набор"

static func fat_rate(fuel:float)->float:
	return -.0024*(1.-smoothstep(1800.,2400.,fuel))+.0015*smoothstep(3600.,4800.,fuel)

# Cut sacrifices fast hypertrophy, not already earned muscle or the
# normal strength/endurance payout. The neutral/bulk bands retain original
# training growth, with the separate modest quality-food advantage.
static func growth_rate(fuel:float)->float:
	return lerpf(.25,1.,smoothstep(1800.,2400.,fuel))

func pay_work(dose:float) -> Dictionary:
	var result:={"strength":1.0,"growth":1.0,"power":1.0,"extra_fat":0.0,"fat_kg":0.0,"composition_paid":false}
	if not is_finite(dose) or dose<=0.0:return result
	var cost:=clampf(1.5+dose*0.5,1.5,3.0)
	# The whole clean unit must be paid for before it earns muscle/fat change.
	# A final exactly funded unit is valid even though the reserve ends at zero.
	var supplied:=kcal>=cost
	result.composition_paid=supplied
	# The starter food mixes with the reserve. Only its spent calories affect composition.
	var source_kcal:=kcal
	var from_stew:=minf(stew_kcal,cost*stew_kcal/maxf(kcal,0.001))
	var from_quality:=minf(quality_kcal,cost*quality_kcal/maxf(kcal,0.001))
	var quality:=clampf(from_quality/cost,0.,1.)
	var rate:=fat_rate(source_kcal)
	result.fat_kg=cost*rate*(1.+quality*.10 if rate<0. else 1.) if supplied else 0.
	result.extra_fat=from_stew*0.0005 if supplied else 0.0 # max +0.30 game percentage points per full portion
	stew_kcal=maxf(0.0,stew_kcal-from_stew)
	quality_kcal=maxf(0.,quality_kcal-from_quality)
	kcal=maxf(0.0,kcal-cost)
	# Strength, mastery and the ability to keep training survive an empty wallet.
	result.growth=growth_rate(source_kcal)*(1.+quality*.10) if supplied else 0.0
	if remaining>0 and ITEMS.has(boost_id):
		result.strength=float(ITEMS[boost_id].strength)
		result.growth*=float(ITEMS[boost_id].growth)
		result.power=float(ITEMS[boost_id].power)
		remaining-=1
		if remaining==0:boost_id=""
	return result
