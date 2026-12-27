extends SceneTree
# Pure scheduling and adjudication contract. Real-world score paths are tested
# independently by series_career_test.gd.
const Series=preload("res://sport_series.gd")
const Rules=preload("res://sport_series_rules.gd")
const Legacy=preload("res://sport_meet.gd")
const Controller=preload("res://sport_meet_controller.gd")
const Wallet=preload("res://economy.gd")
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
var checks:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(msg)
func _initialize()->void:
	var distinct:Array=[{}, {}, {}]
	for seed_idx in range(10):
		var seed_key:="career:schedule:%d"%seed_idx
		for event_id in range(1,501):
			for tier in range(3):
				var plan:=Rules.cards(seed_key,event_id,tier);var ids:Array=[]
				for spec in plan:ids.append(int(spec.exercise))
				ck(plan.size()==3 and Rules.clean_cards(plan,tier)==plan and ids[0]!=ids[1] and ids[0]!=ids[2] and ids[1]!=ids[2],"three valid distinct cards")
				ck(tier>0 or ids.all(func(id):return id in [0,5,6,9]),"beginner no muscle up or exit")
				randf();randf();ck(Rules.cards(seed_key,event_id,tier)==plan,"no dependence on global NPC or animation RNG")
				distinct[tier][str(ids)]=true
	ck(distinct[0].size()==24 and distinct[1].size()==120 and distinct[2].size()==210,"all ordered triples in each published pool")
	var w:=Wallet.new();var t:=Series.new();t.seed_key="career:test:1"
	var preview:Array=t.display({},true,"Атлет").tiers[0].plan
	ck(not t.can_join(1,{}) and not t.can_join(2,{}) and t.enroll(0,{},-1) and t.plan==preview,"preview exact frozen signup, difficult gates")
	ck(not t.enroll(0,{},-1) and not t.start_attempt(1),"no double signup or early start")
	var reopened:=Series.new();reopened.seed_key=t.seed_key;reopened.restore(t.snapshot());ck(reopened.plan==t.plan and reopened.id()==1 and reopened.registered==0,"signup survives restart")
	t.advance(36.,w,"Атлет");ck(t.live(),"actual schedule horn")
	var other_preview:Array=t.display({},true,"Атлет").tiers[1].plan
	t.advance(100.,w,"Атлет");ck(t.display({},true,"Атлет").tiers[1].plan==other_preview,"all displayed tier cards stay on registered event")
	ck(t.id()==1 and t.schedule_id()==2 and t.registered==0 and not t.finalized,"overlapping calendar cannot replace live registered event")
	var roster:=[{"id":2,"name":"Рита","score":0.0,"done":false,"attempted":false},{"id":3,"name":"Лев","score":0.0,"done":false,"attempted":false}]
	var start:=w.balance
	for i in range(3):
		t.begin_wait()
		ck(t.accept_field(1,roster),"matching genuine field contract")
		ck(not t.start_attempt(2) and t.start_attempt(1) and not t.start_attempt(1),"one correct lane")
		ck(not t.record_result(1,t.ex(),t.kg()+1.,0,5,5.) and not t.record_result(1,t.ex(),t.kg(),1,5,5.),"wrong load/grip refused")
		var expected:=5.3 if Rules.is_hold(t.ex()) else 5.0
		ck(t.record_result(1,t.ex(),t.kg(),0,5,5.34) and absf(t.actual_score-expected)<.00001 and not t.record_result(1,t.ex(),t.kg(),0,40,40.),"real format, no resubmit")
		t.observe([{"id":2,"name":"Рита","score":2.,"done":true,"attempted":true},{"id":3,"name":"Лев","score":expected,"done":true,"attempted":true}])
		ck(t.all_done() and t.append_round("Атлет") and w.balance==start,"actual round scoring gate, no partial money")
		if i<2:
			t.next_round()
			var saved:=Series.new();saved.seed_key=t.seed_key;saved.restore(t.snapshot())
			ck(saved.plan==t.plan and saved.round_index==i+1 and saved.results.size()==i+1 and saved.roster==t.roster and saved.id()==1,"versioned completed rounds and roster survive save")
			t=saved
	ck(t.close_series(w,"Атлет",true) and t.last.completed and t.last.place==1 and w.balance==start+Wallet.PURSES[0][0],"aggregate tie for first and exact single award")
	ck(not t.close_series(w,"Атлет",true) and w.award_competition(1,0,1,1.)==0,"no payout twice")
	var complete:=Series.new();complete.seed_key=t.seed_key;complete.restore(t.snapshot())
	ck(complete.finalized and complete.last.completed and complete.results.size()==3 and not complete.close_series(w,"Атлет",true),"final result persistent")
	t.advance(110.,w,"Атлет");ck(t.schedule_id()==3 and t.registered<0 and t.last.id==1,"calendar resumes next scheduled registration without erasing result")
	var pending:=Series.new();pending.seed_key="career:pending:1";pending.enroll(0,{},-1);pending.advance(36,w,"Атлет");pending.accept_field(1,roster);pending.start_attempt(1)
	var crash:=Series.new();crash.seed_key=pending.seed_key;crash.restore(pending.snapshot())
	ck(crash.entered and crash.submitted and crash.actual_score==0. and not crash.start_attempt(1),"mid attempt restart cannot retry or invent progress")
	ck(Rules.score(9,99,1.99)==0. and Rules.score(9,0,2.29)==2.2 and Rules.score(0,3,200.0)==3.,"hold threshold and correct units")
	var ctl:=Controller.new();var old:=Legacy.new();old.enroll(0,{},6)
	ctl.restore(old.snapshot(),"career:old:1",false)
	ck(not ctl.meet is Series and ctl.legacy_until_boundary and ctl.meet.registered==0,"legacy entered calendar remains exact format until boundary")
	ctl.meet.advance(120,w,"Атлет");ctl.upgrade_at_boundary();ck(ctl.meet is Series and ctl.meet.id()==2,"legacy upgraded after boundary")
	ctl.restore({}, "career:net:1",true);ck(not ctl.meet is Series and ctl.meet.ex()==0 and not ctl.legacy_until_boundary,"co-op keeps original single format")
	# A truly old slot with no saved identity derives the same preview on
	# two actual loads, even without any autosave in between.
	var dir:="user://series_legacy_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var store:=Slots.new(dir,dir.path_join("never_used.json"))
	var raw:Dictionary={"version":11,"nickname":"Старый атлет","height_cm":191,"strength":[32.,30.,28.,30.,28.,30.],"endurance":[32.,42.,32.,32.,42.,26.]}
	ck(store.write_slot(0,raw)==OK,"old slot fixture")
	var old_a:=Game.new();old_a.save_store=store;old_a.slot_index=0;old_a.load_game()
	var old_b:=Game.new();old_b.save_store=store;old_b.slot_index=0;old_b.load_game()
	ck(old_a.meet_career_key==old_b.meet_career_key and old_a.height_cm==191 and old_b.height_cm==191 and old_a.sport_meet.meet is Series and old_b.sport_meet.meet is Series and not store.read_slot(0).has("meet_career_key"),"old slot key deterministic without auto-write")
	ck(old_a.sport_meet.meet.display({},true,"Атлет").tiers==old_b.sport_meet.meet.display({},true,"Атлет").tiers,"old slot preview identical after real restart")
	old_a.free();old_b.free()
	for file in DirAccess.get_files_at(dir):DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	var missing:=Series.new();missing.seed_key="career:no-opponent:1";missing.enroll(0,{},-1);missing.advance(36.,Wallet.new(),"Атлет");missing.accept_field(1,roster);missing.start_attempt(1);missing.record_result(1,missing.ex(),missing.kg(),0,1,3.)
	missing.observe([{"id":2,"name":"Рита","score":0.,"done":true,"attempted":false},{"id":3,"name":"Лев","score":0.,"done":true,"attempted":false}])
	var empty_wallet:=Wallet.new()
	ck(not missing.append_round("Атлет") and missing.close_series(empty_wallet,"Атлет",false) and empty_wallet.balance==Wallet.START_BALANCE and empty_wallet.award_competition(1,0,1,1.)==0,"unstarted NPCs cannot become imaginary opponent or prize; abort retires event")
	print("SERIES SCHEDULE: ",checks," checks, ",bad," failures; distinct ",[distinct[0].size(),distinct[1].size(),distinct[2].size()])
	quit(1 if bad else 0)
