extends RefCounted
# Per-athlete virtual currency. Wallets never leave their private save profile.
const Progress = preload("res://progression.gd")
const Catalog = preload("res://cosmetic_catalog.gd")
const START_BALANCE := 200
const MAX_BALANCE := 100000000
const MAX_TRAINING_TIME := 1000000000000.0
const TRAINING_INTERVAL := 180.0
const TRAINING_REWARD := 8
const RECOVERY_PRICE := 25
const RECOVERY_POINTS := 60.0
const DRINK_PRICE := 10
const DRINK_POINTS := 25.0
const MEAL_PRICE := 18
const MEAL_POINTS := 35.0
const CONTRACT_INTERVAL := 600.0
const CONTRACT_DURATION := 3600.0
const SPORT_MATCH_INTERVAL := 300.0
const CONTRACT_ORDER := ["training","record","duel"]
const CONTRACTS := {
	"training":{"title":"Чистая работа","description":"Заверши 4 чистых подхода","target":4,"reward":25},
	"record":{"title":"Личный рекорд","description":"Улучши любой личный рекорд","target":1,"reward":35},
	"duel":{"title":"Спортивный вызов","description":"Победи спортсмена в соревновании 1×1","target":1,"reward":35},
}
# Basic alternatives are cheaper; achievement-gated cosmetics remain free.
const PRICES = {
	"0:1":35, "0:2":55, "0:4":75, "0:5":90,
	"1:1":35, "1:4":180, "1:5":150,
	"2:1":35, "2:5":50, "2:8":95,
	"3:1":45, "3:4":85, "3:5":60, "3:7":180, "3:8":240
}

const STOCK_LIMIT:=20
const STOCK_IDS:=["stew","drink","snack","meal","massage","protein","spark"]
var stock: Dictionary={}
var stew_claimed:=false
var balance := START_BALANCE
var last_competition_id:=0
var meet_ledgers:Dictionary={}
var meet_scope:="solo"
func set_meet_scope(scope:String)->void:
	if scope==meet_scope:return
	meet_ledgers[meet_scope]=last_competition_id
	meet_scope=scope
	last_competition_id=int(meet_ledgers.get(scope,0))
const PURSES:=[[45,32,22],[90,60,45],[165,110,80]]
var claimed: Dictionary = {}
var owned: Dictionary = {}
var training_paid_at := 0.0
var transactions: Array = []
var paid_events: Dictionary = {}
var event_serial := 0
var sport_match_cooldown_until := 0.0
var contract: Dictionary = {}
var contract_serial := 0
var next_contract_at := 0.0

static func clean_number(value: Variant, fallback: float, maximum: float) -> float:
	if not (value is int or value is float) or not is_finite(float(value)):
		return fallback
	return clampf(float(value), 0.0, maximum)

static func recovery_price(kind: String) -> int:
	match kind:
		"drink": return DRINK_PRICE
		"meal": return MEAL_PRICE
		"massage": return RECOVERY_PRICE
		_: return -1

static func recovery_points(kind: String) -> float:
	match kind:
		"drink": return DRINK_POINTS
		"meal": return MEAL_POINTS
		"massage": return RECOVERY_POINTS
		_: return 0.0

static func recovery_name(kind: String) -> String:
	match kind:
		"drink": return "Вода"
		"meal": return "Питание"
		"massage": return "Массаж"
		_: return "Восстановление"

static func stock_price(id: String) -> int:
	return int(preload("res://sport_nutrition.gd").ITEMS[id].price) if preload("res://sport_nutrition.gd").ITEMS.has(id) else recovery_price(id)

func stock_count(id: String) -> int:
	return int(stock.get(id,0))

func purchase_stock(id: String,title: String) -> bool:
	if (id=="stew" and stew_claimed) or id not in STOCK_IDS or stock_count(id)>=STOCK_LIMIT or not spend(stock_price(id),title): return false
	if id=="stew":stew_claimed=true
	stock[id]=stock_count(id)+1
	return true

func consume_stock(id: String) -> bool:
	if id not in STOCK_IDS or stock_count(id)<=0:return false
	stock[id]=stock_count(id)-1
	return true

