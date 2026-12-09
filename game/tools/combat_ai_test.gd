extends SceneTree
const AI = preload("res://combat_ai.gd")
const Fighter = preload("res://combat_fighter.gd")
const Personalities = preload("res://combat_personalities.gd")
const Population = preload("res://district_population.gd")
const Train = preload("res://npc_training.gd")
var failures := 0
const DT = 1.0/60.0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

# Identical stats, fixed spacing, scripted visible opponent; count actual
# accepted actions, not merely attempted decisions. Repeat multiple seeds.
func simulate(style: int, seed_value: int, seconds: float, slot: int = -1) -> Dictionary:
	var ai := AI.new()
	ai.configure({"style":style,"name":"Fixture"},seed_value,slot)
	var npc := Fighter.new()
	var human := Fighter.new()
	npc.configure({})
	human.configure({})
	var quick := 0
	var heavy := 0
	var recovered := 0.0
	var last := Fighter.IDLE
	for i in range(roundi(seconds*60.0)):
		if human.state==Fighter.IDLE and i%87==0:
			human.begin(Fighter.HEAVY if i%174==0 else Fighter.QUICK)
		ai.step(DT,npc,human,Vector3.ZERO,Vector3(1.12,0,0),Vector3.ZERO,2.27,1.12)
		if npc.state!=last:
			if npc.state==Fighter.QUICK:
				quick += 1
			elif npc.state==Fighter.HEAVY:
				heavy += 1
		last = npc.state
		var prior_stamina: float=npc.stamina
		npc.tick(DT)
		recovered+=maxf(0.0,npc.stamina-prior_stamina)
		human.tick(DT)
		check(npc.stamina>=0.0 and npc.stamina<=npc.max_stamina,"bounded stamina")
	return {"quick":quick,"heavy":heavy,"dodges":ai.dodges,"blocks":ai.blocks,"rests":ai.rests,"recovered":recovered,"attacks":ai.attacks,"counters":ai.counters}

func _run() -> void:
	var totals: Array = []
	for style in range(5):
		var sum := {"quick":0,"heavy":0,"dodges":0,"blocks":0,"rests":0,"recovered":0.0,"attacks":0,"counters":0}
		for seed_value in range(6):
			var data := simulate(style,seed_value+11,45.0)
			for k in sum:
				sum[k] += data[k]
		totals.append(sum)
		check(sum.attacks>12,"every style attacks")
		check(float(sum.recovered)>0.0,"every style actually recovers stamina")
		if style!=0:
			check(sum.rests>0,"active styles enter explicit rest")
		print(AI.NAMES[style],": ",sum)
	check(float(totals[2].heavy)/maxf(1.0,totals[2].attacks)>float(totals[0].heavy)/maxf(1.0,totals[0].attacks)+0.12,"power style favors heavy strikes")
	check(totals[1].dodges>totals[2].dodges,"mobile style dodges more than power style")
	check(totals[4].blocks+totals[4].dodges>totals[0].blocks+totals[0].dodges,"counter style defends more than beginner")
	check(simulate(1,42,12.0)==simulate(1,42,12.0),"seeded tactical decisions repeat")
	var ai := AI.new()
	var npc := Fighter.new()
	var human := Fighter.new()
	npc.configure({})
	human.configure({})
	ai.configure({"style":1},8)
	human.begin(Fighter.HEAVY)
	ai.step(DT,npc,human,Vector3.ZERO,Vector3.RIGHT,Vector3.ZERO,2.27,1.0)
	check(ai.seen.is_empty() and npc.state==Fighter.IDLE and not npc.guarding,"no frame-zero input reading")
	npc.stamina = 1.0
	var move := ai.step(DT,npc,human,Vector3(2.2,0,0),Vector3(1.1,0,0),Vector3.ZERO,2.27,1.1)
	check(ai.resting and npc.state==Fighter.IDLE,"exhausted fighter recovers")
	check(move.x<=0.001,"edge retreat steers inward")
	npc.state = Fighter.DOWN
	check(ai.step(DT,npc,human,Vector3.ZERO,Vector3.RIGHT,Vector3.ZERO,2.27,1.0)==Vector3.ZERO,"down fighter cannot move")
	npc.configure({})
	human.configure({})
	ai.configure({"style":3},3)
	for i in range(240):
		ai.step(DT,npc,human,Vector3.ZERO,Vector3(3.0,0,0),Vector3.ZERO,2.27,3.0)
		npc.tick(DT)
	check(ai.attacks==0,"no attacks outside reach")
	ai.configure({"style":0},5)
	check(ai.attacks==0 and ai.history.is_empty() and ai.seen.is_empty(),"round resets tactical memory")
	# Regression: every personality must be able to close a real knockdown.
	# The defender's landing/window state is authored exactly as Fighter expects.
	for finish_style in range(5):
		var finisher := Fighter.new()
		var grounded := Fighter.new()
		finisher.configure({})
		grounded.configure({})
		grounded.state=Fighter.DOWN
		grounded.ko_landed=true
		grounded.age=1.0
		grounded.duration=Fighter.DOWN_TIME
		var finisher_ai := AI.new()
		finisher_ai.configure({"style":finish_style,"name":"Finish regression"},finish_style+101)
		for attempt in range(240):
			finisher_ai.step(DT,finisher,grounded,Vector3.ZERO,Vector3(0.72,0,0),Vector3.ZERO,2.27,0.72)
			if finisher.state==Fighter.FINISH:
				break
		check(finisher.state==Fighter.FINISH,"all five AI styles can initiate a grounded finisher")
	var roster := Train.create_roster()
	roster.append_array(Population.make_profiles())
	check(roster.size()==30 and Personalities.ROSTER.size()==30,"all thirty residents have profiles")
	var titles := {}
	var signatures := {}
	var results := {}
	for slot in range(roster.size()):
		var p: Dictionary = roster[slot]
		ai.configure(p,77,slot)
		check(ai.personality_id==slot,"stable roster identity")
		var title := ai.name_of_style()
		check(not titles.has(title),"unique style title")
		titles[title]=true
		var signature := str([ai.config,ai.pause_factor,ai.counter_bias,ai.retreat_bias,ai.guard_patience,ai.rhythm,ai.advantage_pressure])
		check(not signatures.has(signature),"unique tactical parameters")
		signatures[signature]=true
		ai.configure(p,123,slot)
		check(ai.name_of_style()==title and signature==str([ai.config,ai.pause_factor,ai.counter_bias,ai.retreat_bias,ai.guard_patience,ai.rhythm,ai.advantage_pressure]),"style stable across rounds")
		if slot>=5:
			ai.configure(p,42)
			check(ai.personality_id==slot,"district ID stable without slot")
		var result := simulate(int(p.style),77,45.0,slot)
		check(int(result.attacks)>0,"individual NPC can attack")
		result.erase("recovered")
		results[str(result)]=true
		print(slot," ",title," ",result)
	check(results.size()==30,"all 30 tactical simulations have distinct event counts")
	print("NPC combat AI failures: ",failures)
	quit(0 if failures==0 else 1)
