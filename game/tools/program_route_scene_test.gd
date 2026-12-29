extends SceneTree
## Route-only witness. The production Game is unchanged; the test maps the
## route's world intent into real Godot stick actions and invokes ordinary
## Game._physics_process, including the actual E/F physical-key branches.
## Explicit scene fixtures (initial location/negative actor obstruction) are
## separate from every measured walk; no direct player relocation mid-route.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const Route=preload("res://core/program_route.gd")
const Program=preload("res://core/personal_training_program.gd")
const Stations=preload("res://station_layout.gd")
const District=preload("res://district_map.gd")
const Balance=preload("res://training_balance.gd")
const Steering=preload("res://locomotion_steering.gd")
const Athlete=preload("res://athlete.gd")
const OnlineClient=preload("res://online_client.gd")
const Actions=["walk_left","walk_right","walk_forward","walk_back"]
var checks:=0
var failures:=0
var dt:=1./60.
var hz:=60
func _initialize()->void:call_deferred("run")
func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",what)
	return ok
func isolated_profile()->bool:
	var p:=OS.get_user_data_dir().replace("\\","/")
	var home:=OS.get_environment("XDG_DATA_HOME").replace("\\","/")
	var appdata:=OS.get_environment("APPDATA").replace("\\","/")
	return p.get_file().begins_with("DvorAudit_") or (not home.is_empty() and home.get_file().begins_with("dvor-auto-route-qa") and p.begins_with(home+"/")) or (not appdata.is_empty() and appdata.get_file().begins_with("dvor-auto-route-qa") and p.begins_with(appdata+"/"))
func settle(count:=5)->void:
	for i in range(count):await process_frame
func release_axes()->void:
	for action in Actions:Input.action_release(action)
	Input.flush_buffered_events()
func key(g:Node,code:Key,down:bool)->void:
	var input:=InputEventKey.new()
	input.physical_keycode=code;input.keycode=code;input.pressed=down
	Input.parse_input_event(input);Input.flush_buffered_events()
	ck(Input.is_physical_key_pressed(code)==down,"Actual engine physical key state %d=%s"%[code,str(down)])
	g._physics_process(dt)
func tap(g:Node,code:Key)->void:
	key(g,code,true);key(g,code,false)
func step(g:Node,seconds:float)->void:
	release_axes()
	for i in range(ceili(seconds/dt)):g._physics_process(dt)
func fixture(g:Node,pos:Vector3)->bool:
	# Test-only starting condition, never a movement mechanism.
	release_axes()
	if g.mounted or g.walk_static_blocked(pos) or not District.contains_resident(pos):return false
	g.walk_pos=pos;g.athlete.position=pos;g.athlete.rotation=Vector3.ZERO
	g.net_walk_speed=0.;g.walk_angular_velocity=0.
	g.walk_motion_direction=Vector3.FORWARD;g.walk_gait_direction=Vector2(0.,-1.)
	g.collision_recoil_velocity=Vector3.ZERO
	g.refresh_hud()
	return true
func digest(g:Node)->String:
	# Walking/recovery legitimately changes fatigue and resource timers.
	# Hold actual *earned* state, not those physiological clocks, fixed.
	return JSON.stringify([g.records,g.physique,g.strength,g.endurance,g.growth,g.mastery,g.mastered,g.total_training,g.economy.balance,g.economy.transactions,g.economy.paid_events,g.economy.training_paid_at,g.practice_circuit.weekly_snapshot()]).sha256_text()
func raw_row(ex:int,kg:float,target:=1)->Dictionary:
	return Program.row(ex,kg,target,1,0)
func display_row(ex:int,kg:float,target:=1)->Dictionary:
	var row:=raw_row(ex,kg,target)
	row.timed=ex==9 or ex in Balance.STATICS
	return row
func activate_row(g:Node,ex:int,kg:float)->Dictionary:
	if not g.practice_circuit.weekly_snapshot().is_empty():
		if not ck(g.practice_circuit.cancel_week(),"Cancel old QA prescription normally"):return {}
	if not ck(g.practice_circuit.begin_custom_week([[raw_row(ex,kg)],[raw_row(1,0.)],[raw_row(0,0.)]]),"Create actual weekly prescription"):return {}
	var row:Dictionary=g.practice_circuit.weekly_view().get("current",{})
	ck(not row.is_empty() and int(row.ex)==ex and float(row.kg)==kg and Route.row_allowed(g,row),"Actual current weekly row")
	return row
