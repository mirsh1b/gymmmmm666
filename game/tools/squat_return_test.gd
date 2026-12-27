extends SceneTree
const P=preload("res://plate_load.gd")
const S=preload("res://station_layout.gd")
const Y=preload("res://yard.gd")
const NPC=preload("res://npc_crowd.gd")
const Net=preload("res://online_client_state.gd")
const Contact=preload("res://athlete.gd").SQUAT_BAR_CONTACT
var checks:=0;var bad:=0
func ck(b:bool,m:String)->void:
	checks+=1
	if not b:bad+=1;if bad<=12:push_error(m)
func top(n:MeshInstance3D,origin:Vector3)->float:
	var faces:=n.mesh.get_faces();var a:=n.to_local(origin-Vector3.UP*.060);var b:=n.to_local(origin-Vector3.UP*.003);var r:float=-INF
	for i in range(0,faces.size(),3):
		var hit=Geometry3D.segment_intersects_triangle(a,b,faces[i],faces[i+1],faces[i+2])
		if hit!=null:r=maxf(r,n.to_global(hit).y)
	return r
func snap(sid:int,kg:float)->Array:
	var c:=S.center(sid);return [c.x,0,c.z,0,1,22,.5,.1,1,kg,0,0,1,[0,0,0,0,0,0],2,-1,0,0,0]
func sides(bar:Node3D,stack:Array)->bool:
	for sign_value in [-1,1]:
		var found:Array=[]
		for n:Node in bar.get_children():
			if n is MeshInstance3D and n.visible and n.has_meta("casting_kg") and signf(n.position.x)==sign_value:found.append(n)
		found.sort_custom(func(a,b):return absf(a.position.x)<absf(b.position.x))
		if found.map(func(n):return float(n.get_meta("casting_kg")))!=stack:return false
	return true
