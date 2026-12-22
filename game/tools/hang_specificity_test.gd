extends SceneTree
# Drive the real exercise and payout rather than comparing labels.
const Game=preload("res://game.gd")
const N=preload("res://npc_training.gd")
var errors:=0
func check(b:bool,msg:String)->void:
	if not b:errors+=1;push_error(msg)
func _initialize()->void:
	var g:=Game.new()
	g.exercise=9;g.reset_set();g.active=true
	var start: Array=g.endurance.duplicate();var power:float=g.explosive_power;var grip:float=g.grip_strength
	for frame in range(300):
		var dt:=1.0/60.
		if not g.grip_step(dt,true):break
		g.hang_step(dt,true)
	g.finish_set()
	check(g.grip_strength>grip and g.grip_endurance>32.0,"Actual loaded hang develops grip and its endurance")
	check(g.endurance[0]>start[0] and g.endurance[2]>start[2],"Back and shoulders support the hold")
	check(g.endurance[3]==start[3] and g.endurance[4]==start[4] and g.explosive_power==power,"Straight-arm hanging is not a curl, press or speed rep")
	check(N.weights(9)==g.weights() and N.weights(9)!=N.weights(0),"Resident uses the same dedicated straight-arm load")
	g.free();print("Passive hang specificity: ",errors," failures");quit(1 if errors else 0)
