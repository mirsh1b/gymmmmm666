extends RefCounted
## A visual presence witness only: reservations, loads and actor poses remain
## authoritative elsewhere. Retain the real parked rod until its unique
## occupant actually draws the carried rod. No synthetic transfer animation.
const Stations=preload("res://station_layout.gd")
const TARGETS=[2,5,8,16]
const OCCUPIED_PHASES=["mount","train","exit","failed","fall"]
var queued:=false

static func packet_at(packet:Variant,sid:int)->bool:
	if not packet is Array or packet.size()!=19:return false
	for index in [0,2,4,5]:
		if not (packet[index] is int or packet[index] is float) or not is_finite(float(packet[index])):return false
	return float(packet[4])==1. and float(packet[5])==float(Stations.station_type(sid)) and Stations.remote_station(packet)==sid

static func live_rod(actor,ex:int)->bool:
	if not is_instance_valid(actor) or not actor.is_visible_in_tree() or actor.motion_mode!=ex:return false
	if ex==6:return is_instance_valid(actor.bar) and actor.bar.is_visible_in_tree()
	if ex==23:
		var gear=actor.hand_equipment
		return is_instance_valid(gear) and gear.is_visible_in_tree() and gear.active_ex==23 and is_instance_valid(gear.scott) and gear.scott.is_visible_in_tree()
	return false

static func visitor_rod(visitor,sid:int,check_network:bool)->bool:
	if not is_instance_valid(visitor) or not visitor.is_visible_in_tree() or not packet_at(visitor.snapshot,sid):return false
	if check_network and visitor.network_frozen:return false
	if visitor.global_position.distance_to(Stations.center(sid))>Stations.REACH:return false
	var ex:=Stations.station_type(sid)
	return visitor.visual_ex==ex and live_rod(visitor.actor,ex)

static func attached(g,sid:int,occupied:Array)->bool:
	if occupied.count(sid)!=1:return false
	var ex:=Stations.station_type(sid)
	if g.mounted and g.station_id==sid:
		return g.exercise==ex and g.athlete.global_position.distance_to(Stations.center(sid))<=Stations.REACH and live_rod(g.athlete,ex)
	# A stale visual actor, a promise to train, or a duplicate packet claim
	# must never make the only real parked rod disappear.
	var claims:=0;var carrying:=false
	var net=g.online_connection
	if is_instance_valid(net) and net.ready_online:
		for role in net.players:
			if role==net.role:continue
			var packet:Variant=net.players[role]
			var inferred:int=Stations.remote_station(packet) if packet_at(packet,sid) else -1
			var claim:Variant=net.player_stations.get(role,inferred)
			if not (claim is int or claim is float) or not is_finite(float(claim)) or float(claim)!=float(sid):continue
			claims+=1
			if packet_at(packet,sid) and g.remote_players.has(role):carrying=carrying or visitor_rod(g.remote_players[role],sid,true)
	var crowd=g.npc_crowd
	if is_instance_valid(crowd) and crowd.authority:
		for i in crowd.agents.size():
			var a:Dictionary=crowd.agents[i]
			if int(a.get("station",-1))!=sid or str(a.get("phase","")) not in OCCUPIED_PHASES:continue
			claims+=1
			if int(a.get("ex",-1))==ex and i<crowd.actors.size():carrying=carrying or visitor_rod(crowd.actors[i],sid,false)
	elif is_instance_valid(crowd) and crowd.online and is_instance_valid(net) and net.ready_online and sid in net.npc_stations:
		for i in net.npc_states.size():
			if not packet_at(net.npc_states[i],sid):continue
			claims+=1
			if i<crowd.actors.size():carrying=carrying or visitor_rod(crowd.actors[i],sid,true)
	return claims==1 and carrying

func sync(g,occupied:Array)->void:
	if not is_instance_valid(g.yard):return
	for sid in TARGETS:
		var parked:Node3D
		if sid==16:parked=g.yard.specialty.free_bars.get(sid)
		else:
			var row:=Stations.rack_index(sid)
			if row>=0 and row<g.yard.rack_bars.size():parked=g.yard.rack_bars[row]
		if not is_instance_valid(parked):continue
		var wanted:=not attached(g,sid,occupied)
		if parked.visible!=wanted:parked.visible=wanted

func observe(g,occupied:Array)->void:
	sync(g,occupied)
	if queued:return
	for sid in TARGETS:
		if sid in occupied and not (g.mounted and g.station_id==sid):
			queued=true;_after_remote_pose.call_deferred(weakref(g));return

func _after_remote_pose(ref:WeakRef)->void:
	queued=false
	var g=ref.get_ref()
	if not is_instance_valid(g) or not g.is_inside_tree() or g.is_queued_for_deletion():return
	# Remote children may draw or release after the parent rack update in
	# this frame. Resample only the stationary four rods, never other stock.
	var now:Array=g.all_occupied_stations()
	if g.mounted and g.station_id>=0:now.append(g.station_id)
	sync(g,now)