func _initialize()->void:call_deferred("run")
func run()->void:
	print("SQUAT_GATE stage=instantiate")
	var y:=Y.new();root.add_child(y);await process_frame;print("SQUAT_GATE stage=legal-loads")
	var net:=Net.new();var npc:=NPC.new();var vis=y.squat_return_display;var bars:=y.squat_bars
	var g={"yard":y,"mounted":false,"station_id":-1,"exercise":0,"squat_stack":[],"mass":0.,"online_connection":net,"npc_crowd":npc}
	ck(vis.remembered.is_empty() and vis.meshes.is_empty() and bars.size()==3,"No manufactured history on a fresh game")
	var max_radius:=0.;var min_plate_x:float=INF;var legal:=0
	# The actual transformed casting AABB bounds every indexed triangle, including
	# raised letters: no assumption that the largest plate is a particular weight.
	for i in 203:
		var kg:=20.+2.5*i
		if not P.representable(kg):continue
		legal+=1;var stk:=P.for_weight(kg);vis.display(bars,9,stk)
		ck(sides(bars[0],stk),"Exact symmetric ordered moulds "+str(kg))
		for n:Node in bars[0].get_children():
			if not(n is MeshInstance3D and n.visible and n.has_meta("casting_kg")):continue
			var bounds:AABB=n.transform*n.mesh.get_aabb()
			min_plate_x=minf(min_plate_x,minf(absf(bounds.position.x),absf(bounds.end.x)))
			max_radius=maxf(max_radius,maxf(absf(bounds.position.z),absf(bounds.end.z)))
	var thin:Array=[];thin.resize(26);thin.fill(1.25);vis.display(bars,9,thin);ck(sides(bars[0],thin),"Lazy symmetric pool holds all 26 physical pairs")
	vis.display(bars,9,null);print("SQUAT_GATE stage=triangles legal=",legal)
	var ntri:=0;var seats:=0;var max_seat_mm:=0.
	for bar:Node3D in bars:
		for n:Node in y.get_children():
			if not n is MeshInstance3D or not(str(n.name).begins_with("SquatShaftCradle") or str(n.name).begins_with("SquatCupBridges")) or n.position.distance_to(bar.position)>1.0:continue
			var m:ArrayMesh=n.mesh;var a:=m.surface_get_arrays(0);var vv:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var nn:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var ii:PackedInt32Array=a[Mesh.ARRAY_INDEX]
			for i in range(0,ii.size(),3):
				var p:Vector3=bar.to_local(n.to_global(vv[ii[i]]));var q:Vector3=bar.to_local(n.to_global(vv[ii[i+1]]));var r:Vector3=bar.to_local(n.to_global(vv[ii[i+2]]));ntri+=1
				var separation:bool=maxf(absf(p.x),maxf(absf(q.x),absf(r.x)))<min_plate_x-.001 or maxf(p.z,maxf(q.z,r.z)) < -max_radius-.001
				ck(separation,"Actual stationary J/brace triangle separates from envelope of all ordered castings")
				var norm:Vector3=(vv[ii[i+2]]-vv[ii[i]]).cross(vv[ii[i+1]]-vv[ii[i]])
				ck(norm.length_squared()>1e-20 and norm.dot(nn[ii[i]])>0.,"Solid winding on each bracket face")
			if str(n.name).begins_with("SquatShaftCradle"):
				var origin:=Vector3(n.global_position.x+.00031,bar.global_position.y,bar.global_position.z+.00013);var gap_mm:float=1000.*absf(top(n,origin)-top(bar.get_child(0),origin));max_seat_mm=maxf(max_seat_mm,gap_mm);seats+=1;ck(gap_mm<.15,"Saddle touches 28mm shaft from below: "+str(gap_mm)+" mm")
	ck(legal==198 and seats==6 and ntri==(176*2+72)*3,"All legal loads, 6 separate true seats and 3 paired rear brackets")
	print("SQUAT_GATE measured seats=",seats," triangles=",ntri," max_contact_mm=",max_seat_mm)
	# Controlled legitimate NPC station, actual reservation and snapshot producers.
	npc.authority=true;npc.agents=[{"station":9,"ex":22,"phase":"walk","blend":0.,"pos":S.center(9),"kg":120.,"yaw":0.,"height":.5,"sway":.1,"form":1.,"grip":0,"air":-1.,"speed":0.,"reps":0,"hold":0.}];npc.profiles=[{"growth":[0,0,0,0,0,0],"hair":0}]
	vis.observe(g,[9],Contact);ck(not vis.remembered.has(9),"Mere reservation or walking to rack is not a witnessed load")
	npc.agents[0].phase="train";npc.agents[0].blend=1.;var states:Array=npc.snapshots();var occ:Array=npc.occupied();ck(states[0][9]==120. and occ==[9],"Production NPC occupancy and 19-field snapshot")
	vis.observe(g,occ,Contact);ck(sides(bars[0],P.for_weight(120.)),"Authority NPC canonical 120, not player's custom stack")
	npc.authority=false;net.ready_online=true;net.role="guest";net.npc_stations=[9];net.npc_states=states;vis.display(bars,9,null);vis.observe(g,[9],Contact);ck(sides(bars[0],P.for_weight(120.)),"Same confirmed guest NPC snapshot and station render same castings")
	net.npc_stations=[];net.npc_states=[];net.players={"host":snap(10,50.)};net.player_stations={"host":10};net.player_plates={"host":[10.,5.]};vis.observe(g,[10],Contact);ck(sides(bars[1],[10.,5.]),"Remote exact combination from normal packet")
	net.player_plates.host=[15.];vis.observe(g,[10,10],Contact);ck(sides(bars[1],[10.,5.]),"Contended ownership cannot attribute a new load")
	vis.observe(g,[10],Contact);ck(sides(bars[1],[15.]),"Same mass, different reported remote combination")
	net.players.host[4]=0;net.player_stations.host=-1;net.player_plates.host=null;vis.observe(g,[],Contact);ck(sides(bars[1],[15.]),"After release retain last observed value")
	net.players.host=snap(10,50.);net.player_stations.host=10;vis.observe(g,[10],Contact);ck(sides(bars[1],[]) and not vis.remembered.has(10),"Unknown peer stack is never replaced with a guess")
	ck(not vis.remembered.has(11) and sides(bars[2],[]) and sides(bars[0],P.for_weight(120.)),"Third rack remains unobserved, first retains NPC load")
	print("SQUAT_VISUAL checks=",checks," errors=",bad," totals=",legal," saddle_triangles=",ntri," contact_mm=",max_seat_mm," min_abs_x=",min_plate_x," max_radial_z=",max_radius)
	net.free();npc.free();y.queue_free();await process_frame;quit(1 if bad else 0)
