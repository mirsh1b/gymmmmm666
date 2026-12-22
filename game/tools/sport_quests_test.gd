extends SceneTree
# Tables below exercise rejection/validation in isolation; a second script tests real physical sets and saves.
const Q=preload("res://career/sport_quests.gd")
const Runtime=preload("res://career/quest_runtime.gd")
const Wallet=preload("res://economy.gd")
const Meet=preload("res://sport_meet.gd")
var checks:=0
var bad:=0

func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(msg)

func result(discipline:String,tier:int,player:int,enemies:Array)->Dictionary:
	# Use the shipped competition model's actual rankings and finalization, not guessed placements.
	var m=Meet.new();m.clock=40. if discipline=="Воркаут" else 160.
	m.registered=tier;m.station=1;m.entered=true
	ck(m.record_set(1,m.ex(),m.kg(),0,player),"engine accepts the enrolled discipline")
	var r:=[]
	for i in enemies.size():r.append({"id":i,"name":"Участник","score":enemies[i][0],"done":enemies[i][1]})
	m.observe(r)
	ck(m.settle(Wallet.new(),"Тест",true),"actual table sealed")
	return m.last

func _initialize()->void:
	var q=Q.new();var w=Wallet.new()
	ck(q.rows().size()==8 and q.rows(false)[2].hint.contains("недоступно"),"eight concrete milestones; unavailable mentor is honest")
	q.set_completed(0,0.,10,0.,0.,0.,10.,false,w)
	ck(q.receipts.is_empty(),"zero verified units never award")
	q.set_completed(0,10.,12,0.,12.,0.,12.,false,w)
	ck(not q.receipts.has("pull10") and not q.receipts.has("pb"),"weighted effort and first mark are not the two milestones")
	q.set_completed(0,0.,9,0.,9.,0.,9.,false,w)
	ck(q.best_pull==9 and not q.receipts.has("pull10"),"9/10 progress (noncumulative)")
	q.set_completed(0,0.,10,0.,10.,9.,10.,false,w)
	ck(q.receipts.pull10==35 and q.receipts.pb==35,"10 in one set and improved existing exact mark")
	q.set_completed(18,0.,1,0.,1.,0.,1.,false,w)
	ck(not q.receipts.has("muscle_up"),"kip is not strict muscle up")
	q.set_completed(2,0.,1,0.,1.,0.,1.,false,w)
	ck(q.receipts.has("muscle_up"),"strict muscle up")
	var same:int=w.balance
	q.set_completed(0,0.,16,0.,16.,10.,16.,false,w)
	ck(w.balance==same,"no repeat award")
	var heat=result("Воркаут",2,3,[[3,true],[2,false]])
	q.meet_completed(heat,w)
	ck(not q.receipts.has("rival") and q.district_wins==0,"tie and unfinished NPC not a district win")
	q.set_completed(6,60.,3,0.,3.,0.,3.,true,w)
	ck(q.prep_kinds==1,"tournament performance cannot double as preparation")
	q.set_completed(6,60.,3,0.,3.,0.,3.,false,w)
	var beginner:=result("Воркаут",0,1,[[2,true]])
	q.meet_completed(beginner,w);ck(not q.receipts.has("prep"),"an earlier official result cannot retroactively finish preparation")
	q.enrolled(int(beginner.id),w);q.meet_completed(beginner,w)
	ck(q.receipts.has("prep") and not q.receipts.has("rival"),"authentic positive result after both kinds of training")
	q.meet_completed(result("Зал",2,4,[[2,true],[4,true]]),w)
	ck(q.receipts.has("rival") and q.district_wins==0,"beats a real seeded competitor but tied first is not champion")
	q.meet_completed(result("Зал",2,5,[[2,true],[4,false]]),w)
	ck(q.district_wins==0,"unfinished field cannot confer a title")
	q.meet_completed(result("Зал",2,5,[[2,true],[4,true]]),w)
	ck(q.district_wins==2 and not q.receipts.has("district"),"one discipline is not the district title")
	q.meet_completed(result("Воркаут",2,9,[[2,true],[4,true]]),w)
	ck(q.receipts.has("district") and q.district_wins==3,"two real sole wins")
	q.social_counters("guest:A",{"mentor":-1,"together":-1},w)
	q.social_counters("guest:A",{"mentor":7,"together":5},w)
	q.social_counters("host:A",{"mentor":90,"together":100},w)
	ck(not q.receipts.has("mentor") and not q.receipts.has("together"),"old guest history/other roles cannot pay")
	q.social_counters("host:A",{"mentor":91,"together":100},w)
	ck(q.receipts.has("mentor") and not q.receipts.has("together"),"new role-attributed mentor proof only")
	var x=Runtime.new();x.start_shared(3)
	var d={"id":3,"shared":true,"role":"host","phase":"done","player_score":3.,"npc_score":2.}
	x.observe_duel(q,d,"host",w,.2)
	ck(not q.receipts.has("together"),"stale already-finished local duel cannot pay")
	d.phase="player";x.observe_duel(q,d,"host",w,.2);d.phase="done";d.npc_score=0.;x.observe_duel(q,d,"host",w,.2)
	ck(not q.receipts.has("together"),"zero NPC output not a joint workout")
	q.social_counters("host:A",{"mentor":91,"together":101},w)
	ck(q.receipts.size()==8,"all eight awards genuinely recognized")
	var restored=Q.new();var money=Wallet.new();money.restore(w.snapshot(),{},[],0.);restored.restore(q.snapshot(),{},money)
	var before:int=money.balance
	for id in Q.IDS:restored.award(id,money)
	restored.social_counters("host:A",{"mentor":99,"together":196},money);restored.meet_completed(heat,money)
	ck(money.balance==before and restored.snapshot()==q.snapshot(),"reopen/replay keeps every receipt and wallet")
	for i in 270:money.credit_once("unrelated:"+str(i),1,"Другое")
	var long_save=Q.new();long_save.restore(restored.snapshot(),{},money);var aged:int=money.balance
	for id in Q.IDS:long_save.award(id,money)
	ck(money.balance==aged,"permanent receipts outlive the 256-event rolling wallet")
	var old=Q.new();var empty=Wallet.new();old.restore(null,{"0:0:0":10,"2:0":1},empty)
	ck(old.receipts=={"pull10":0,"muscle_up":0} and empty.balance==Wallet.START_BALANCE,"historical records visible without surprise payout")
	var stale=Q.new();stale.restore({}, {},w);ck(stale.receipts.size()==8,"wallet protects against partial quest restore")
	var cup=Q.new();var cw=Wallet.new();var du={"phase":"done","confirmed":true,"more":false,"mode":104,"player_score":5.,"npc_score":4.,"rounds":[{"id":4,"player":9.,"npc":5.},{"id":1,"player":6.,"npc":3.},{"id":2,"player":5.,"npc":4.}]}
	du.confirmed=false;cup.cup_completed(du,cw);du.confirmed=true;du.rounds[1].id=4;cup.cup_completed(du,cw)
	ck(cup.receipts.is_empty(),"unconfirmed or repeated opponents rejected")
	du.rounds[1].id=1;cup.cup_completed(du,cw)
	ck(cup.receipts.has("rival") and not cup.receipts.has("district"),"official final proves rival, not both district disciplines")
	print("SPORT QUESTS %d checks, %d failures"%[checks,bad]);quit(1 if bad else 0)