func snapshot() -> Dictionary:
	return {
		"meet_ledgers":meet_ledgers.duplicate(),"meet_scope":meet_scope,"last_competition_id":last_competition_id,"stock":stock.duplicate(),"stew_claimed":stew_claimed,"balance":balance,"claimed":claimed.duplicate(),"owned":owned.duplicate(),
		"training_paid_at":training_paid_at,"transactions":transactions.duplicate(true),
		"paid_events":paid_events.duplicate(),"event_serial":event_serial,
		"sport_match_cooldown_until":sport_match_cooldown_until,
		"contract":contract.duplicate(true),"contract_serial":contract_serial,
		"next_contract_at":next_contract_at
	}

func restore(raw: Variant, records: Dictionary, equipped: Array, training: float) -> void:
	balance = START_BALANCE
	stock.clear()
	stew_claimed=false
	claimed.clear()
	owned.clear()
	transactions.clear()
	paid_events.clear()
	event_serial = 0
	sport_match_cooldown_until = 0.0
	contract.clear()
	contract_serial = 0
	next_contract_at = 0.0
	training_paid_at = clean_number(training,0.0,MAX_TRAINING_TIME)
	last_competition_id=0;meet_scope="solo";meet_ledgers.clear()
	if raw is Dictionary:
		var scopes:Variant=raw.get("meet_ledgers",{})
		if scopes is Dictionary:
			for k in scopes:
				if k is String and (k=="solo" or k.is_valid_int()) and k.length()<=16:meet_ledgers[k]=int(clean_number(scopes[k],0,1000000000))
		var scope_name:=str(raw.get("meet_scope","solo"))
		if scope_name=="solo" or (scope_name.is_valid_int() and scope_name.length()<=16):meet_scope=scope_name
		last_competition_id=int(clean_number(raw.get("last_competition_id",0),0,1000000000))
		if raw.get("stock") is Dictionary:
			for id in STOCK_IDS:
				var count:=int(clean_number(raw.stock.get(id,0),0,STOCK_LIMIT))
				if count>0:stock[id]=mini(count,1) if id=="stew" else count
		stew_claimed=raw.get("stew_claimed",false)==true or stock_count("stew")>0
		if raw.has("balance"):
			balance = int(clean_number(raw.get("balance"),START_BALANCE,MAX_BALANCE))
		training_paid_at = clean_number(raw.get("training_paid_at"),training_paid_at,training_paid_at)
		var saved_claims: Variant = raw.get("claimed",{})
		if saved_claims is Dictionary:
			for id in Progress.PRIORITY:
				if saved_claims.get(id,false)==true:
					claimed[id]=true
		var saved_owned: Variant = raw.get("owned",{})
		if saved_owned is Dictionary:
			for id in PRICES:
				if saved_owned.get(id,false)==true:
					owned[id]=true
		var saved_events: Variant = raw.get("paid_events",{})
		if saved_events is Dictionary:
			var event_keys: Array=saved_events.keys()
			for i in range(maxi(0,event_keys.size()-256),event_keys.size()):
				var key: Variant=event_keys[i]
				if key is String and not str(key).is_empty() and str(key).length()<=96 and saved_events[key]==true:
					paid_events[str(key)]=true
		var saved_transactions: Variant = raw.get("transactions",[])
		if saved_transactions is Array:
			for i in range(maxi(0,saved_transactions.size()-16),saved_transactions.size()):
				var row: Variant=saved_transactions[i]
				if not row is Dictionary:
					continue
				var amount := int(clean_number(row.get("amount"),0.0,MAX_BALANCE))
				var incoming: Variant=row.get("incoming",false)
				var label := str(row.get("label","")).left(48)
				if amount>0 and incoming is bool and not label.is_empty():
					transactions.append({"amount":amount,"incoming":incoming,"label":label})
		event_serial=int(clean_number(raw.get("event_serial",0),0.0,1000000000.0))
		sport_match_cooldown_until=clean_number(raw.get("sport_match_cooldown_until",raw.get("street_duel_cooldown_until",0.0)),0.0,MAX_TRAINING_TIME)
		contract_serial=int(clean_number(raw.get("contract_serial",0),0.0,1000000000.0))
		next_contract_at=clean_number(raw.get("next_contract_at",0.0),0.0,MAX_TRAINING_TIME)
		var saved_contract: Variant=raw.get("contract",{})
		if saved_contract is Dictionary:
			var kind := str(saved_contract.get("type",""))
			if kind in ["ranked","coop","gang"]: next_contract_at=minf(next_contract_at,training)
			var definition: Dictionary=CONTRACTS.get(kind,{})
			if not definition.is_empty():
				var target := int(definition.target)
				var progress := int(clean_number(saved_contract.get("progress",0),0.0,float(target)))
				var id := int(clean_number(saved_contract.get("id",0),0.0,1000000000.0))
				var expires_raw: Variant=saved_contract.get("expires_at",training)
				var expires: float=float(expires_raw) if (expires_raw is int or expires_raw is float) and is_finite(float(expires_raw)) else -1.0
				if id>0 and progress<target and expires>=training and expires<=MAX_TRAINING_TIME:
					contract={"id":id,"type":kind,"title":str(definition.title),"target":target,"progress":progress,"reward":int(definition.reward),"giver":str(saved_contract.get("giver","Спортсмен")).left(28),"giver_id":int(saved_contract.get("giver_id",-1)),"expires_at":expires}
					contract_serial=maxi(contract_serial,id)
	# Old saves keep equipped items without paying again.
	var cleaned: Array=Catalog.clean(equipped)
	for category in range(cleaned.size()):
		var key := "%d:%d" % [category,int(cleaned[category])]
		if PRICES.has(key):
			owned[key]=true
	award_achievements(records)

