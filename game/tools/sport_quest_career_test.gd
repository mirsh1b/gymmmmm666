extends SceneTree
# A private slot, real campus/labels, real ascent/descent input and actual wallet transactions.
const Main=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const Game=preload("res://game.gd")
const Q=preload("res://career/sport_quests.gd")
const DT:=1./60.
var fails:=0
var checks:=0
func ck(value:bool,text:String)->void:
	checks+=1
	if not value:fails+=1;push_error(text)
func _initialize()->void:call_deferred("run")
func start(g)->void:
	g.exercise=0;g.mass=0.;g.grip=0;g.reset_set();g.active=true
func rep(g)->bool:
	var before:int=g.reps
	for f in 480:
		g.dynamic_step(DT,true,false)
		if g.reached_top or g.failed:break
	for f in 300:
		g.dynamic_step(DT,false,false)
		if g.reps>before or g.failed:break
	return g.reps==before+1 and not g.failed
func run()->void:
	var path:="user://sport_quest_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app=Main.instantiate();app.store=Slots.new(path,path+"/absent.json")
	if not app.store.write_slot(0,{"nickname":"Задания QA","height_cm":178,"yard_population":30,"strength":[180,180,180,180,180,180],"endurance":[170,170,170,170,170,170]})==OK:ck(false,"isolated slot");app.free();quit(1);return
	root.add_child(app);await app.start_slot(0);var g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"campus failed to load");quit(1);return
	g.set_process(false);g.set_physics_process(false)
	ck(g.npc_crowd.agents.size()==30 and g.npc_crowd.population_count(g.npc_crowd.profiles)==30,"real 30-resident scene, not synthetic quest fixtures")
	g.open_quest_board()
	ck(g.record_book.visible and g.record_book.sport_quests_open and g.record_book.sport_quest_rows.size()==8,"eight missions reachable through the in-game journal")
	var text:=[]
	for node in g.record_book.find_children("*","Label",true,false):text.append(node.text)
	ck(text.has("Первые десять") and text.has("Лучший спортсмен района"),"actual card titles rendered")
	g.record_book.toggle_sport_quests(false);ck(not g.record_book.sport_quests_open,"normal achievement page preserved")
	g.record_book.hide()
	# Configure an experienced test athlete; no repetitions, records or payouts are injected.
	g.strength.fill(180.);g.endurance.fill(170.);g.grip_strength=180.;g.grip_endurance=170.
	start(g)
	for f in 3:g.dynamic_step(DT,true,false)
	for f in 100:g.dynamic_step(DT,false,false)
	ck(g.reps==0,"physically incomplete attempt did not count");g.finish_set()
	ck(g.sport_quests.receipts.is_empty(),"no reward for partial repetition")
	start(g)
	for i in 2:
		if not rep(g):break
	ck(g.reps==2,"two clean ascent-release cycles");g.finish_set()
	ck(g.sport_quests.best_pull==2 and not g.sport_quests.receipts.has("pb"),"first set establishes a record only")
	start(g)
	for i in 10:
		if not rep(g):break
	ck(g.reps==10,"ten independent clean ascent-release cycles")
	g.finish_set();g.finish_set()
	for id in ["pull10","pb"]:
		ck(g.sport_quests.receipts.has(id) and g.economy.paid_events.has(Q.key(id)),str(id)+" paid exactly through the wallet bridge")
	var balance:int=g.economy.balance
	g.open_quest_board()
	var complete:Array=g.record_book.sport_quest_rows.filter(func(r:Dictionary):return r.done)
	ck(complete.size()==2,"freshly opened journal sees the two earned career results")
	g.record_book.hide()
	ck(g.save_game(),"atomic slot write")
	var second:=Game.new();second.save_store=g.save_store;second.slot_index=0;second.load_game()
	ck(second.sport_quests.receipts==g.sport_quests.receipts and second.economy.balance==balance,"private wallet+receipts reopened with matching totals")
	second.finish_set();ck(second.sport_quests.receipts==g.sport_quests.receipts and second.economy.balance==balance,"reopening and closing no active set cannot mint money")
	g.open_quest_board();ck(g.economy.balance==balance,"opening the quest board is never a reward trigger")
	second.free();app.queue_free();await process_frame
	print("SPORT QUEST CAREER %d checks, %d failures"%[checks,fails]);quit(1 if fails else 0)
