extends SceneTree
## Real solo slot and physical E controls; calendar advanced through its actual controller.
const Startup := preload("res://startup.gd")
const Slots := preload("res://save_slots.gd")
const Guide := preload("res://ui/walking_guidance.gd")
const Venue := preload("res://district_map.gd")
const Layout := preload("res://station_layout.gd")
const Meet := preload("res://sport_meet.gd")
const Series := preload("res://sport_series.gd")
const PC := preload("res://pc_desktop.gd")
const DT := 1.0/60.0
var checks:=0
var failures:=0

func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",what)

func tap(g:Node,code:Key)->void:
	for down in [true,false]:
		var input:=InputEventKey.new()
		input.physical_keycode=code;input.keycode=code;input.pressed=down
		Input.parse_input_event(input);Input.flush_buffered_events();g._physics_process(DT)

func settle(n:int=5)->void:
	for i in range(n):await process_frame

func to(g:Node,p:Vector3)->void:
	g.walk_pos=p;g.athlete.position=p;g.refresh_hud()

func snapshot(g:Node)->String:
	# Gameplay-state projection before/after presenting hints; no new state
	# fields or clock advancement are allowed from merely observing the HUD.
	return JSON.stringify([g.records,g.physique,g.strength,g.endurance,g.growth,g.mastery,g.nutrition.status(),g.economy.snapshot(),g.sport_meet.meet.snapshot(),g.npc_crowd.occupied(),g.all_occupied_stations(),g.walk_pos,g.athlete.position]).sha256_text()

func geometry(g:Node)->bool:
	var cap:Control=g.contract_label
	var tools:Control=g.hud_tools
	var inner:Control=g.workout_wallet_row.get_parent()
	var a:Rect2=cap.get_global_rect()
	var b:Rect2=tools.get_global_rect()
	var c:Rect2=inner.get_global_rect()
	print("WALK_GEOMETRY label=",a," tools=",b," inner=",c," root=",g.hud_root.get_global_rect()," lines=",cap.get_line_count()," parent=",cap.get_parent().name," font=",cap.get_theme_font_size("font_size")," scale=",root.get_stretch_transform().get_scale()," text=",cap.text)
	return cap.is_visible_in_tree() and tools.is_visible_in_tree() and b.grow(2.).encloses(a) and c.grow(2.).encloses(a) and g.hud_root.get_global_rect().grow(2.).encloses(b) and cap.get_line_count()<=4 and float(cap.get_theme_font_size("font_size"))*root.get_stretch_transform().get_scale().y>=12.5

