extends SceneTree
const Progression = preload("res://progression.gd")
const Balance = preload("res://training_balance.gd")
const Iron = preload("res://free_weights.gd")
const Wallet = preload("res://economy.gd")
const Journal = preload("res://journal/record_data.gd")
const Catalog = preload("res://cosmetic_catalog.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var all_nodes := {}
	var exercises := {}
	var perfect := {}
	var old_nodes := 0
	var extra_by_ex := {}
	var prior_records := {}
	var advanced_ids := ["squat100","squat140","scott35_5","scott48","dbpress24","dbpress32","dbrow28","dbrow36","dbraise12","dbraise18","dbtriceps20","dbtriceps28"]
	var legacy_only := {}
	for path in Progression.PATHS:
		for node in path[1]:
			check(not all_nodes.has(node[0]), "Duplicate goal ID")
			all_nodes[node[0]] = node
			var ex := int(node[2])
			var kg := float(node[3])
			exercises[ex] = true
			check(kg >= 0.0 and kg <= Balance.max_weight(ex), "Impossible weight")
			if ex < 22:
				old_nodes += 1
				check(ex < 7 or kg == 0.0, "Original weighted trick/hang rule retained")
			else:
				extra_by_ex[ex] = int(extra_by_ex.get(ex, 0)) + 1
				check(Progression.valid_new_load(ex, kg), "Catalogue legal goal load " + str(node))
				check(Progression.valid_new_value(ex, float(node[4])), "Correct goal metric " + str(node[0]))
				var exact_key := "%d:%d" % [ex, roundi(kg * 2.0)]
				var threshold := float(node[4])
				check(not Progression.completed({exact_key: threshold - 1.0})[node[0]], "Not credited before target " + str(node[0]))
				check(Progression.completed({exact_key: threshold})[node[0]], "Exact already-earned record credits target " + str(node[0]))
			var key := "%d:%d" % [ex, roundi(kg * 2.0)]
			perfect[key] = maxf(float(perfect.get(key, 0.0)), float(node[4]))
			if str(node[0]) not in advanced_ids:
				prior_records[key] = maxf(float(prior_records.get(key, 0.0)), float(node[4]))
			if ex < 22:
				legacy_only[key] = maxf(float(legacy_only.get(key, 0.0)), float(node[4]))
	check(old_nodes == 52 and all_nodes.size() == 88 and exercises.size() == Balance.EXERCISE_COUNT, "76 prior goals plus twelve advanced gym goals")
	for ex in range(22, Balance.EXERCISE_COUNT):
		check(extra_by_ex.get(ex,0) == (4 if ex <= 27 else 2), "Four iron and two ring goals per exercise " + str(ex))
	var visited := {}
	for id in Progression.PRIORITY:
		check(all_nodes.has(id) and not visited.has(id), "Invalid priority ID")
		if all_nodes.has(id):
			for dep in all_nodes[id][5]:
				check(visited.has(dep), "Missing or cyclic prerequisite")
			visited[id] = true
	check(visited.size() == all_nodes.size(), "Priority must cover every achievement")
	var prior_done := Progression.completed(prior_records)
	for id in all_nodes:
		check(bool(prior_done[id]) == (id not in advanced_ids), "A former complete career keeps exact prior success and no unearned advanced claim: "+id)
	check(Progression.recommended(prior_records) == "Присед 100 кг × 5", "The former complete career gains a real next target")
	var beginner := Progression.completed({"9:0": 8.0, "0:0": 5.0, "1:0": 10.0, "5:0": 5.0, "6:120": 1.0, "2:0": 1.0})
	for value in beginner.values():
		check(not bool(value), "Old introductory thresholds are no longer achievements")
	var legacy := Progression.completed({"0:0": 8.0, "0:25:2": 8.0, "6:200": 5.0})
	check(legacy["pull"] and legacy["pullw"] and legacy["bench100"], "Existing qualifying records and alternate grips count")
	check(not legacy["pull10"] and not legacy["pull20w"], "Higher tiers remain incomplete")
	check(Progression.best({"0:20:0": 30.0}, 0, 0.0) == 0.0, "Weighted set cannot satisfy bodyweight goal")
	check(Progression.best({"0:0": 4.0, "0:0:0": 6.0}, 0, 0.0) == 6.0, "Legacy duplicate is not summed")
	check(Progression.best({"0:162:0": 99.0, "0:20:9": 99.0, "0:20:0": "999"}, 0, 10.0) == 0.0, "Invalid records cannot award goals")
	check(Progression.recommended({}) == "Вис 15 с", "First goal is realistic grip practice")
	check(Progression.recommended({"9:0": 15.0}) == "20 отжиманий", "Recommendations advance across branches")
	var legacy_done := Progression.completed(legacy_only)
	for id in all_nodes:
		check(bool(legacy_done[id]) == (int(all_nodes[id][2]) < 22), "Legacy complete career retains every old goal without fabricating a new one")
	check(Progression.recommended(legacy_only) == "Присед 20 кг × 3", "Completed old career has a next goal, not a reset")
	# Enumerate every legal Scott stack independently of the validator, including
	# all possible half-kilo keys. A zero value means choosing no additional pair.
	var all_scott := {}
	scott_reference(all_scott,0,0,8.)
	check(all_scott.size()==52,"52 independently reachable physical EZ totals")
	for half_kg in range(0, roundi(Iron.SCOTT_MAX*2.0)+2):
		check(Progression.valid_new_load(23, float(half_kg)*0.5) == all_scott.has(half_kg), "Scott catalogue exact weight " + str(half_kg))
	for ex in [22,23,24,25,26,27,29]:
		var key := "%d:0" % ex
		check(Progression.best({key:999.0},ex,0.0)==0.0 and Journal.record_rows({key:999.0}).is_empty(),"Zero load invalid for this weighted movement")
	for entry in [[22,497.5,20.0],[23,9.0,8.0],[24,3.0,2.0],[25,34.0,2.0],[26,1.0,2.0],[27,41.0,6.0],[29,7.0,2.5],[28,2.5,0.0],[30,5.0,0.0],[31,5.0,0.0],[32,5.0,0.0],[33,2.5,0.0]]:
		var key := "%d:%d" % [int(entry[0]),roundi(float(entry[1])*2.0)]
		check(Progression.best({key:999.0},int(entry[0]),float(entry[2]))==0.0 and Journal.record_rows({key:999.0}).is_empty(), "Impossible load may not become an achievement or journal row: "+key)
	check(Progression.best({"22:120":5.0},22,20.0)==5.0,"Heavier valid squat can satisfy light goal")
	check(Progression.best({"24:12":4.5,"24:12:0":10.0},24,6.0)==0.0,"Fractional reps or illegal grip do not count")
	check(Progression.best({"29:30":8.0},28,0.0)==0.0,"Added ring load cannot satisfy unweighted ring pull")
	check(Progression.best({"33:0":5.125},33,0.0)==5.125,"Hold keeps fractional seconds")
	check(Progression.best({"33:0":1.99},33,0.0)==0.0,"Uncredited short hold cannot count")
	var wallet:=Wallet.new()
	var before: int=wallet.balance
	check(wallet.award_achievements(legacy_only)==0 and wallet.balance==before and wallet.claimed.size()==52,"Old claims have no money grant")
	var prior_wallet:=wallet.snapshot()
	var former_complete:=Wallet.new()
	former_complete.restore(prior_wallet,prior_records,[0,0,0,0],123.0)
	check(former_complete.claimed.size()==76 and former_complete.balance==before, "Former completed career retains all 76 claims and no money")
	var existing_advanced:=Wallet.new()
	var former_snapshot:=former_complete.snapshot()
	existing_advanced.restore(former_snapshot,perfect,[0,0,0,0],123.0)
	check(existing_advanced.claimed.size()==88 and existing_advanced.balance==before and existing_advanced.transactions==former_snapshot.transactions and existing_advanced.owned==former_snapshot.owned, "Pre-earned advanced records restore without rewards or cosmetic grants")
	var reopened:=Wallet.new()
	reopened.restore(prior_wallet,perfect,[0,0,0,0],123.0)
	check(reopened.balance==before and reopened.claimed.size()==88 and reopened.transactions==prior_wallet.transactions,"Old save with previously earned new-exercise records is recognized without minting money")
	check(wallet.award_achievements(perfect)==0 and wallet.balance==before and wallet.claimed.size()==88, "Recognize new goals exactly once with no money grant")
	check(wallet.award_achievements(perfect)==0 and wallet.balance==before,"Reopening goals cannot pay twice")
	for group in Catalog.REQUIREMENTS:
		for requirement in group:
			check(str(requirement).is_empty() or (all_nodes.has(requirement) and int(all_nodes[requirement][2])<22), "New goals add no cosmetic unlocks")
	for value in Progression.completed(perfect).values():
		check(bool(value), "All exact thresholds must count")
	check(Progression.recommended(perfect) == "Все достижения выполнены!", "Completion message requires all goals")
	if failures == 0:
		print("Achievement tests OK")
	quit(0 if failures == 0 else 1)


# Enumerate unordered choices directly from actual authored thickness and spacing.
func scott_reference(totals:Dictionary,start:int,mm:int,kg:float)->void:
	totals[roundi(kg*2.)]=true
	var values:=[1.25,2.5,5.,10.,15.]
	for i in range(start,values.size()):
		var add:=roundi(20.+1.6*float(values[i]))+(3 if mm>0 else 0)
		if mm+add<=228:scott_reference(totals,i,mm+add,kg+2.*float(values[i]))