func axis_hook(g:Node,world:Vector2)->bool:
	# The route is not installed into production input. For this isolated
	# test only, drive the normal Godot action map using inverse camera yaw
	# and the actual Steering.read_axes circular 0.18 deadzone.
	release_axes()
	var rotated:=Vector3(world.x,0.,world.y).rotated(Vector3.UP,-float(g.yard.rendered_yaw))
	var desired:=Vector2(rotated.x,rotated.z).limit_length(1.)
	if desired.length_squared()>0.:
		var raw:=desired.normalized()*(.18+.82*desired.length())
		if raw.x<0.:Input.action_press("walk_left",-raw.x)
		elif raw.x>0.:Input.action_press("walk_right",raw.x)
		if raw.y<0.:Input.action_press("walk_forward",-raw.y)
		elif raw.y>0.:Input.action_press("walk_back",raw.y)
	Input.flush_buffered_events()
	return Steering.read_axes().distance_to(desired)<.00025
func walk_route(g:Node,route,tag:String)->Dictionary:
	var authority_before:=digest(g)
	var origin:Vector3=g.athlete.position
	var length:=0.;var peak_speed:=0.;var largest_step:=0.;var driven:=0
	var last:Dictionary={}
	for i in range(ceili(route.deadline/dt)+2):
		release_axes()
		last=route.intent(g,dt)
		if last.invalid or last.arrived:break
		if not ck(not g.mounted and g.station_id==-1 and not g.active,"No auto reservation or work before arrival "+tag):break
		var pos:Vector3=g.athlete.position
		var recoil:float=g.collision_recoil_velocity.length()
		var move:Vector2=last.move
		if not ck(move.is_finite() and move.length()<=1.00001 and axis_hook(g,move),"Actual action/deadzone readback "+tag):break
		if move.length_squared()>.0001:driven+=1
		g._physics_process(dt)
		release_axes()
		var now:Vector3=g.athlete.position
		var distance:=now.distance_to(pos)
		length+=distance;largest_step=maxf(largest_step,distance);peak_speed=maxf(peak_speed,g.net_walk_speed)
		if not ck(not g.mounted and g.station_id==-1 and not g.active and now.is_finite() and District.contains_resident(now) and not g.walk_static_blocked(now),"Actual unmoved ownership, walkable body "+tag):break
		if not ck(distance<=(Athlete.WALK_SPEED+recoil)*dt+.0015 and g.net_walk_speed<=Athlete.WALK_SPEED+.001,"Actual swept locomotion step, no teleport "+tag):break
		if not ck(Route.precise_static(g,pos,now),"Actual traversed segment inside real world "+tag):break
	release_axes()
	ck(digest(g)==authority_before,"No earned state/weekly marks/transaction mutation while walking "+tag)
	print("PROGRAM_ROUTE_WALK ",tag," hz=",hz," start=",origin," goal=",route.target," pos=",g.athlete.position," waypoints=",route.path.size()," driven=",driven," walked=",length," speed=",peak_speed," step_mm=",largest_step*1000.," arrived=",last.get("arrived",false)," invalid=",last.get("invalid",true)," reason=",last.get("error",""))
	return {"intent":last,"distance":length,"driven":driven,"peak":peak_speed}
func mount_arrived(g:Node,route,is_floor:bool,tag:String)->void:
	var before:=digest(g)
	var now:Vector3=g.athlete.position
	ck(Vector2(now.x-route.target.x,now.z-route.target.z).length()<=Route.ARRIVE_DISTANCE and g.net_walk_speed<=Route.ARRIVE_SPEED and g.collision_recoil_velocity.length()<=Route.ARRIVE_SPEED,"Actual stopped within 18cm/0.12m/s "+tag)
	if is_floor:
		ck(route.station==-1 and Route.floor_goal(g,now) and g.floor_training_safe(now),"Actual F footprint "+tag)
		tap(g,KEY_F);ck(g.mounted and g.station_id==-1 and g.exercise==1,"Actual F physical-key branch "+tag)
	else:
		ck(Stations.nearest(now)==route.station and Route.station_free(g,route.station,route.exercise) and g.station_open_for_training and not Route.other_e_target(g,now),"Actual E target is free and correct "+tag)
		tap(g,KEY_E);ck(g.mounted and g.station_id==route.station and Stations.family(g.exercise)==Stations.family(route.exercise),"Actual E physical-key branch "+tag)
	step(g,.8)
	ck(g.mounted and g.mount_blend>=.99 and not g.active,"Actual mount complete, no exercise performed "+tag)
	tap(g,KEY_E);step(g,.8)
	ck(not g.mounted and not g.dismounting and g.station_id==-1,"Actual E releases station "+tag)
	ck(digest(g)==before,"No earned marks/record/wallet from mount or exit "+tag)

