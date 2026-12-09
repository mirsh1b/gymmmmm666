extends SceneTree
const Crowd=preload("res://npc_crowd.gd")
const G=preload("res://gang_system.gd")
var failures:int=0
func _initialize()->void:
	call_deferred("_run")
func check(ok:bool,line:String)->void:
	if not ok:
		failures+=1
		push_error(line)
func _run()->void:
	var c:=Crowd.new()
	c.become_authority([])
	var s:=G.state(c)
	var w:=G.roster(c.profiles,0)
	var e:=G.roster(c.profiles,1)
	check(w.size()==5 and e.size()==5,"Five permanent members per team")
	check(G.owner(s,0)==0 and G.owner(s,1)==-1 and G.owner(s,2)==1,"Starting territories")
	var id:int=w[0]
	var point:Vector3=c.agents[id].pos
	G.action(c,"solo","gang_join",id,point+Vector3(10,0,0))
	check(G.rank(s,"solo")==-1,"No remote membership")
	G.action(c,"solo","gang_join",id,point)
	check(G.rank(s,"solo")==0,"Recruit accepted")
	G.action(c,"solo","gang_lead",id,point)
	check(G.rank(s,"solo")==0,"No unearned leadership")
	G.award(c,"solo",id,true,"win",0.0)
	check(float(G.member(s,"solo").rep)==0.0,"Empty workout no reputation")
	for i in range(4):
		G.award(c,"solo",id,true,"draw",5.0)
	for i in range(2):
		G.award(c,"solo",int(e[0]),false,"win",8.0)
	G.action(c,"solo","gang_lead",id,point)
	check(G.rank(s,"solo")==3,"Earned leader")
	check(G.credit_treasury(s,0,100,"event:one","Территориальный бой","solo")==100,"Team event funds the shared treasury")
	check(G.credit_treasury(s,0,100,"event:one","Территориальный бой","solo")==0,"Treasury event payout is idempotent")
	check(G.purchase_support(s,"solo",0).contains("Поддержка оплачена"),"Only the earned leader can buy team support")
	check(int(s.treasury[0])==20 and bool(s.treasury_support[0]),"Support purchase debits the correct gang")
	check(G.purchase_support(s,"solo",0).contains("уже оплачена"),"Support cannot be bought twice before a battle")
	G.settle_support(s,1,0)
	check(not bool(s.treasury_support[0]) and is_equal_approx(G.influence_value(s,1),-8.0),"Winning support adds eight territory influence")
	check(G.treasury_description(s,0,"solo").contains("Баланс: 20 ₽"),"Treasury balance and history are readable")
	G.action(c,"host","gang_join",id,point)
	check(G.rank(s,"host")==0,"Independent role")
	check(G.choose_zone(s)==1,"Autonomous meeting prioritises disputed territory")
	check(G.choose_zone(s,0)==2 and G.choose_zone(s,1)==0,"Team request targets weakest district")
	G.record_bout(c,[w[0],w[1]],int(w[0]))
	check(float(s.control[1])==0.0,"Allied bout does not change influence")
	G.record_bout(c,[w[0],e[0]],int(w[0]))
	check(float(s.control[1])==-3.0 and G.owner(s,1)==-1,"Rival arena win gives modest influence")
	G.shift(s,1,1,3.0)
	G.action(c,"solo","gang_train",id,point)
	check(s.request=="training" and float(s.left)==G.REQUEST_LIMIT,"Training request has expiry")
	check(not G.due(c,id),"Training request does not reserve all members")
	check(float(s.next)>G.PREP_WINDOW,"Training gets priority over the next battle")
	G.finish(s,"Reset for battle test")
	var old_kind: String=c.agents[id].social_kind
	c.agents[id].social_kind="chat"
	check(not G.available(c,id),"Conversation cannot be interrupted for a gang battle")
	c.agents[id].social_kind=old_kind
	var a: Dictionary=c.agents[id]
	var old_pos: Vector3=a.pos
	var old_phase: String=a.phase
	var old_duration: float=a.social_duration
	var old_path: Array=a.path.duplicate()
	var center:=Vector3(-22,0,48)
	var arrival_point:=preload("res://gang_battle.gd").start_point(center,0)
	a.pos=arrival_point
	a.phase="rest"
	check(G.gather_member(c,id,arrival_point,center,false),"Arrived member is ready")
	check(a.phase=="social" and a.social_duration>G.GATHER_LIMIT and a.path.is_empty(),"Early arrival waits without entering a workout")
	a.phase="train"
	check(not G.gather_member(c,id,arrival_point,center,true) and a.phase=="train","Gathering never interrupts unrelated training")
	a.pos=old_pos
	a.phase=old_phase
	a.social_kind=old_kind
	a.social_duration=old_duration
	a.path=old_path
	check(G.patrol_point(c,id) is Vector3,"Patrol searches all owned districts")
	G.finish(s,"Result preview")
	check(not G.banner(s).is_empty(),"Result remains visible after completion")
	G.tick(c,G.RESULT_TIME+0.1)
	check(G.banner(s).is_empty(),"Result banner expires")
	G.action(c,"solo","gang_contest",id,point)
	check(s.request=="contest" and float(s.left)==G.REQUEST_LIMIT,"Leader schedules bounded territory match")
	s.kind="battle"
	s.zone=1
	s.ids=w+e
	s.scores=[]
	G.record_bout(c,[w[0],e[0]],int(e[0]))
	check(G.owner(s,1)==-1,"Individual fight cannot transfer territory")
	var b:=preload("res://gang_battle.gd").new()
	root.add_child(c)
	b.setup(c,c.profiles,s.ids,Vector3(-22,0,48),1234)
	check(b.actors.size()==10 and b.alive(0)==5 and b.alive(1)==5,"Ten concurrent fighters")
	for i in range(10):
		check(b.target_for(i)==(i+5 if i<5 else i-5),"Initial matchups distribute opponents")
	var original_state:int=b.fighters[5].state
	b.fighters[5].state=preload("res://combat_fighter.gd").KO
	check(b.target_for(0)!=5 and b.target_for(5)==-1,"Eliminated fighters cannot engage")
	b.fighters[5].state=original_state
	for i in range(240):
		b.step(1.0/60.0)
	check(b.frame().size()==10 and b.clock>3.9,"One real simultaneous simulation")
	check(G.INTERVAL==300.0,"Five minute start interval")
	for i in range(10):
		var target:int=b.target_for(i)
		check(target<0 or (i<5)!=(target<5),"No allied targets")
	for i in range(5):
		b.fighters[i].state=preload("res://combat_fighter.gd").KO
		b.fighters[i].health=0.0
	b.step(1.0/60.0)
	check(b.winner==1,"Team eliminated")
	b.dispose()
	G.shift(s,1,1,45.0)
	G.finish(s,"Result")
	check(G.owner(s,1)==1,"Team result shifts territory")
	var restored:=Crowd.new()
	restored.become_authority(JSON.parse_string(JSON.stringify(c.profiles)),JSON.parse_string(JSON.stringify(c.checkpoint_data())))
	var saved:=G.state(restored)
	check(G.rank(saved,"solo")==3 and G.owner(saved,1)==1,"Checkpoint preserves leadership and territory")
	check(int(saved.treasury[0])==20 and is_equal_approx(float(saved.treasury_bonus[1]),-8.0),"Checkpoint preserves shared treasury and support influence")
	G.action(c,"solo","gang_leave",id,point)
	check(G.rank(s,"solo")==-1 and s.leaders[0]=="","Leave returns leadership")
	restored.free()
	c.free()
	print("Gang system regression: failures=",failures)
	quit(0 if failures==0 else 1)
