extends RefCounted
## Per-slot bridge. Strictly reads the local athlete's attributed results, never a remote wallet.
const Model=preload("res://career/sport_quests.gd")
var pending_id:=-1
var saw_active:=false
var waiting:=0.
var clock:=0.

func start_shared(id:int)->void:
	pending_id=id;saw_active=false;waiting=0.

func clear()->void:
	pending_id=-1;saw_active=false;waiting=0.;clock=0.

func observe_duel(q,duel:Dictionary,role:String,wallet,dt:float)->void:
	if pending_id<0:return
	waiting+=dt
	if duel.get("id")!=pending_id or duel.get("shared")!=true or duel.get("role")!=role:
		if waiting>12.:clear()
		return
	var phase:=str(duel.get("phase",""))
	if phase in ["npc","exit","ready","player"]:
		saw_active=true;waiting=0.
	elif phase=="cancelled":
		clear()
	elif phase=="done" and saw_active:
		var player:Variant=duel.get("player_score");var npc:Variant=duel.get("npc_score")
		if (player is int or player is float) and (npc is int or npc is float) and is_finite(float(player)) and is_finite(float(npc)) and player>0 and npc>0:
			q.award("together",wallet)
		clear()
	elif waiting>12.:clear()

func tick(g,dt:float)->void:
	var q=g.sport_quests
	var crowd=g.npc_crowd
	if not is_instance_valid(crowd):return
	var role:String=crowd.role_key()
	if pending_id>=0:observe_duel(q,crowd.duel,role,g.economy,dt)
	clock+=dt
	if clock<0.7:return
	clock=0.
	if crowd.has_method("resident_event_total") and (not q.receipts.has("mentor") or not q.receipts.has("together")):
		var scope:="solo"
		if role!="solo":
			var net=g.online_connection
			if not is_instance_valid(net) or not net.ready_online:return
			scope=str(net.meet_key)
			if scope.is_empty() or scope=="0":return
		var counts:={}
		for id in Model.SOCIAL:
			if not q.receipts.has(id):counts[id]=crowd.resident_event_total(role,Model.SOCIAL[id])
		q.social_counters(role+":"+scope,counts,g.economy)
	if q.dirty:g.save_game() # Failed writes are retried; money+receipt live in one atomic slot.
	if not q.notices.is_empty() and g.toast_time<=0.:
		g.toast="Задание выполнено: "+str(q.notices.pop_front());g.toast_time=4.0