func positive_routes(g:Node)->void:
	var row:=activate_row(g,23,8.)
	if row.is_empty():return
	var route=Route.new();var chosen:=false
	# A real north/south/outside approach must route around the hall wall.
	# Check the actual collision map, not an assumed wall location.
	for point in [Vector3(0,0,-3.5),Vector3(-11,0,-13),Vector3(14,0,-13),Vector3(0,0,-3.0)]:
		if not fixture(g,point):continue
		var plan:Dictionary=route.plan(g,row)
		if plan.ok and int(plan.station)==16 and route.path.size()>1 and not Route.precise_static(g,point,route.target) and float(plan.path_length)>point.distance_to(route.target)+.04:
			chosen=true;break
	if ck(chosen,"Actual Scott hallway detour via shared NPC AStar"):
		var result:=walk_route(g,route,"hall-scott")
		if ck(bool(result.intent.get("arrived",false)) and float(result.distance)>.5 and int(result.driven)>3,"Actually walk around hall wall to Scott"):
			mount_arrived(g,route,false,"hall-scott")
	if g.mounted:return
	row=activate_row(g,1,0.)
	if row.is_empty():return
	route=Route.new()
	var found:=false
	for point in [Vector3(0,0,2.7),Vector3(4.5,0,4.0),Vector3(-4.5,0,10.5),Vector3(0,0,12.7)]:
		if not fixture(g,point):continue
		var plan:Dictionary=route.plan(g,row)
		if plan.ok and float(plan.path_length)>.5:
			found=true;break
	if ck(found,"Actual outdoor mat route"):
		var result:=walk_route(g,route,"floor")
		if ck(bool(result.intent.get("arrived",false)) and float(result.distance)>.4 and int(result.driven)>3,"Actually walk to F mat"):
			mount_arrived(g,route,true,"floor")

func family_row(sid:int)->Dictionary:
	match Stations.station_type(sid):
		0:return display_row(0,0.)
		5:return display_row(5,0.)
		6:return display_row(6,20.)
		22:return display_row(22,20.)
		23:return display_row(23,8.)
		24:return display_row(24,2.)
		28:return display_row(28,0.)
	return {}
func avoid_others(sid:int)->Array:
	var out:Array=[]
	for other in Stations.TYPES.size():
		if other!=sid and Stations.station_type(other)==Stations.station_type(sid):out.append(other)
	return out
func occupation(g:Node,index:int)->void:
	# Form actual candidate routes before an actual resident planner reserves
	# one. No fabricated reservation for this primary race witness.
	if not ck(fixture(g,Vector3(0.,0.,3.0)),"Safe claim fixture"):return
	var routes:Dictionary={}
	for sid in Stations.TYPES.size():
		var route=Route.new()
		if route.plan(g,family_row(sid),avoid_others(sid)).ok:routes[sid]=route
	var npc=g.npc_crowd
	# Explicit synthetic initial resident plan cursor only (Maxim's true
	# first routine is pull-ups). Actual begin_plan chooses/path-reserves
	# the free station itself; the test never writes a primary claim.
	npc.profiles[index].cursor=0
	npc.profiles[index].goal_cursor=0
	for attempt in range(8):
		var a:Dictionary=npc.agents[index]
		if a.phase=="walk" and int(a.station)>=0:break
		if a.phase!="rest" or int(a.station)>=0:break
		npc.begin_plan(index,[])
	var a:Dictionary=npc.agents[index]
	var sid:=int(a.station)
	if not ck(a.phase=="walk" and sid>=0 and routes.has(sid),"Actual NPC planner takes previously available approach"):return
	ck(not g.all_occupied_stations().has(sid) and Route.approaching_resident(g,sid),"Actual approaching claim distinct from mounted E availability")
	var route=routes[sid]
	var denial:Dictionary=route.intent(g,dt)
	ck(denial.invalid and denial.move==Vector2.ZERO and not g.mounted and g.station_id==-1,"Approaching NPC wins before player mount")
	var retry=Route.new()
	var alternative:Dictionary=retry.plan(g,family_row(sid),[sid])
	var alternatives:=0
	for other in routes:
		if other!=sid and Stations.station_type(other)==Stations.station_type(sid):alternatives+=1
	if alternatives>0:
		ck(alternative.ok and int(alternative.station)!=sid and Stations.station_type(int(alternative.station))==Stations.station_type(sid),"Replan to a different free same-family station")
	else:
		ck(not alternative.ok,"No unclaimed same-family apparatus; wait instead")
	print("PROGRAM_ROUTE_ACTUAL_CLAIM sid=",sid," ex=",a.ex," path=",a.path.size()," replan=",alternative)
	# Let the real resident simulation turn the approaching claim into an
	# actual mounted reservation. The player remains off apparatus.
	var reached:=false
	for i in range(ceili(40./dt)):
		if g.all_occupied_stations().has(sid):reached=true;break
		g._process(dt)
		if int(npc.agents[index].station)!=sid:break
	if ck(reached,"Real approaching NPC reaches mounted reservation"):
		ck(not Route.station_free(g,sid,int(a.ex)) and not Route.new().plan(g,family_row(sid),avoid_others(sid)).ok,"Actual occupied station denied")
		print("PROGRAM_ROUTE_ACTUAL_OCCUPIED sid=",sid," phase=",npc.agents[index].phase)