func run()->void:
	# Pure geometry and legacy/network readout boundaries, no fake world state.
	ck(Guide.time_seconds(120.000000000001)==120 and Guide.time_seconds(120.01)==121,"Countdown handles exact floating boundary without adding a fake second")
	ck(Guide.bearing(Vector3.ZERO,Vector3(0,0,-10),0.).arrow=="↑","Forward at yaw zero")
	ck(Guide.bearing(Vector3.ZERO,Vector3(0,0,-10),PI/2).arrow=="→","Same target after rotating camera")
	ck(is_equal_approx(float(Guide.bearing(Vector3.ZERO,Vector3(3,120,4),0.).distance),5.),"Distance measured horizontally, not an invented path")
	var free:=Guide.nearest_hang(Vector3.ZERO,0.,[],[])
	ck(free.station==0 and free.target==Layout.center(0),"Nearest real pull-up location")
	var busy:=Guide.nearest_hang(Vector3.ZERO,0.,[0],[3])
	ck(busy.station>=0 and busy.station!=0 and busy.station!=3 and Layout.station_type(busy.station)==0,"Occupied and reserved bars excluded")
	var all:Array=[]
	for sid in range(Layout.TYPES.size()):
		if Layout.station_type(sid)==0:all.append(sid)
	ck(Guide.nearest_hang(Vector3.ZERO,0.,all,[]).station==-1,"No false free claim with every bar occupied")
	var legacy:=Meet.new()
	var net:=Guide.schedule_hint(legacy,Venue.GATE,0.,true,true)
	ck(net.text.contains("1 раунд") and not net.text.contains("3 дисциплины") and net.help.contains("В сети действует один зачётный раунд"),"Co-op actual one-round model, not local series")
	ck(Guide.schedule_hint(legacy,Venue.GATE,0.,true,false).phase=="sync","No guessed network calendar before server synchronization")
	ck(Guide.schedule_hint(legacy,Venue.GATE,0.,false,true).help.contains("прежним правилам"),"Existing solo one-round save retains its format")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_factor=.85
	root.size=Vector2i(800,600)
	seed(42872)
	var app:=Startup.new()
	var folder:="user://walking_guide_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(folder,folder.path_join("unused.json"))
	root.add_child(app);await settle();await app.start_slot(0,"Спортсмен")
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		ck(false,"Real fresh slot did not reach yard");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	g.hud_text_index=2;g.apply_hud_text_scale()
	g.refresh_hud();await settle(8)
	var state_digest:=snapshot(g)
	var data:=Guide.describe(g)
	var sid:int=data.hang_station
	ck(g.walk_pos==Venue.GATE and g.records.is_empty() and g.economy.balance==200 and g.nutrition.kcal==2400.,"Actual unmodified career starts at gate")
	ck(is_equal_approx(float(PC.HUD_TEXT[g.hud_text_index]),1.3) and root.size==Vector2i(800,600),"800x600 at actual 130% text")
	ck(sid>=0 and not g.all_occupied_stations().has(sid) and not g.npc_crowd.meet_lane_reserved(sid) and data.hang_target==Layout.center(sid),"Live hint selects an actually free bar")
	var distance:float=Vector2(g.athlete.position.x-data.hang_target.x,g.athlete.position.z-data.hang_target.z).length()
	var nearest:=true
	for index in all:
		if not g.all_occupied_stations().has(index) and not g.npc_crowd.meet_lane_reserved(index):
			var other:=Layout.center(index)
			nearest=nearest and distance<=Vector2(g.athlete.position.x-other.x,g.athlete.position.z-other.z).length()+.0001
	ck(nearest,"Actual free candidate is the closest current physical bar")
	ck(data.tournament.phase=="registration" and data.tournament.seconds==36 and g.contract_label.text.contains("вис 15 с") and g.contract_label.text.contains("36 с"),"Real gate HUD tells initial exercise and open registration")
	ck(g.contract_label.tooltip_text.contains("1×1 без денежных призов") and g.contract_label.tooltip_text.contains("все 3"),"No money confusion; local series requires three")
	ck(geometry(g) and g.contract_label.get_parent()!=g.workout_wallet_row,"Two-line advice fits actual small walking dock")
	for i in range(10):g.refresh_hud()
	ck(snapshot(g)==state_digest,"Repeated guidance changes no game state or countdown")
	# Explicit saved-record projection only (not claiming a performed exercise).
	var first_records:Dictionary=g.records.duplicate(true)
	g.records["9:0"]=15.0;g.refresh_hud()
	ck(Guide.describe(g).hang_station==-1 and g.contract_label.text.contains("20 отжиманий") and g.contract_label.text.contains("F"),"A previously earned first goal advances advice to authentic floor practice")
	g.records=first_records;g.refresh_hud()
	if OS.get_cmdline_user_args().has("--geometry-only"):
		app.queue_free();await settle();print("WALK_GUIDANCE_GEOMETRY ",checks," checks, ",failures," failures");quit(1 if failures else 0);return
	# No remote activation, acceptance or teleport; E at the gate is inert.
	tap(g,KEY_E)
	ck(not g.mounted and not g.competition_panel.visible and g.sport_meet.meet.registered<0,"E at the gate cannot mount or register remotely")
	# Actual nearest player apparatus and a normal E mount; while mounted the
	# walking line is suppressed without removing the normal exercise controls.
	to(g,Layout.center(sid)+Vector3(0,0,1.05))
	tap(g,KEY_E)
	for i in range(90):g._physics_process(DT)
	g.refresh_hud()
	ck(g.mounted and g.station_id==sid and g.exercise==9,"E on directed station enters actual hang")
	ck(Guide.describe(g).is_empty() and not g.contract_label.text.contains("Турнир ("),"Advice suppressed on apparatus")
	tap(g,KEY_E)
	for i in range(100):g._physics_process(DT)
	to(g,Venue.GATE)
	g.open_pause_menu();await settle()
	var clock_before:float=g.sport_meet.meet.clock
	g.sport_meet.tick(5.)
	ck(not g.hud_tools.is_visible_in_tree() and Guide.describe(g).is_empty() and g.sport_meet.meet.clock==clock_before,"Offline pause hides advice and keeps the actual calendar paused")
	g.close_pause_menu();await settle();g.refresh_hud()
	# A synthetic active legacy task tests precedence without granting rewards.
	var offer:String=g.economy.offer_contract(0,"Тест",g.total_training,true)
	g.refresh_hud();await settle()
	var task_digest:=snapshot(g)
	ck(not offer.is_empty() and not g.economy.contract.is_empty() and Guide.describe(g).is_empty() and g.contract_label.text==g.economy.contract_text(),"Existing active task has precedence over advice")
	g.refresh_hud();ck(snapshot(g)==task_digest,"Task progress unchanged by observing HUD")
	g.economy.cancel_contract();g.refresh_hud()
	# The real time model, not a local display-specific timer.
	g.sport_meet.tick(35.);g.refresh_hud()
	ck(Guide.describe(g).tournament.seconds==1 and Guide.describe(g).tournament.phase=="registration","One second remaining on true calendar")
	g.sport_meet.tick(1.);g.refresh_hud()
	ck(Guide.describe(g).tournament.phase=="next" and Guide.describe(g).tournament.seconds==84 and g.contract_label.text.contains("84 с"),"Registration closed; true wait of 84 seconds")
	g.sport_meet.tick(84.);g.refresh_hud()
	ck(Guide.describe(g).tournament.phase=="registration" and Guide.describe(g).tournament.seconds==36 and g.sport_meet.meet.id()==2,"Next true tournament window")
	# Physical walk-to-board fixture; actual E and real signup button.
	to(g,Venue.EVENT_ENTRY)
	ck(g.contract_label.text.contains("стойка [E]"),"Actual entry reticle distance allows board E")
	tap(g,KEY_E);await settle()
	var board=g.competition_panel
	ck(board.is_visible_in_tree() and Guide.describe(g).is_empty() and g.sport_meet.meet.registered<0,"Actual E opens board without enrolling")
	ck(not board.tiers[0].action.disabled and g.economy.balance==200,"Beginner can choose the real free entry")
	board.tiers[0].action.pressed.emit();await settle()
	ck(g.sport_meet.meet.registered==0 and g.economy.balance==200,"Explicit real signup, no fee")
	board.close();await settle();g.refresh_hud()
	ck(Guide.describe(g).tournament.phase=="registered" and Guide.describe(g).tournament.seconds==36 and g.contract_label.text.contains("записан"),"Advice follows actual registration instead of suggesting another activity")
	g.sport_meet.tick(15.);g.refresh_hud()
	var expected=Guide.describe(g).tournament.duplicate(true)
	ck(g.save_game(),"Actual slot saved in a registration window")
	var before_wallet:int=g.economy.balance
	await g.leave_to_menu();await settle(5);await app.start_slot(0);await settle()
	g=app.game
	if not is_instance_valid(g) or not g.session_ready:
		ck(false,"Normal menu reload failed");quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);g.refresh_hud()
	var restored=Guide.describe(g).tournament
	ck(restored.phase==expected.phase and abs(int(restored.seconds)-int(expected.seconds))<=1 and g.sport_meet.meet.registered==0 and g.economy.balance==before_wallet,"Save/reload preserves actual registration and countdown")
	# Wait for the real series controller to assign a station from population
	# and occupancy; no fabricated NPC field or result is injected.
	for i in range(400):
		if g.sport_meet.meet.station>=0 or g.sport_meet.meet.finalized:break
		g._process(.20)
	g.refresh_hud()
	var assigned=Guide.describe(g).tournament
	var live_sid:int=g.sport_meet.meet.station
	ck(live_sid>=0 and assigned.phase=="assigned" and assigned.station==live_sid and g.contract_label.text.contains(Guide.station_name(live_sid)) and assigned.seconds>=0 and assigned.seconds<=120,"Live actual assigned apparatus shown by exact number")
	ck(g.economy.balance==before_wallet and g.records.is_empty(),"Advice and enrollment alone cannot mint rewards or records")
	print("WALK_GUIDE live first_bar=",sid," assigned=",live_sid," restored seconds=",restored.seconds," active=",assigned.phase," / ",assigned.text)
	app.queue_free();await settle()
	print("WALK_GUIDANCE_SCENE ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
