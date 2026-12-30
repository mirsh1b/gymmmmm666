extends SceneTree
const N=preload("res://sport_nutrition.gd")
const Game=preload("res://game.gd")
const E=preload("res://economy.gd")
var fails:=0
var checks:=0
func ck(value:bool,detail:String) -> void:
	checks+=1
	if not value:fails+=1;push_error(detail)
func _initialize() -> void:
	var n:=N.new()
	ck(n.kcal==2400.0,"fresh reserve")
	n.pay_work(0);n.pay_work(-2);n.pay_work(NAN)
	ck(n.kcal==2400.0,"idle and invalid do not pay")
	ck(n.consume("meal") and n.kcal==3400 and n.consume("snack") and n.kcal==3900,"two real foods")
	for i in range(6):n.consume("meal")
	ck(n.kcal==6000 and not n.consume("snack"),"no overfill or waste")
	for id in ["protein","spark"]:
		ck(n.consume(id) and not n.consume("spark") and not n.consume("protein"),"one active effect")
		var mirror:=N.new();mirror.restore(n.status())
		ck(mirror.status()==n.status(),"effect save roundtrip")
		for i in range(int(N.ITEMS[id].units)):
			var expected:=N.growth_rate(n.kcal)*(1.+.10*n.quality_kcal/n.kcal)*float(N.ITEMS[id].growth);var m:=n.pay_work(1.0);ck(is_equal_approx(m.strength,N.ITEMS[id].strength) and is_equal_approx(m.growth,expected) and is_equal_approx(m.power,N.ITEMS[id].power),"earned effect only, with actual reserve and paid food quality")
		ck(n.remaining==0 and n.pay_work(1.0).strength==1.0,"exact expiry")
	n.restore({"kcal":0})
	var dry:=n.pay_work(2.0)
	ck(dry.growth==0.0 and not dry.composition_paid and dry.strength==1.0 and dry.power==1.0,"empty reserve can still train strength/power, but not change composition")
	n.restore({"kcal":1.99,"stew_kcal":1.99})
	var partial:=n.pay_work(1.0)
	ck(not partial.composition_paid and partial.growth==0.0 and partial.extra_fat==0.0 and n.kcal==0.0,"partially funded work earns no composition")
	n.restore({"kcal":2.0,"stew_kcal":2.0})
	var exact:=n.pay_work(1.0)
	ck(exact.composition_paid and exact.growth==N.growth_rate(2.) and exact.extra_fat>0.0 and n.kcal==0.0,"exactly funded last clean unit still earns composition")
	var starter:=N.new();var buyer:=E.new()
	ck(buyer.purchase_stock("stew","Бурда") and not buyer.purchase_stock("stew","Бурда") and buyer.balance==E.START_BALANCE,"one free pickup per wallet")
	ck(buyer.consume_stock("stew") and starter.consume("stew") and starter.kcal==3000 and starter.stew_kcal==600,"manual consumption")
	var restored:=E.new();restored.restore(buyer.snapshot(),{},[],0)
	ck(not restored.purchase_stock("stew","Бурда"),"one-time claim survives restart after consumption")
	var mirror:=N.new();mirror.restore(starter.status())
	ck(mirror.status()==starter.status() and starter.pay_work(0).extra_fat==0,"no passive fat, save retains source")
	ck(starter.pay_work(1.0).extra_fat>0 and N.new().pay_work(1.0).extra_fat==0,"food-quality tradeoff on clean work")
	var g:=Game.new();g.nutrition.consume("spark");var stock:int=g.nutrition.remaining
	g.credit_work(2.0)
	ck(g.nutrition.remaining==stock and g.nutrition.kcal==2400,"empty Game credit cannot farm or consume")
	g.pending_work[0]=1.0;g.pending_growth[0]=1.0;g.pending_power=1.0;g.pending_grip=1.0
	g.credit_work(2.0)
	ck(g.earned_work[0]>1.35 and g.earned_growth[0]>1.35 and g.earned_power>1.35 and g.earned_grip==1 and g.earned_visual_grip>1.35,"only legitimate units enhance indicated development")
	ck(g.nutrition.remaining==stock-1 and g.nutrition.kcal==2398,"one unit debits once")
	g.free()
	ck(E.stock_price("spark")==160 and E.stock_price("protein")==45 and E.stock_price("snack")==12 and E.stock_price("meal")==18,"honest store prices")
	print("Sport nutrition: ",checks," checks, ",fails," failures");quit(fails)
