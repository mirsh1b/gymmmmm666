extends RefCounted
# In-game progression only. No passive hunger, real-time clock or stats for simply buying an item.
const MAX_KCAL:=6000.0
const START_KCAL:=2400.0
const ITEMS:={
	"snack":{"name":"Перекус","shop":"grocery","price":12,"description":"+500 игровых ккал.","kcal":500},
	"meal":{"name":"Обед","shop":"grocery","price":18,"description":"+1000 игровых ккал и обычное восстановление после тренировки.","kcal":1000},
	"protein":{"name":"Протеин","shop":"sports","price":45,"description":"Следующие 16 чистых повторов или двухсекундных удержаний: +15% к развитию силы и мышц.","units":16,"strength":1.15,"growth":1.15,"power":1.0},
	"spark":{"name":"Игровая инъекция «Искра»","shop":"sports","price":160,"description":"Вымышленный игровой эффект: +40% к развитию мышц, силы и взрыва за 24 чистые единицы движения. Не складывается.","units":24,"strength":1.4,"growth":1.4,"power":1.4}
}
var kcal:float=START_KCAL
var boost_id:=""
var remaining:=0
func status() -> Dictionary:
	return {"kcal":kcal,"max_kcal":MAX_KCAL,"boost_id":boost_id,"remaining":remaining}
func restore(raw:Variant) -> void:
	kcal=START_KCAL
	boost_id=""
	remaining=0
	if not raw is Dictionary:return
	var value:Variant=raw.get("kcal",null)
	if (value is int or value is float) and is_finite(float(value)):kcal=clampf(float(value),0.0,MAX_KCAL)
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
	if ITEMS[id].has("kcal"):kcal=minf(MAX_KCAL,kcal+float(ITEMS[id].kcal))
	else:
		boost_id=id
		remaining=int(ITEMS[id].units)
	return true
func pay_work(dose:float) -> Dictionary:
	var result:={"strength":1.0,"growth":1.0,"power":1.0}
	if not is_finite(dose) or dose<=0.0:return result
	var cost:=clampf(1.5+dose*0.5,1.5,3.0)
	var supplied:=clampf(kcal/cost,0.0,1.0)
	kcal=maxf(0.0,kcal-cost)
	# Strength, mastery and the ability to keep training survive an empty wallet.
	result.growth=lerpf(0.35,1.0,supplied)
	if remaining>0 and ITEMS.has(boost_id):
		result.strength=float(ITEMS[boost_id].strength)
		result.growth*=float(ITEMS[boost_id].growth)
		result.power=float(ITEMS[boost_id].power)
		remaining-=1
		if remaining==0:boost_id=""
	return result