func negatives(g:Node,index:int)->void:
	if not ck(fixture(g,Vector3(0.,0.,3.0)),"Safe manual/negative fixture"):return
	var row:=display_row(0,0.)
	var route=Route.new()
	if not ck(route.plan(g,row).ok,"Valid manual override route"):return
	Input.action_press("walk_left",.20);Input.flush_buffered_events()
	var axis:=Steering.read_axes()
	ck(axis.length()>0. and axis.length()<.10,"Actual tiny nonzero post-deadzone manual stick")
	var intent:Dictionary=route.intent(g,dt)
	ck(intent.invalid and intent.move==Vector2.ZERO,"Tiny manual input cancels route")
	g._physics_process(dt);release_axes()
	ck(not g.mounted and g.station_id==-1,"Actual manual walking keeps station unclaimed")
	step(g,.4)
	for code in [KEY_SHIFT,KEY_SPACE,KEY_E,KEY_F]:
		if not ck(route.plan(g,row).ok,"Route before actual manual key"):break
		var event:=InputEventKey.new()
		event.physical_keycode=code;event.keycode=code;event.pressed=true
		Input.parse_input_event(event);Input.flush_buffered_events()
		ck(Input.is_physical_key_pressed(code) and route.intent(g,dt).invalid,"Real manual key takes precedence "+str(code))
		event=InputEventKey.new();event.physical_keycode=code;event.keycode=code;event.pressed=false
		Input.parse_input_event(event);Input.flush_buffered_events()
		ck(not Input.is_physical_key_pressed(code),"Actual key released")
	# The real UI touch effort/control flags must also stop the route.
	if ck(route.plan(g,row).ok,"Route before manual touch"):
		g.effort_touch=true
		ck(route.intent(g,dt).invalid,"Real effort touch flag cancels route")
		g.effort_touch=false;g.control_touch=true
		ck(route.intent(g,dt).invalid,"Real control touch flag cancels route")
		g.control_touch=false
	var invalid:=display_row(6,20.)
	invalid.kg=20.0001
	ck(not Route.row_allowed(g,invalid) and not route.plan(g,invalid).ok,"Shared strict invalid plate weight rejected")
	invalid=display_row(0,2.5)
	if not bool(g.mastered[0]):ck(not Route.row_allowed(g,invalid),"No locked extra weight")
	invalid=display_row(1,0.);invalid.timed=true
	ck(not route.plan(g,invalid).ok,"Timed metadata cannot contradict real exercise")
	ck(not Route.floor_goal(g,Vector3(1.,0.,-10.7)),"Actual hall floor is not F mat")
	ck(Route.other_e_target(g,g.yard.locker_position+Vector3(0.,0.,-.65)) and Route.other_e_target(g,District.SHOP_POINTS.grocery) and Route.other_e_target(g,District.EVENT_ENTRY),"Actual locker/shop/competition E priorities rejected")
	if ck(route.plan(g,row).ok,"Route before pause"):
		g.pause_panel.show()
		ck(route.intent(g,dt).invalid and not route.plan(g,row).ok,"Pause stops route and new planning")
		g.pause_panel.hide()
	# Synthetic **canonical negative fixture**, deliberately separate from
	# genuine approaching/occupied witness above: mark all same-family E
	# lanes occupied in real authority rows, recheck actual occupancy API.
	var npc=g.npc_crowd;var previous:Array=npc.agents.duplicate(true);var slot:=0
	for sid in Stations.TYPES.size():
		if Stations.station_type(sid)!=0:continue
		var a:Dictionary=npc.agents[slot];a.station=sid;a.phase="train";a.ex=0;a.population_absent=false;slot+=1
	ck(not route.plan(g,row).ok and g.all_occupied_stations().size()>=slot and not g.mounted,"All compatible canonical lanes busy; no reservation")
	npc.agents=previous
	# Inject one blocked *visible actor* into a planned lane in this test
	# fixture. Player movement still runs only through the real guard.
	var actor=npc.actors[index]
	if not ck(is_instance_valid(actor) and actor.visible,"Real actor for blocked approach"):return
	if not ck(route.plan(g,row).ok,"Before blocking the approach"):return
	var old_actor:Vector3=actor.position
	var old_agent:Dictionary=npc.agents[index].duplicate(true)
	actor.position=route.target
	npc.agents[index].pos=route.target;npc.agents[index].phase="rest";npc.agents[index].station=-1
	var blocked:Dictionary=walk_route(g,route,"blocked-approach")
	ck(blocked.intent.get("invalid",false) and not blocked.intent.get("arrived",false) and not g.mounted,"Real visible obstruction invalidates route, no mount")
	actor.position=old_actor;npc.agents[index]=old_agent
	route.clear()
	ck(route.intent(g,dt).invalid and route.station==-2,"Cleared route has no stale command")

