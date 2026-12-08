extends SceneTree
const F = preload("res://combat_fighter.gd")
var failures := 0

func check(condition: bool, note: String) -> void:
	if not condition:
		failures += 1
		push_error(note)

func _initialize() -> void:
	var p = F.new()
	var q = F.new()
	p.configure({})
	q.configure({})
	check(p.begin(F.QUICK),"quick must start")
	check(not p.begin(F.HEAVY),"no animation cancel")
	check(p.tick(0.10)==F.IDLE,"windup must not hit")
	check(p.tick(0.10)==F.QUICK,"contact emits once")
	check(p.tick(0.10)==F.IDLE,"no duplicate contact")
	p.tick(1.0)
	check(p.state==F.IDLE,"recovery ends")
	q.set_guard(true)
	check(q.receive(p.attack_damage(F.QUICK),false)=="block","guard")
	check(q.health>95.0 and q.stamina<q.max_stamina,"chip and guard cost")
	q.set_guard(false)
	check(q.begin(F.DODGE),"dodge")
	q.tick(q.duration*0.3)
	var before: float = q.health
	check(q.receive(20.0,true)=="dodge" and q.health==before,"dodge contact")
	q.tick(1.0)
	check(q.receive(200.0,true)=="ko" and q.health==0.0,"KO")
	check(not q.begin(F.QUICK),"no attack after KO")
	check(F.in_range(Vector3.ZERO,0.0,Vector3(0,0,-1),F.QUICK),"forward hit")
	check(not F.in_range(Vector3.ZERO,0.0,Vector3(0,0,1),F.QUICK),"rear miss")
	check(not F.in_range(Vector3.ZERO,0.0,Vector3(0,0,-2),F.HEAVY),"range miss")
	var trained = F.new()
	trained.configure({"strength":[90,90,90,90,90,90],"endurance":[90,90,90,90,90,90],"power":90,"mass":80})
	check(trained.damage_scale>p.damage_scale and trained.max_stamina>p.max_stamina,"training matters")
	var tired = F.new()
	tired.configure({"fatigue":[100,100,100,100,100,100]})
	check(tired.stamina<p.max_stamina and tired.damage_scale<p.damage_scale,"fatigue matters")
	p.configure({})
	p.stamina=2.0
	check(not p.begin(F.HEAVY),"no negative stamina")
	p.tick(2.0)
	check(p.stamina>2.0,"regeneration")
	p.set_guard(true)
	p.stamina=5.0
	check(p.receive(40.0,true)=="hit" and p.state==F.STAGGER,"guard break")
	p.configure({})
	p.health=73.0
	check(p.receive(22.0,true)=="down" and p.state==F.DOWN,"Strong clean hit causes knockdown")
	check(not p.begin(F.QUICK) and p.movement_factor()==0.0,"Downed fighter cannot attack or move")
	check(p.receive(11.0,false)=="miss","Standing strike cannot hit ground state")
	check(p.receive_finish(18.0)=="miss","Follow-up requires ground contact")
	p.ko_landed=true
	p.tick(0.8)
	check(p.can_finish(),"Ground window opens")
	check(p.receive_finish(18.0)=="ground_hit" and p.health>0.0,"One follow-up uses remaining health")
	check(p.receive_finish(18.0)=="miss","Cannot spam ground strikes")
	p.tick(F.DOWN_TIME)
	check(p.state==F.GETUP,"Knockdown transitions to get-up")
	p.tick(F.GETUP_TIME)
	check(p.state==F.IDLE,"Fighter stands again")
	p.configure({})
	p.receive(11.0,false)
	check(p.balance<1.0 and p.state==F.STAGGER,"Every clean hit affects balance")
	p.balance=0.10
	check(p.receive(11.0,false)=="down","Accumulated light hits can cause knockdown")
	p.configure({})
	p.set_guard(true)
	check(p.receive(20.0,true)=="block" and p.balance==1.0,"Successful block protects balance")
	print("Combat unit tests: ",failures," failures")
	quit(0 if failures==0 else 1)
