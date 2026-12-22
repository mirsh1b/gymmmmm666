extends RefCounted
const R=preload("res://competition/rules.gd")

static func career(c):
	if not is_instance_valid(c.owner_game) or not "sport_meet" in c.owner_game: return null
	return c.owner_game.sport_meet.meet.contest_career

static func clock(c) -> float:
	if not is_instance_valid(c.owner_game) or not "sport_meet" in c.owner_game: return 0.
	return c.owner_game.sport_meet.meet.clock

static func calendar(c, mode:int, participant:String, save:bool=false) -> bool:
	if mode not in [R.WEEKLY,R.SEASON]: return true
	var scope:=str(preload("res://meet_residents.gd").scope(c))
	var key:=participant+":"+str(mode)
	var stamp:=R.week(clock(c)) if mode==R.WEEKLY else R.season(clock(c))
	var book:Dictionary=c.agents[0].get("contest_calendar",{})
	if book.get("scope","")!=scope: book={"scope":scope}
	if int(book.get(key,0))>=stamp: return false
	var local=career(c)
	if participant==c.role_key() and local!=null and not local.eligible(mode,clock(c)): return false
	if save:
		book[key]=stamp;c.agents[0].contest_calendar=book
		if participant==c.role_key() and local!=null: local.mark_start(mode,clock(c))
	return true

static func seeds(c,first:int) -> Array:
	var choices:Array=[]
	var stats=career(c)
	for i in c.agents.size():
		if i==first: continue
		var a:Dictionary=c.agents[i]
		if a.get("away",false) or a.get("population_absent",false) or a.get("phase","") not in ["rest","social","walk"] or c.protected_resident(i): continue
		var pts:=int(stats.points.get(str(i),0)) if stats!=null else 0
		choices.append({"id":i,"points":pts})
	choices.sort_custom(func(a,b):return a.points>b.points or (a.points==b.points and a.id<b.id))
	if choices.size()<2: return []
	return [first,int(choices[1].id),int(choices[0].id)]

static func settle(d:Dictionary) -> void:
	var mode:=int(d.get("mode",d.ex))
	var rounds:Array=d.get("rounds",[])
	rounds.append({"id":int(d.id),"name":str(d.name),"ex":int(d.ex),"player":float(d.player_score),"npc":float(d.npc_score)})
	d.rounds=rounds
	d.more=rounds.size()<3 and (mode==R.MEDLEY or (mode in [R.WEEKLY,R.SEASON] and d.player_score>d.npc_score))
	d.phase="done"
	d.confirmed=true

static func summary(d:Dictionary) -> String:
	var mode:=int(d.get("mode",d.ex))
	var rounds:Array=d.get("rounds",[])
	if mode==R.MEDLEY:
		return "Многоборье: %.1f : %.1f очков · этап %d/3"%[R.count_points(rounds,true),R.count_points(rounds,false),int(d.get("leg",0))+1]
	if mode in [R.WEEKLY,R.SEASON]:
		var bracket:=PackedStringArray()
		for i in 3:
			var ids:Array=d.get("seeds",[])
			var names:Array=d.get("seed_names",[])
			if ids.size()!=3: break
			var name:=str(names[i]) if names.size()==3 else "№%d"%(int(ids[i])+1)
			var mark:="✓ " if i<rounds.size() and rounds[i].player>rounds[i].npc else ("× " if i<rounds.size() else "")
			bracket.append(mark+name)
		return "Сетка: "+" → ".join(bracket)
	return ""

static func spectators(c,d:Dictionary) -> int:
	var rival:=int(d.id)
	if rival<0 or rival>=c.agents.size(): return -1
	var target:Vector3=c.agents[rival].pos
	var best:=-1
	var radius:=7.0
	for i in c.agents.size():
		if i==rival or not c.can_chat(i) or float(c.agents[i].get("social_cooldown",0.0))>0.0: continue
		var point:Vector3=c.agents[i].pos
		var dist:=point.distance_to(target)
		if dist>=radius or not c.clear_view(point,target): continue
		radius=dist;best=i
	if best<0:return -1
	var line:="Ничья, по-честному!" if is_equal_approx(d.player_score,d.npc_score) else "Вот это финиш!"
	c.say(best,line,3.0);c.agents[best].social_cooldown=8.
	c.face_point(c.agents[best],target,.1)
	return best
