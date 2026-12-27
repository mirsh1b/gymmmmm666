extends SceneTree
# Real initial NPC roster, not generated test scores. Every unordered draw in
# the published pool must have at least one resident capable when recovered.
const Crowd=preload("res://npc_crowd.gd")
const Train=preload("res://npc_training.gd")
const Rules=preload("res://sport_series_rules.gd")
func _initialize()->void:
	var c:=Crowd.new();c.become_authority([])
	var seen:Dictionary={};var checks:=0;var bad:=0;var minimums:Array=[];var expected:=[4,20,35]
	for tier in range(3):
		var minimum:=30;var total:=0
		for a in range(Rules.POOLS[tier].size()):
			for b in range(a+1,Rules.POOLS[tier].size()):
				for d in range(b+1,Rules.POOLS[tier].size()):
					var plan:Array=[Rules.card(tier,int(Rules.POOLS[tier][a])),Rules.card(tier,int(Rules.POOLS[tier][b])),Rules.card(tier,int(Rules.POOLS[tier][d]))]
					var able:=0
					for profile in c.profiles:
						var p:Dictionary=profile.duplicate(true);p.fatigue=[0.,0.,0.,0.,0.,0.];p.grip_fatigue=0.;p.power_fatigue=0.
						if plan.all(func(spec):return Train.can_train(p,int(spec.exercise),float(spec.kg))):able+=1
					total+=1;minimum=mini(minimum,able);checks+=1
					if able<1:bad+=1;push_error("No actual template resident for "+str(plan))
		checks+=1
		if total!=expected[tier]:bad+=1;push_error("Wrong pool breadth")
		minimums.append(minimum);print("SERIES_ROSTER tier=",tier," unordered=",total," minimum actual recovered residents=",minimum)
	c.free();print("SERIES ROSTER ",checks," checks, ",bad," failures; minimums ",minimums);quit(1 if bad else 0)