func record_transaction(amount: int, label: String, incoming: bool) -> void:
	if amount<=0:
		return
	transactions.append({"amount":amount,"label":label.left(48),"incoming":incoming})
	while transactions.size()>16:
		transactions.pop_front()

func credit(amount: int, reason: String = "Награда") -> int:
	if amount<=0:
		return 0
	var credited: int=mini(amount,maxi(0,MAX_BALANCE-balance))
	balance+=credited
	record_transaction(credited,reason,true)
	return credited

func credit_once(event_id: String, amount: int, reason: String) -> int:
	var key := event_id.strip_edges().left(96)
	if key.is_empty() or amount<=0 or paid_events.has(key):
		return 0
	paid_events[key]=true
	while paid_events.size()>256:
		var keys: Array=paid_events.keys()
		paid_events.erase(keys[0])
	return credit(amount,reason)

func spend(amount: int, reason: String = "Покупка") -> bool:
	if amount<0 or amount>balance:
		return false
	balance-=amount
	record_transaction(amount,reason,false)
	return true

func new_event_id(prefix: String) -> String:
	event_serial=1 if event_serial>=1000000000 else event_serial+1
	return prefix.left(32)+":"+str(event_serial)

func award_achievements(records: Dictionary) -> int:
	var done := Progress.completed(records)
	var reward := 0
	for i in range(Progress.PRIORITY.size()):
		var id: String=Progress.PRIORITY[i]
		if done.get(id,false) and not claimed.has(id):
			claimed[id]=true
			reward+=40+floori(float(i)/10.0)*20
	return 0 # Milestone unlocks remain; no independent source of cash.

func award_training(_training: float, _clean_units: float, _is_hold: bool) -> int:
	return 0 # Training awards ability and mastery only.

func award_sport_match(_event_id: String, _outcome: String, _training: float) -> int:
	return 0 # Casual challenges are practice, not the scheduled competition.

func award_competition(event_id:int,tier:int,place:int,score:float) -> int:
	if event_id<=last_competition_id or event_id<=0 or event_id>1000000000 or tier<0 or tier>=PURSES.size() or place<1 or place>4 or not is_finite(score) or score<=0.0:return 0
	last_competition_id=event_id
	var amount:=int(PURSES[tier][place-1]) if place<=3 else 12
	return credit(amount,"Соревнования · место %d"%place)

# An incomplete/zero-score series is retired without minting money; a
# later retry or stale payout cannot turn that finished event into a prize.
func retire_competition(event_id:int)->bool:
	if event_id<=last_competition_id or event_id<=0 or event_id>1000000000:return false
	last_competition_id=event_id
	return true

