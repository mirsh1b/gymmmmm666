extends SceneTree
const Catalog = preload("res://cosmetic_catalog.gd")
const Economy = preload("res://economy.gd")
const Athlete = preload("res://athlete.gd")
const Remote = preload("res://remote_athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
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
	for pair in [[179.0,3.0,false],[180.0,2.0,false],[180.0,3.0,false],[360.0,8.0,true]]:
		check(e.award_training(pair[0],pair[1],pair[2])==0,"Ordinary holds and reps never print money")
	var rec:={"0:0:0":8.0}
	check(e.award_achievements(rec)==0 and e.award_achievements(rec)==0,"Personal achievements carry no cash")
	check(not e.has_method("award_bout"),"Retired bouts cannot award cash")
	for outcome in ["win","loss","draw"]:
		check(e.award_sport_match(e.new_event_id("casual"),outcome,600.0)==0,"A casual 1×1 does not issue a tournament prize")
	check(e.balance==Economy.START_BALANCE,"No balance drift outside a tournament")
	var prizes:=[[45,32,22],[90,60,45],[165,110,80]]
	var serial:=0
	for tier in range(3):
		for place in range(1,5):
			serial+=1
			var before_cash:int=e.balance
			var pay:int=prizes[tier][place-1] if place<=3 else 12
			check(e.award_competition(serial,tier,place,5.0)==pay and e.balance==before_cash+pay,"Verified tournament tier/placing is paid exactly once")
			check(e.award_competition(serial,tier,place,5.0)==0 and e.balance==before_cash+pay,"Repeated event cannot pay twice")
	check(e.award_competition(1,2,1,9.0)==0,"Old event id cannot replay a larger prize")
	check(e.award_competition(serial+1,2,1,0.0)==0,"No participation prize for standing idle")
	var outfit := [5,5,0,0]
	var before := e.balance
	check(e.outfit_cost(outfit)==240 and e.purchase_outfit(outfit),"Buy optional clothes")
	check(e.balance==before-240 and e.outfit_cost(outfit)==0,"Owned clothes never charged twice")
	check(e.item_price(0,1)==35 and e.item_price(3,5)==60 and e.item_price(3,7)==180,"Expanded cosmetic shop prices")
	check(Economy.recovery_price("drink")==10 and Economy.recovery_price("meal")==18 and Economy.recovery_price("massage")==25,"Recovery service prices")
	var job:=Economy.new()
	job.offer_contract(7,"Сосед",0.0,false,false)
	for i in range(6):
		check(job.advance_contract("training",30.0)==0,"Legacy errands cannot pay virtual currency")
	check(job.balance==Economy.START_BALANCE,"Old dialogue never deposits money")
	check(not e.has_method("begin_gang_request") and not e.snapshot().has("pending_gang"),"New wallets have no retired team API or fields")
	var loaded := Economy.new()
	loaded.restore(e.snapshot(),rec,outfit,360.0)
	check(loaded.balance==e.balance and loaded.outfit_cost(outfit)==0 and loaded.award_achievements(rec)==0,"Economy save roundtrip")
	check(loaded.award_competition(serial,2,1,7.0)==0 and loaded.balance==e.balance,"Reloading the wallet cannot reclaim already paid events")
	check(loaded.transactions.size()>0 and loaded.history_text().contains("ПОСЛЕДНЕЕ"),"Wallet history persists")
	loaded.balance=1
	check(not loaded.purchase_outfit([0,4,0,8]) and loaded.balance==1 and loaded.item_price(1,4)==180,"Insufficient funds atomic")
	loaded.restore(null,{},[5,0,0,0],500.0)
	check(loaded.balance==200 and loaded.item_price(0,5)==0 and loaded.award_training(501.0,8.0,true)==0,"Legacy equipped item and training migration")
	loaded.restore(null,{},[true,{},null,"bad"],NAN)
	check(loaded.training_paid_at==0.0 and loaded.balance==200 and loaded.owned.is_empty(),"Malformed old save cannot create purchases or nonfinite timer")
	loaded.balance=Economy.MAX_BALANCE-3
	check(loaded.award_competition(500,2,1,7.0)==3 and loaded.balance==Economy.MAX_BALANCE,"Tournament payment saturates without overflow")
	check(loaded.award_competition(501,2,1,7.0)==0 and not loaded.spend(-1),"Wallet bounds remain intact")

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
	var model=a.anatomical_model;var other=remote.actor.anatomical_model;var source:Mesh=D7.skin(model).mesh;var colors:Dictionary={}
	for i in range(10):
		var value:=[i,i,i,i];model.set_outfit(value);remote.set_outfit(value)
		check(model.outfit==value and other.outfit==value,"Original stable local and remote outfit IDs")
		check(D7.skin(model).mesh==source and D7.skin(other).mesh==source and model.body.mesh==null,"One real new body; no retired shorts/skin mesh")
		check(model.cz_d7_visual.briefs_materials[0]!=other.cz_d7_visual.briefs_materials[0],"Actual garment material private")
		colors[str(model.cz_d7_visual.briefs_materials[0].albedo_color)]=true
		var source_skin:ShaderMaterial=model.material_slots[0]
		check(bool(source_skin.get_shader_parameter("pants"))==(i in Catalog.LONG_BOTTOMS) and source_skin.get_shader_parameter("pants_color")==Catalog.COLORS[0][i],"Actual D7 fitted long-bottom coverage and color")
		check(int(source_skin.get_shader_parameter("pants_pattern"))==Catalog.BOTTOM_PATTERNS[i] and source_skin.get_shader_parameter("vein_mask") is Texture2D,"Real authored UV coverage/stripe input")
		var shoe:ShaderMaterial=model.material_slots[2]
		check(shoe.get_shader_parameter("fabric_color")==Catalog.COLORS[1][i] and int(shoe.get_shader_parameter("pattern"))==Catalog.SHOE_PATTERNS[i],"Actual trainer material color and pattern")
		var h=model.cz_d7_visual.props
		if i==0:check(not is_instance_valid(h) or (not h.cap.visible and not h.buds.visible),"Default source outfit without hat or audio")
		else:
			check(is_instance_valid(h),"Actual separate D7 headwear model")
			if is_instance_valid(h):
				check(int(h.cap.visible)+int(h.beanie.visible)+int(h.band.visible)+int(h.visor.visible)+int(h.bucket.visible)==1,"Exactly one actual headwear model")
				check(int(h.headphones.visible)+int(h.buds.visible)==1,"Exactly one actual audio accessory")
		a.walk(.016,1.4,[.65,.65,.65,.65,.65,.65])
	check(colors.size()>=8,"Distinct real garment colors; fitted long-bottom surface with loose geometry pending")
	model.set_outfit([0,0,0,0]);check(not model.cz_d7_visual.props.cap.visible and not model.cz_d7_visual.props.buds.visible,"Reset actual D7 outfit")
	for i in range(5):
		check(Catalog.unlocked_outfit(Catalog.npc_outfit({"style":i,"records":{}}),{})==Catalog.npc_outfit({"style":i,"records":{}}),"NPC starters unlocked")
	a.queue_free()
	remote.queue_free()
	await process_frame
	print("Wardrobe failures: ",failures," (",checks," checks)")
	quit(0 if failures==0 else 1)
