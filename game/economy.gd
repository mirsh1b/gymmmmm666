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
const CONTRACT_INTERVAL := 300.0
const CONTRACT_DURATION := 2400.0
const STREET_DUEL_INTERVAL := 180.0
const ROLES := ["solo","host","guest"]
const CONTRACT_ORDER := ["training","record","duel","ranked","gang","coop"]
const CONTRACTS := {
	"training":{"title":"Чистая работа","description":"Заверши 4 чистых подхода","target":4,"reward":35},
	"record":{"title":"Личный рекорд","description":"Улучши любой личный рекорд","target":1,"reward":50},
	"duel":{"title":"Уличный вызов","description":"Победи NPC в спортивной дуэли","target":1,"reward":50},
	"ranked":{"title":"Официальный бой","description":"Выиграй рейтинговый поединок","target":1,"reward":65},
	"gang":{"title":"Дело команды","description":"Заверши командное событие своей банды","target":1,"reward":55},
	"coop":{"title":"Работа в паре","description":"Выиграй один кооперативный бой","target":1,"reward":65}
}
# Basic alternatives are cheaper; achievement-gated cosmetics remain free.
const PRICES = {
	"0:1":35, "0:2":55, "0:4":75, "0:5":90,
	"1:1":35, "1:4":180, "1:5":150,
	"2:1":35, "2:5":50, "2:8":95,
	"3:1":45, "3:4":85, "3:5":60, "3:7":180, "3:8":240
}

var balance := START_BALANCE
var claimed: Dictionary = {}
var owned: Dictionary = {}
var training_paid_at := 0.0
var transactions: Array = []
var paid_events: Dictionary = {}
var event_serial := 0
var street_duel_cooldown_until := 0.0
var contract: Dictionary = {}
var contract_serial := 0
var next_contract_at := 0.0
var pending_gang: Dictionary = {}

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

func snapshot() -> Dictionary:
	return {
		"balance":balance,"claimed":claimed.duplicate(),"owned":owned.duplicate(),
		"training_paid_at":training_paid_at,"transactions":transactions.duplicate(true),
		"paid_events":paid_events.duplicate(),"event_serial":event_serial,
		"street_duel_cooldown_until":street_duel_cooldown_until,
		"contract":contract.duplicate(true),"contract_serial":contract_serial,
		"next_contract_at":next_contract_at,"pending_gang":pending_gang.duplicate(true)
	}

func restore(raw: Variant, records: Dictionary, equipped: Array, training: float) -> void:
	balance = START_BALANCE
	claimed.clear()
	owned.clear()
	transactions.clear()
	paid_events.clear()
	event_serial = 0
	street_duel_cooldown_until = 0.0
	contract.clear()
	contract_serial = 0
	next_contract_at = 0.0
	pending_gang.clear()
	training_paid_at = clean_number(training,0.0,MAX_TRAINING_TIME)
	if raw is Dictionary:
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
		street_duel_cooldown_until=clean_number(raw.get("street_duel_cooldown_until",0.0),0.0,MAX_TRAINING_TIME)
		contract_serial=int(clean_number(raw.get("contract_serial",0),0.0,1000000000.0))
		next_contract_at=clean_number(raw.get("next_contract_at",0.0),0.0,MAX_TRAINING_TIME)
		var saved_contract: Variant=raw.get("contract",{})
		if saved_contract is Dictionary:
			var kind := str(saved_contract.get("type",""))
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
		var saved_gang: Variant=raw.get("pending_gang",{})
		if saved_gang is Dictionary and not saved_gang.is_empty():
			var gang_kind := str(saved_gang.get("kind",""))
			var team_value: Variant=saved_gang.get("team",-1)
			var team: int=int(team_value) if team_value is int else -1
			var role := str(saved_gang.get("role",""))
			var gang_id := str(saved_gang.get("id","")).left(96)
			var started := clean_number(saved_gang.get("started_at",0.0),0.0,1000000000000000.0)
			var seen: Variant=saved_gang.get("seen",false)
			if gang_kind in ["training","contest"] and team in [0,1] and role in ROLES and not gang_id.is_empty() and seen is bool:
				pending_gang={"id":gang_id,"kind":gang_kind,"team":team,"role":role,"started_at":started,"seen":seen}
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
	return credit(reward,"Спортивные достижения")

func award_training(training: float, clean_units: float, is_hold: bool) -> int:
	if not is_finite(training) or not is_finite(clean_units) or training<0.0 or training>MAX_TRAINING_TIME:
		return 0
	if clean_units<(8.0 if is_hold else 3.0) or training<training_paid_at+TRAINING_INTERVAL:
		return 0
	training_paid_at=training
	return credit(TRAINING_REWARD,"Чистая тренировка")

func award_bout(mode: String, outcome: String, method: String, rating_delta: int, champion: bool, event_id: String = "") -> int:
	if outcome!="win" or method=="forfeit":
		return 0
	var amount := 0
	var reason := "Победа на арене"
	if mode=="ranked" and rating_delta>0:
		amount=30+mini(32,rating_delta)*2
		reason="Рейтинговая победа"
	elif mode=="cup":
		amount=90+(350 if champion else 0)
		reason="Кубок · чемпионство" if champion else "Победа в кубке"
	if amount<=0:
		return 0
	var key := event_id if not event_id.is_empty() else new_event_id("official-bout")
	return credit_once(key,amount,reason)

func award_street_duel(event_id: String, outcome: String, training: float) -> int:
	if outcome!="win" or not is_finite(training) or training<street_duel_cooldown_until:
		return 0
	var reward := credit_once(event_id,18,"Победа в уличном вызове")
	if reward>0:
		street_duel_cooldown_until=minf(MAX_TRAINING_TIME,training+STREET_DUEL_INTERVAL)
	return reward

func offer_contract(npc_id: int, npc_name: String, training: float, has_gang: bool, has_coop: bool) -> String:
	expire_contract(training)
	if not contract.is_empty():
		return "У тебя уже есть поручение: "+contract_text()
	if not is_finite(training) or training<next_contract_at:
		return "Пока нет новой работы. Загляни через %d сек. активной тренировки." % ceili(maxf(0.0,next_contract_at-training))
	var candidates: Array=[]
	for kind in CONTRACT_ORDER:
		if kind=="gang" and not has_gang:
			continue
		if kind=="coop" and not has_coop:
			continue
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
	return "%s: %s. Награда — %d ₽. Срок — 40 минут активной тренировки." % [giver,str(definition.description),int(definition.reward)]

func contract_text() -> String:
	if contract.is_empty():
		return "ПОРУЧЕНИЕ · спроси NPC [G]"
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
	var reward := credit_once("contract:"+str(contract.id),int(contract.reward),"Поручение · "+str(contract.title))
	contract.clear()
	return reward

func cancel_contract() -> bool:
	if contract.is_empty():
		return false
	contract.clear()
	return true

func begin_gang_request(kind: String, team: int, role: String, started_at: float) -> bool:
	if not pending_gang.is_empty() or kind not in ["training","contest"] or team not in [0,1] or role not in ROLES:
		return false
	pending_gang={"id":new_event_id("gang-event"),"kind":kind,"team":team,"role":role,"started_at":maxf(0.0,started_at),"seen":false}
	return true

func mark_gang_seen() -> void:
	if not pending_gang.is_empty():
		pending_gang.seen=true

func complete_gang_request(amount: int, reason: String) -> int:
	if pending_gang.is_empty():
		return 0
	return credit_once(str(pending_gang.get("id","")),amount,reason)

func clear_gang_request() -> void:
	pending_gang.clear()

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
