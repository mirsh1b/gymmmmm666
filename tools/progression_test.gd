extends SceneTree
const Progression = preload("res://progression.gd")
const Balance = preload("res://training_balance.gd")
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
	for path in Progression.PATHS:
		for node in path[1]:
			check(not all_nodes.has(node[0]), "Duplicate goal ID")
			all_nodes[node[0]] = node
			var ex := int(node[2])
			var kg := float(node[3])
			exercises[ex] = true
			check(kg >= 0.0 and kg <= Balance.max_weight(ex), "Impossible weight")
			check(ex < 7 or kg == 0.0, "Weighted trick/hang is unavailable")
			var key := "%d:%d" % [ex, roundi(kg * 2.0)]
			perfect[key] = maxf(float(perfect.get(key, 0.0)), float(node[4]))
	check(all_nodes.size() == 52 and exercises.size() == 22, "All exercise families must have goals")
	var visited := {}
	for id in Progression.PRIORITY:
		check(all_nodes.has(id) and not visited.has(id), "Invalid priority ID")
		if all_nodes.has(id):
			for dep in all_nodes[id][5]:
				check(visited.has(dep), "Missing or cyclic prerequisite")
			visited[id] = true
	check(visited.size() == all_nodes.size(), "Priority must cover every achievement")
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
	for value in Progression.completed(perfect).values():
		check(bool(value), "All exact thresholds must count")
	check(Progression.recommended(perfect) == "Все достижения выполнены!", "Completion message requires all goals")
	if failures == 0:
		print("Achievement tests OK")
	quit(0 if failures == 0 else 1)
