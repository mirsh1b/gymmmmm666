extends SceneTree
const Game=preload("res://game.gd")
const Crowd=preload("res://npc_crowd.gd")
const Slots=preload("res://save_slots.gd")
const Dialogue=preload("res://npc_dialogue.gd")
const STEP=1.0/60.0
var checks:=0
var errors:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:errors+=1;push_error(msg)
func frames(n:=3)->void:
	for t in n:await process_frame
func values(card)->Array:
	var result:=[]
	for cell:Label in card.iron_values:result.append(cell.text)
	return result
func open_records(card)->void:
	card.detail_button.button_pressed=true
	card.detail_kind.select(2);card.detail_kind.item_selected.emit(2)
func _initialize()->void:call_deferred("run")
func run()->void:
	# project_audit creates DvorAudit_<uuid>; CI and direct runs use an
	# explicitly named, temporary data root. No normal career storage is read.
	var user_path:=OS.get_user_data_dir().replace("\\","/")
	if not (user_path.get_file().begins_with("DvorAudit_") or "/dvor-workout-qa." in user_path or "/dvor-npc-card-qa." in user_path):
		printerr("Use an isolated dvor-npc-card-qa.<unique> data root or project_audit.");quit(2);return
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--benchmark"):
		printerr("Run headless or pass --benchmark to keep ordinary resident storage disabled.");quit(2);return
	seed(7082)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var g:=Game.new();g.save_store=Slots.new("user://npc_iron_card_%d"%OS.get_process_id(),"");g.slot_index=-1
	root.add_child(g);g.set_process(false);g.set_physics_process(false)
	var c:Crowd=g.npc_crowd;var card=g.npc_info
	for a:Dictionary in c.agents:a.timer=10000.0
	c.render_roster(c.profiles,c.snapshots());g.start_npc_watch(3);g.update_npc_features(.16)
	ck(g.watch_id==3 and card.visible,"Watching a real Ilya opens the existing card")
	open_records(card);var empty:=["Пока нет записи","Пока нет записи","Пока нет записи"]
	ck(card.iron_details.is_visible_in_tree() and values(card)==empty,"First visit has no fabricated records")
	# Only the time of this scheduled fixture is selected. Strength, load,
	# repetitions and the completed Scott record all come from the normal sim.
	var p:Dictionary=c.profiles[3];p.cursor=Crowd.Origins.plan(p).find(23);p.goal_cursor=0
	c.begin_plan(3,[]);var a:Dictionary=c.agents[3];var kg:=float(a.kg)
	ck(a.ex==23 and a.phase=="walk" and kg>8.,"Ordinary planner selects a feasible loaded EZ")
	for t in 10800:
		c.simulate(STEP,[])
		if a.phase=="rest":break
	var key:="23:%d"%roundi(kg*2.);var reps:=int(p.records.get(key,0))
	ck(a.reps>0 and reps==a.reps and int(p.sets)==1,"Resident completed real set and earned load-specific result")
	c.render_roster(c.profiles,c.snapshots());g.update_npc_features(.16)
	var own_txt:=Dialogue.weight_text({"ex":23,"kg":kg})+" · %d повт."%reps
	ck(values(card)==[empty[0],own_txt,empty[2]],"Actual completed record appears on the same watch card")
	# Detached fixtures cover older/damaged data, never injected into the world.
	var row:Dictionary=c.conversation_data(3).duplicate(true);var q:Dictionary=row.profile
	q.records={"23:71":10,"23:76":2,"23:78":88,"25:48":3,"25:50":10,"22:110":4,"22:1040":3.5,"wrong":982}
	var ledger:Dictionary=q.records.duplicate(true);var original_profiles:Array=c.profiles.duplicate(true);var money:int=g.economy.balance
	card.render(row,true)
	ck(values(card)==["55 кг всего · 4 повт.","38 кг всего · 2 повт.","24 кг на гантель · 3 повт."],"Heavier exact-load reps, no 35.5×10 carryover and no nonexistent bells or EZ weights")
	q.records["23:76"]=5;card.render(row,true)
	ck(card.iron_values[1].text=="38 кг всего · 5 повт.","Live dictionary update invalidates an old display")
	q.records["23:76"]=ledger["23:76"]
	q.records={"22:15":1,"23:999":2,"25:40":NAN,"25:44":-1};card.render(row,true)
	ck(values(card)==empty,"Damaged/invalid old rows produce no score")
	q.erase("records");card.render(row,false);ck(values(card)==["Нет данных","Нет данных","Нет данных"],"Unknown data not presented as an empty lifetime record")
	q.records=ledger.duplicate(true);card.render(row,true)
	for dim in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=dim;await frames()
		for zoom in [0,2]:
			g.hud_text_index=zoom;g.apply_hud_text_scale();card.render(row,true);await frames(5)
			ck(g.hud_root.get_global_rect().grow(1.).encloses(card.get_global_rect()),"Card on screen "+str(dim)+" scale "+str(zoom))
			ck(card.detail_kind.get_item_text(2)=="Результаты в зале" and card.iron_values.size()==3,"Three real keyboard-accessible detail rows")
			for cell:Label in card.iron_values:
				card.detail_scroll.ensure_control_visible(cell);await frames()
				ck(cell.is_visible_in_tree() and card.detail_scroll.get_global_rect().grow(2.).encloses(cell.get_global_rect()),"Result legible by normal scroll at "+str(dim)+" "+cell.text)
	card.render_player(q,row.state,"guest");ck(card.detail_kind.item_count==2 and not card.iron_details.visible and card.detail_kind.selected!=2,"No NPC tab or scores leak to player card")
	g.start_npc_watch(2);g.update_npc_features(.16);open_records(card)
	ck(card.heading.text.contains("Кирилл") and values(card)==empty,"Different resident never inherits Ilya's records")
	card.render({},false);ck(not card.visible and not card.iron_details.visible,"Leaving sight clears former resident")
	ck(q.records==ledger and c.profiles==original_profiles and g.economy.balance==money,"Read-only switching does not write any record, stats or currency")
	ck(Dialogue.weight_text({"ex":23,"kg":35.5})=="35,5 кг всего" and Dialogue.weight_text({"ex":27,"kg":6.})=="6 кг на гантель" and Dialogue.weight_text({"ex":29,"kg":2.5})=="+2.5 кг","Correct EZ/one-bell units; extra ring weight unchanged")
	ck(Dialogue.weight_text({"ex":23,"kg":0.})=="вес неизвестен" and Dialogue.weight_text({"ex":25,"kg":25.})=="вес неизвестен","Impossible live apparatus loads not shown as facts")
	print("NPC iron record card: ",checks," checks, ",errors," failures; actual Ilya ",own_txt);g.free();quit(1 if errors else 0)
