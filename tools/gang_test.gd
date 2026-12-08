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
	G.action(c,"host","gang_join",id,point)
	check(G.rank(s,"host")==0,"Independent role")
	G.action(c,"solo","gang_contest",id,point)
	check(s.request=="contest","Leader schedules territory match")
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
	G.action(c,"solo","gang_leave",id,point)
	check(G.rank(s,"solo")==-1 and s.leaders[0]=="","Leave returns leadership")
	restored.free()
	c.free()
	print("Gang system regression: failures=",failures)
	quit(0 if failures==0 else 1)
