extends RefCounted
## A scene-local rendering witness, not a save, shared inventory or occupation rule.
const P=preload("res://plate_load.gd")
const Bars=preload("res://world/bar_hardware.gd")
const Stations=preload("res://station_layout.gd")
var remembered:Dictionary={}
var meshes:Dictionary={}
var npc_shapes:Dictionary={}

func display(bars:Array,sid:int,stack:Variant)->void:
	if sid<9 or sid>11 or sid-9>=bars.size():return
	# Unknown is deliberately bare. Unseen rows allocate no meshes.
	if stack==null and not remembered.has(sid):return
	if remembered.has(sid) and remembered[sid]==stack:return
	var bar:Node3D=bars[sid-9]
	var visible_stack:Array=stack if stack is Array else []
	if not visible_stack.is_empty() and not meshes.has(sid):
		var pair:Array=[]
		for k in 2:
			var n:=MeshInstance3D.new();n.rotation.z=PI*.5;bar.add_child(n);pair.append(n)
		meshes[sid]=pair
	if meshes.has(sid):P.layout(meshes[sid],visible_stack)
	Bars.locks(bar,P.used_mm(visible_stack))
	if stack==null:remembered.erase(sid)
	else:remembered[sid]=visible_stack.duplicate()

func observe(g,occupied:Array,contact:float)->void:
	if not (9 in occupied or 10 in occupied or 11 in occupied):return
	var claims:Dictionary={}
	if g.mounted and g.exercise==22 and g.station_id in [9,10,11] and occupied.count(g.station_id)==1:
		claims[g.station_id]=g.squat_stack if P.matches(g.squat_stack,g.mass) else null
	var net=g.online_connection
	if is_instance_valid(net) and net.ready_online:
		for role in net.players:
			if role==net.role:continue
			var s:Variant=net.players[role]
			if not s is Array or s.size()!=19 or int(s[4])!=1 or int(s[5])!=22:continue
			var sid:=Stations.remote_station(s)
			if sid not in [9,10,11] or int(net.player_stations.get(role,sid))!=sid or occupied.count(sid)!=1:continue
			var stack:Variant=net.player_plates.get(role)
			claims[sid]=stack if not claims.has(sid) and P.matches(stack,float(s[9])) else null
	var crowd=g.npc_crowd
	if is_instance_valid(crowd) and crowd.authority:
		for a:Dictionary in crowd.agents:
			var sid:=int(a.station)
			if sid not in [9,10,11] or int(a.ex)!=22 or str(a.phase) not in ["mount","train","exit","failed"]:continue
			if smoothstep(0.,1.,float(a.blend))<contact or Stations.nearest(a.pos,22)!=sid:continue
			npc_claim(claims,occupied,sid,float(a.kg))
	elif is_instance_valid(net) and net.ready_online:
		for s:Variant in net.npc_states:
			if not s is Array or s.size()!=19 or int(s[4])!=1 or int(s[5])!=22 or float(s[12])<contact:continue
			var sid:=Stations.remote_station(s)
			if sid in net.npc_stations:npc_claim(claims,occupied,sid,float(s[9]))
	for sid:int in claims:display(g.yard.squat_bars,sid,claims[sid])

func npc_claim(claims:Dictionary,occupied:Array,sid:int,kg:float)->void:
	if sid not in [9,10,11] or occupied.count(sid)!=1:return
	if claims.has(sid) or not P.representable(kg):claims[sid]=null;return
	# NPCs publish a scalar; use the same canonical castings as their actor.
	if not npc_shapes.has(kg):npc_shapes[kg]=P.for_weight(kg)
	claims[sid]=npc_shapes[kg]
