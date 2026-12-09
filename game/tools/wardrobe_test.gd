extends SceneTree
const Catalog = preload("res://cosmetic_catalog.gd")
const Economy = preload("res://economy.gd")
const Athlete = preload("res://athlete.gd")
const Remote = preload("res://remote_athlete.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func test_economy() -> void:
	var e := Economy.new()
	check(e.balance==200,"Starter balance")
	check(e.item_price(2,4)==0,"Achievement cosmetics stay free")
	check(not e.purchase_outfit([3,0,0,0]),"Locked achievement cosmetics cannot be purchased")
	var unlocked_records := {"6:360":3.0}
	check(e.item_price(1,3)==0 and e.purchase_outfit([0,3,0,0],unlocked_records),"Unlocked achievement cosmetic remains free")
	for category in range(Catalog.ITEMS.size()):
		for item in range(Catalog.item_count(category)):
			if not str(Catalog.REQUIREMENTS[category][item]).is_empty():
				check(e.item_price(category,item)==0,"Achievement cosmetics must remain free")
	check(e.award_training(179.0,3.0,false)==0,"No early training payout")
	check(e.award_training(180.0,2.0,false)==0,"No incomplete training payout")
	check(e.award_training(180.0,3.0,false)==8,"Balanced clean training payout")
	check(e.award_training(180.0,10.0,true)==0,"No duplicate training payout")
	check(e.award_training(359.0,8.0,true)==0,"Training interval remains capped")
	check(e.award_training(360.0,8.0,true)==8,"Valid static hold payout")
	var rec := {"0:0:0":8.0}
	var reward := e.award_achievements(rec)
	check(reward>0 and e.award_achievements(rec)==0,"One-time achievement")
	check(e.award_bout("practice","win","ko",20,false,"practice:1")==0,"No practice prizes")
	check(e.award_bout("ranked","loss","points",0,false,"ranked:1")==0,"No loss prizes")
	check(e.award_bout("ranked","win","forfeit",20,false,"ranked:2")==0,"No forfeit prizes")
	check(e.award_bout("ranked","win","points",0,false,"ranked:3")==0,"No farming zero ELO wins")
	check(e.award_bout("ranked","win","points",16,false,"ranked:4")==62,"Ranked prize")
	check(e.award_bout("ranked","win","points",16,false,"ranked:4")==0,"Official result cannot pay twice")
	check(e.award_bout("cup","win","points",0,true,"cup:1")==440,"Cup prize")
	var duel_id := e.new_event_id("duel")
	check(e.award_street_duel(duel_id,"win",0.0)==10,"Street duel win pays once")
	var next_duel := e.new_event_id("duel")
	check(e.award_street_duel(next_duel,"win",60.0)==0,"Street duel payout cooldown")
	check(e.award_street_duel(next_duel,"win",300.0)==10,"Street duel cooldown expires")
	var outfit := [5,5,0,0]
	var before := e.balance
	check(e.outfit_cost(outfit)==240 and e.purchase_outfit(outfit),"Buy optional clothes")
	check(e.balance==before-240 and e.outfit_cost(outfit)==0,"Owned clothes never charged twice")
	check(e.item_price(0,1)==35 and e.item_price(3,5)==60 and e.item_price(3,7)==180,"Expanded cosmetic shop prices")
	check(Economy.recovery_price("drink")==10 and Economy.recovery_price("meal")==18 and Economy.recovery_price("massage")==25,"Recovery service prices")
	var job := Economy.new()
	var offer := job.offer_contract(7,"Сосед",0.0,false,false)
	check(job.contract.get("type","")=="training" and offer.contains("4 чистых подхода"),"NPC offers a clean training contract")
	for i in range(3):
		check(job.advance_contract("training",30.0)==0,"Contract progress does not pay early")
	check(job.advance_contract("training",30.0)==25 and job.contract.is_empty(),"Contract pays on completion")
	check(job.offer_contract(7,"Сосед",100.0,false,false).contains("через"),"NPC contract cooldown prevents spam")
	var next_offer := job.offer_contract(7,"Сосед",600.0,true,true)
	check(job.contract.get("type","")=="record" and next_offer.contains("личный рекорд"),"Contract rotation offers a different activity")
	check(job.cancel_contract(),"Player can abandon a contract without penalty")
	var duel_offer := job.offer_contract(7,"Сосед",1200.0,true,true)
	check(job.contract.get("type","")=="duel" and duel_offer.contains("спортивной дуэли"),"Contract rotation includes NPC duels")
	check(job.cancel_contract(),"NPC duel contract can be cancelled")
	var ranked_offer := job.offer_contract(7,"Сосед",1800.0,true,true)
	check(job.contract.get("type","")=="ranked" and ranked_offer.contains("рейтинговый"),"Contract rotation includes official fights")
	var gang := Economy.new()
	check(gang.begin_gang_request("contest",1,"guest",1000.0),"Co-op gang request can be tracked locally")
	var gang_copy := Economy.new()
	gang_copy.restore(gang.snapshot(),{},[],0.0)
	check(gang_copy.pending_gang.get("role","")=="guest" and gang_copy.pending_gang.get("team",-1)==1,"Gang request survives profile save")
	gang_copy.mark_gang_seen()
	check(bool(gang_copy.pending_gang.get("seen",false)),"Gang event acknowledgement is retained")
	check(gang_copy.complete_gang_request(65,"Территориальный бой")==65,"Gang win pays")
	check(gang_copy.complete_gang_request(65,"Территориальный бой")==0,"Gang result cannot pay twice")
	gang_copy.clear_gang_request()
	check(gang_copy.pending_gang.is_empty(),"Gang request clears after settlement")
	var loaded := Economy.new()
	loaded.restore(e.snapshot(),rec,outfit,360.0)
	check(loaded.balance==e.balance and loaded.outfit_cost(outfit)==0 and loaded.award_achievements(rec)==0,"Economy save roundtrip")
	check(loaded.transactions.size()>0 and loaded.history_text().contains("ПОСЛЕДНЕЕ"),"Wallet history persists")
	loaded.balance=1
	check(not loaded.purchase_outfit([0,4,0,8]) and loaded.balance==1 and loaded.item_price(1,4)==180,"Insufficient funds atomic")
	loaded.restore(null,{},[5,0,0,0],500.0)
	check(loaded.balance==200 and loaded.item_price(0,5)==0 and loaded.award_training(501.0,8.0,true)==0,"Legacy equipped item and training migration")
	loaded.restore(null,{},[true,{},null,"bad"],NAN)
	check(loaded.training_paid_at==0.0 and loaded.balance==200 and loaded.owned.is_empty(),"Malformed old save cannot create purchases or nonfinite timer")
	check(loaded.credit(9223372036854775807)==Economy.MAX_BALANCE-200 and loaded.balance==Economy.MAX_BALANCE,"Large credit saturates without overflow")
	check(loaded.credit(1)==0 and loaded.spend(-1)==false,"Wallet bounds remain intact")

func _run() -> void:
	test_economy()
	var a := Athlete.new()
	root.add_child(a)
	var remote := Remote.new()
	root.add_child(remote)
	check(Catalog.clean([9,8,7,6])==[9,8,7,6],"new IDs accepted")
	check(Catalog.clean([10,-1,2.5,true])==[0,0,0,0],"invalid IDs rejected")
	check(Catalog.unlocked_outfit([9,9,9,9],{})==[0,0,0,0],"achievement gates")
	check(Catalog.unlocked_outfit([4,4,4,4],{})==[4,4,4,4],"starter expansion")
	for category in range(4):
		check(Catalog.ITEMS[category].size()==Catalog.REQUIREMENTS[category].size() and Catalog.ITEMS[category].size()==Catalog.COLORS[category].size(),"catalog table lengths")
	for i in range(10):
		var value := [i,i,i,i]
		a.anatomical_model.set_outfit(value)
		remote.set_outfit(value)
		check(a.anatomical_model.outfit==value and remote.actor.anatomical_model.outfit==value,"local and remote variants")
		var m: ShaderMaterial = a.anatomical_model.material_slots[0]
		check(bool(m.get_shader_parameter("pants"))==(i in Catalog.LONG_BOTTOMS),"correct shorts/pants classification")
		var outfit_model=a.anatomical_model
		check(outfit_model.material_slots[0]==outfit_model.material_slots[1],"Skin and bottom surfaces use identical continuous waistband material")
		check(outfit_model.body.get_surface_override_material(0)==outfit_model.body.get_surface_override_material(1),"No triangle-defined material edge at waist")
		check(outfit_model.material_slots[0]!=remote.actor.anatomical_model.material_slots[0],"Garment material stays per athlete")
		var h = a.anatomical_model.cosmetic_head
		check(int(h.cap.visible)+int(h.beanie.visible)+int(h.band.visible)+int(h.visor.visible)+int(h.bucket.visible)==(0 if i==0 else 1),"exactly one headwear model")
		check(int(h.headphones.visible)+int(h.buds.visible)==(0 if i==0 else 1),"exactly one audio accessory")
		a.walk(0.016,1.4,[0.65,0.65,0.65,0.65,0.65,0.65])
	# The rest-space garment gate must include the complete authored shorts
	# boundary and must not accidentally color hanging hands or fingers.
	var model=a.anatomical_model
	var old_cloth: PackedInt32Array=model.faces[1]
	for id in old_cloth:
		var v: Vector3=model.base_vertices[id]
		check(v.y<=1.005 and absf(v.x)<0.30,"Original waistband lies inside new continuous coverage")
	for id in range(model.base_vertices.size()):
		var p: Vector3=model.base_vertices[id]
		if p.y>=0.085 and p.y<=1.005:
			check(absf(p.x)<0.30 or absf(p.x)>0.45,"Rest-space garment gate separates body from hands")
	a.anatomical_model.set_outfit([0,0,0,0])
	check(not a.anatomical_model.cosmetic_head.cap.visible and not a.anatomical_model.cosmetic_head.buds.visible,"reset legacy outfit")
	for i in range(5):
		check(Catalog.unlocked_outfit(Catalog.npc_outfit({"style":i,"records":{}}),{})==Catalog.npc_outfit({"style":i,"records":{}}),"NPC starters unlocked")
	a.queue_free()
	remote.queue_free()
	await process_frame
	print("Wardrobe failures: ",failures)
	quit(0 if failures==0 else 1)
