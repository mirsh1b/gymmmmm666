extends RefCounted
# Per-athlete virtual currency, no real payments.
const Progress = preload("res://progression.gd")
const Catalog = preload("res://cosmetic_catalog.gd")
const START_BALANCE := 200
const MAX_BALANCE := 100000000
const MAX_TRAINING_TIME := 1000000000000.0
const TRAINING_INTERVAL := 60.0
const TRAINING_REWARD := 12
const RECOVERY_PRICE := 25
const RECOVERY_POINTS := 60.0
const PRICES = {"0:5": 90, "1:5": 150, "1:4": 180, "2:4": 70, "2:8": 95, "3:7": 180, "3:8": 240}

var balance := START_BALANCE
var claimed: Dictionary = {}
var owned: Dictionary = {}
var training_paid_at := 0.0

static func clean_number(value: Variant, fallback: float, maximum: float) -> float:
	if not (value is int or value is float) or not is_finite(float(value)):
		return fallback
	return clampf(float(value), 0.0, maximum)

func snapshot() -> Dictionary:
	return {"balance":balance, "claimed":claimed.duplicate(), "owned":owned.duplicate(), "training_paid_at":training_paid_at}

func restore(raw: Variant, records: Dictionary, equipped: Array, training: float) -> void:
	balance = START_BALANCE
	claimed.clear()
	owned.clear()
	training_paid_at = clean_number(training,0.0,MAX_TRAINING_TIME)
	if raw is Dictionary and raw.has("balance"):
		balance = int(clean_number(raw.get("balance"), START_BALANCE, MAX_BALANCE))
		training_paid_at = clean_number(raw.get("training_paid_at"), training_paid_at, training_paid_at)
		var saved_claims: Variant = raw.get("claimed", {})
		if saved_claims is Dictionary:
			for id in Progress.PRIORITY:
				if saved_claims.get(id, false) == true:
					claimed[id] = true
		var saved_owned: Variant = raw.get("owned", {})
		if saved_owned is Dictionary:
			for id in PRICES:
				if saved_owned.get(id, false) == true:
					owned[id] = true
	# Old saves keep equipped items and receive earned achievement prizes once.
	var cleaned: Array=Catalog.clean(equipped)
	for category in range(cleaned.size()):
		var key := "%d:%d" % [category, int(cleaned[category])]
		if PRICES.has(key):
			owned[key] = true
	award_achievements(records)

func credit(amount: int) -> int:
	if amount <= 0:
		return 0
	# Clamp before addition so an unexpectedly huge reward cannot overflow
	# signed integers and turn a valid wallet into a negative balance.
	var credited: int=mini(amount,maxi(0,MAX_BALANCE-balance))
	balance+=credited
	return credited

func spend(amount: int) -> bool:
	if amount < 0 or amount > balance:
		return false
	balance -= amount
	return true

func award_achievements(records: Dictionary) -> int:
	var done := Progress.completed(records)
	var reward := 0
	for i in range(Progress.PRIORITY.size()):
		var id: String = Progress.PRIORITY[i]
		if done.get(id, false) and not claimed.has(id):
			claimed[id] = true
			reward += 40 + floori(float(i) / 10.0) * 20
	return credit(reward)

func award_training(training: float, clean_units: float, is_hold: bool) -> int:
	if not is_finite(training) or not is_finite(clean_units) or training<0.0 or training>MAX_TRAINING_TIME:
		return 0
	if clean_units < (8.0 if is_hold else 3.0) or training < training_paid_at + TRAINING_INTERVAL:
		return 0
	training_paid_at = training
	return credit(TRAINING_REWARD)

func award_bout(mode: String, outcome: String, method: String, rating_delta: int, champion: bool) -> int:
	# Called only after accepting the official result once.
	if outcome != "win" or method == "forfeit":
		return 0
	if mode == "ranked" and rating_delta > 0:
		return credit(30 + mini(32, rating_delta) * 2)
	if mode == "cup":
		return credit(90 + (350 if champion else 0))
	return 0

func item_price(category: int, item: int) -> int:
	var key := "%d:%d" % [category, item]
	return 0 if owned.has(key) else int(PRICES.get(key, 0))

func outfit_cost(items: Array) -> int:
	var value := 0
	for category in range(Catalog.ITEMS.size()):
		if category < items.size():
			value += item_price(category, int(items[category]))
	return value

func purchase_outfit(items: Array) -> bool:
	if not spend(outfit_cost(items)):
		return false
	for category in range(Catalog.ITEMS.size()):
		if category < items.size():
			var key := "%d:%d" % [category, int(items[category])]
			if PRICES.has(key):
				owned[key] = true
	return true
