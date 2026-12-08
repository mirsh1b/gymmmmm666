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
	check(w.size()==3 and e.size()==3,"Three permanent members per team")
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
	s.kind="contest"
	s.zone=1
	s.ids=[w[0],w[1],e[0],e[1]]
	s.scores=[-1.0,-1.0]
	G.record_bout(c,[w[0],e[0]],int(e[0]))
	check(G.owner(s,1)==-1,"Single result not enough")
	G.record_bout(c,[w[0],e[0]],int(e[0]))
	check(float(s.scores[1])<0.0,"Duplicate result rejected")
	G.record_bout(c,[w[1],e[1]],int(e[1]))
	check(G.owner(s,1)==1 and s.kind=="","Real series shifts ownership")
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