func offer_contract(npc_id: int, npc_name: String, training: float, _unused: bool, _legacy_coop: bool = false) -> String:
	expire_contract(training)
	if not contract.is_empty():
		return "У тебя уже есть поручение: "+contract_text()
	if not is_finite(training) or training<next_contract_at:
		return "Пока нет новой работы. Загляни через %d сек. активной тренировки." % ceili(maxf(0.0,next_contract_at-training))
	var candidates: Array=[]
	for kind in CONTRACT_ORDER:
		candidates.append(kind)
	if candidates.is_empty():
		return "Пока нет подходящего поручения."
	var selected := str(candidates[contract_serial%candidates.size()])
	var definition: Dictionary=CONTRACTS[selected]
	contract_serial+=1
	var giver := npc_name.strip_edges().left(28)
	if giver.is_empty():
		giver="Спортсмен"
	contract={"id":contract_serial,"type":selected,"title":str(definition.title),"target":int(definition.target),"progress":0,"reward":int(definition.reward),"giver":giver,"giver_id":clampi(npc_id,-1,100000),"expires_at":minf(MAX_TRAINING_TIME,training+CONTRACT_DURATION)}
	next_contract_at=minf(MAX_TRAINING_TIME,training+CONTRACT_INTERVAL)
	return "%s: %s. Награда — %d ₽. Срок — 60 минут активной тренировки." % [giver,str(definition.description),int(definition.reward)]

func contract_text() -> String:
	if contract.is_empty():
		return "СПОРТ 1×1 · вызови спортсмена [G]"
	return "ПОРУЧЕНИЕ · %s %d/%d · %d ₽" % [str(contract.get("title","Задание")),int(contract.get("progress",0)),int(contract.get("target",1)),int(contract.get("reward",0))]

func expire_contract(training: float) -> bool:
	if contract.is_empty() or not is_finite(training) or training<=float(contract.get("expires_at",MAX_TRAINING_TIME)):
		return false
	contract.clear()
	return true

func advance_contract(event: String, training: float) -> int:
	if expire_contract(training) or contract.is_empty() or str(contract.get("type",""))!=event:
		return 0
	contract.progress=mini(int(contract.target),int(contract.progress)+1)
	if int(contract.progress)<int(contract.target):
		return 0
	var reward:=0 # Old optional tasks no longer pay currency.
	contract.clear()
	return reward

func cancel_contract() -> bool:
	if contract.is_empty():
		return false
	contract.clear()
	return true

func history_text() -> String:
	if transactions.is_empty():
		return "ИСТОРИЯ · пока нет операций"
	var parts := PackedStringArray()
	for i in range(maxi(0,transactions.size()-2),transactions.size()):
		var row: Dictionary=transactions[i]
		var prefix := "+" if bool(row.get("incoming",false)) else "−"
		parts.append("%s%d ₽ · %s" % [prefix,int(row.get("amount",0)),str(row.get("label","Операция"))])
	return "ПОСЛЕДНЕЕ · "+"   ".join(parts)

func item_price(category: int, item: int) -> int:
	if category<0 or category>=Catalog.ITEMS.size() or item<0 or item>=Catalog.item_count(category):
		return 0
	# Achievement cosmetics are rewards, never store purchases.
	if not str(Catalog.REQUIREMENTS[category][item]).is_empty():
		return 0
	var key := "%d:%d" % [category,item]
	return 0 if owned.has(key) else int(PRICES.get(key,0))

func outfit_cost(items: Array) -> int:
	var value := 0
	for category in range(Catalog.ITEMS.size()):
		if category<items.size():
			value+=item_price(category,int(items[category]))
	return value

func purchase_outfit(items: Array, records: Dictionary = {}) -> bool:
	var cleaned: Array=Catalog.clean(items)
	# Accept achievement unlocks from either the saved claim ledger or current records.
	var completed := Progress.completed(records)
	for category in range(Catalog.ITEMS.size()):
		var requirement: String=str(Catalog.REQUIREMENTS[category][int(cleaned[category])])
		if not requirement.is_empty() and not claimed.has(requirement) and not bool(completed.get(requirement,false)):
			return false
	if not spend(outfit_cost(cleaned),"Одежда"):
		return false
	for category in range(Catalog.ITEMS.size()):
		if category<cleaned.size():
			var key := "%d:%d" % [category,int(cleaned[category])]
			if PRICES.has(key):
				owned[key]=true
	return true