func guest_checkpoint_controls(g:Node)->void:
	# Detached genuine OnlineClient with serialized current NPC rows.
	# This is a guest observer data fixture, never a network session.
	var npc=g.npc_crowd
	var rows:Array=npc.checkpoint_data()
	if not ck(rows.size()==30,"Actual serialized NPC checkpoint"):return
	var net:=OnlineClient.new()
	net.ready_online=true;net.role="guest";net.npc_checkpoint=rows.duplicate(true)
	var old_online:bool=npc.online;var old_authority:bool=npc.authority
	g.online_connection=net;npc.authority=false;npc.online=true
	var sid:=16
	net.npc_checkpoint[1].station=sid;net.npc_checkpoint[1].phase="walk";net.npc_checkpoint[1].population_absent=false
	ck(Route.can_route(g) and Route.approaching_resident(g,sid) and not Route.station_free(g,sid,23),"Serialized guest approaching claim denied")
	net.npc_checkpoint.pop_back()
	ck(not Route.can_route(g) and Route.approaching_resident(g,sid) and Route.floor_claimed(g,Stations.FLOOR_POINTS[0]),"Incomplete guest checkpoint fails closed")
	net.npc_checkpoint=rows.duplicate(true);net.npc_checkpoint[1].station="bad"
	ck(Route.approaching_resident(g,sid) and Route.floor_claimed(g,Stations.FLOOR_POINTS[0]),"Malformed guest checkpoint fails closed")
	net.npc_checkpoint=rows.duplicate(true);net.reconnecting=true
	ck(not Route.can_route(g),"Guest reconnect invalidates route")
	npc.authority=old_authority;npc.online=old_online;g.online_connection=null;net.free()

func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--route-hz="):hz=int(arg.get_slice("=",1))
	if hz not in [30,60,120] or not isolated_profile():
		printerr("Refusing nonprivate user-data root or invalid test rate ",OS.get_user_data_dir());quit(2);return
	dt=1./float(hz);seed(42872)
	var app:=Startup.new()
	var folder:="user://auto_route_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(folder,folder.path_join("unused.json"))
	root.add_child(app);await settle();await app.start_slot(0,"Маршрут")
	var g=app.game
	if not ck(is_instance_valid(g) and g.session_ready,"Fresh actual Game and profile"):quit(1);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	if not ck(g.npc_crowd.authority and g.npc_crowd.agents.size()==30 and g.npc_crowd.navigation_ready and g.athlete.anatomical_model.d7_ready(),"Actual authority, D7 and shared path grid"):quit(1);return
	ck(g.npc_crowd.request_population(2),"Real two-resident controlled scene")
	await settle()
	var index:=1 # Maxim's existing actual plan begins with pull-ups.
	if not ck(is_instance_valid(g.npc_crowd.actors[index]) and g.npc_crowd.actors[index].visible and g.npc_crowd.population_count(g.npc_crowd.agents)==2,"Actual visible controlled residents and 30 stable rows"):quit(1);return
	print("PROGRAM_ROUTE_FIXTURE hz=",hz," height_cm=",g.height_cm," mass_kg=",g.body_mass()," user_data=",OS.get_user_data_dir()," resident=",index)
	positive_routes(g)
	if not g.mounted:occupation(g,index)
	if not g.mounted:negatives(g,index)
	if not g.mounted:guest_checkpoint_controls(g)
	release_axes()
	print("PROGRAM_ROUTE_SCENE hz=",hz," ",checks," checks, ",failures," failures")
	app.queue_free();await settle()
	quit(0 if failures==0 else 1)
