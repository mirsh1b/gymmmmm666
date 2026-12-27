extends RefCounted
## The fictional in-game height service. Exactly 500 virtual rubles per cm;
## no real-world health claim, extra muscle, inventory or strength reward.
const Genetics=preload("res://genetics.gd")
const Composition=preload("res://career_composition.gd")
const Map=preload("res://district_map.gd")
const PRICE=500

static func at_counter(g:Node)->bool:
	return not OS.get_cmdline_user_args().has("--benchmark") and g.session_ready and not g.returning_to_menu and not g.mounted and not g.active and not g.dismounting and g.watch_id<0 and g.death_time<=0. and g.slip_time<=0. and g.collision_fall_time<0. and g.preview_stage<0 and is_instance_valid(g.athlete) and Map.shop_at(g.athlete.position)=="sports" and is_instance_valid(g.campus_shop) and g.campus_shop.visible and g.campus_shop.store=="sports" and not (is_instance_valid(g.npc_crowd) and g.npc_crowd.duel_active()) and not g.sport_meet.locked()

static func available(g:Node)->bool:
	return at_counter(g) and Genetics.valid(g.height_cm) and g.height_cm<Genetics.MAX_HEIGHT and g.economy.balance>=PRICE

# JSON numbers are decoded as floats. Compare the entire relevant durable
# transaction using numeric values, not the incidental Variant number type.
static func same_json(a:Variant,b:Variant)->bool:
	if (a is int or a is float) and (b is int or b is float):return float(a)==float(b)
	if typeof(a)!=typeof(b):return false
	if a is Dictionary and b is Dictionary:
		if a.size()!=b.size():return false
		for key in a:
			if not b.has(key) or not same_json(a[key],b[key]):return false
		return true
	if a is Array and b is Array:
		if a.size()!=b.size():return false
		for i in range(a.size()):
			if not same_json(a[i],b[i]):return false
		return true
	return a==b

static func durable_commit(g:Node)->bool:
	# OnlineSlots can commit the full local mirror and then fail its sync
	# manifest. In that case the paid purchase is already durable: never
	# roll the memory state back to a contradicting wallet/height.
	if not g.save_store.valid_slot(g.slot_index):return false
	var stored:Dictionary=g.save_store.read_slot(g.slot_index)
	if not Genetics.valid(stored.get("height_cm")) or int(stored.height_cm)!=g.height_cm:return false
	for field in ["growth","physique","strength","endurance","composition_v1"]:
		if not same_json(stored.get(field),g.get(field)):return false
	return same_json(stored.get("economy"),g.economy.snapshot()) and same_json(stored.get("nutrition"),g.nutrition.status())

static func purchase(g:Node)->bool:
	if not available(g):return false
	var old_height:int=g.height_cm
	var old_ledger:Dictionary=g.composition_v1.duplicate(true)
	var old_balance:int=g.economy.balance
	var old_transactions:Array=g.economy.transactions.duplicate(true)
	# Seed or retain the ORIGINAL frame reference BEFORE updating stature.
	g.composition_v1=Composition.project(g.composition_v1,old_height,g.growth,g.physique)
	if not g.economy.spend(PRICE,"Игровой рост +1 см"):
		g.composition_v1=old_ledger
		return false
	g.height_cm=old_height+1
	g.composition_v1=Composition.project(g.composition_v1,g.height_cm,g.growth,g.physique)
	# Wallet and height are committed together to the same career snapshot.
	# Move the visible rig only when that durable write succeeds.
	var saved:bool=g.save_game()
	if not saved and not durable_commit(g):
		g.height_cm=old_height;g.composition_v1=old_ledger
		g.economy.balance=old_balance;g.economy.transactions=old_transactions
		return false
	g.athlete.set_height_cm(g.height_cm)
	g.message="Рост %d см. Масса, мышцы, жир и сила сохранены."%g.height_cm
	if not saved:g.message+=" Локальный слот записан; синхронизация не подтверждена."
	return true
