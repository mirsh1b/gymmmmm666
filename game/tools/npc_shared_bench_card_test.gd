extends "res://tools/shared_path_test.gd"
## Reuse the same input/ordinary 30-resident world stepping as the partner-route witness.
const InviteCard=preload("res://npc_dialogue.gd")
func near_partner(g,id:int)->bool:
	var c=g.npc_crowd;var pt:Vector3=c.actors[id].position
	for offset in [Vector3.BACK,Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD]:
		var place:Vector3=pt+offset*1.14
		if not g.walk_static_blocked(place) and c.clear_view(pt,place):
			to(g,place)
			if g.nearby_npc()==id:return true
	return false
func talk(g,id:int)->bool:
	if not near_partner(g,id):return false
	tap(g,KEY_G)
	for t in 13:
		if g.npc_dialogue.visible and g.npc_dialogue.target_id==id and not g.npc_dialogue.waiting:return true
		world(g,.20)
	return false
func finish(app)->void:
	app.queue_free();await process_frame
	print("SHARED BENCH CARD ",checks," checks, ",bad," failures");quit(1 if bad else 0)
func run()->void:
	var path:=OS.get_user_data_dir().replace("\\","/")
	if not (path.get_file().begins_with("DvorAudit_") or "/dvor-workout-qa." in path or "/dvor-npc-card-qa." in path):
		printerr("Use a named synthetic dvor-npc-card-qa.<unique> data root or project_audit.");quit(2);return
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--benchmark"):
		printerr("Run headless or pass --benchmark, not a normal career.");quit(2);return
	seed(92176)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var dir:="user://shared_records_%d"%OS.get_process_id()
	var app:=Startup.new();app.store=Slots.new(dir,dir+"/unused.json");root.add_child(app);await process_frame;await app.start_slot(0,"Саша")
	var g=app.game;var c=g.npc_crowd;var p=g.npc_dialogue
	g.set_process(false);g.set_physics_process(false);c._render_local_roster(true)
	for a in c.actors:
		if is_instance_valid(a):a._process(DT)
	var id:=-1
	for i in [1,2,3,4,0]:
		if Train.can_train(c.profiles[i],6,20.) and talk(g,i):id=i;break
	ck(id>=0 and p.visible,"Physical G opens a genuine nearby resident invitation")
	if id<0:await finish(app);return
	p.sports[2].pressed.emit();ck(p.selected_ex==6 and p.mark.text.count("пока нет записи")==2 and p.common_weight.disabled,"Two empty career logs are not zeroes or a suggested weight")
	# Voluntarily complete the existing ordinary partner practice: the new UI
	# never awards either record. Both characters still lift the actual empty bar.
	p.bench_input.value=20.;p.together.grab_focus();tap(g,KEY_ENTER);await process_frame
	ck(c.duel_active() and c.duel.shared and c.duel.ex==6 and c.duel.kg==20.,"Separate ordinary confirmation starts real partner set")
	if not c.duel_active():await finish(app);return
	var station:int=c.duel.station;var entry:=Layout.center(station)+Vector3.BACK*1.25
	if g.watch_id>=0:tap(g,KEY_V)
	# Keep the player at the original conversation point during the NPC turn;
	# moving into the only narrow approach would correctly cancel the set.
	var at_bench:=false;var witness_reps:=0
	c.collect_humans()
	for tick in 750:
		var actor:Dictionary=c.agents[id]
		at_bench=at_bench or (actor.phase=="train" and actor.station==station)
		witness_reps=maxi(witness_reps,int(actor.reps))
		if c.duel.phase in ["ready","cancelled","done"]:break
		for substep in 12:c.simulate(DT,g.remote_occupied_stations())
	c._render_local_roster(true)
	for actor in c.actors:
		if is_instance_valid(actor):actor._process(.2)
	var their_best:int=int(c.profiles[id].records.get("6:40",0))
	print("BENCH_PARTNER ",id," ",c.duel.phase," actual ",witness_reps," ledger ",their_best)
	ck(c.duel.phase=="ready" and at_bench and their_best>0 and their_best==witness_reps and int(c.duel.npc_score)==their_best,"NPC's walked and completed real 20 kg set becomes the other record")
	if c.duel.phase!="ready":await finish(app);return
	if g.watch_id>=0:tap(g,KEY_V)
	# Position only the test player at the assigned bench after the lane is released.
	to(g,entry);tap(g,KEY_E)
	ck(g.mounted and g.station_id==station and c.duel.phase=="player" and g.mass==20.,"Real E mounts assigned shared bench and exact mass")
	if not g.mounted:await finish(app);return
	for t in 100:g._physics_process(DT)
	key(g,KEY_SPACE,true)
	for t in 450:
		if g.reached_top or g.failed:break
		g._physics_process(DT)
	key(g,KEY_SPACE,false)
	for t in 300:
		if g.reps>0 or g.failed:break
		g._physics_process(DT)
	var own_best:=int(g.records.get("6:40",0))
	tap(g,KEY_E)
	ck(own_best>0 and c.duel.phase=="done" and int(c.duel.player_score)==own_best,"Player's successful actual rep creates own record")
	print("BENCH_PLAYER actual ",own_best," paid balance ",g.economy.balance," phase ",c.duel.phase)
	world(g,2.)
	if c.duel.phase=="done":c.dismiss_duel()
	c._render_local_roster(true)
	for a in c.actors:
		if is_instance_valid(a):a._process(DT)
	ck(talk(g,id),"Physical G reopens the same real partner after the set")
	if not p.visible:await finish(app);return
	p.select_sport(6)
	ck(p.bench_input.value==50. and not p.common_weight.disabled and p.common_weight.text.contains("20 кг") and p.mark.text.count("пока нет записи")==2,"Two 20-kg records never spill into default 50 kg")
	var ours:Dictionary=g.records.duplicate(true);var theirs:Dictionary=c.profiles[id].records.duplicate(true)
	var money:Dictionary=g.economy.snapshot().duplicate(true);var occupied:Array=c.occupied().duplicate();var sent:=[]
	p.shared_requested.connect(func(_i,_e,_k):sent.append(true));p.duel_requested.connect(func(_i,_e,_k):sent.append(true))
	p.common_weight.grab_focus();tap(g,KEY_ENTER);await process_frame
	ck(p.bench_input.value==20. and p.mark.text.contains("Вы: %d повт."%own_best) and p.mark.text.contains("Соперник: %d повт."%their_best),"Real Enter prefills highest common bar and shows both earned counts")
	ck(p.visible and p.common_weight.has_focus() and not c.duel_active() and c.occupied()==occupied and sent.is_empty() and g.economy.snapshot()==money and ours==g.records and theirs==c.profiles[id].records,"Prefill sends no request/reservation, reward or state write")
	for dim in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=dim
		for i in 4:await process_frame
		for cell:Control in [p.mark,p.common_weight]:
			p.body_scroll.ensure_control_visible(cell);await process_frame
			ck(p.body_scroll.get_global_rect().grow(2.).encloses(cell.get_global_rect()),"Both results and button readable at "+str(dim))
		ck(p.dialogue_shell.get_global_rect().grow(1.).encloses(p.send.get_global_rect()),"Separate invitation confirmation still in view")
	to(g,Vector3(32,0,38));g.update_player_conversation(.2)
	ck(not p.visible and not p.local_records.is_valid() and p.mark.text=="" and sent.is_empty(),"Losing contact closes menu without keeping private records or sending")
	# Detached old/damaged snapshots validate intersection and exact conditions.
	var peer:={"id":7,"profile":{"name":"Тест","records":{"0:0:1":12,"0:0:0":4,"4:0":5.86,"6:80":3,"6:120":2,"6:110":9,"6:995":12,"6:124":16,"6:130":3.5,"6:160":1.e32}}}
	var mine:={"6:80":7,"6:120":4,"6:125":2,"6:995":20,"6:124":8,"6:130":7,"6:160":19,"0:0:2":9,"4:0":9.22}
	var detached:=InviteCard.new();root.add_child(detached)
	detached.open_for(7,func():return peer,false,func():return mine)
	ck(detached.mark.text.contains("Вы: пока нет записи") and detached.mark.text.contains("Соперник: 4 повт."),"Nonstandard pull grip never leaks into standard result")
	detached.select_sport(4);ck(detached.mark.text.contains("9.2 с") and detached.mark.text.contains("5.8 с") and not detached.common_weight.visible,"Hold records remain fractional seconds")
	detached.select_sport(6);detached.apply_common_weight()
	ck(detached.bench_input.value==60 and detached.mark.text.contains("Вы: 4 повт.") and detached.mark.text.contains("Соперник: 2 повт."),"Greatest exact intersection excludes higher one-sided, unbuildable and fractional-rep records")
	mine.clear();detached.bench_input.value=45;detached.apply_common_weight()
	ck(detached.bench_input.value==45 and detached.common_weight.disabled,"Removed records cannot prefill a stale suggestion")
	peer.id=6;detached.apply_common_weight();ck(detached.mark.text.contains("недоступны") and not detached.common_weight.visible,"Changed source identity cannot supply another person's records")
	detached.close_dialogue();peer.id=7;detached.open_for(7,func():return peer)
	ck(detached.mark.text.contains("соперника") and not detached.common_weight.visible,"Legacy card with no local reader preserves original single mark")
	detached.queue_free();await finish(app)
